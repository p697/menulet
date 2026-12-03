package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class BrowseTest {
    private val catalog = Fixture.catalog
    @Test fun starterAndPartyPromisesHoldAcrossTheRealCatalog() {
        val drinks = MenuBuilder(catalog).menu(Pantry(), includesNonAlcoholic = true).all
        val first = drinks.filter { MenuCollection.starter.contains(it, catalog) }
        assertTrue(first.size >= 3)
        assertTrue(first.all { it.recipe.method == Method.build && it.recipe.essentials.size <= 3 && !it.recipe.isNonAlcoholic })
        assertFalse(MenuCollection.starter.contains(MenuBuilder(catalog).summary(catalog.recipe("daiquiri")!!, Pantry()), catalog))
        val party = drinks.filter { MenuCollection.party.contains(it, catalog) }
        assertTrue(party.size >= 3)
        assertTrue(party.all { it.recipe.method in setOf(Method.build, Method.blend) && !it.recipe.isNonAlcoholic })
        assertEquals(drinks.filter { it.recipe.isNonAlcoholic }, drinks.filter { MenuCollection.alcoholFree.contains(it, catalog) })
    }
    @Test fun gentleUsesThePrintedPercentageBoundary() {
        val drink = MenuBuilder(catalog).summary(catalog.recipe("gin_tonic")!!, Pantry())
        assertTrue(MenuCollection.gentle.contains(drink.copy(strength = Strength(.094, 0.0, 100.0)), catalog))
        assertFalse(MenuCollection.gentle.contains(drink.copy(strength = Strength(.096, 0.0, 100.0)), catalog))
    }
    @Test fun familiesIncludeSpecificSpiritsAndAllOtherRecipes() {
        val recipe = catalog.recipe("gin_tonic")!!
        assertEquals(DrinkFamily.whiskey, DrinkFamily.of(recipe.copy(base = "bourbon"), catalog))
        assertEquals(DrinkFamily.rum, DrinkFamily.of(recipe.copy(base = "overproof_rum"), catalog))
        assertEquals(DrinkFamily.aperitif, DrinkFamily.of(recipe.copy(base = "aperol"), catalog))
        assertEquals(DrinkFamily.other, DrinkFamily.of(recipe.copy(base = null), catalog))
        assertEquals(catalog.drinks.size, DrinkFamily.entries.sumOf { family -> catalog.drinks.count { DrinkFamily.of(it, catalog) == family } })
    }
    @Test fun colorsReadLiquidAndLayerHues() {
        assertEquals(SearchColor.pale, SearchColor.of("#FFFFFF"))
        assertEquals(SearchColor.amber, SearchColor.of("#102020"))
        assertEquals(SearchColor.blue, SearchColor.of("#0033FF"))
        assertEquals(SearchColor.green, SearchColor.of("#33AA22"))
        assertEquals(SearchColor.red, SearchColor.of("#CC0000"))
        assertEquals(SearchColor.pink, SearchColor.of("#FF99BB"))
    }
    @Test fun availabilityNeverTreatsUncertainStockAsOneAway() {
        val drink = MenuBuilder(catalog).summary(catalog.recipe("gin_tonic")!!, Pantry())
        val one = drink.copy(missing = listOf(catalog["tonic_water"]!!), needsConfirmation = emptyList(), usesSubstitute = false)
        assertTrue(SearchAvailability.oneAway.contains(one))
        assertFalse(SearchAvailability.oneAway.contains(one.copy(needsConfirmation = listOf(catalog["gin"]!!))))
        assertTrue(SearchAvailability.ready.contains(one.copy(missing = emptyList())))
        assertFalse(SearchAvailability.ready.contains(one.copy(missing = emptyList(), usesSubstitute = true)))
        assertTrue(SearchAvailability.substitute.contains(one.copy(missing = emptyList(), usesSubstitute = true)))
    }
}
