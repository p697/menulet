package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class LookupReuseTest {
    private val catalog = Fixture.catalog

    @Test fun anOverlayCannotChangeTheSharedCatalogOrASecondPantry() {
        val base = catalog.recipe("gin_tonic")!!
        val edited = base.copy(items = listOf(RecipeItem("gin", Amount(15.0, AmountUnit.ml))))
        val own = edited.copy(id = "personal_example")
        val changed = catalog.withUserContent(emptyList(), listOf(edited, own))
        assertEquals(base, catalog.recipe(base.id))
        assertEquals(edited, changed.recipes.single { it.id == base.id })
        assertEquals(own, changed.recipe(own.id))
        assertEquals(catalog.recipes.size + 1, changed.recipes.size)

        val builder = MenuBuilder(changed)
        val full = builder.menu(Pantry(setOf("gin")), separatePersonal = true)
        val empty = builder.menu(Pantry(), separatePersonal = true)
        for (recipe in listOf(edited, own)) {
            assertEquals(recipe, full.ready.single { it.id == recipe.id }.recipe)
            assertEquals(listOf("gin"), empty.all.single { it.id == recipe.id }.missing.map { it.id })
        }
    }

    @Test fun preferredAndMakeableVersionsCanBeDifferent() {
        val base = catalog.recipe("gin_tonic")!!
        val variant = base.copy(id = "test_gin", items = listOf(RecipeItem("gin", Amount(45.0, AmountUnit.ml))))
        val local = Catalog(catalog.ingredients.values, emptyList(), listOf(base, variant))
        val builder = MenuBuilder(local)
        val pantry = Pantry(setOf("gin"))
        val menu = builder.menu(pantry, preferred = mapOf(base.cocktailID to base.id))
        assertEquals(builder.summary(base, pantry), menu.all.single())
        assertEquals(builder.summary(variant, pantry), menu.ready.single())
    }

    @Test fun localizedFiltersKeepTheirOrderBoundariesAndSearchKeys() {
        val drinks = MenuBuilder(catalog).menu(Pantry(), includesNonAlcoholic = true).all
        val words = L10n("en", mapOf("en" to mapOf("清爽" to "FRESH", "果香" to "FRESH fruit")))
        val english = RecipeSearch(catalog, words)
        val chinese = RecipeSearch(catalog)
        repeat(2) {
            assertEquals(drinks.filter { Mood.fruity.matches(it.recipe, it.strength) }, english.browse("fresh FRUIT", drinks))
            assertEquals(drinks.filter { Mood.refreshing.matches(it.recipe, it.strength) }, english.browse("fresh", drinks))
            assertEquals(drinks.filter { Mood.refreshing.matches(it.recipe, it.strength) }, chinese.browse("清爽", drinks))
        }
        assertEquals("cafe", L10n.searchKey(" ＣＡＦÉ "))
        assertEquals("cafe", L10n.searchKey("Cafe\u0301"))
        assertEquals("cafe", L10n.searchKey(" CAFE "))
    }
}
