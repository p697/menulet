package com.ziweiliu.xiaojiudan.billing

import com.ziweiliu.xiaojiudan.core.PlusAccess
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.flow.MutableSharedFlow

/** Google Play as the tests want it to answer. */
internal class FakeBilling : PlayBilling {
    override val updates = MutableSharedFlow<PurchaseUpdate>(extraBufferCapacity = 8)
    var purchasesResult: Pair<BillingCode, List<PlayPurchase>> = BillingCode.OK to emptyList()
    var productResult: Pair<BillingCode, PlayProduct?> = BillingCode.OK to PlayProduct("$9.99")
    var launchResult = BillingCode.OK
    val acknowledged = mutableListOf<String>()
    var launches = 0
    /** When set, the next purchases() query waits here, so an update can arrive while it is in flight. */
    var gate: CompletableDeferred<Unit>? = null
    override suspend fun product() = productResult
    override suspend fun purchases(): Pair<BillingCode, List<PlayPurchase>> {
        val result = purchasesResult
        gate?.let { gate = null; it.await() }
        return result
    }
    override suspend fun acknowledge(token: String): BillingCode { acknowledged += token; return BillingCode.OK }
    override suspend fun launchPurchase(): BillingCode { launches++; return launchResult }
}

internal fun purchase(state: PurchaseState, token: String = "t", acknowledged: Boolean = false, product: String = PlusAccess.PRODUCT_ID) =
    PlayPurchase(listOf(product), state, token, acknowledged)
