package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.*

class PlusAccessTest {
    private val menu = DrinkMenu.create("Tonight").adding(Fixture.catalog.recipe("negroni")!!, Fixture.catalog)

    @Test fun everyEarlierStyleAndTheMonthsWindowStayFree() {
        for (style in listOf("dusk", "group", "swatch", "poem", "cut", "shape", "light", "window", "signature", "signatureList", "handwritten", "gilded", "cellar", "list"))
            assertFalse(PlusAccess.needsPlus(MenuPosterStyle.valueOf(style)), style)
        assertFalse(PlusAccess.needsPlus(MonthPage(2026, 12).painting(Fixture.catalog, L10n()).selectedPosterStyle))
    }

    @Test fun onlyAPlusPaintingWaitsForThePurchaseBeforeItLeaves() {
        for (style in MenuPosterStyle.entries) {
            assertTrue(PlusAccess.canHandOut(menu.withPosterStyle(style), purchased = true))
            assertEquals(style !in PlusAccess.paintings, PlusAccess.canHandOut(menu.withPosterStyle(style), purchased = false))
        }
        assertEquals("lily dots woodcut engraving crayon memphis impasto field tower mobile ledger night curtain", PlusAccess.paintings.joinToString(" ") { it.name })
    }

    @Test fun theDeckIsTurnedAsOnIOS() {
        assertEquals("dusk group swatch light window lily dots woodcut engraving crayon memphis impasto field poem tower mobile shape ledger night curtain",
            MenuPosterStyle.paintings.joinToString(" ") { it.name })
        for ((index, style) in MenuPosterStyle.paintings.withIndex()) {
            assertEquals(MenuPosterStyle.paintings[(index + 1) % 20], style.adjacentPainting(true))
            assertEquals(style, style.adjacentPainting(true).adjacentPainting(false))
        }
        assertEquals(MenuPosterStyle.ledger to MenuPosterStyle.mobile, MenuPosterStyle.cut.adjacentPainting(true) to MenuPosterStyle.cut.adjacentPainting(false))
        assertEquals(MenuPosterStyle.dusk to MenuPosterStyle.curtain, MenuPosterStyle.list.adjacentPainting(true) to MenuPosterStyle.list.adjacentPainting(false))
        assertEquals(MenuPosterStyle.entries - MenuPosterStyle.paintings.toSet(), listOf("cut", "signature", "signatureList", "handwritten", "gilded", "cellar", "list").map(MenuPosterStyle::valueOf))
        // Every name is one iOS already translates.
        val english = Catalog.json.decodeFromString<Map<String, String>>(Fixture.resource("locale-en.json"))
        assertTrue(MenuPosterStyle.entries.all { it.sourceName in english })
    }

    /** What iOS painted in a style this app cannot paint is read as a list, and goes back out as it came. */
    @Test fun aStyleWithoutAPainterIsShownAsAListAndKeepsItsName() {
        for (style in MenuPosterStyle.entries.filter { it.isPainting && it !in PaintedStyles }) {
            val document = MenuDocument.decode(MenuDocument.create(menu.withPosterStyle(style)).encode())
            assertEquals(style, document.menu.selectedPosterStyle)
            assertEquals(MenuPosterStyle.list, document.menu.shownPosterStyle)
            assertEquals(MenuPosterStyle.list, MenuLayoutPlanner().plan(document.menu, Fixture.catalog).single().template)
            assertEquals(JsonPrimitive(style.name), document.withMenu(document.menu.copy(title = "改过")).encode()["posterStyle"])
            assertFalse(style in PaintedStyles.choices)
        }
        for (style in PaintedStyles.choices) assertEquals(style, menu.withPosterStyle(style).shownPosterStyle)
        assertTrue(PaintedStyles.ready.all { it.isPainting })
    }

    @Test fun guestsAreKeptWithTheMenuButNotWithItsCopy() {
        val poured = MenuDocument.create(menu.copy(guests = listOf("Lin", "Mia")))
        assertEquals(listOf("Lin", "Mia"), MenuDocument.decode(poured.encode()).menu.guests)
        assertNull(poured.duplicate().menu.guests)
        assertFalse("guests" in MenuDocument.create(menu).encode())
        assertFalse(menu.copy(guests = listOf("x".repeat(61))).isValid)
        assertFalse(menu.copy(guests = List(201) { "x" }).isValid)
    }
}
