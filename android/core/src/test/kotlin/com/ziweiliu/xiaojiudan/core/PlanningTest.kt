package com.ziweiliu.xiaojiudan.core

import java.time.LocalDate
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

class PlanningTest {
    private val catalog get() = Fixture.catalog
    private fun recipe(id: String) = assertNotNull(catalog.recipe(id))

    @Test fun authoredChoreographyCoversTheFullCatalogAndMatchesItsSignature() {
        val programs = PreparationProgram.load(Fixture.resource("mixing-programs.json"))
        assertEquals(442, programs.size)
        catalog.recipes.forEach { recipe ->
            val program = assertNotNull(programs[recipe.id], recipe.id)
            assertEquals(PreparationProgram.signature(recipe), program.signature, recipe.id)
            assertTrue(program.operations.isNotEmpty(), recipe.id)
            assertTrue(program.operations.all { it.step in recipe.steps.indices }, recipe.id)
            assertTrue(program.operations.all { it.ingredient == null || it.ingredient in recipe.items.indices }, recipe.id)
        }
    }

    @Test fun menuCountsCocktailsAndChoosesAFeasibleVersion() {
        val builder = MenuBuilder(catalog)
        val empty = builder.menu(Pantry(), LocalDate.of(2026, 10, 23))
        assertEquals(catalog.drinks.size, empty.all.size + empty.nonAlcoholic.size)
        assertTrue(empty.nonAlcoholic.all { it.recipe.isNonAlcoholic })
        val full = builder.menu(Pantry(catalog.ingredients.keys), preferred = mapOf("negroni" to "gin_tonic"))
        assertEquals(full.all.size, full.ready.size)
        assertEquals(full.ready.size, full.ready.map { it.recipe.cocktailID }.distinct().size)
        assertEquals("negroni", full.all.first { it.recipe.cocktailID == "negroni" }.id)
        assertEquals(catalog.drinks.size, builder.menu(Pantry(), includesNonAlcoholic = true).all.size)
    }

    @Test fun suggestionsActuallyUnlockEveryPromisedDrink() {
        val pantry = Pantry(setOf("gin", "bourbon", "sweet_vermouth", "lime", "sugar"))
        val matcher = Matcher(catalog)
        val current = matcher.matchAll(pantry).filter { it.canMake }.map { it.recipe.cocktailID }.toSet()
        val suggestions = NextBottleAdvisor(catalog).suggestions(pantry, limit = 10)
        assertTrue(suggestions.isNotEmpty())
        suggestions.forEach { suggestion ->
            assertFalse(suggestion.ingredient.startsWith("custom_"))
            assertTrue(suggestion.unlocks.isNotEmpty())
            val after = pantry.copy(owned = pantry.owned + suggestion.ingredient)
            suggestion.unlocks.forEach { assertTrue(matcher.match(it, after).canMake, it.id); assertFalse(it.cocktailID in current) }
            assertEquals(suggestion.unlocks.size, suggestion.unlocks.map { it.cocktailID }.distinct().size)
        }
    }

    @Test fun kitchenCountsMatchesInsteadOfIngredientOccurrences() {
        val pantry = Pantry(setOf("gin"))
        val kitchen = KitchenAdvisor(catalog, pantry, Kitchen.items("CN"))
        val selection = setOf("lemon", "sugar", "soda_water")
        val before = MenuBuilder(catalog).menu(pantry).ready.map { it.recipe.cocktailID }.toSet()
        val after = MenuBuilder(catalog).menu(pantry.copy(owned = pantry.owned + selection)).ready.map { it.recipe.cocktailID }.toSet()
        assertEquals((after - before).size, kitchen.advice(selection).gained)
        assertTrue(kitchen.advice().hints.isNotEmpty())
    }

    @Test fun batchPreservesRatiosAndFreshIngredientsStaySeparate() {
        val negroni = Batch.plan(recipe("negroni"), Batch.Container.Servings(6), catalog)
        assertEquals(6, negroni.servings)
        assertEquals(listOf(180.0, 180.0, 180.0), negroni.lines.map { it.amount.value })
        assertTrue(negroni.waterML > 0)
        val paloma = Batch.plan(recipe("paloma"), Batch.Container.Servings(8), catalog)
        assertTrue(paloma.canBatch)
        assertTrue(paloma.addAtServing.any { it.ingredient == "grapefruit_soda" && it.amount.value == 100.0 })
        assertEquals(0.0, paloma.waterML)
        assertEquals(Batch.Unavailable.dairy, Batch.plan(recipe("whiskey_sour"), Batch.Container.Servings(6), catalog).unavailable)
        catalog.recipes.forEach { recipe ->
            val batch = Batch.plan(recipe, Batch.Container.Millilitres(2000), catalog)
            if (batch.canBatch) {
                assertTrue(batch.totalML.isFinite() && batch.totalML > 0 && batch.totalML <= 1900.001, recipe.id)
                assertTrue(abs(batch.totalML - batch.perGlassML * batch.servings) < 0.001, recipe.id)
            } else assertNotNull(batch.unavailable, recipe.id)
        }
    }

    @Test fun invalidBatchInputsNeverOverflow() {
        assertFalse(Batch.plan(recipe("negroni"), Batch.Container.Millilitres(1), catalog).canBatch)
        assertFalse(Batch.plan(recipe("negroni"), Batch.Container.Servings(-1), catalog).canBatch)
        val enormous = Batch.plan(recipe("negroni"), Batch.Container.Millilitres(Int.MAX_VALUE), catalog)
        assertEquals(2000.0, enormous.capacityML)
        assertTrue(enormous.totalML <= 1900)
        val invalid = recipe("negroni").copy(items = listOf(RecipeItem("gin", Amount(Double.NaN, AmountUnit.ml))))
        assertEquals(Batch.Unavailable.amount, Batch.plan(invalid, Batch.Container.Servings(5), catalog).unavailable)
    }

    @Test fun partyAllocatesExactServingsAndKeepsZeroProofGuestsSeparate() {
        val selected = listOf("negroni", "manhattan", "tom_collins", "shirley_temple").map(::recipe)
        val plan = PartyPrep.plan(selected, 8, 1, Pantry(), catalog, alcoholFreeGuests = 2)
        assertEquals(listOf(2, 2, 2, 2), plan.drinks.map { it.servings })
        val odd = PartyPrep.plan(selected.take(3), 8, 1, Pantry(), catalog)
        assertEquals(listOf(3, 3, 2), odd.drinks.map { it.servings })
        assertTrue(PartyPrep.plan(emptyList(), 8, 1, Pantry(), catalog).drinks.isEmpty())
        val limited = PartyPrep.plan(selected, -4, 99, Pantry(), catalog, alcoholFreeGuests = Int.MAX_VALUE)
        assertEquals(1, limited.guests); assertEquals(3, limited.perGuest)
        assertTrue(limited.drinks.single().recipe.isNonAlcoholic)
    }

    @Test fun partyConvertsWholeFruitSyrupAndConsumablesOnce() {
        val collins = recipe("tom_collins").let { it.copy(items = it.items + RecipeItem("lemon", Amount(1.0, AmountUnit.slice), optional = true)) }
        val plan = PartyPrep.plan(listOf(collins), 8, 1, Pantry(setOf("gin", "lemon", "soda_water")), catalog, runningLow = setOf("gin"))
        val lemon = plan.ingredients.single { it.ingredient.id == "lemon" }
        assertEquals(10.0, lemon.amount.value)
        assertEquals(AmountUnit.piece, lemon.amount.unit)
        assertTrue(lemon.shouldBuy)
        assertFalse(plan.ingredients.any { it.ingredient.id == "lemon_juice" })
        assertTrue(plan.shopping.any { it.ingredient.id == "gin" && it.runningLow })
        assertTrue(plan.syrupWaterML > 0)
    }

    @Test fun tasteRemediesNeverAddAlcoholAndArePerGlass() {
        val recipe = recipe("daiquiri")
        val fixes = TasteFix.fixes(recipe, catalog, TasteFix.Vessel.shaker)
        fixes.mapNotNull { it.remedy as? TasteFix.Remedy.Add }.forEach { assertFalse(catalog.containsAlcohol(it.ingredient)) }
        val snapshot = RecipeSnapshot(recipe, servings = 4)
        val made = snapshot.tasted(listOf(TasteFix.Remedy.Add("simple_syrup", 5.0)), catalog)
        assertEquals(4, made.servings)
        assertEquals(recipe.items.first { it.ingredient == "simple_syrup" }.amount.value + 5, made.recipe.items.first { it.ingredient == "simple_syrup" }.amount.value)
        assertTrue(made.recipe.versionWasAdjusted == true)
    }

    @Test fun snapshotPreservesHistoricalIngredientStrengthAndBrands() {
        val historicalGin = catalog["gin"]!!.copy(abv = 0.3)
        val snapshot = RecipeSnapshot(recipe("gin_tonic"), ingredients = listOf(historicalGin))
        assertEquals(0.3, snapshot.catalog(catalog)["gin"]?.abv)
        val original = recipe("negroni")
        val baseline = RecipeBaseline(original, brands = mapOf("gin" to "Original"))
        val changed = RecipeSnapshot(original.copy(items = original.items.reversed()), brands = mapOf("gin" to "New"))
        val report = SpecDiff.diff(baseline, changed)
        assertEquals(original.items.size, report.unchangedIngredients)
        assertEquals(listOf(SpecDiff.Change.Brand("gin", "Original", "New")), report.changes)
    }
}
