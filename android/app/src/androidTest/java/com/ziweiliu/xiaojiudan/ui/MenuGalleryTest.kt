package com.ziweiliu.xiaojiudan.ui

import android.graphics.Bitmap
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.CatalogBundle
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.paint.PigmentPress
import com.ziweiliu.xiaojiudan.ui.party.*
import java.io.File
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Between the paintings a swipe is kept by itself; a menu in an older style only changes when it is saved. */
@RunWith(AndroidJUnit4::class)
class MenuGalleryTest {
    @get:Rule val compose = createComposeRule()
    private val bundle: CatalogBundle by lazy { runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() } }
    private val saved = mutableListOf<MenuPosterStyle>()

    private fun open(style: MenuPosterStyle) {
        var menu by mutableStateOf(DrinkMenu.create("海边").adding(requireNotNull(bundle.catalog.recipe("negroni")), bundle.catalog).withPosterStyle(style))
        compose.setContent {
            CompositionLocalProvider(LocalWords provides L10n("zh-Hans", bundle.translations)) {
                MenuletTheme("light") {
                    MenuGallery(listOf(menu), bundle.catalog, emptyMap(), menu.id, {}, {}, {}, {}, {}, {}, {}) { _, next -> saved += next; menu = menu.withPosterStyle(next) }
                }
            }
        }
        compose.waitForIdle()
    }

    @Test fun aSwipeBetweenPaintingsIsKeptOnceItSettles() {
        open(PaintedStyles.deck.first())
        // By hand: waiting for the paint to come to rest would run the clock past the pause that keeps it.
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("menus.print").performTouchInput { swipeLeft() }
        compose.mainClock.advanceTimeBy(500)
        compose.runOnUiThread { assertTrue("still on its way past", saved.isEmpty()) }
        compose.mainClock.advanceTimeBy(500)
        compose.mainClock.autoAdvance = true
        compose.onNodeWithContentDescription("保存").assertDoesNotExist()
        compose.runOnIdle { assertEquals(listOf(PaintedStyles.deck[1]), saved) }
    }

    /** The samples open under the page, which stays in sight above them. Touching one is the choice; going back closes them. */
    @Test fun aSampleUnderThePageIsTheChoice() {
        open(MenuPosterStyle.dusk)
        fun page() = compose.onNodeWithTag("menus.print").fetchSemanticsNode().boundsInRoot
        val before = page()
        compose.onNodeWithTag("menu.appearance").assertDoesNotExist()
        compose.onNodeWithTag("menus.prints").performClick()
        compose.onNodeWithTag("menu.appearance").assertIsDisplayed()
        assertTrue("the page gives way", page().height < before.height && !page().overlaps(compose.onNodeWithTag("menu.appearance").fetchSemanticsNode().boundsInRoot))
        compose.onNodeWithTag("menu.style.dusk").assertIsSelected()
        compose.onNodeWithTag("menu.appearance").performScrollToNode(hasTestTag("menu.style.memphis"))
        compose.onNodeWithTag("menu.style.memphis").performClick()
        compose.waitUntil(8_000) { saved == listOf(MenuPosterStyle.memphis) }
        compose.onNodeWithTag("menu.style.memphis").assertIsSelected()
        compose.onNodeWithTag("menu.styles.plain").performClick()
        compose.onNodeWithTag("menu.appearance").performScrollToNode(hasTestTag("menu.style.shape"))
        compose.onNodeWithTag("menu.style.shape").performClick()
        compose.waitUntil(8_000) { saved.last() == MenuPosterStyle.shape }
        androidx.test.espresso.Espresso.pressBack()
        compose.onNodeWithTag("menu.appearance").assertDoesNotExist()
        assertEquals(before, page())
    }

    /** By day, at night, in large type and from right to left, with the names nobody owns yet marked. */
    @Test fun theSamplesFitUnderEveryPage() {
        val drinks = listOf("negroni", "espresso_martini", "pina_colada", "gin_tonic").mapNotNull(bundle.catalog::recipe)
        val menu = drinks.fold(DrinkMenu.create("晚餐之后")) { all, next -> all.adding(next, bundle.catalog) }
        var look by mutableStateOf(Triple(MenuPosterStyle.dusk, "light", "zh-Hans"))
        compose.setContent {
            val (style, theme, language) = look; val density = LocalDensity.current
            CompositionLocalProvider(LocalWords provides L10n(language, bundle.translations), LocalDensity provides Density(density.density, if (language == "zh-Hans") 1f else 1.9f),
                LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr) {
                key(look) { MenuletTheme(theme) { MenuGallery(listOf(menu.withPosterStyle(style)), bundle.catalog, emptyMap(), menu.id, {}, {}, {}, {}, {}, {}, {}) { _, _ -> } } }
            }
        }
        for (next in listOf(Triple(MenuPosterStyle.dusk, "light", "zh-Hans"), Triple(MenuPosterStyle.swatch, "light", "zh-Hans"), Triple(MenuPosterStyle.engraving, "dark", "zh-Hans"), Triple(MenuPosterStyle.shape, "light", "ar"), Triple(MenuPosterStyle.memphis, "light", "de"))) {
            compose.runOnIdle { look = next }
            compose.onNodeWithTag("menus.prints").performClick()
            compose.waitUntil(120_000) { compose.onAllNodesWithTag("menus.artwork.dry", useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
            keep("tray-${next.first.name}-${next.second}-${next.third}")
            compose.onNodeWithTag("menu.style.${next.first.name}").assertIsDisplayed()
        }
    }

    @Test fun anOlderStyleIsOnlyAProofUntilItIsSaved() {
        open(MenuPosterStyle.handwritten)
        compose.onNodeWithTag("menus.print").performTouchInput { swipeLeft() }
        compose.waitUntil(8_000) { compose.onAllNodesWithContentDescription("保存").fetchSemanticsNodes().isNotEmpty() }
        compose.mainClock.advanceTimeBy(1_500)
        compose.runOnIdle { assertTrue(saved.isEmpty()) }
        compose.onNodeWithContentDescription("撤销").performClick()
        compose.onNodeWithContentDescription("保存").assertDoesNotExist()
        compose.runOnIdle { assertTrue(saved.isEmpty()) }
        compose.onNodeWithTag("menus.print").performTouchInput { swipeLeft() }
        compose.onNodeWithContentDescription("保存").performClick()
        compose.runOnIdle { assertEquals(1, saved.size) }
    }

    /** The way back is there to be seen, over the page and never on it, and the list behind the dots names no shelf. */
    @Test fun theWayBackStandsClearOfThePrint() {
        val menu = DrinkMenu.create("海边").adding(requireNotNull(bundle.catalog.recipe("negroni")), bundle.catalog)
        var style by mutableStateOf(MenuPosterStyle.window); var left = 0
        compose.setContent {
            CompositionLocalProvider(LocalWords provides L10n("zh-Hans", bundle.translations)) {
                key(style) { MenuletTheme("light") { MenuGallery(listOf(menu.withPosterStyle(style)), bundle.catalog, emptyMap(), menu.id, {}, { left++ }, {}, {}, {}, {}, {}) { _, _ -> } } }
            }
        }
        for (next in listOf(MenuPosterStyle.window, MenuPosterStyle.group, MenuPosterStyle.poem, MenuPosterStyle.dusk)) {
            compose.runOnIdle { style = next }
            compose.onNodeWithTag("menus.back").assertIsDisplayed().assertContentDescriptionEquals("返回").performClick()
            if (next == MenuPosterStyle.dusk) continue
            val back = compose.onNodeWithTag("menus.back").fetchSemanticsNode().boundsInRoot
            val print = compose.onNode(SemanticsMatcher("artwork") { it.config.getOrNull(SemanticsProperties.TestTag)?.startsWith("menus.artwork.") == true }, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
            assertTrue("$next lies under the way back: $back $print", !back.overlaps(print))
        }
        compose.runOnIdle { assertEquals(4, left) }
        compose.onNodeWithTag("menus.more").performClick()
        compose.onNodeWithText("编辑酒单").assertIsDisplayed(); compose.onNodeWithText("酒单架").assertDoesNotExist()
        compose.onNodeWithTag("menus.share", useUnmergedTree = true).assertExists()
    }

    private val evidence by lazy { File(requireNotNull(ApplicationProvider.getApplicationContext<MenuletApplication>().getExternalFilesDir(null)), "press").apply { mkdirs() } }
    /** A busy machine sometimes hands over no picture in time. That says nothing about the page. */
    private fun shot(tries: Int = 4): Bitmap = try { compose.onRoot().captureToImage().asAndroidBitmap() } catch (late: AssertionError) { if (tries > 1) shot(tries - 1) else throw late }
    private fun keep(name: String) = shot().also { shot -> File(evidence, "$name.png").outputStream().use { shot.compress(Bitmap.CompressFormat.PNG, 100, it) } }

    /** Until a painting is dry its reader sees the same picture made in a hurry, never an empty ground. */
    @Test fun aPaintingThatTakesLongIsNeverAnEmptyPage() {
        val drinks = listOf("negroni", "espresso_martini", "pina_colada", "gin_tonic").mapNotNull(bundle.catalog::recipe)
        val menu = drinks.fold(DrinkMenu.create("晚餐之后")) { all, next -> all.adding(next, bundle.catalog) }
        var style by mutableStateOf(MenuPosterStyle.window)
        PigmentPress.clear(ApplicationProvider.getApplicationContext()); PigmentPress.held = true
        try {
            compose.setContent {
                CompositionLocalProvider(LocalWords provides L10n("zh-Hans", bundle.translations)) {
                    key(style) { MenuletTheme("light") { MenuGallery(listOf(menu.withPosterStyle(style)), bundle.catalog, emptyMap(), menu.id, {}, {}, {}, {}, {}, {}, {}) { _, _ -> } } }
                }
            }
            for (next in listOf(MenuPosterStyle.window, MenuPosterStyle.dusk, MenuPosterStyle.light, MenuPosterStyle.group, MenuPosterStyle.swatch, MenuPosterStyle.field, MenuPosterStyle.curtain, MenuPosterStyle.night, MenuPosterStyle.mobile, MenuPosterStyle.impasto, MenuPosterStyle.memphis, MenuPosterStyle.lily, MenuPosterStyle.dots, MenuPosterStyle.engraving)) {
                compose.runOnIdle { style = next }
                if (next.isPicture) {
                    compose.waitUntil(30_000) { listOf("standing", "draft").any { compose.onAllNodesWithTag("menus.artwork.$it", useUnmergedTree = true).fetchSemanticsNodes().size == 1 } }
                    keep("waiting-${next.name}-first")
                }
                // 悬 has nothing that could be made in a hurry: its glasses stand there until the page is done.
                if (next != MenuPosterStyle.mobile) compose.waitUntil(60_000) { compose.onAllNodesWithTag("menus.artwork.draft", useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
                compose.mainClock.advanceTimeBy(600); compose.waitForIdle()
                val shot = keep("waiting-${next.name}")
                val colours = (0 until 400).map { shot.getPixel(shot.width * (it % 20 + 1) / 22, shot.height * (it / 20 + 1) / 44) shr 4 and 0x0F0F0F }.toSet()
                assertTrue("$next shows ${colours.size} colours", colours.size > 6)
            }
        } finally { PigmentPress.held = false }
        compose.waitUntil(120_000) { compose.onAllNodesWithTag("menus.artwork.dry", useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
    }

    /** A new evening is painted as a window: whole, by day and by night. */
    @Test fun tonightHangsAsAWindow() {
        val drinks = listOf("negroni", "espresso_martini", "pina_colada", "gin_tonic").mapNotNull(bundle.catalog::recipe)
        val night = PartyNight(drinks.fold(DrinkMenu.create("今晚").withPosterStyle(MenuPosterStyle.window)) { all, next -> all.adding(next, bundle.catalog) })
        var theme by mutableStateOf("light")
        compose.setContent {
            CompositionLocalProvider(LocalWords provides L10n("zh-Hans", bundle.translations)) {
                key(theme) { MenuletTheme(theme) { EveningScreen(night, {}, emptyList(), emptyList(), night.menu.catalog(bundle.catalog), false, EveningActions(invite = {}, keep = {}), onBack = {}, shelf = EveningShelf()) } }
            }
        }
        for (next in listOf("light", "dark")) {
            compose.runOnIdle { theme = next }
            compose.waitUntil(120_000) { compose.onAllNodesWithTag("menus.artwork.dry", useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
            keep("tonight-window-$next")
        }
    }

    /** Those that bring their own ground, and the one with long shadows, as they hang in the gallery: by day, at night, in large type and from right to left. */
    @Test fun paintingsWithTheirOwnGroundHangInTheGallery() {
        val drinks = listOf("negroni", "espresso_martini", "pina_colada", "gin_tonic").mapNotNull(bundle.catalog::recipe)
        val menu = drinks.fold(DrinkMenu.create("晚餐之后")) { all, next -> all.adding(next, bundle.catalog) }
        var look by mutableStateOf(Triple(MenuPosterStyle.window, "light", "zh-Hans"))
        compose.setContent {
            val (style, theme, language) = look; val density = LocalDensity.current
            CompositionLocalProvider(LocalWords provides L10n(language, bundle.translations), LocalDensity provides Density(density.density, if (language == "ar") 1.7f else 1f),
                LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr) {
                key(look) { MenuletTheme(theme) { MenuGallery(listOf(menu.withPosterStyle(style)), bundle.catalog, emptyMap(), menu.id, {}, {}, {}, {}, {}, {}, {}) { _, _ -> } } }
            }
        }
        for (style in listOf(MenuPosterStyle.window, MenuPosterStyle.shape, MenuPosterStyle.light, MenuPosterStyle.field, MenuPosterStyle.curtain, MenuPosterStyle.night, MenuPosterStyle.mobile, MenuPosterStyle.impasto, MenuPosterStyle.memphis, MenuPosterStyle.lily, MenuPosterStyle.dots, MenuPosterStyle.engraving)) for ((theme, language) in listOf("light" to "zh-Hans", "dark" to "zh-Hans", "light" to "ar")) {
            compose.runOnIdle { look = Triple(style, theme, language) }
            compose.waitUntil(120_000) { compose.onAllNodesWithTag("menus.artwork.dry", useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
            keep("gallery-${style.name}-$theme-$language")
        }
    }
}
