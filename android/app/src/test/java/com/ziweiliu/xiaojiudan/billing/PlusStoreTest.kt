package com.ziweiliu.xiaojiudan.billing

import com.android.billingclient.api.BillingClient.BillingResponseCode
import com.ziweiliu.xiaojiudan.core.PlusAccess
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class PlusStoreTest {
    private class FakeBilling : PlayBilling {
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

    private fun purchase(state: PurchaseState, token: String = "t", acknowledged: Boolean = false, product: String = PlusAccess.PRODUCT_ID) =
        PlayPurchase(listOf(product), state, token, acknowledged)
    private val billing = FakeBilling()
    private val store = PlusStore(billing, CoroutineScope(Dispatchers.Unconfined), flowGraceMs = 20, entitlementWaitMs = 200)

    @Test fun onlyPurchasedUnlocksAndIsAcknowledged() = runBlocking {
        billing.purchasesResult = BillingCode.OK to listOf(purchase(PurchaseState.PENDING, "pending"))
        store.refreshEntitlements()
        assertFalse(store.hasPlus)
        assertTrue(store.state.value.checkedEntitlements)
        assertTrue(billing.acknowledged.isEmpty())

        billing.purchasesResult = BillingCode.OK to listOf(purchase(PurchaseState.PURCHASED, "paid"), purchase(PurchaseState.PURCHASED, "done", acknowledged = true))
        store.refreshEntitlements()
        assertTrue(store.hasPlus)
        assertEquals(listOf("paid"), billing.acknowledged)
    }

    @Test fun otherProductsAndEmptyAccountsDoNotUnlock() = runBlocking {
        billing.purchasesResult = BillingCode.OK to listOf(purchase(PurchaseState.PURCHASED, product = "something.else"))
        store.refreshEntitlements()
        assertFalse(store.hasPlus)
        assertTrue(billing.acknowledged.isEmpty())
    }

    @Test fun failedQueriesKeepTheLastAnswer() = runBlocking {
        billing.purchasesResult = BillingCode.UNAVAILABLE to emptyList()
        store.refreshEntitlements()
        assertFalse(store.hasPlus)
        assertTrue(store.state.value.checkedEntitlements)
        billing.purchasesResult = BillingCode.OK to listOf(purchase(PurchaseState.PURCHASED, acknowledged = true))
        store.refreshEntitlements()
        billing.purchasesResult = BillingCode.NETWORK to emptyList()
        store.refreshEntitlements()
        assertTrue(store.hasPlus)
        billing.purchasesResult = BillingCode.OK to emptyList()
        store.refreshEntitlements()
        assertFalse("A refund re-locks once Play answers", store.hasPlus)
    }

    @Test fun purchaseFlowUnlocksFromTheUpdateAndAcknowledges() = runBlocking {
        store.loadProductNow()
        assertEquals("$9.99", store.state.value.price)
        store.purchaseNow()
        assertEquals(1, billing.launches)
        assertEquals(PlusAction.PURCHASE, store.state.value.action)
        store.handle(PurchaseUpdate(BillingCode.OK, listOf(purchase(PurchaseState.PURCHASED, "new"))))
        assertTrue(store.hasPlus)
        assertNull(store.state.value.action)
        assertNull(store.state.value.message)
        assertEquals(listOf("new"), billing.acknowledged)
    }

    @Test fun pendingPurchaseExplainsAndStaysLocked() = runBlocking {
        store.loadProductNow()
        store.purchaseNow()
        store.handle(PurchaseUpdate(BillingCode.OK, listOf(purchase(PurchaseState.PENDING))))
        assertFalse(store.hasPlus)
        assertNull(store.state.value.action)
        assertEquals(PlusStore.PENDING, store.state.value.message)
        assertTrue(billing.acknowledged.isEmpty())
        // The pending purchase completing later arrives without a purchase in progress.
        store.handle(PurchaseUpdate(BillingCode.OK, listOf(purchase(PurchaseState.PURCHASED, "later"))))
        assertTrue(store.hasPlus)
        assertEquals(listOf("later"), billing.acknowledged)
    }

    @Test fun cancelAndErrorsEndThePurchase() = runBlocking {
        store.loadProductNow()
        store.purchaseNow()
        store.handle(PurchaseUpdate(BillingCode.CANCELED, emptyList()))
        assertNull(store.state.value.action)
        assertNull(store.state.value.message)
        store.purchaseNow()
        store.handle(PurchaseUpdate(BillingCode.ERROR, emptyList()))
        assertEquals(PlusStore.PURCHASE_FAILED, store.state.value.message)
        billing.launchResult = BillingCode.UNAVAILABLE
        store.purchaseNow()
        assertNull(store.state.value.action)
        assertEquals(PlusStore.PLAY_UNAVAILABLE, store.state.value.message)
        assertFalse(store.hasPlus)
    }

    @Test fun alreadyOwnedRestoresInsteadOfFailing() = runBlocking {
        store.loadProductNow()
        billing.launchResult = BillingCode.ALREADY_OWNED
        store.purchaseNow()
        assertEquals(PlusStore.PURCHASE_FAILED, store.state.value.message)
        billing.purchasesResult = BillingCode.OK to listOf(purchase(PurchaseState.PURCHASED, acknowledged = true))
        billing.launchResult = BillingCode.OK
        store.handle(PurchaseUpdate(BillingCode.ALREADY_OWNED, emptyList()))
        assertTrue(store.hasPlus)
    }

    @Test fun cannotBuyWithoutAPrice() = runBlocking {
        billing.productResult = BillingCode.UNAVAILABLE to null
        store.loadProductNow()
        assertTrue(store.state.value.productUnavailable)
        assertTrue(store.state.value.playUnavailable)
        store.purchaseNow()
        assertEquals(0, billing.launches)
        billing.productResult = BillingCode.OK to null
        store.loadProductNow()
        assertTrue(store.state.value.productUnavailable)
        assertFalse(store.state.value.playUnavailable)
    }

    @Test fun restoreReportsWhatPlayFound() = runBlocking {
        store.restoreNow()
        assertEquals(PlusStore.NOTHING_TO_RESTORE, store.state.value.message)
        billing.purchasesResult = BillingCode.OK to listOf(purchase(PurchaseState.PENDING))
        store.restoreNow()
        assertEquals(PlusStore.PENDING, store.state.value.message)
        billing.purchasesResult = BillingCode.NETWORK to emptyList()
        store.restoreNow()
        assertEquals(PlusStore.RESTORE_FAILED, store.state.value.message)
        billing.purchasesResult = BillingCode.OK to listOf(purchase(PurchaseState.PURCHASED))
        store.restoreNow()
        assertEquals(PlusStore.RESTORED, store.state.value.message)
        assertTrue(store.hasPlus)
        assertNull(store.state.value.action)
    }

    @Test fun updateArrivingDuringAQueryIsNotUndoneByIt() = runBlocking {
        val gate = CompletableDeferred<Unit>().also { billing.gate = it }
        val query = async(Dispatchers.Unconfined) { store.refreshEntitlements() }
        store.handle(PurchaseUpdate(BillingCode.OK, listOf(purchase(PurchaseState.PURCHASED, "new"))))
        gate.complete(Unit)
        query.await()
        assertTrue("A stale empty answer cannot re-lock a purchase Play just reported", store.hasPlus)
        assertTrue(store.state.value.checkedEntitlements)
    }

    @Test fun invalidatedQueryStillMarksEntitlementsChecked() = runBlocking {
        val gate = CompletableDeferred<Unit>().also { billing.gate = it }
        val query = async(Dispatchers.Unconfined) { store.refreshEntitlements() }
        store.handle(PurchaseUpdate(BillingCode.CANCELED, emptyList()))
        gate.complete(Unit)
        query.await()
        assertTrue(store.state.value.checkedEntitlements)
        assertFalse(store.hasPlus)
    }

    @Test fun restoreDecidesOnItsOwnAnswerWhenOvertaken() = runBlocking {
        billing.purchasesResult = BillingCode.OK to listOf(purchase(PurchaseState.PURCHASED, acknowledged = true))
        val gate = CompletableDeferred<Unit>().also { billing.gate = it }
        val restore = launch(Dispatchers.Unconfined) { store.restoreNow() }
        store.refreshEntitlements() // A foreground refresh overtakes the restore's query.
        gate.complete(Unit)
        restore.join()
        assertEquals(PlusStore.RESTORED, store.state.value.message)
        assertTrue(store.hasPlus)
    }

    @Test fun pendingEntitlementDoesNotRelaunchThePurchase() = runBlocking {
        store.loadProductNow()
        billing.purchasesResult = BillingCode.OK to listOf(purchase(PurchaseState.PENDING))
        store.purchaseNow()
        assertEquals(0, billing.launches)
        assertEquals(PlusStore.PENDING, store.state.value.message)
        assertNull(store.state.value.action)
    }

    @Test fun purchaseWithoutAnswerEndsAfterReturningToTheApp() = runBlocking {
        store.loadProductNow()
        store.purchaseNow()
        assertEquals(PlusAction.PURCHASE, store.state.value.action)
        store.onForeground()
        delay(100)
        assertNull(store.state.value.action)
    }

    @Test fun entitlementWaitsForPlaysFirstAnswer() = runBlocking {
        billing.purchasesResult = BillingCode.OK to listOf(purchase(PurchaseState.PURCHASED, acknowledged = true))
        assertFalse(store.state.value.checkedEntitlements)
        assertTrue(store.entitlement())
    }

    @Test fun playResponseCodesFoldIntoPaywallOutcomes() {
        assertEquals(BillingCode.OK, billingCode(BillingResponseCode.OK))
        assertEquals(BillingCode.CANCELED, billingCode(BillingResponseCode.USER_CANCELED))
        assertEquals(BillingCode.ALREADY_OWNED, billingCode(BillingResponseCode.ITEM_ALREADY_OWNED))
        assertEquals(BillingCode.UNAVAILABLE, billingCode(BillingResponseCode.BILLING_UNAVAILABLE))
        assertEquals(BillingCode.NETWORK, billingCode(BillingResponseCode.SERVICE_DISCONNECTED))
        assertEquals(BillingCode.NETWORK, billingCode(BillingResponseCode.NETWORK_ERROR))
        assertEquals(BillingCode.ERROR, billingCode(BillingResponseCode.DEVELOPER_ERROR))
    }
}
