package com.ziweiliu.xiaojiudan.ui

import android.graphics.Bitmap
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.ziweiliu.xiaojiudan.CatalogBundle
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.billing.*
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import com.ziweiliu.xiaojiudan.ui.ink.paper
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/** The page and the gate before it, with a store of the test's own. Free styles stand in for the ones being sold. */
@RunWith(AndroidJUnit4::class)
class PlusPaywallTest {
    @get:Rule val compose = createComposeRule()
    private val bundle: CatalogBundle by lazy { runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() } }
    private val sold = PaintedStyles.deck
    private val menu by lazy {
        listOf("negroni", "pina_colada", "gin_tonic", "blue_lagoon").mapNotNull(bundle.catalog::recipe)
            .fold(DrinkMenu.create("海边")) { all, next -> all.adding(next, bundle.catalog) }.withPosterStyle(sold[1])
    }

    private class Play : PlayBilling {
        override val updates = MutableSharedFlow<PurchaseUpdate>(extraBufferCapacity = 8)
        var launches = 0
        override suspend fun product() = BillingCode.OK to PlayProduct("US$9.99")
        override suspend fun purchases(): Pair<BillingCode, List<PlayPurchase>> = BillingCode.OK to emptyList()
        override suspend fun acknowledge(token: String) = BillingCode.OK
        override suspend fun launchPurchase(): BillingCode { launches++; return BillingCode.OK }
        fun answer(code: BillingCode, state: PurchaseState? = null) =
            assertTrue(updates.tryEmit(PurchaseUpdate(code, listOfNotNull(state?.let { PlayPurchase(listOf(PlusAccess.PRODUCT_ID), it, "t", true) }))))
    }
    private val play = Play()
    private val store = PlusStore(play, CoroutineScope(Dispatchers.Main.immediate), flowGraceMs = 60_000)
    private val done = mutableListOf<Boolean>()

    @Composable private fun Look(theme: String = "light", language: String = "zh-Hans", scale: Float = 1f, content: @Composable () -> Unit) {
        CompositionLocalProvider(LocalWords provides L10n(language, bundle.translations), LocalDensity provides Density(LocalDensity.current.density, scale),
            LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr) {
            MenuletTheme(theme) { Box(Modifier.fillMaxSize().paper(LocalInk.current).statusBarsPadding()) { content() } }
        }
    }

    @Composable private fun Shop() = Look {
        val share = rememberPlusGate<Boolean>(store, menu, bundle.catalog, bundle.programs, sold) { done += it }
        TextButton({ share(true) }) { Text("存图") }
    }

    private fun waitFor(tag: String, there: Boolean = true) = compose.waitUntil(8_000) { compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty() == there }

    private fun buy() {
        compose.runOnUiThread { store.onForeground() }
        compose.onNodeWithText("存图").performClick()
        waitFor("plus.purchase")
        compose.waitUntil(5_000) { store.state.value.price != null }
        compose.onNodeWithText("一次买断 · US$9.99").performClick()
        compose.waitUntil(5_000) { play.launches == 1 }
        assertTrue(done.isEmpty())
    }

    @Test fun whatWasWantedGoesOnOnceItIsBought() {
        compose.setContent { Shop() }
        buy()
        play.answer(BillingCode.OK, PurchaseState.PURCHASED)
        compose.waitUntil(8_000) { done.isNotEmpty() }
        waitFor("plus.paintings", there = false)
        compose.runOnIdle { assertEquals(listOf(true), done) }
        compose.onNodeWithText("存图").performClick()
        compose.waitUntil(5_000) { done.size == 2 }
    }

    /** The gallery itself, with the styles that are really for sale: saving asks and sharing asks, and what was wanted is done once it is bought. */
    @Test fun aPaintingForSaleAsksWhereItLeavesTheGallery() {
        var style by mutableStateOf(PlusAccess.paintings.first())
        compose.setContent { Look { key(style) {
            MenuGallery(listOf(menu.withPosterStyle(style)), bundle.catalog, bundle.programs, menu.id, {}, {}, {}, {}, {}, {}, {}, plus = store) { _, _ -> }
        } } }
        compose.runOnUiThread { store.onForeground() }
        for (next in PlusAccess.paintings) {
            compose.runOnIdle { style = next }
            compose.waitUntil(20_000) { compose.onAllNodesWithTag("plus.mark", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithTag("menus.share").performClick()
            // Closed without buying, the sheet still lies there ready to go.
            for (way in listOf("保存到相册", "分享高清图片")) {
                compose.onNodeWithText(way).performClick()
                waitFor("plus.purchase")
                compose.onNodeWithText("酒单已保存到相册").assertDoesNotExist()
                if (way == "保存到相册") { dry(); shoot("asks-${next.name}") }
                compose.onNodeWithTag("plus.close").performClick()
                waitFor("plus.paintings", there = false)
            }
        }
        compose.onNodeWithText("保存到相册").performClick()
        waitFor("plus.purchase")
        compose.waitUntil(5_000) { store.state.value.price != null }
        compose.onNodeWithTag("plus.purchase").performClick()
        compose.waitUntil(5_000) { play.launches == 1 }
        play.answer(BillingCode.OK, PurchaseState.PURCHASED)
        compose.waitUntil(60_000) { compose.onAllNodesWithText("酒单已保存到相册").fetchSemanticsNodes().isNotEmpty() }
    }

    @Test fun itStillGoesOnAfterTheActivityWasTakenDown() {
        val tester = StateRestorationTester(compose)
        tester.setContent { Shop() }
        buy()
        tester.emulateSavedInstanceStateRestore()
        waitFor("plus.purchase")
        play.answer(BillingCode.OK, PurchaseState.PURCHASED)
        compose.waitUntil(8_000) { done.isNotEmpty() }
        compose.runOnIdle { assertEquals(listOf(true), done) }
    }

    @Test fun cancelledAndClosedNothingLeaves() {
        compose.setContent { Shop() }
        buy()
        play.answer(BillingCode.CANCELED)
        compose.waitUntil(5_000) { !store.state.value.busy }
        compose.onNodeWithTag("plus.purchase").assertIsEnabled()
        compose.onNodeWithTag("plus.message").assertDoesNotExist()
        compose.onNodeWithTag("plus.close").performClick()
        waitFor("plus.paintings", there = false)
        play.answer(BillingCode.OK, PurchaseState.PURCHASED)
        compose.waitUntil(5_000) { store.hasPlus }
        compose.runOnIdle { assertTrue(done.isEmpty()) }
    }

    @Test fun aPendingPaymentSaysSoAndGoesOnWhenItIsThrough() {
        compose.setContent { Shop() }
        buy()
        play.answer(BillingCode.OK, PurchaseState.PENDING)
        waitFor("plus.message")
        compose.onNodeWithText(PlusStore.PENDING).assertIsDisplayed()
        shoot("sheet-pending")
        compose.runOnIdle { assertTrue(done.isEmpty()) }
        play.answer(BillingCode.OK, PurchaseState.PURCHASED)
        compose.waitUntil(8_000) { done.isNotEmpty() }
        compose.runOnIdle { assertEquals(listOf(true), done) }
    }

    @Test fun withNothingToSellThePageHasNoPriceAndStillRestores() {
        compose.setContent { Look { PlusPaywall(store, bundle.catalog, programs = bundle.programs, sold = emptyList()) {} } }
        compose.onNodeWithText("现在的画法都免费。").assertIsDisplayed()
        compose.onNodeWithTag("plus.purchase").assertDoesNotExist()
        compose.onNodeWithText("一次付款，不用订阅。").assertDoesNotExist()
        compose.onNodeWithTag("plus.restore").performClick()
        compose.waitUntil(5_000) { store.state.value.message == PlusStore.NOTHING_TO_RESTORE }
        assertNull(store.state.value.price)
        assertEquals(0, play.launches)
    }

    private data class Shot(val name: String, val theme: String = "light", val language: String = "zh-Hans", val scale: Float = 1f, val nothing: Boolean = false)

    /** Every look of the page, for the eye: `adb pull` them from the app's own files. */
    @Test fun thePageInEveryLook() {
        var shot by mutableStateOf(Shot("day"))
        compose.setContent {
            key(shot) { Look(shot.theme, shot.language, shot.scale) { PlusPaywall(store, bundle.catalog, menu = menu.takeIf { shot.name != "sample" }, programs = bundle.programs, sold = if (shot.nothing) emptyList() else sold) {} } }
        }
        val shots = listOf(Shot("day"), Shot("sample"), Shot("night", "dark"), Shot("en", language = "en"), Shot("de", language = "de"), Shot("ar", language = "ar"), Shot("large", scale = 2f), Shot("nothing", nothing = true))
        for (next in shots) {
            compose.runOnIdle { shot = next }
            dry()
            compose.onNodeWithTag("plus.restore").assertExists()
            shoot(next.name)
        }
        compose.runOnIdle { runBlocking { store.handle(PurchaseUpdate(BillingCode.OK, listOf(PlayPurchase(listOf(PlusAccess.PRODUCT_ID), PurchaseState.PURCHASED, "t", true)))) } }
        dry()
        shoot("owned-nothing")
        compose.runOnIdle { shot = Shot("owned") }
        dry()
        shoot("owned")
    }

    /** The press works beside the test's own clock. */
    private fun dry() = repeat(20) { Thread.sleep(400); compose.mainClock.advanceTimeBy(300); compose.waitForIdle() }

    private fun shoot(name: String) {
        val app = ApplicationProvider.getApplicationContext<MenuletApplication>()
        val screen = app.resources.configuration
        val folder = File(requireNotNull(app.getExternalFilesDir(null)), "plus-${screen.screenWidthDp}x${screen.screenHeightDp}").apply { mkdirs() }
        val picture = requireNotNull(InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot())
        File(folder, "$name.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }
}
