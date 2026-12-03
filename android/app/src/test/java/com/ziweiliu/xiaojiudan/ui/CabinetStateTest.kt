package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

class CabinetStateTest {
    private val gin = Ingredient("gin", "金酒", "Gin", IngredientKind.spirit)
    private val dry = gin.copy(id = "dry", name = "伦敦干金酒", parent = "gin")
    private val soda = Ingredient("soda", "苏打水", "Soda", IngredientKind.soda)
    private fun recipe(id: String, items: List<String>, cocktail: String = id) = Recipe(id, id,
        items = items.map { RecipeItem(it, Amount(30.0, AmountUnit.ml)) }, method = Method.build,
        glass = Glassware.highball, ice = Ice.cubes, steps = listOf("Build"), look = DrinkLook(listOf("#ffffff")),
        source = RecipeSource.classic, cocktailID = cocktail)

    @Test fun caseInsensitiveBrandsAggregateOnlyWhenEveryBottleIsLow() {
        val groups = cabinetBrands(listOf(CabinetItem("gin", brand = " Beefeater ", isRunningLow = true),
            CabinetItem("gin", brand = "beefeater"), CabinetItem("gin", isRunningLow = true), CabinetItem("gin", brand = "")))
        assertEquals(2, groups.size)
        assertEquals("beefeater", groups.first().key)
        assertTrue(groups.all { it.stock == CabinetStock.HAVE })
    }

    @Test fun editingOneBrandPreservesOtherBrandsAndConcurrentStock() {
        val original = listOf(CabinetBrand("A", CabinetStock.HAVE), CabinetBrand("B", CabinetStock.HAVE))
        val concurrent = AppState(cabinet = listOf(CabinetItem("gin", brand = "A"), CabinetItem("gin", brand = "B", isRunningLow = true), CabinetItem("gin", brand = "C"), CabinetItem("soda")))
        val next = concurrent.applyCabinetBrands("gin", original, original.map { if (it.name == "A") it.copy(stock = CabinetStock.GONE) else it })
        assertEquals(listOf("B", "C", null), next.cabinet.map { it.brand })
        assertTrue(next.cabinet.first().isRunningLow)
    }

    @Test fun addingThenMarkingGoneNeverWritesBottleAndUnchangedBrandsDoNotReappear() {
        val original = listOf(CabinetBrand("A", CabinetStock.HAVE))
        val next = AppState().applyCabinetBrands("gin", original, original + CabinetBrand("new", CabinetStock.GONE))
        assertTrue(next.cabinet.isEmpty())
    }

    @Test fun editingDuplicateBrandConsolidatesCaseVariantsAndKeepsDate() {
        val state = AppState(cabinet = listOf(CabinetItem("gin", brand = "A", addedAt = "2024-01-01T00:00:00Z"), CabinetItem("gin", brand = "a")))
        val next = state.applyCabinetBrands("gin", cabinetBrands(state.cabinet), listOf(CabinetBrand("A", CabinetStock.LOW)))
        assertEquals(1, next.cabinet.size)
        assertTrue(next.cabinet.single().isRunningLow)
        assertEquals("2024-01-01T00:00:00Z", next.cabinet.single().addedAt)
    }

    @Test fun removalImpactUsesRealIngredientCoverageAndDistinctDrinks() {
        val catalog = Catalog(listOf(gin, dry, soda), emptyList(), listOf(recipe("a", listOf("gin", "soda")), recipe("a_v2", listOf("dry", "soda"), "a"), recipe("b", listOf("soda"))))
        assertEquals(1, cabinetDrinksLost(catalog, setOf("dry", "soda"), setOf("dry")))
        assertEquals(0, cabinetDrinksLost(catalog, setOf("dry", "gin", "soda"), setOf("dry")))
        assertEquals(2, cabinetDrinksLost(catalog, setOf("dry", "soda"), setOf("soda")))
    }

    @Test fun customDeletionCountsStructuredReferencesIncludingHistoricalSnapshots() {
        val value = Json.parseToJsonElement("""{"items":[{"ingredient":"custom_test"}]}""").jsonObject
        val menu = Json.parseToJsonElement("""{"ingredients":[{"id":"custom_test"}]}""").jsonObject
        val state = AppState(customIngredients = listOf(CustomIngredientRecord("custom_child", "Child", "spirit", parent = "custom_test")),
            personalRecipes = listOf(PersonalRecipeRecord("personal_a", recipe = value)),
            drinkMenus = listOf(menu), journal = listOf(JournalEntry(title = "Old", recipeSnapshot = value)))
        assertEquals(CabinetReferenceCounts(1, 1, 1, 1), state.cabinetReferences("custom_test"))
        assertThrows(IllegalArgumentException::class.java) { state.deleteCabinetCustomIngredient("custom_test") }
    }

    @Test fun noteTextDoesNotBecomeFalseReferenceAndDeletionRemovesOnlyItsInventory() {
        val state = AppState(customIngredients = listOf(CustomIngredientRecord("custom_test", "Test", "spirit")),
            cabinet = listOf(CabinetItem("custom_test", brand = "A"), CabinetItem("custom_test", brand = "B"), CabinetItem("gin")),
            shoppingList = listOf(ShoppingItemRecord("custom_test"), ShoppingItemRecord("soda")),
            personalRecipes = listOf(PersonalRecipeRecord("personal_a", recipe = Json.parseToJsonElement("""{"note":"custom_test"}""").jsonObject)))
        val next = state.deleteCabinetCustomIngredient("custom_test")
        assertTrue(next.customIngredients.isEmpty())
        assertEquals(listOf("gin"), next.cabinet.map { it.ingredient })
        assertEquals(listOf("soda"), next.shoppingList.map { it.ingredient })
        assertEquals(state.personalRecipes, next.personalRecipes)
    }

    @Test fun localizedAlcoholValuesHaveFiniteBoundedValidation() {
        assertTrue(validCustomIngredient("Test", "４０,５"))
        assertTrue(validCustomIngredient("Test", "٤٠٫٥"))
        assertTrue(validCustomIngredient("Test", ""))
        assertTrue(validCustomIngredient("Test", "0"))
        assertFalse(validCustomIngredient("Test", "NaN"))
        assertFalse(validCustomIngredient("Test", "101"))
        assertFalse(validCustomIngredient("Test", "-1"))
        assertFalse(validCustomIngredient(" ", "40"))
        assertFalse(validCustomIngredient("x".repeat(41), "40"))
    }

    @Test fun customParentSuggestionRespectsWholeLatinWordsAndChineseCompoundEnding() {
        val coffee = Ingredient("coffee", "咖啡", "Coffee", IngredientKind.tea)
        val syrup = Ingredient("syrup", "糖浆", "Syrup", IngredientKind.syrup)
        val catalog = Catalog(listOf(gin, coffee, syrup), emptyList(), emptyList())
        assertNull(suggestCabinetParent("Ginger", catalog))
        assertEquals("gin", suggestCabinetParent("My Gin", catalog)?.id)
        assertEquals("syrup", suggestCabinetParent("自制咖啡糖浆", catalog)?.id)
        assertNull(suggestCabinetParent("", catalog))
    }
}
