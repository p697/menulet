package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.wall.*
import java.time.Instant
import java.time.ZoneId
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.*
import org.junit.Test

class WallTest {
    private val catalog = CatalogFixture.catalog
    private val words = L10n()
    private fun menu(title: String, day: Int, vararg drinks: String) =
        drinks.fold(DrinkMenu.create(title, Day(2026, 12, day).noon())) { menu, id -> menu.adding(catalog.recipe(id)!!, catalog) }
            .copy(modifiedAt = JsonPrimitive(Day(2026, 12, day).noon().toString()))
    private fun raw(menu: DrinkMenu) = MenuDocument.create(menu).encode()

    @Test fun everyMenuThatCanBeReadHangsOnTheWall() {
        val late = menu("晚", 20, "negroni"); val early = menu("早", 3, "mojito")
        val draft = menu("草稿", 25); val away = menu("收起", 28, "gimlet").copy(isArchived = true); val pinned = menu("常用", 1, "daiquiri").copy(isPinned = true)
        val broken = JsonObject(mapOf("id" to JsonPrimitive("?"), "drinks" to JsonPrimitive("?")))
        val shown = shownMenus(listOf(raw(early), broken, raw(late), raw(draft), raw(away), raw(pinned)), words)
        assertEquals(5, shown.size)
        assertEquals("A draft hangs there too, or it could not be found again", listOf("常用", "草稿", "晚", "早"), DrinkMenu.sorted(shown).map { it.title })
        assertEquals("Only what is printed has a page to turn to", listOf("常用", "晚", "早"), prints(shown).map { it.title })
        assertEquals(listOf("收起"), DrinkMenu.sorted(shown, archived = true).map { it.title })
    }

    @Test fun aCoverSaysWhenAndForWhom() {
        val day = { it: Day -> "${it.month}/${it.day}" }
        val plain = menu("年末", 9, "negroni")
        assertEquals("12/9", plain.occasion(words, day))
        assertEquals("12/9，和小林、阿明、Jo", plain.copy(guests = listOf("小林", "阿明", "Jo", "第四位")).occasion(words, day))
        val poured = Day(2026, 11, 2).date.atTime(21, 0).atZone(ZoneId.systemDefault()).toInstant()
        assertEquals("The evening, not the last change", "11/2", plain.copy(date = JsonPrimitive(poured.toString()), guests = emptyList()).occasion(words, day))
        val sample = shownMenus(defaultMenus(catalog, Instant.EPOCH), words).first()
        assertNull("A sample belongs to no evening", sample.occasion(words, day))
    }

    @Test fun coversKeepAReadableWidth() {
        assertEquals("The narrowest phones still have two", 2, coverColumns(278f, false))
        assertEquals(2, coverColumns(369f, false)); assertEquals(5, coverColumns(820f, false))
        assertEquals(1, coverColumns(369f, true)); assertEquals(2, coverColumns(560f, true))
        for (across in 300..820) coverColumns(across.toFloat(), false).let { assertTrue((across - 18 * (it - 1)) / it.toFloat() in 141f..240f) }
    }

    /** A little smaller when that shows the names whole; never made small for it. */
    @Test fun theMonthGivesWayToTheFirstNames() {
        assertEquals("There is room", 200f, monthWidth(200f, 900f, 1.44f, 280f))
        val given = monthWidth(200f, 650f, 1.44f, 280f)
        assertTrue(given in 140f..199f)
        assertEquals("The first row ends just above the button", 650f, 14 + given * 1.44f + 34 + 48 + 14 + 280 + 10, .5f)
        assertEquals("Too low a window for both", 200f, monthWidth(200f, 520f, 1.44f, 280f))
        assertEquals("No menus to make room for", 200f, monthWidth(200f, 600f, 1.44f, 0f))
    }

    @Test fun aYearFitsItsWindow() {
        assertEquals(listOf(3, 4, 6, 2), listOf(yearColumns(411f, 800f, false), yearColumns(800f, 1200f, false), yearColumns(1200f, 800f, false), yearColumns(1200f, 800f, true)))
        assertTrue("No row is left half empty", listOf(2, 3, 4, 6).all { 12 % it == 0 })
    }
}
