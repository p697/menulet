package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class BarTest {
    private val catalog = Fixture.catalog
    private val orders = Catalog.json.decodeFromString<List<BarOrder>>(Fixture.resource("coast-orders.json"))

    @Test fun partialCupKeepsItsMeasuresBeforeTheFirstPour() {
        val empty = BarCup()
        assertFalse(empty.recordDraft(catalog, L10n()).hasUserInput(empty.glass.glass, empty.ice))
        val page = BarCup(mintLeaves = 6, sugar = BarSugar.TwoSpoons).recordDraft(catalog, L10n())
        assertTrue(page.hasUserInput(empty.glass.glass, empty.ice))
        assertEquals(listOf("mint", "sugar"), page.items.map { it.ingredient })
        assertEquals(listOf("6", "2"), page.items.map { it.amount })
        assertEquals(listOf(AmountUnit.leaf, AmountUnit.tsp), page.items.map { it.unit })
    }

    @Test fun unmeasuredSpiritsAndTraceDosesNeverBecomeZeroAlcoholWhenSavedOrShared() {
        val spirit = Ingredient("unknown-gin", "Gin from home", kind = IngredientKind.spirit)
        val ingredients = catalog.withUserContent(listOf(spirit), emptyList())
        val words = L10n()
        val soda = assertNotNull(BarCup().pour("soda_water", 155.0))
        for ((id, label) in listOf(spirit.id to "酒精度待确认", "gin" to "<1%")) {
            val cup = assertNotNull(soda.pour(id, 1.0))
            assertFalse(BarNeed.zero.met(cup, ingredients))
            assertEquals(label, cup.strengthText(ingredients, words))
            val saved = assertNotNull(cup.recipe("personal_cup", "Try it", ingredients, words))
            assertFalse(saved.isNonAlcoholic)
            val strength = StrengthEstimator(ingredients).estimate(saved)
            assertEquals(label, strength.text(words))
            assertNotEquals("0%", strength.compact)
            if (id == spirit.id) {
                assertFalse(strength.isKnown)
                assertFalse(Mood.gentle.matches(saved, strength))
            }
            val snapshot = FollowSnapshots.capture(saved, ingredients)
            val card = ShareCardContent(snapshot, saved.name, "", "", "")
            val planner = ShareCardPlanner { request -> ShareTextMetrics(request.size, listOf(request.text.length), listOf(request.size)) }
            for (style in ShareCardStyle.entries) {
                val texts = planner.plan(card, style, SharePaper.paper, ingredients, words)
                    .flatMap { it.texts }.map { it.request.text }
                assertTrue(texts.any { label in it }, texts.toString())
                assertFalse(texts.any { "0%" in it })
            }
        }
    }

    @Test fun rimPositionSurvivesRecipeEditingStorageAndReopeningWithoutOrphanKeys() {
        val blank = assertNotNull(BarCup().pour("pea_tea", 90.0))
        val left = assertNotNull(blank.decorate(Garnish.limeWedge, -1))
        val both = assertNotNull(left.decorate(Garnish.mint, 1))
        val swapped = assertNotNull(both.decorate(Garnish.lemonWedge, 1))
        assertEquals(listOf(Garnish.mint, Garnish.lemonWedge), swapped.garnish)
        assertEquals(mapOf("mint" to 1, "lemonWedge" to 1), swapped.garnishSides)
        assertEquals(both, both.decorate(Garnish.mint, 1))
        assertEquals(left, both.decorate(Garnish.mint))
        assertEquals(blank, left.decorate(Garnish.limeWedge))
        assertTrue(both.fits())
        assertFalse(both.copy(garnishSides = mapOf("onion" to -1)).fits())
        assertNull(left.decorate(Garnish.mint, 2))
        assertNull(left.decorate(Garnish.coffeeBeans, 1))
        val olive = assertNotNull(blank.decorate(Garnish.olive))
        assertEquals(listOf(Garnish.candiedGinger), olive.decorate(Garnish.candiedGinger)?.garnish)
        assertFalse(Garnish.candiedGinger.canPlace)
        val saved = assertNotNull(both.recipe("personal_seaside", "Tea", catalog, L10n()))
        val copy = Catalog.json.decodeFromString<Recipe>(Catalog.json.encodeToString(Recipe.serializer(), saved))
        assertEquals(both.garnishSides, copy.look.garnishSides)
        assertEquals(both.garnishSides, BarCollection(catalog).trial(copy)?.prepared?.garnishSides)
        val draft = RecipeEditorDraft.from(copy, catalog, L10n())
        assertEquals(both.garnishSides, draft.preview(catalog, L10n()).look.garnishSides)
        assertEquals(left.garnishSides, draft.toggleGarnish(Garnish.mint).displayLook(catalog).garnishSides)
    }

    @Test fun everyHouseOrderCanBePlayedAndSaved() {
        assertEquals(12, orders.size)
        assertEquals(orders.size, orders.distinctBy { it.id }.size)
        for (order in orders) {
            var cup = order.opening()
            assertTrue(cup.fits())
            order.steps.forEachIndexed { i, step ->
                assertEquals(i, order.check(cup).completed, order.id)
                assertEquals(step, order.check(cup).next, order.id)
                cup = when (step.key) {
                    "ice" -> assertNotNull(cup.ice(order.ice))
                    "stir" -> cup.stir()
                    "shake" -> assertNotNull(cup.shake(catalog))
                    else -> if (step.isPour) {
                        val ingredient = assertNotNull(catalog[step.key])
                        assertTrue(BarCup.accepts(ingredient))
                        val single = BarRound(order.id, cup).target(ingredient, order)
                        assertEquals(step.ml, single)
                        assertNotNull(cup.pour(step.key, single))
                    } else assertNotNull(cup.decorate(assertNotNull(step.garnish)))
                }
                assertTrue(cup.fits())
            }
            val result = order.check(cup)
            assertNull(result.next)
            assertNull(result.issue, order.id)
            assertTrue(result.ready)
            val round = BarRound(order.id, cup)
            assertEquals(1, round.awards(order))
            assertEquals(7, round.copy(byHand = true, blind = true).awards(order))
            val actual = assertNotNull(cup.recipe("personal_bar_test", order.name, catalog, L10n()))
            assertTrue(actual.isPersonal)
            if (order.id == "negroni") {
                val standard = assertNotNull(catalog.recipe(order.id))
                assertEquals(standard.method, actual.method)
                assertEquals(StrengthEstimator(catalog).estimate(standard).percent, cup.estimatedPercent(catalog))
            }
            assertEquals(StrengthEstimator(catalog).estimate(actual).percent, cup.estimatedPercent(catalog), order.id)
            assertEquals(cup.ml, actual.items.sumOf { it.amount.value })
            assertEquals(cup.glass.glass, actual.glass)
            assertEquals(cup.garnish, actual.garnish)
            assertEquals(cup.ice, actual.ice)
            assertEquals(cup.layered, actual.look.layered)
            assertTrue(actual.look.colors.all { it.matches(Regex("#[0-9A-F]{6}")) })
            assertTrue(actual.steps.isNotEmpty())
            assertEquals(cup, Catalog.json.decodeFromString<BarCup>(Catalog.json.encodeToString(BarCup.serializer(), cup)))
        }
    }

    @Test fun colorResponseAndStratificationAreProportionalAndReversible() {
        val blue = orders.first().opening()
        val violet = assertNotNull(blue.pour("lemon_juice", 15.0))
        val half = assertNotNull(blue.pour("lemon_juice", 7.5))
        fun red(cup: BarCup) = BarPigment.of(cup, catalog).top shr 16
        assertTrue(red(blue) < red(half) && red(half) < red(violet))
        assertEquals(blue, violet.set("lemon_juice", 0.0))
        val dawn = assertNotNull(orders[1].opening().pour("grenadine", 15.0))
        val pigment = BarPigment.of(dawn, catalog)
        assertTrue(pigment.base != pigment.top && pigment.lowerFraction in 0.1..0.8)
        val mixed = BarPigment.of(dawn.stir(), catalog)
        assertEquals(0.0, mixed.lowerFraction)
        assertEquals(mixed.base, mixed.top)
        assertFalse(assertNotNull(dawn.set("orange_juice", 0.0)).layered)
    }

    @Test fun boundedCupAndCorrections() {
        val small = BarCup(BarGlass.rocks, Ice.bigCube)
        val filled = assertNotNull(small.pour("tonic_water", 500.0))
        assertEquals(150.0, filled.ml)
        assertNull(filled.pour("gin", .1))
        assertNull(filled.set("tonic_water", 151.0))
        assertNull(filled.set("tonic_water", Double.NaN))
        assertNull(filled.shake(catalog))
        val larger = assertNotNull(filled.changeGlass(BarGlass.highball))
        val tooBig = assertNotNull(larger.pour("gin", 52.0))
        assertNull(tooBig.changeGlass(BarGlass.coupe))
        assertNull(BarCup(BarGlass.coupe).ice(Ice.cubes))
        val many = (0 until 12).fold(small) { acc, i -> assertNotNull(acc.pour("item$i", 1.0)) }
        assertNull(many.pour("one-too-many", 1.0))
        assertEquals(12, many.pour("item2", 4.0)?.doses?.size)
        assertNull(many.estimatedPercent(catalog))
        assertNull(many.recipe("personal_test", "Invalid", catalog, L10n()))
    }

    @Test fun oneTapFillsOnlyRemainderAndLongPressHasAnEasyTarget() {
        val order = orders.first()
        val cup = assertNotNull(order.opening().pour("lemon_juice", 7.0))
        val remaining = BarRound(order.id, cup).target(assertNotNull(catalog["lemon_juice"]), order)
        assertEquals(8.0, remaining)
        for (target in listOf(1.6, 15.0, 30.0, 60.0, 120.0)) {
            val amounts = (0..1200).map { t -> BarMeasure.amount(t / 100.0, target, 145.0) }
            assertTrue(amounts.zipWithNext().all { (a, b) -> a <= b })
            assertTrue(amounts.all { it in 0.0..145.0 })
            assertTrue(amounts.count { BarMeasure.release(it, target, 145.0) == target } > 15)
        }
    }

    @Test fun adjustmentsRevealTheCorrectGuestHint() {
        val order = orders[1]
        val first = assertNotNull(order.opening().pour("grenadine", 21.0))
        assertEquals(BarIssue.TooMuch, order.check(first).issue)
        assertEquals("grenadine", order.check(first).correctionID)
        assertNull(order.check(first).recommended)
        val wrong = order.check(assertNotNull(first.pour("gin", 5.0)))
        assertEquals(BarIssue.Extra, wrong.issue)
        assertEquals("gin", wrong.correctionID)
        assertNull(wrong.recommended)
        val fixed = assertNotNull(first.set("grenadine", 13.0))
        assertEquals("orangeSlice", order.check(fixed).recommended?.key)
        val served = assertNotNull(fixed.decorate(Garnish.orangeSlice))
        assertTrue(order.check(served).ready)
        assertEquals(BarIssue.Layers, order.check(served.stir()).issue)
        assertEquals(BarIssue.Extra, order.check(assertNotNull(served.pour("gin", 30.0))).issue)
    }
}
