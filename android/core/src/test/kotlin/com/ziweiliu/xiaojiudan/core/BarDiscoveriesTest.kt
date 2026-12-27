package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class BarDiscoveriesTest {
    private val catalog = Fixture.catalog
    private val book = BarDiscoveries(catalog, index)
    private companion object {
        val index by lazy { Catalog.json.decodeFromString<Map<String, List<String>>>(Fixture.resource("coast-discoveries.json")) }
    }

    private fun source(vararg doses: Dose) = BarRound(cup = BarCup(doses = doses.toList()))
    private fun red(gin: Double, campari: Double) = source(Dose("gin", gin), Dose("campari", campari))

    @Test fun indexOnlyContainsSmallMeasuredRecipesAndEveryKeyIsExactOrOneShort() {
        val recipes = mutableSetOf<String>()
        val excluded = mutableSetOf<String>()
        for ((key, ids) in index) {
            val parts = key.split('+')
            assertEquals(parts.distinct().sorted(), parts)
            assertTrue(parts.size in 2..6)
            assertTrue(ids.size in 1..6 && ids.toSet().size == ids.size)
            for (id in ids) {
                val recipe = assertNotNull(catalog.recipe(id))
                val must = recipe.items.filterNot { it.optional }
                val required = must.map { it.ingredient }
                assertTrue(!recipe.isPersonal && recipe.items.size <= 8, id)
                assertTrue(required.size in 2..6 && required.distinct().size == required.size, id)
                assertTrue(required.containsAll(parts) && required.size - parts.size in 0..1, id)
                assertTrue(must.all { (it.amount.millilitres ?: 0.0) > 0 }, id)
                if (recipes.add(id)) {
                    assertTrue(id in index.getValue(required.sorted().joinToString("+")))
                    val doses = must.map { Dose(it.ingredient, assertNotNull(it.amount.millilitres) / 2) }
                    if (required.any { catalog[it]?.let(BarCup::accepts) != true }) {
                        excluded += id
                        assertNull(book.find(source(*doses.toTypedArray())), id)
                        continue
                    }
                    val match = assertNotNull(book.find(source(*doses.toTypedArray())), id)
                    assertEquals("同款配比", match.label, id)
                }
            }
        }
        println("Exploration coverage: ${index.size} keys, ${recipes.size} recipes, unsuited: $excluded")
        assertTrue(recipes.size >= 300)
    }

    @Test fun proportionalSuggestionsHandleTiesAndBoundTheVolumeWithoutFillingTheGlass() {
        for (key in listOf("gin", "campari", "sweet_vermouth")) {
            assertEquals(30.0, BarCup.single(assertNotNull(catalog[key])))
        }
        val equal = assertNotNull(book.find(red(30.0, 30.0)))
        assertEquals("再添一味", equal.label)
        assertEquals("negroni", equal.recipe.id)
        assertEquals(Dose("sweet_vermouth", 30.0), equal.missing)
        assertEquals(Dose("sweet_vermouth", 15.0), book.find(red(15.0, 15.0))?.missing)
        assertEquals(Dose("sweet_vermouth", 13.6), book.find(red(13.0, 14.1))?.missing)
        assertEquals(Dose("dry_vermouth", 20.0), book.find(red(40.0, 10.0))?.missing)
        assertNull(book.find(red(60.0, 60.0)))
        assertNull(book.find(red(60.0, 1.0)))
        val short = red(25.0, 25.0).cup.copy(glass = BarGlass.shot)
        assertNull(book.find(BarRound(cup = short)))
    }

    @Test fun finishingMovesAreOptionalPreserveLiquidAndDoNotDisplaceExistingWork() {
        val recipes = BarCollection(catalog, PreparationProgram.load(Fixture.resource("mixing-programs.json")), index)
        val base = assertNotNull(red(30.0, 30.0).cup.pour("sweet_vermouth", 30.0))
        fun advice(cup: BarCup) = recipes.discover(BarRound(cup = cup))?.finish
        var cup = base
        for (key in listOf("glass", "ice", "stir", "orangeSlice")) {
            val move = assertNotNull(advice(cup))
            assertEquals(key, move.key)
            assertEquals(cup.doses, move.after.doses)
            assertTrue(move.after.fits())
            cup = move.after
        }
        assertNull(advice(cup))
        assertEquals(BarGlass.rocks, cup.glass)
        assertEquals(Ice.bigCube, cup.ice)
        assertEquals(listOf(Garnish.orangeSlice), cup.garnish)
        assertNull(advice(assertNotNull(base.set("gin", 42.0))))
        val mixed = cup.copy(garnish = listOf(Garnish.grapefruitSlice))
        assertNull(advice(mixed))
        assertNull(advice(assertNotNull(mixed.shake(catalog))))
        val iced = assertNotNull(base.ice(Ice.cubes))
        assertEquals(Ice.cubes, advice(iced)?.after?.ice)
        assertEquals("stir", advice(iced.copy(glass = BarGlass.rocks))?.key)
        val full = base.copy(doses = base.doses.map { it.copy(ml = 90.0) })
        assertNull(advice(full))
        val divided = source(Dose("gin", 30.0), Dose("campari", 30.0), Dose("coffee_liqueur", 30.0))
            .cup.copy(glass = BarGlass.rocks, ice = Ice.bigCube, layer = "coffee_liqueur")
        assertTrue(advice(divided)?.key !in setOf("stir", "shake"))
    }

    @Test fun allIngredientsWinOverProportionsAndZeroAlcoholCannotPromptForSpirits() {
        val dry = source(Dose("orange_juice", 90.0), Dose("grenadine", 15.0))
        assertNull(book.find(dry))
        val highball = source(Dose("vodka", 30.0), Dose("orange_juice", 60.0))
        val matched = assertNotNull(book.find(highball))
        assertNull(matched.missing)
        assertEquals("screwdriver", matched.recipe.id)
        assertEquals("同款配比", matched.label)
        val changed = highball.copy(cup = assertNotNull(highball.cup.set("vodka", 35.0)))
        assertEquals("同款用料", book.find(changed)?.label)
        assertNull(book.find(highball.copy(cup = highball.cup.copy(mintLeaves = 5))))
        assertNull(book.find(highball.copy(orderID = "guest")))
        assertNull(book.find(highball.copy(letterID = "sea")))
        assertNull(book.find(highball.copy(trialID = matched.recipe.id)))
        assertNull(book.find(source(Dose("vodka", 30.0))))
    }

    /** Ice and garnish are all serving may add; anything of the maker's own keeps their glass as it is. */
    @Test fun onlyIceAndGarnishAreEverAddedToAClassic() {
        val collection = BarCollection(catalog, PreparationProgram.load(Fixture.resource("mixing-programs.json")), index)
        val poured = BarCup(glass = BarGlass.rocks, doses = listOf(Dose("gin", 30.0), Dose("campari", 30.0), Dose("sweet_vermouth", 30.0)))
        val whole = assertNotNull(collection.original(BarRound(cup = poured)))
        assertEquals("negroni", whole.recipe.id)
        assertEquals(Ice.bigCube, whole.ice)
        assertEquals(listOf(Garnish.orangeSlice), whole.garnish)
        assertEquals(poured.doses, whole.complete.doses)
        assertEquals(poured.glass, whole.complete.glass)
        val done = assertNotNull(collection.original(BarRound(cup = whole.complete)))
        assertEquals(whole.complete, done.complete)
        assertNull(done.ice); assertTrue(done.garnish.isEmpty())
        for (own in listOf(poured.copy(ice = Ice.cubes), poured.copy(garnish = listOf(Garnish.lemonWheel)),
            poured.copy(glass = BarGlass.highball), poured.copy(doses = poured.doses.dropLast(1)),
            whole.complete.copy(garnishSides = mapOf("orangeSlice" to -1)))) assertNull(collection.original(BarRound(cup = own)), "$own")
    }
}
