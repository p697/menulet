package com.ziweiliu.xiaojiudan.billing

import com.ziweiliu.xiaojiudan.ProductAnalytics
import com.ziweiliu.xiaojiudan.ProductEvent

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

enum class PlusAction { PURCHASE, RESTORE }

/** `message` and the unavailable reason are Chinese source strings, translated where they are shown. */
data class PlusState(
    val hasPlus: Boolean = false,
    val checkedEntitlements: Boolean = false,
    val price: String? = null,
    val loadingProduct: Boolean = false,
    val productUnavailable: Boolean = false,
    val playUnavailable: Boolean = false,
    val action: PlusAction? = null,
    val message: String? = null,
) {
    val busy: Boolean get() = action != null
}

/**
 * iOS `PlusStore` on Google Play. Entitlement comes only from Play's purchase records (its own on-device cache when
 * offline): nothing here is persisted, so no preference, backup or import can grant a purchase. A failed query keeps
 * the last known answer, so a network hiccup neither unlocks nor re-locks. Refreshed on start and whenever the app
 * returns to the foreground; restoring is the same query, run on a deliberate tap.
 */
class PlusStore(private val billing: PlayBilling, private val scope: CoroutineScope, private val flowGraceMs: Long = 5_000, private val entitlementWaitMs: Long = 10_000) {
    private val _state = MutableStateFlow(PlusState())
    val state: StateFlow<PlusState> = _state.asStateFlow()
    val hasPlus: Boolean get() = _state.value.hasPlus
    private val started = AtomicBoolean(false)
    /** A purchase update is authoritative; it invalidates scans started before it, as iOS `refreshVersion`. */
    private val refreshVersion = AtomicInteger()
    /** Counts purchase sheets opened; the one Play has not reported back on yet is `openFlow`. */
    private val flows = AtomicInteger()
    @Volatile private var openFlow = 0

    fun onForeground() {
        if (started.compareAndSet(false, true)) scope.launch { billing.updates.collect { handle(it) } }
        scope.launch { refreshEntitlements() }
        // Returning from Play's sheet normally brings its result first. If the listener never answers, stop
        // showing a purchase in progress after a short grace period; the refresh above still unlocks a real purchase.
        val flow = openFlow
        if (flow != 0) scope.launch {
            delay(flowGraceMs)
            if (openFlow == flow) { openFlow = 0; if (_state.value.action == PlusAction.PURCHASE) finish(null) }
        }
    }

    /**
     * The answer for a menu about to leave the app in a Plus style. Right after launch Play may not have answered yet;
     * wait for that first answer (bounded) so an owner is not shown the paywall by a race.
     */
    suspend fun entitlement(): Boolean {
        if (!_state.value.checkedEntitlements) {
            scope.launch { refreshEntitlements() }
            withTimeoutOrNull(entitlementWaitMs) { state.first { it.checkedEntitlements } }
        }
        return hasPlus
    }
    fun loadProduct() { scope.launch { loadProductNow() } }
    fun purchase() { scope.launch { purchaseNow() } }
    fun restore() { scope.launch { restoreNow() } }
    fun clearMessage() { _state.update { it.copy(message = null) } }

    internal suspend fun refreshEntitlements(): Pair<BillingCode, List<PlayPurchase>> {
        val version = refreshVersion.incrementAndGet()
        val result = billing.purchases()
        val (code, purchases) = result
        val owned = code == BillingCode.OK && PlusEntitlement.owned(purchases)
        // A scan overtaken by a newer one or by a purchase update can still prove ownership, never its absence.
        val current = version == refreshVersion.get()
        _state.update { it.copy(hasPlus = if (current && code == BillingCode.OK) owned else it.hasPlus || owned,
            checkedEntitlements = true, message = if (owned) null else it.message) }
        if (code == BillingCode.OK) acknowledge(purchases)
        return result
    }

    internal suspend fun loadProductNow() {
        if (_state.value.loadingProduct) return
        _state.update { it.copy(loadingProduct = true) }
        val (code, product) = billing.product()
        _state.update { it.copy(loadingProduct = false, price = product?.formattedPrice, productUnavailable = product == null,
            playUnavailable = product == null && code == BillingCode.UNAVAILABLE) }
    }

    internal suspend fun purchaseNow() {
        val current = _state.value
        if (current.busy || current.hasPlus || current.price == null) return
        _state.update { it.copy(action = PlusAction.PURCHASE, message = null) }
        val (code, purchases) = refreshEntitlements()
        if (hasPlus) return finish(null) // Any scan that saw the purchase has already granted it.
        if (code == BillingCode.OK && PlusEntitlement.pending(purchases)) return finish(PENDING)
        val flow = flows.incrementAndGet()
        ProductAnalytics.capture(ProductEvent.CHECKOUT)
        when (billing.launchPurchase()) {
            BillingCode.OK -> openFlow = flow // Play reports the outcome through `updates`; `handle` ends the action.
            BillingCode.CANCELED -> finish(null)
            BillingCode.ALREADY_OWNED -> { refreshEntitlements(); finish(if (hasPlus) null else PURCHASE_FAILED) }
            BillingCode.UNAVAILABLE -> finish(PLAY_UNAVAILABLE)
            else -> finish(PURCHASE_FAILED)
        }
    }

    internal suspend fun restoreNow() {
        if (_state.value.busy) return
        _state.update { it.copy(action = PlusAction.RESTORE, message = null) }
        val (code, purchases) = refreshEntitlements()
        // Decided on this query's own answer: a concurrent refresh may not have reached the state yet.
        finish(when {
            code == BillingCode.UNAVAILABLE -> PLAY_UNAVAILABLE
            code != BillingCode.OK -> RESTORE_FAILED
            PlusEntitlement.owned(purchases) -> RESTORED
            PlusEntitlement.pending(purchases) -> PENDING
            else -> NOTHING_TO_RESTORE
        })
    }

    internal suspend fun handle(update: PurchaseUpdate) {
        refreshVersion.incrementAndGet()
        openFlow = 0
        val purchasing = _state.value.action == PlusAction.PURCHASE
        var message: String? = null
        when (update.code) {
            BillingCode.OK -> {
                // Only ever grants: an update lists what just changed, not everything the account owns.
                if (PlusEntitlement.owned(update.purchases)) {
                    if (purchasing) ProductAnalytics.capture(ProductEvent.PURCHASED)
                    _state.update { it.copy(hasPlus = true, checkedEntitlements = true, message = null) }
                }
                else if (PlusEntitlement.pending(update.purchases)) message = PENDING
                else if (purchasing) message = UNVERIFIED
                acknowledge(update.purchases)
            }
            BillingCode.CANCELED -> Unit
            BillingCode.ALREADY_OWNED -> { refreshEntitlements(); if (!hasPlus) message = PURCHASE_FAILED }
            BillingCode.UNAVAILABLE -> message = PLAY_UNAVAILABLE
            else -> message = PURCHASE_FAILED
        }
        if (purchasing) finish(message)
        else if (message == PENDING) _state.update { it.copy(message = message) }
    }

    /** An acknowledgement that fails is retried on the next refresh; Play allows three days. */
    private suspend fun acknowledge(purchases: List<PlayPurchase>) {
        PlusEntitlement.unacknowledged(purchases).forEach { billing.acknowledge(it.token) }
    }

    private fun finish(message: String?) { _state.update { it.copy(action = null, message = message) } }

    companion object {
        const val PENDING = "付款正在处理中，完成后会自动解锁。"
        const val PURCHASE_FAILED = "购买未完成，请稍后重试。"
        const val UNVERIFIED = "暂时无法验证购买，请稍后恢复购买。"
        const val RESTORED = "购买已恢复。"
        const val NOTHING_TO_RESTORE = "这个 Google 账户下还没有这项购买。"
        const val RESTORE_FAILED = "恢复购买未完成，请检查网络后重试。"
        const val PLAY_UNAVAILABLE = "无法连接 Google Play。请确认已安装并登录 Play 商店后重试。"
        const val PRICE_UNAVAILABLE = "暂时无法读取价格，请检查网络后重试。"
    }
}
