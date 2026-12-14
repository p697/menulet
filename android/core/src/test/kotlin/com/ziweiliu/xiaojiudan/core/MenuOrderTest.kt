package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class MenuOrderTest {
    @Test fun sumOnlyMatchingUnitsAndRespectTheMenuSnapshot() {
        val catalog = Fixture.catalog
        val gin = assertNotNull(catalog["gin"])
        val recipe = assertNotNull(catalog.recipe("gin_tonic"))
        val a = DrinkMenu.Drink(snapshot = RecipeSnapshot(recipe.copy(items = listOf(
            RecipeItem("gin", Amount(30.0, AmountUnit.ml)), RecipeItem("tonic_water", Amount(90.0, AmountUnit.topUp)),
            RecipeItem("lime", Amount(1.0, AmountUnit.wedge), optional = true))), servings = 5, ingredients = listOf(gin)))
        val b = DrinkMenu.Drink(snapshot = RecipeSnapshot(recipe.copy(items = listOf(
            RecipeItem("gin", Amount(40.0, AmountUnit.ml)), RecipeItem("tonic_water", Amount(60.0, AmountUnit.ml))))))
        val menu = DrinkMenu(drinks = listOf(a,b))
        val order = MenuOrder(menu, mapOf(a.id to 2, b.id to 3, "removed" to 8))
        assertEquals(5, order.size)
        assertEquals(2, order.lines.first().snapshot.servings)
        assertEquals(5, a.snapshot.servings)
        assertEquals(3, order.totals.size)
        assertEquals(gin, order.totals.first().known)
        assertEquals(listOf(Amount(180.0, AmountUnit.ml), Amount(180.0, AmountUnit.topUp), Amount(180.0, AmountUnit.ml)),
            order.totals.map { it.amount })
        assertEquals(MenuOrder.MAX_SERVINGS, MenuOrder(menu, mapOf(a.id to -4, b.id to Int.MAX_VALUE)).size)
        assertTrue(MenuOrder(menu.copy(drinks = emptyList()), mapOf(a.id to 99)).totals.isEmpty())
    }
}
