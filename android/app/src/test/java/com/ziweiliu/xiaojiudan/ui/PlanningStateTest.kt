package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*
import org.junit.Assert.*
import org.junit.Test

class PlanningStateTest {
    private val gin = Ingredient("gin", "金酒", "Gin", IngredientKind.spirit, abv = .4)
    private val soda = Ingredient("soda", "汽水", "Soda", IngredientKind.soda)
    private fun recipe(id: String, zero: Boolean = false, cocktail: String = id) = Recipe(id, id, items = listOf(RecipeItem(if (zero) "soda" else "gin", Amount(60.0, AmountUnit.ml))),
        method = Method.build, glass = Glassware.highball, ice = Ice.cubes, steps = listOf("Build"), look = DrinkLook(listOf("#ffffff")), source = RecipeSource.classic, nonAlcoholic = zero, cocktailID = cocktail)
    private val catalog = Catalog(listOf(gin, soda), emptyList(), listOf(recipe("a"), recipe("a2", cocktail = "a"), recipe("b"), recipe("c"), recipe("d"), recipe("zero", true)))

    @Test fun draftSanitizationRemovesStaleDuplicateAndWrongCategoryRecipes() {
        val draft = PlanningPartyDraft(date = "invalid", guests = 999, perGuest = -1, recipeIDs = listOf("missing", "a", "a2", "b", "zero", "c", "d"), alcoholFreeID = "a", alcoholFreeGuests = 900).sanitized(catalog)
        assertEquals(listOf("a", "b", "c"), draft.recipeIDs)
        assertEquals(200, draft.guests); assertEquals(1, draft.perGuest); assertNull(draft.alcoholFreeID); assertEquals(0, draft.alcoholFreeGuests)
        assertNotEquals("9999-01-01", draft.copy(date = "9999-01-01").sanitized(catalog).date)
    }

    @Test fun checkedRowsSurviveCheckChangesButResetWhenQuantitiesChange() {
        val draft = PlanningPartyDraft(recipeIDs = listOf("a"), checked = setOf("prepare"))
        assertEquals(setOf("prepare", "ice"), draft.changed(draft.copy(checked = draft.checked + "ice")).checked)
        assertTrue(draft.changed(draft.copy(guests = 8)).checked.isEmpty())
        assertEquals(draft, PlanningPartyDraft.decode(draft.encoded))
        assertNull(PlanningPartyDraft.decode("broken"))
    }

    @Test fun alcoholFreeGuestsAreAllocatedByCoreAndHaveAnIndependentRecipe() {
        val draft = PlanningPartyDraft(guests = 8, perGuest = 3, recipeIDs = listOf("a", "b", "c"), alcoholFreeID = "zero", alcoholFreeGuests = 2).sanitized(catalog)
        val plan = PartyPrep.plan(draft.recipes(catalog), draft.guests, draft.perGuest, Pantry(), catalog, draft.alcoholFreeGuests)
        assertEquals(listOf(6, 6, 6, 6), plan.drinks.map { it.servings })
        assertEquals(24, plan.drinks.sumOf { it.servings })
    }

    @Test fun batchNoteUsesCoreCumulativeMarksAndPerGlassServingAdditions() {
        val recipe = recipe("test").copy(items = listOf(RecipeItem("gin", Amount(60.0, AmountUnit.ml)), RecipeItem("soda", Amount(90.0, AmountUnit.ml))))
        val plan = Batch.plan(recipe, Batch.Container.Millilitres(500), catalog)
        assertEquals(7, plan.servings)
        assertEquals(420.0, plan.totalML, .001)
        val note = planningBatchNote(plan, catalog, L10n("zh-Hans"))
        assertTrue(note.text.contains("倒到 420 ml"))
        assertTrue(note.text.contains("汽水 · 90 ml"))
        assertFalse(note.text.contains("汽水 · 630 ml"))
    }

    @Test fun partyShareContainsEveryChecklistRowAndKeepsCheckedState() {
        val draft = PlanningPartyDraft(guests = 4, perGuest = 1, recipeIDs = listOf("a"), checked = setOf("prepare", "ice"))
        val plan = PartyPrep.plan(draft.recipes(catalog), 4, 1, Pantry(), catalog)
        val note = planningPartyNote(plan, draft, catalog, L10n("zh-Hans"), false)
        val ids = note.rows.mapNotNull { it.checkID }.toSet()
        assertTrue(ids.containsAll(plan.ingredients.map { it.id } + listOf("prepare", "fresh", "serve", "ice")))
        assertTrue(note.text.contains("☑ 冰块"))
        assertTrue(note.text.contains("☐ 按配方现调"))
    }

    @Test fun incompleteGuestAllocationIsExplicitInTheSharedNote() {
        val draft = PlanningPartyDraft(guests = 4, perGuest = 1, alcoholFreeID = "zero", alcoholFreeGuests = 1)
        val plan = PartyPrep.plan(draft.recipes(catalog), 4, 1, Pantry(), catalog, 1)
        val note = planningPartyNote(plan, draft, catalog, L10n("zh-Hans"), false)
        assertTrue(note.text.contains("还有 3 位朋友未分配饮品。"))
        assertEquals(1, plan.drinks.single().servings)
    }
}
