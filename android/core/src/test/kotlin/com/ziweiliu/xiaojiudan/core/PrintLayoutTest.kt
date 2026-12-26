package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class PrintLayoutTest {
    private val catalog get() = Fixture.catalog

    @Test fun sixPrintsOpenIntactAndKeepTheirLanguageAndOrder() {
        val source = catalog.drinks.take(16).fold(DrinkMenu.create("海边的午后")) { menu, recipe -> menu.adding(recipe, catalog) }
        assertEquals(6, MenuPosterStyle.prints.size)
        for (style in MenuPosterStyle.prints) for (size in listOf(1, 2, 3, 4, 5, 6, 7, 16)) {
            val menu = source.withPosterStyle(style).copy(drinks = source.drinks.take(size))
            val decoded = MenuDocument.decode(MenuDocument.create(menu).encode()).menu
            assertEquals(menu, decoded)
            val pages = MenuLayoutPlanner().plan(decoded, catalog)
            assertEquals(menu.drinks.map { it.id }, pages.flatMap { it.entries.map { cell -> cell.entry.id } })
            pages.forEach { page ->
                assertEquals(style, page.template)
                assertTrue(page.entries.isNotEmpty())
                assertTrue(page.texts.all { it.bounds.bottom <= page.height && it.bounds.right <= page.width + .001 })
                page.entries.forEach { cell ->
                    val name = cell.texts.first { it.role == "name" }
                    assertEquals(cell.entry.name, name.request.text.replace("\n", ""))
                    assertTrue(name.bounds.bottom <= cell.bounds.bottom + .001)
                }
            }
        }
    }

    @Test fun dinnerGlassesLeaveRoomForTheirRimsAndNames() {
        val dinner = listOf("negroni", "espresso_martini", "ramos_gin_fizz", "old_fashioned").fold(
            DrinkMenu.create("晚餐之后").withPosterStyle(MenuPosterStyle.group)
        ) { menu, id -> menu.adding(requireNotNull(catalog.recipe(id)), catalog) }
        val cells = MenuLayoutPlanner().plan(dinner, catalog).single().entries
        assertEquals(listOf("后排", "前排"), cells.flatMap { it.texts }.filter { it.role == "rowName" }.map { it.request.text })
        assertTrue(cells.take(2).maxOf { it.illustration.bottom } < cells.takeLast(2).minOf { it.illustration.y })
        assertTrue(cells.minOf { it.texts.first().bounds.y } - cells.maxOf { it.illustration.bottom } >= 50.0)
    }

    @Test fun theNamesTiltWithEachShadowAndTheRaysEndAtDifferentHeights() {
        val source = listOf("spritz", "mojito", "tequila_sunrise", "gin_tonic", "daiquiri").fold(
            DrinkMenu.create("午后").withPosterStyle(MenuPosterStyle.light)
        ) { menu, id -> menu.adding(requireNotNull(catalog.recipe(id)), catalog) }
        val cells = MenuLayoutPlanner().plan(source, catalog).single().entries
        assertTrue(cells.map { it.ray?.length }.distinct().size > 1)
        for (cell in cells) {
            assertEquals(requireNotNull(cell.ray).angle, cell.texts.first().rotation)
            assertTrue(cell.texts.first().bounds.y > cell.illustration.bottom)
        }
    }

    @Test fun explicitDetailsUseMeasuredTextEvenOnThePainting() {
        val source = DrinkMenu.create("今晚").adding(catalog.drinks.first(), catalog)
        val copy = "朋友自带的一瓶。".repeat(25)
        val menu = source.copy(showsMeasures = true, showsDescriptions = true,
            design = MenuDesign(text = mapOf(source.drinks.single().id to MenuDesign.Copy(note = copy))))
        for (style in MenuPosterStyle.prints) {
            val page = MenuLayoutPlanner().plan(menu.withPosterStyle(style), catalog).single()
            assertTrue(page.entries.isNotEmpty())
            assertEquals(copy, page.texts.single { it.role == "note" }.request.text)
            assertTrue(page.texts.any { it.role == "composition" })
            assertEquals(1, page.entries.size)
        }
    }
}
