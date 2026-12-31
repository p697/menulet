package com.ziweiliu.xiaojiudan.ui

import androidx.compose.runtime.mutableStateOf
import com.ziweiliu.xiaojiudan.billing.*
import com.ziweiliu.xiaojiudan.core.*
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class PlusGateTest {
    private val billing = FakeBilling()
    private val store = PlusStore(billing, CoroutineScope(Dispatchers.Unconfined), flowGraceMs = 20, entitlementWaitMs = 200)
    private val waiting = mutableStateOf<String?>(null)
    private val gate = PlusGate(store, waiting)
    private val done = mutableListOf<String>()
    private val paid = PurchaseUpdate(BillingCode.OK, listOf(purchase(PurchaseState.PURCHASED)))

    @Test fun whatIsFreeOrOwnedGoesStraightOn() = runBlocking {
        gate.ask(free = true, "share") { done += it }
        assertEquals(listOf("share"), done)
        store.handle(paid)
        gate.ask(free = false, "save") { done += it }
        assertEquals(listOf("share", "save"), done)
        assertNull(gate.wanted)
    }

    /** The first styles really for sale: saving and sharing both wait for Plus, and a free menu never does. */
    @Test fun aPlusPaintingAsksWhetherItIsSavedOrShared() = runBlocking {
        val menu = DrinkMenu.create("海边")
        assertTrue(PlusAccess.paintings.isNotEmpty())
        for (style in PlusAccess.paintings) for (wish in listOf("save", "share")) {
            gate.ask(PlusAccess.canHandOut(menu.withPosterStyle(style), store.hasPlus), wish) { done += it }
            assertEquals(style.name, wish, gate.wanted)
            gate.settle { done += it }
        }
        assertTrue(done.isEmpty())
        gate.ask(PlusAccess.canHandOut(menu.withPosterStyle(MenuPosterStyle.window), store.hasPlus), "share") { done += it }
        assertEquals(listOf("share"), done)
        store.handle(paid)
        for (style in PlusAccess.paintings) gate.ask(PlusAccess.canHandOut(menu.withPosterStyle(style), store.hasPlus), "save") { done += it }
        assertEquals(listOf("share") + PlusAccess.paintings.map { "save" }, done)
    }

    @Test fun aPurchaseGoesOnWithWhatWasWantedOnce() = runBlocking {
        store.loadProductNow()
        gate.ask(free = false, "share") { done += it }
        assertEquals("share", gate.wanted)
        assertTrue(done.isEmpty())
        store.purchaseNow()
        store.handle(paid)
        // The page may say twice that it has closed.
        repeat(2) { gate.settle { done += it } }
        assertEquals(listOf("share"), done)
        assertNull(gate.wanted)
    }

    @Test fun cancellingKeepsThePageAndClosingItForgetsTheWish() = runBlocking {
        store.loadProductNow()
        gate.ask(free = false, "share") { done += it }
        store.purchaseNow()
        store.handle(PurchaseUpdate(BillingCode.CANCELED, emptyList()))
        assertEquals("share", gate.wanted)
        gate.settle { done += it }
        assertNull(gate.wanted)
        // Bought later, from Settings: nothing is shared out of the blue.
        store.handle(paid)
        gate.settle { done += it }
        assertTrue(done.isEmpty())
    }

    @Test fun aPendingPaymentWaitsAndGoesOnWhenItIsThrough() = runBlocking {
        store.loadProductNow()
        gate.ask(free = false, "save") { done += it }
        store.purchaseNow()
        store.handle(PurchaseUpdate(BillingCode.OK, listOf(purchase(PurchaseState.PENDING))))
        assertEquals(PlusStore.PENDING, store.state.value.message)
        assertFalse(store.hasPlus)
        assertEquals("save", gate.wanted)
        store.handle(paid)
        gate.settle { done += it }
        assertEquals(listOf("save"), done)
    }

    @Test fun aPendingPaymentLeftBehindDoesNothingByItself() = runBlocking {
        gate.ask(free = false, "save") { done += it }
        store.handle(PurchaseUpdate(BillingCode.OK, listOf(purchase(PurchaseState.PENDING))))
        gate.settle { done += it }
        store.handle(paid)
        assertTrue(done.isEmpty())
        gate.ask(free = false, "save") { done += it }
        assertEquals(listOf("save"), done)
    }

    @Test fun anOwnerAskedBeforePlayAnswersNeverSeesThePage() = runBlocking {
        billing.purchasesResult = BillingCode.OK to listOf(purchase(PurchaseState.PURCHASED, acknowledged = true))
        val answer = CompletableDeferred<Unit>().also { billing.gate = it }
        val asking = launch(Dispatchers.Unconfined) { gate.ask(free = false, "share") { done += it } }
        // A second tap meanwhile is the same wish.
        gate.ask(free = false, "share") { done += it }
        assertNull(gate.wanted)
        answer.complete(Unit)
        asking.join()
        assertEquals(listOf("share"), done)
        assertNull(gate.wanted)
    }

    /** Play's page may take the activity down; the wish is kept with the page that asked. */
    @Test fun aWishBroughtBackStillGoesOn() = runBlocking {
        gate.ask(free = false, "share") { done += it }
        val back = PlusGate(store, mutableStateOf(waiting.value))
        store.handle(paid)
        back.settle { done += it }
        assertEquals(listOf("share"), done)
    }

    @Test fun paintingsHangFromTheMiddleOutwards() {
        assertEquals(listOf(4, 5, 4), paintingRows(13, 3).map { it.size })
        assertEquals(0, paintingRows(13, 3)[1][2])
        for (count in 1..20) for (lines in 1..3) if (count >= lines * 2 - 1) {
            val rows = paintingRows(count, lines)
            assertEquals((0 until count).toList(), rows.flatten().sorted())
            assertTrue("no empty row for $count", rows.all { it.isNotEmpty() })
            assertTrue("no lonely row for $count", rows.maxOf { it.size } - rows.minOf { it.size } <= 1)
        }
    }
}
