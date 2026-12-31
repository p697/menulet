package com.ziweiliu.xiaojiudan.ui.wall

import android.graphics.Bitmap
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.ziweiliu.xiaojiudan.CatalogBundle
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.MenuletTheme
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/** The pages alone, with made-up months. Nothing here reads or writes what the reader keeps. */
@RunWith(AndroidJUnit4::class)
class MenuWallTest {
    @get:Rule val compose = createComposeRule()
    private val bundle: CatalogBundle by lazy { runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() } }
    private val catalog get() = bundle.catalog
    private val today = Day(2026, 12, 30)

    private fun month(month: Int, vararg ids: String, year: Int = 2026) = MonthPage(year, month, ids.mapIndexed { i, id ->
        catalog.recipe(id)!!.let { DayMark(Day(year, month, i + 2), it.name, it, it.look.colors, isDrunk = i % 2 == 0) }
    })
    private fun menu(title: String, vararg ids: String) = ids.fold(DrinkMenu.create(title, today.noon())) { menu, id -> menu.adding(catalog.recipe(id)!!, catalog) }

    private fun show(language: String = "zh-Hans", type: Float = 1f, page: @Composable () -> Unit) {
        val words = L10n(language, bundle.translations)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words, LocalLayoutDirection provides if (words.isRTL) LayoutDirection.Rtl else LayoutDirection.Ltr,
                LocalDensity provides Density(LocalDensity.current.density, type)) { MenuletTheme("light") { page() } }
        }
        compose.waitForIdle()
    }

    @Test fun theFirstDayIsABlankSheetAndAWayToHaveFriendsOver() {
        val taps = mutableListOf<String>()
        show { Column { MenuWall(MonthPage(2026, 12), emptyList(), catalog, bundle.programs, null, WallActions(party = { taps += "party" }, create = { taps += "create" }, year = { taps += "year" }, month = { taps += "month" })) } }
        compose.onNodeWithText("倒第一杯，就开始画").assertIsDisplayed()
        compose.onNodeWithText("以前的酒单").assertDoesNotExist(); compose.onNodeWithTag("menus.archive").assertDoesNotExist()
        for (tag in listOf("menus.month", "menus.year", "menus.create", "menus.party")) compose.onNodeWithTag(tag).assertIsDisplayed().assertHeightIsAtLeast(44.dpOf()).performClick()
        assertEquals(listOf("month", "year", "create", "party"), taps)
    }

    @Test fun everyMenuCanBeReachedHoweverManyThereAre() {
        val menus = (1..30).map { menu("酒单 $it", "negroni", "mojito") } + menu("收起的", "gimlet").copy(isArchived = true)
        val opened = mutableListOf<String>(); var archive = 0
        show("ar", 1.9f) { Column { MenuWall(month(12, "negroni", "mojito"), menus, catalog, bundle.programs, 2, WallActions(open = { opened += it.id }, archive = { archive++ })) } }
        for (menu in listOf(DrinkMenu.sorted(menus).first(), DrinkMenu.sorted(menus).last())) {
            compose.onNodeWithTag("menus.wall").performScrollToNode(hasTestTag("menus.cover.${menu.id}"))
            compose.onNodeWithTag("menus.cover.${menu.id}").performClick()
            assertEquals(menu.id, opened.last())
        }
        compose.onNodeWithTag("menus.wall").performScrollToNode(hasTestTag("menus.archive"))
        compose.onNodeWithTag("menus.archive").performClick()
        assertEquals(1, archive)
    }

    @Test fun aMonthIsPaintedAnotherWayAndOpensItsDrinks() {
        var page by mutableStateOf(month(12, "negroni", "mojito", "gimlet")); var opened: String? = null
        show { MonthScreen(page, rememberMonthSheet(page, catalog, bundle.programs), true, false, true, { page = page.copy(style = it) }, {}, { opened = it.id }, {}) }
        compose.onNodeWithTag("month.share").assertIsEnabled()
        compose.onNodeWithTag("month.page").performScrollToNode(hasTestTag("menu.appearance"))
        compose.onNodeWithTag("menu.style.window").assertIsSelected()
        compose.onNodeWithTag("menu.appearance").performScrollToNode(hasTestTag("menu.style.dusk"))
        compose.onNodeWithTag("menu.style.dusk").performClick()
        compose.runOnIdle { assertEquals(MenuPosterStyle.dusk, page.style) }
        compose.onNodeWithTag("menu.styles.plain").performClick()
        compose.onNodeWithTag("menu.style.poem").performClick()
        compose.runOnIdle { assertEquals(MenuPosterStyle.poem, page.style) }
        compose.onNodeWithTag("month.page").performScrollToNode(hasTestTag("month.mojito"))
        compose.onNodeWithTag("month.mojito").performClick()
        assertEquals("mojito", opened)
    }

    @Test fun anEmptyMonthHasNothingToPaintOrShare() {
        show { MonthScreen(MonthPage(2026, 10), null, false, false, true, {}, {}, {}, {}) }
        compose.onNodeWithText("这个月没有倒过酒。").assertIsDisplayed()
        compose.onNodeWithTag("month.share").assertIsNotEnabled(); compose.onNodeWithTag("menu.appearance").assertDoesNotExist()
    }

    @Test fun aYearOpensAtItsLatestPictureAndOnlyThoseOpen() {
        val pages = listOf(month(3, "negroni"), month(8, "mojito"), month(10, "gimlet")).associateBy { it.month }
        val opened = mutableListOf<Int>()
        show(type = 1.9f) { YearScreen(2026, listOf(2025, 2026), pages, today, catalog, bundle.programs, {}, { opened += it.month }, {}) }
        compose.onNodeWithTag("year.month.10").assertIsDisplayed().performClick()
        compose.onNodeWithTag("year.month.9").assertIsNotEnabled()
        assertEquals(listOf(10), opened)
    }

    /** The wall is left while it paints and comes back: what was laid while nobody looked must still reach it. */
    @Test fun aWallLeftWhileItPaintsShowsEveryCoverOnItsReturn() {
        val menus = PaintedStyles.deck.take(4).mapIndexed { i, style -> menu("画 $i ${System.nanoTime()}", "negroni", "mojito", listOf("gimlet", "daiquiri", "margarita", "bramble")[i]).withPosterStyle(style) }
        val page = month(12, "bramble", "mai_tai"); var away by mutableStateOf(false)
        compose.mainClock.autoAdvance = true
        show { if (away) MonthScreen(page, rememberMonthSheet(page, catalog, bundle.programs), true, false, true, {}, {}, {}, {})
            else Column { MenuWall(page, menus, catalog, bundle.programs, null, WallActions(month = { away = true })) } }
        for (wait in listOf(0L, 300L, 1200L)) {
            Thread.sleep(wait)
            compose.onNodeWithTag("menus.month").performClick()
            compose.runOnIdle { away = false }
        }
        for (menu in menus) {
            compose.onNodeWithTag("menus.wall").performScrollToNode(hasTestTag("menus.cover.${menu.id}"))
            compose.waitUntil(20_000) { compose.onAllNodes(hasTestTag("menus.artwork.dry") and hasAnyAncestor(hasTestTag("menus.cover.${menu.id}")), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        }
    }

    /** A month in every painting that is for sale: on the wall beside menus in the others, and alone. */
    @Test fun aMonthHangsInEveryPaintingForSale() {
        val app = ApplicationProvider.getApplicationContext<MenuletApplication>()
        val folder = File(requireNotNull(app.getExternalFilesDir(null)), "press").apply { mkdirs() }
        val menus = PlusAccess.paintings.map { menu("画 ${it.name}", "negroni", "mojito", "gimlet").withPosterStyle(it) }
        var page by mutableStateOf(month(12, "negroni").copy(style = PlusAccess.paintings.first())); var alone by mutableStateOf(false)
        compose.mainClock.autoAdvance = true
        show { if (alone) MonthScreen(page, rememberMonthSheet(page, catalog, bundle.programs), true, false, false, {}, {}, {}, {})
            else Column { MenuWall(page, menus, catalog, bundle.programs, null, WallActions()) } }
        val ids = arrayOf("negroni", "mojito", "gimlet", "bramble", "mai_tai", "daiquiri", "espresso_martini", "margarita", "blue_lagoon")
        for (style in PlusAccess.paintings) for (count in listOf(2, ids.size)) for (large in listOf(false, true)) {
            compose.runOnIdle { page = month(12, *ids.take(count).toTypedArray()).copy(style = style); alone = large }
            val here = if (large) hasTestTag("menus.artwork.dry") else hasTestTag("menus.artwork.dry") and hasAnyAncestor(hasTestTag("menus.month"))
            compose.waitUntil(60_000) { compose.onAllNodes(here, useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
            // The covers below have their own turn at the press.
            repeat(8) { Thread.sleep(250); compose.waitForIdle() }
            File(folder, "month-${style.name}-$count-${if (large) "alone" else "wall"}.png").outputStream().use { file ->
                requireNotNull(InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot()).compress(Bitmap.CompressFormat.PNG, 100, file)
            }
        }
    }

    private fun Int.dpOf() = androidx.compose.ui.unit.Dp(toFloat())
}
