package com.ziweiliu.xiaojiudan.core

import kotlin.math.*
import kotlin.test.*

class FieldPageTest {
    private val catalog get() = Fixture.catalog
    private val planner = MenuLayoutPlanner(cut = { Fixture.cuts[it.id] })
    private fun page(vararg ids: String, words: L10n? = null) = ids.fold(DrinkMenu.create("海边的午后").copy(subtitle = "An afternoon by the sea").withPosterStyle(MenuPosterStyle.field)) { menu, id ->
        menu.adding(requireNotNull(catalog.recipe(id)) { id }, catalog)
    }.let { if (words == null) planner.plan(it, catalog) else planner.plan(it, catalog, words) }.single()
    private val menus = listOf(listOf("negroni"), listOf("pina_colada", "espresso_martini"), listOf("spritz", "daiquiri", "moscow_mule"), listOf("negroni", "espresso_martini", "ramos_gin_fizz", "old_fashioned"),
        listOf("margarita", "blue_lagoon", "mojito", "manhattan", "gin_tonic"), listOf("aviation", "pina_colada", "gin_tonic", "whiskey_sour", "tequila_sunrise", "irish_coffee"))

    /** A drink is painted in the hue of its glass, on every page (iOS `DrinkVoice`). */
    @Test fun everyDrinkKeepsItsHue() {
        val taste = DrinkVoice.Taste(.47..(.78), .05, .14..(.21), 1.2, .34 to .06)
        for (recipe in catalog.drinks.filter { it.look.colors.isNotEmpty() }) {
            val drink = PrintDrink(recipe.id, null, null, recipe.look.colors.map(Pigment::of), recipe.name, false, recipe.glass, recipe.ice); val own = drink.voice; val paint = own.painted(taste)
            assertTrue(DrinkVoice.turn(paint.hue, own.hue) <= 14, recipe.id)
            assertTrue(paint.strength >= .06, recipe.id)
            if (own.pale) assertTrue(paint.light in .7..(.9), "${recipe.id} ${paint.light}")
        }
        // The clearest of the greenish ones is cooler than a margarita.
        assertEquals(134.0, DrinkVoice(.95, .0, 120.0).painted, .01); assertEquals(120.0, DrinkVoice(.95, .06, 120.0).painted, .01)
        assertEquals(20.0, DrinkVoice.turn(350.0, 10.0), .001)
    }

    /** Every name can be read off the paint that is really under it. */
    @Test fun namesAreReadOffTheFields() {
        for (ids in menus) {
            val plan = MenuPigments.plan(page(*ids.toTypedArray()).paintings.single().order); val job = plan.job as PrintJob.Field; val paint = ColourField(job, 540)
            paint.inks().forEachIndexed { i, ink ->
                val under = paint.light(job.names[i]).second; val a = ink.relativeLuminance
                assertTrue((max(a, under) + .05) / (min(a, under) + .05) >= 3.6, "$ids $i ${(max(a, under) + .05) / (min(a, under) + .05)}")
            }
        }
    }

    @Test fun glassesAndNamesStayOnThePageAndApart() {
        // Names that lie, from the left and from the right, beside those that stand.
        val lying = catalog.drinks.associate { it.name to it.nameEn }
        for (words in listOf(null, L10n("ar", emptyMap()), L10n("en", mapOf("en" to lying)), L10n("ar", mapOf("ar" to lying)))) for (ids in menus) {
            val page = page(*ids.toTypedArray(), words = words); val job = MenuPigments.plan(page.paintings.single().order).job as PrintJob.Field
            val names = job.names; val cups = job.cups.map { MenuRect(it.x * 1080, it.y * 1080, it.width * 1080, it.height * 1080) }
            for (box in names + cups) assertTrue(box.x >= 24 && box.right <= 1056 && box.y >= 0 && box.bottom <= job.height * 1080, "$ids $box")
            for (i in names.indices) for (j in names.indices) if (i != j) {
                assertTrue(names[i].right <= names[j].x || names[j].right <= names[i].x || names[i].bottom <= names[j].y || names[j].bottom <= names[i].y, "$ids $i $j")
                assertTrue(names[i].right <= cups[j].x || cups[j].right <= names[i].x || names[i].bottom <= cups[j].y || cups[j].bottom <= names[i].y, "$ids name $i on glass $j")
            }
            // Whichever way the page runs, a name keeps clear of its own glass and of what hangs on the rim.
            val drinks = page.paintings.single().order.drinks
            if (ids.size > 1) for (i in names.indices) CupOutline.of(drinks[i]).reach(cups[i], names[i].y + names[i].height * .15, names[i].bottom - names[i].height * .15)?.let { glass ->
                assertTrue(names[i].right <= glass.start + 1 || names[i].x >= glass.endInclusive - 1, "$ids ${words?.language} name $i ${names[i]} on its glass $glass")
            }
            // The title lies under the last field.
            assertTrue(page.header.single { it.role == "title" }.bounds.y * 1080 / 440 > cups.maxOf { it.bottom })
        }
    }

    /** Six letters and more go on in a second column, none lost, the first of them on the right. */
    @Test fun aLongNameStandsInTwoColumns() {
        val cell = page("negroni", "espresso_martini", "ramos_gin_fizz").entries[1]
        assertEquals(listOf("浓缩咖啡", "马天尼"), cell.texts.map { it.request.text.replace("\n", "") })
        assertTrue(cell.texts[0].bounds.x > cell.texts[1].bounds.x)
    }

    /** What is bright shines, what is dark lets the field through, and clear film stays clear. */
    @Test fun aGlassIsMadeOfLight() {
        val n = 60; val film = IntArray(n * n) { i -> val x = i % n; val y = i / n; if (x !in 15..44 || y !in 15..44) 0 else if (y < 30) 0xFFFFFFFF.toInt() else 0xFF101010.toInt() }
        ColourField.shine(film, n, n, 1f)
        fun alpha(x: Int, y: Int) = film[y * n + x] ushr 24
        assertEquals(0, alpha(1, 1)); assertTrue(alpha(30, 20) > 140); assertTrue(alpha(30, 40) < 60)
        // Its outline is there even where the drink is dark.
        assertTrue(alpha(15, 38) > alpha(30, 38) + 30)
    }
}
