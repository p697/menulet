package com.ziweiliu.xiaojiudan.billing

import com.ziweiliu.xiaojiudan.core.PlusAccess
import kotlinx.coroutines.flow.Flow

/** Google Play's response codes, folded into the outcomes the paywall distinguishes. */
enum class BillingCode { OK, CANCELED, ALREADY_OWNED, UNAVAILABLE, NETWORK, ERROR }

enum class PurchaseState { PURCHASED, PENDING, UNSPECIFIED }

data class PlayPurchase(val products: List<String>, val state: PurchaseState, val token: String, val acknowledged: Boolean)

/** What the PurchasesUpdatedListener delivers: a finished purchase flow, or a pending purchase completing later. */
data class PurchaseUpdate(val code: BillingCode, val purchases: List<PlayPurchase>)

/** The one-time product as Play prices it for this account. */
data class PlayProduct(val formattedPrice: String)

/**
 * The thin seam over the Play Billing Library. Everything above it (entitlement, acknowledgement, messages) is
 * plain Kotlin and tested with a fake; the real client lives in `GooglePlayBilling`.
 */
interface PlayBilling {
    val updates: Flow<PurchaseUpdate>
    suspend fun product(): Pair<BillingCode, PlayProduct?>
    suspend fun purchases(): Pair<BillingCode, List<PlayPurchase>>
    suspend fun acknowledge(token: String): BillingCode
    /** Opens Play's purchase sheet over the resumed activity; its result arrives through [updates]. */
    suspend fun launchPurchase(): BillingCode
}

/** Only platform-confirmed purchases count. A pending purchase never unlocks anything. */
internal object PlusEntitlement {
    private fun PlayPurchase.isPlus() = PlusAccess.PRODUCT_ID in products
    fun owned(purchases: List<PlayPurchase>) = purchases.any { it.isPlus() && it.state == PurchaseState.PURCHASED }
    fun pending(purchases: List<PlayPurchase>) = purchases.any { it.isPlus() && it.state == PurchaseState.PENDING }
    /** Play refunds a purchase that stays unacknowledged for three days. */
    fun unacknowledged(purchases: List<PlayPurchase>) = purchases.filter { it.isPlus() && it.state == PurchaseState.PURCHASED && !it.acknowledged }
}
