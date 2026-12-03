package com.ziweiliu.xiaojiudan.core

import kotlin.math.abs

object SpecDiff {
    sealed interface Change {
        data class Measure(val ingredient: String, val before: Amount?, val after: Amount?): Change
        data class Brand(val ingredient: String, val before: String?, val after: String?): Change
        data class Preparation(val before: Method, val after: Method): Change
        data class ServingIce(val before: Ice, val after: Ice): Change
    }
    data class Report(val changes: List<Change>, val unchangedIngredients: Int) { val isEmpty: Boolean get() = changes.isEmpty() }
    fun diff(base: RecipeBaseline, actual: RecipeSnapshot): Report {
        val unused = base.recipe.items.indices.toMutableSet()
        val changes = mutableListOf<Change>(); var unchanged = 0
        for (item in actual.recipe.items) {
            val candidates = unused.sorted().filter { base.recipe.items[it].ingredient == item.ingredient }
            val index = candidates.firstOrNull { equal(base.recipe.items[it].amount, item.amount) }
                ?: candidates.firstOrNull { base.recipe.items[it].amount.unit == item.amount.unit } ?: candidates.firstOrNull()
            if (index == null) { changes += Change.Measure(item.ingredient, null, item.amount); continue }
            unused.remove(index)
            val before = base.recipe.items[index].amount
            if (equal(before, item.amount)) unchanged++ else changes += Change.Measure(item.ingredient, before, item.amount)
        }
        unused.sorted().forEach { val item = base.recipe.items[it]; changes += Change.Measure(item.ingredient, item.amount, null) }
        (base.recipe.items + actual.recipe.items).map { it.ingredient }.toSortedSet().forEach { id ->
            val before = base.brands[id]?.trim()?.takeIf { it.isNotEmpty() }; val after = actual.brands[id]?.trim()?.takeIf { it.isNotEmpty() }
            if (before != after) changes += Change.Brand(id, before, after)
        }
        if (base.recipe.method != actual.recipe.method) changes += Change.Preparation(base.recipe.method, actual.recipe.method)
        if (base.recipe.ice != actual.recipe.ice) changes += Change.ServingIce(base.recipe.ice, actual.recipe.ice)
        return Report(changes, unchanged)
    }
    fun reference(recipe: Recipe, catalog: Catalog): Recipe? = when {
        !recipe.isPersonal -> catalog.recipe(recipe.id)
        recipe.sourceRecipeID != null && recipe.sourceRecipeID != recipe.id -> catalog.recipe(recipe.sourceRecipeID)
        recipe.cocktailID != recipe.id -> catalog.versions(recipe.cocktailID).firstOrNull { !it.isPersonal }
        else -> catalog.recipe(recipe.id)
    }
    private fun equal(a: Amount, b: Amount): Boolean {
        if (a.unit in setOf(AmountUnit.topUp, AmountUnit.dash, AmountUnit.drop) || b.unit in setOf(AmountUnit.topUp, AmountUnit.dash, AmountUnit.drop)) return a.unit == b.unit && abs(a.value - b.value) < 0.0001
        val mlA = a.millilitres; val mlB = b.millilitres
        return if (mlA != null && mlB != null) abs(mlA - mlB) < 0.0001 else a.unit == b.unit && abs(a.value - b.value) < 0.0001
    }
}
