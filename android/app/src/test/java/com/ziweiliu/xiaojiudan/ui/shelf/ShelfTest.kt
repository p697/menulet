package com.ziweiliu.xiaojiudan.ui.shelf

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.CatalogFixture
import com.ziweiliu.xiaojiudan.ui.stocking
import org.junit.Assert.*
import org.junit.Test

class ShelfTest {
    private val catalog = CatalogFixture.catalog
    private val words = L10n("zh-Hans")
    private fun match(id: String, brand: String?, evidence: String, score: Double) =
        LabelMatch(id, brand?.let { Product("test:$id:$it", id, it) }, evidence, score)
    private fun read(owned: Set<String>, vararg matches: LabelMatch) = ShelfReading.of(matches.toList(), owned, catalog, words)

    @Test fun aPhotoOnlyProposesAndWritesWhatIsKept() {
        val before = AppState(cabinet = listOf(CabinetItem("campari", brand = "Old label")))
        val reading = read(before.cabinetIngredientIDs, match("gin", "Bombay", "BOMBAY", .9), match("campari", "Campari", "CAMPARI", .95), match("vodka", null, "VODKA", .8))
        assertEquals(listOf("gin", "vodka"), reading.fresh.map { it.ingredient })
        assertEquals(listOf("campari"), reading.known)
        assertEquals(listOf("Bombay", null), reading.bottles.map { it.brand })
        val kept = reading.turning("vodka")
        assertEquals(listOf("gin"), kept.bottles.map { it.ingredient })
        assertEquals(reading, kept.turning("vodka"))
        val after = before.shelving(kept.bottles)
        assertEquals(before.cabinet, after.cabinet.dropLast(1))
        assertEquals("gin" to "Bombay", after.cabinet.last().let { it.ingredient to it.brand })
        // Said twice, it is still one bottle; and nothing kept writes nothing.
        assertSame(after, after.shelving(kept.bottles)); assertSame(before, before.shelving(emptyList()))
    }

    @Test fun unsureLabelsAreAskedAboutOneByOne() {
        val reading = read(setOf("rum"), match("gin", null, "GIN", .9), match("gin", null, "GN", .3), match("vodka", null, "V0DKA", .4), match("rum", null, "RVM", .3))
        assertEquals(listOf("vodka", "rum"), reading.unsettled.map { it.guess })
        assertTrue(reading.bottles.map { it.ingredient } == listOf("gin"))
        val named = reading.answering(catalog["tequila"], setOf("rum"))
        assertEquals(listOf("gin", "tequila"), named.fresh.map { it.ingredient })
        val known = named.answering(catalog["rum"], setOf("rum"))
        assertEquals(listOf("rum"), known.known); assertTrue(known.unsettled.isEmpty())
        assertEquals(known, known.answering(catalog["gin"], emptySet()))
        assertEquals(reading.fresh, reading.answering(null, emptySet()).fresh)
        // Named again after it was let go of, it is wanted after all.
        assertEquals(emptySet<String>(), reading.turning("gin").answering(catalog["gin"], emptySet()).refused)
    }

    @Test fun aHardPictureAsksOnlyAFewQuestions() {
        val many = catalog.ingredients.values.filter { it.id !in Catalog.stapleIDs }.take(20).mapIndexed { n, one -> match(one.id, null, "label $n", .2) }
        assertEquals(ShelfReading.QUESTIONS, read(emptySet(), *many.toTypedArray()).unsettled.size)
    }

    @Test fun theKitchenGoesBackAsItCame() {
        val before = AppState(cabinet = listOf(CabinetItem("lemon"), CabinetItem("gin", brand = "A")))
        val missing = listOf("lime", "mint", "sugar")
        val stocked = before.stocking(missing)
        assertEquals(before, stocked.unstocking(missing))
        // One that was given a bottle of its own meanwhile stays.
        val marked = stocked.copy(cabinet = stocked.cabinet.map { if (it.ingredient == "mint") it.copy(isRunningLow = true) else it })
        assertEquals(before.cabinetIngredientIDs + "mint", marked.unstocking(missing).cabinetIngredientIDs)
        assertSame(before, before.unstocking(listOf("gin")))
    }

    @Test fun aBottleGoesOnlyAsItWasAskedAbout() {
        val bottles = listOf(CabinetItem("gin", brand = "A"), CabinetItem("gin", brand = "B"))
        val state = AppState(cabinet = bottles + CabinetItem("rum"))
        assertEquals(setOf("rum"), state.removing("gin", bottles).cabinetIngredientIDs)
        assertSame(state, state.removing("gin", bottles.take(1)))
    }

    @Test fun everyPanStandsInAPart() { for (kind in IngredientKind.entries) assertNotNull(ShelfPart.of(kind)) }

    /** Whatever light is on, a drop stands where it stood, and a swap without the drink's colour leaves only its ring. */
    @Test fun aLightNeverMovesADrop() {
        val blue = catalog.recipe("blue_lagoon")!!
        val pantry = Pantry(blue.items.map { it.ingredient }.toSet() - "blue_curacao" + "triple_sec")
        val menu = MenuBuilder(catalog).menu(pantry, includesNonAlcoholic = true, separatePersonal = true)
        val lights = ColourLights(menu.ready, menu.all.map { it.recipe }, listOf(blue), setOf("negroni", "a drink long gone"))
        assertTrue("blue_lagoon" in lights.included(ColourLight.Ready)!!)
        assertFalse("blue_lagoon" in lights.lit(ColourLight.Ready)!!)
        assertTrue("blue_lagoon" in lights.lit(ColourLight.Liked)!!)
        assertEquals(1, lights.count(ColourLight.Mine))
        assertNull(lights.included(ColourLight.All)); assertEquals(menu.all.size, lights.count(ColourLight.All))
        for (light in ColourLight.entries) for (drink in lights.drinks) {
            assertEquals(lights.included(light)?.contains(drink.colourKey) != false, lights.recipe(light, drink.colourKey) != null)
        }
    }
}
