package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class PartyNightTest {
    private val catalog = Fixture.catalog
    private val words = L10n()
    private fun menu(vararg ids: String) = ids.fold(DrinkMenu.create("今晚")) { menu, id -> menu.adding(requireNotNull(catalog.recipe(id)), catalog) }

    @Test fun guestOrderUsesFrozenRecipesAndSumsOnlyLikeUnits() {
        val recipe = catalog.recipe("negroni")!!.copy(items = listOf(RecipeItem("gin", Amount(15.0, AmountUnit.ml)), RecipeItem("mint", Amount(1.0, AmountUnit.sprig), optional = true)))
        val other = catalog.recipe("gin_tonic")!!.copy(items = listOf(RecipeItem("gin", Amount(30.0, AmountUnit.ml)), RecipeItem("gin", Amount(5.0, AmountUnit.topUp)),
            RecipeItem("angostura_bitters", Amount(1.0, AmountUnit.dash))))
        val plain = DrinkMenu.create().adding(recipe, catalog).adding(other, catalog)
        val (first, second) = plain.drinks
        var night = PartyNight(plain.copy(design = MenuDesign(text = mapOf(first.id to MenuDesign.Copy(name = "Little Red")))))
        for (guest in listOf("Lin", "Mia")) night = night.order(first.id, guest, words)
        for (guest in listOf("Lin", " ", "Ada")) night = night.order(second.id, guest, words)
        val rounds = night.rounds(catalog, words)
        val red = rounds.first { it.id == first.id }
        assertEquals(5, night.orders.size); assertEquals(5, rounds.sumOf { it.count })
        assertEquals("Little Red", red.name); assertEquals(2, red.snapshot.servings); assertEquals(first.snapshot.recipe, red.snapshot.recipe)
        assertTrue(night.menu.drinks.all { it.snapshot.servings == 1 })
        assertEquals(listOf("Lin", "Mia", "4 号朋友", "Ada"), night.guests)
        assertEquals(setOf(Triple("gin", 120.0, AmountUnit.ml), Triple("gin", 15.0, AmountUnit.topUp), Triple("angostura_bitters", 3.0, AmountUnit.dash)),
            PartyNight.supplies(rounds, catalog, words).map { Triple(it.ingredient, it.amount.value, it.amount.unit) }.toSet())
    }

    @Test fun removedOrCopiedDrinksNeverInheritAnOrder() {
        val menu = menu("shirley_temple", "virgin_mojito")
        val (a, b) = menu.drinks
        val night = PartyNight(menu).order(a.id, "Lin", words).order(b.id, "Mia", words).copy(made = setOf(a.id, b.id))
        val shorter = night.withMenu(menu.copy(drinks = listOf(a)))
        assertEquals(listOf("Lin"), shorter.orders.map { it.guest }); assertEquals(setOf(a.id), shorter.made)
        assertEquals(listOf(a.id), shorter.rounds(catalog, words).map { it.id })
        val copied = night.withMenu(MenuDocument.create(menu).duplicate().menu)
        assertTrue(copied.orders.isEmpty() && copied.made.isEmpty())
    }

    @Test fun anEveningSurvivesTheAppAndCountsOnlyWhatWasMade() {
        val menu = menu("negroni", "espresso_martini", "old_fashioned")
        var night = PartyNight(menu)
        assertEquals(PartyNight.Stage.ordering, night.invite().stage)
        for ((guest, drink) in listOf("Lin", "Mia", "Ada").zip(menu.drinks)) night = night.order(drink.id, guest, words)
        assertEquals(PartyNight.Stage.bar, night.invite().stage)
        assertEquals(3, night.served(catalog, words).size, "Nobody ticked anything: everything ordered was poured")
        night = night.toggleMade(menu.drinks[1].id)
        assertEquals(listOf(menu.drinks[1].id), night.served(catalog, words).map { it.id })
        assertEquals(night, Catalog.json.decodeFromString(PartyNight.serializer(), Catalog.json.encodeToString(PartyNight.serializer(), night)))
        assertTrue(night.order(menu.drinks[1].id, "Lin", words).made.isEmpty(), "Another round is waiting again")
        assertEquals(2, night.cancel(night.orders.first()).orders.size)
    }

    @Test fun theLightOnesComeFirstAndNamesAreNeverCutInHalf() {
        val menu = menu("old_fashioned", "gin_tonic")
        var night = PartyNight(menu)
        for (drink in menu.drinks) night = night.order(drink.id, "👩‍🍳".repeat(3), words)
        assertEquals(listOf("gin_tonic", "old_fashioned"), night.rounds(catalog, words).map { it.drink.snapshot.recipe.id })
        assertEquals("酒".repeat(20), night.order(menu.drinks.first().id, "  " + "酒".repeat(30), words).orders.last().guest)
        assertEquals(setOf("gin", "tonic_water"), PartyNight(menu("gin_tonic")).lacking(catalog, Pantry(emptySet())).map { it.id }.toSet().intersect(setOf("gin", "tonic_water")))
        assertTrue(PartyNight(menu("gin_tonic")).lacking(catalog, Pantry(catalog.ingredients.keys)).isEmpty())
        val filled = night.filled(listOfNotNull(catalog.recipe("negroni")), catalog)
        assertEquals(listOf("negroni"), filled.menu.drinks.map { it.snapshot.recipe.id }); assertTrue(filled.orders.isEmpty())
    }
}
