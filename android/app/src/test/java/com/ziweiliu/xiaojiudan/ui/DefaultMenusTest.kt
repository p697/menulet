package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.Instant

class DefaultMenusTest {
    private val now = Instant.parse("2026-11-05T12:00:00Z")
    private val english = L10n("en", mapOf("en" to Catalog.json.decodeFromString<Map<String, String>>(File(resources, "locale-en.json").readText())))

    @Test fun startersMatchIOSDefaults() {
        val menus = defaultMenus(catalog, now).map { MenuDocument.decode(it).menu }
        assertEquals(listOf("DC27A301-6373-4E04-983D-38A8A0B2D101", "DC27A301-6373-4E04-983D-38A8A0B2D102", "DC27A301-6373-4E04-983D-38A8A0B2D103"), menus.map { it.id })
        assertEquals(listOf(3L, 2L, 1L), menus.map { DrinkMenu.instant(it.modifiedAt).epochSecond })
        assertTrue(menus.all { DrinkMenu.instant(it.createdAt) == now && it.drinks.size == 5 && it.subtitle.isNotBlank() && it.date == null })
    }

    @Test fun untouchedStartersShowTheirLineInsteadOfTheRevisionDate() {
        val raw = defaultMenus(catalog, now).first()
        val shown = displayedMenu(MenuDocument.decode(raw).menu, raw, english)
        assertEquals("No Shaker, No Problem", shown.title)
        assertEquals("Ice, pour, a gentle stir. Five easy drinks.", shown.subtitle)
    }

    @Test fun startersSeededBeforeSubtitlesStillShowTheirLine() {
        val legacy = MenuDocument.decode(defaultMenus(catalog, now).first()).let { it.withMenu(it.menu.copy(subtitle = "")).encode() }
        assertEquals("Ice, pour, a gentle stir. Five easy drinks.", displayedMenu(MenuDocument.decode(legacy).menu, legacy, english).subtitle)
    }

    @Test fun editedStartersKeepTheUsersWords() {
        val raw = MenuDocument.decode(defaultMenus(catalog, now).first()).let { it.withMenu(it.menu.copy(subtitle = "")).encode() }
        val edited = JsonObject(raw + ("androidTitleEdited" to JsonPrimitive(true)))
        assertEquals("", displayedMenu(MenuDocument.decode(edited).menu, edited, english).subtitle)
    }

    companion object {
        private val resources by lazy { generateSequence(File(System.getProperty("user.dir"))) { it.parentFile }.map { File(it, "Kit/Sources/Catalog/Resources") }.first { it.isDirectory } }
        private val catalog by lazy { Catalog.load(File(resources, "ingredients.json").readText(), File(resources, "products.json").readText(), resources.listFiles()!!.filter { it.name.startsWith("recipes-") && it.extension == "json" }.sortedBy { it.name }.map { it.readText() }) }
    }
}
