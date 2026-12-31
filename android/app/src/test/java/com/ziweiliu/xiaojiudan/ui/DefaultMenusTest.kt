package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import com.ziweiliu.xiaojiudan.ui.shelf.ColourLight
import com.ziweiliu.xiaojiudan.ui.shelf.ColourLights
import java.io.File
import java.time.Instant

class DefaultMenusTest {
    private val now = Instant.parse("2026-11-05T12:00:00Z")
    private val english = L10n("en", mapOf("en" to Catalog.json.decodeFromString<Map<String, String>>(File(resources, "locale-en.json").readText())))

    @Test fun startersMatchIOSDefaults() {
        val menus = defaultMenus(catalog, now).map { MenuDocument.decode(it).menu }
        assertEquals(listOf("DC27A301-6373-4E04-983D-38A8A0B2D101", "DC27A301-6373-4E04-983D-38A8A0B2D102", "DC27A301-6373-4E04-983D-38A8A0B2D103"), menus.map { it.id })
        assertEquals(listOf(3L, 2L, 1L), menus.map { DrinkMenu.instant(it.modifiedAt).epochSecond })
        assertEquals(listOf(5, 4, 6), menus.map { it.drinks.size })
        assertTrue(menus.all { menu -> menu.drinks.distinctBy { it.snapshot.recipe.cocktailID }.size == menu.drinks.size })
        assertEquals(listOf(MenuPosterStyle.dusk, MenuPosterStyle.group, MenuPosterStyle.swatch), menus.map { it.selectedPosterStyle })
        assertTrue(menus.all { DrinkMenu.instant(it.createdAt) == now && it.subtitle.isNotBlank() && it.date == null })
    }

    @Test fun untouchedStartersShowTheirLineInsteadOfTheRevisionDate() {
        val raw = defaultMenus(catalog, now).first()
        val shown = displayedMenu(MenuDocument.decode(raw).menu, raw, english)
        assertEquals("An afternoon by the sea", shown.title)
        assertEquals("An afternoon by the sea", shown.subtitle)
    }

    @Test fun startersSeededBeforeSubtitlesStillShowTheirLine() {
        val legacy = MenuDocument.decode(defaultMenus(catalog, now).first()).let { it.withMenu(it.menu.copy(title = "不用摇壶，也能开吧", subtitle = "", posterStyle = "signature")).encode() }
        assertEquals("Ice, pour, a gentle stir. Five easy drinks.", displayedMenu(MenuDocument.decode(legacy).menu, legacy, english).subtitle)
    }

    @Test fun editedStartersKeepTheUsersWords() {
        val raw = MenuDocument.decode(defaultMenus(catalog, now).first()).let { it.withMenu(it.menu.copy(subtitle = "")).encode() }
        val edited = JsonObject(raw + ("androidTitleEdited" to JsonPrimitive(true)))
        assertEquals("", displayedMenu(MenuDocument.decode(edited).menu, edited, english).subtitle)
    }

    @Test fun previousDefaultsChangeOnlyInAppearanceAndOnlyWhenPristine() {
        val old = listOf("gin_tonic", "whisky_highball", "screwdriver", "cuba_libre", "garibaldi")
            .fold(DrinkMenu(id = "DC27A301-6373-4E04-983D-38A8A0B2D101", title = "不用摇壶，也能开吧",
                modifiedAt = JsonPrimitive(Instant.ofEpochSecond(3).toString()), posterStyle = "signature")) { menu, id ->
                menu.adding(requireNotNull(catalog.recipe(id)), catalog)
            }
        val shown = old.onDisplay()
        assertEquals(old.copy(posterStyle = "dusk", showsDescriptions = false), shown)
        for (edited in listOf(old.copy(modifiedAt = JsonPrimitive(now.toString())), old.copy(title = "我的酒单"),
            old.copy(drinks = old.drinks.reversed()), old.copy(design = MenuDesign()), old.copy(isPinned = true))) {
            assertEquals(edited, edited.onDisplay())
        }
    }

    @Test fun independentVariationsNeverOverwriteTheOriginalOrOneAnother() {
        val classic = requireNotNull(catalog.recipe("negroni"))
        val first = classic.copy(id = "personal_a", name = "我的尼格罗尼 A")
        val second = classic.copy(id = "personal_b", name = "我的尼格罗尼 B")
        val third = classic.copy(id = "personal_c", items = requireNotNull(catalog.recipe("screwdriver")).items)
        val personal = listOf(first, second, third)
        val library = catalog.withUserContent(emptyList(), personal)
        val pantry = Pantry(setOf("gin", "campari", "sweet_vermouth"))
        val menu = HomeMenu(MenuBuilder(library).menu(pantry, preferred = mapOf(classic.id to second.id),
            separatePersonal = true), library)
        val lights = ColourLights(menu.ready, menu.drinks.map { it.recipe }, listOf(first, second), setOf(first.id))
        assertEquals(setOf(classic, first, second, third), lights.drinks.filter { it.cocktailID == classic.id }.toSet())
        fun lit(light: ColourLight) = lights.shown(light).filter { it.cocktailID == classic.id }.toSet()
        assertEquals(setOf(classic, first, second), lit(ColourLight.Ready))
        assertEquals(setOf(first, second), lit(ColourLight.Liked))
        assertEquals(setOf(first), lit(ColourLight.Mine))
        assertEquals(personal.toSet(), lit(ColourLight.Creations))

        val choices = lights.shown(ColourLight.Ready)
        assertEquals(null, readyMenu(choices, emptyList(), library, pantry.owned, english))
        val draft = requireNotNull(readyMenu(choices, listOf(second.id, classic.id, second.id, third.id), library, pantry.owned, english))
        assertEquals(listOf(second, classic), draft.drinks.map { it.snapshot.recipe })
        assertTrue(draft.usesIngredients && draft.ingredientIDs.containsAll(pantry.owned + Catalog.stapleIDs))
        assertEquals(draft, MenuDocument.decode(MenuDocument.create(draft).encode()).menu)
    }

    @Test fun builtInAlternatesShareTheirDropButOpenTheVersionOnHand() {
        val classic = requireNotNull(catalog.recipe("virgin_mojito"))
        val ginger = requireNotNull(catalog.recipe("virgin_mojito_ginger"))
        val lights = ColourLights(emptyList(), listOf(classic), listOf(ginger), emptySet())
        assertEquals(listOf(classic), lights.drinks)
        assertEquals(listOf(ginger), lights.shown(ColourLight.Liked))
    }

    companion object {
        private val resources by lazy { generateSequence(File(System.getProperty("user.dir"))) { it.parentFile }.map { File(it, "Kit/Sources/Catalog/Resources") }.first { it.isDirectory } }
        private val catalog by lazy { Catalog.load(File(resources, "ingredients.json").readText(), File(resources, "products.json").readText(), resources.listFiles()!!.filter { it.name.startsWith("recipes-") && it.extension == "json" }.sortedBy { it.name }.map { it.readText() }) }
    }
}
