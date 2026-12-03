package com.ziweiliu.xiaojiudan.core

import kotlin.math.floor
import kotlin.math.max

/** A preparation plan, not a shelf-life or freezer-safety promise. */
object Batch {
    sealed interface Container {
        data class Millilitres(val value: Int): Container
        data class Servings(val value: Int): Container
    }
    enum class Unavailable { dairy, technique, amount, capacity }
    data class Line(val id: Int, val ingredient: String, val amount: Amount, val cumulativeML: Double)
    data class Plan(
        val recipe: Recipe, val servings: Int, val lines: List<Line>, val addAtServing: List<RecipeItem>,
        val waterML: Double, val totalML: Double, val perGlassML: Double, val capacityML: Double,
        val shakeAtServing: Boolean, val hasFreshJuice: Boolean, val limited: Boolean, val unavailable: Unavailable?,
    ) { val canBatch: Boolean get() = unavailable == null && servings > 0 }
    fun plan(recipe: Recipe, container: Container, catalog: Catalog): Plan {
        val capacity = when (container) { is Container.Millilitres -> container.value.coerceIn(0, 2000).toDouble(); is Container.Servings -> 2000.0 }
        val requested = (container as? Container.Servings)?.value?.coerceIn(0, 200)
        val fresh = recipe.items.any { catalog[it.ingredient]?.kind == IngredientKind.juice }
        fun unavailable(reason: Unavailable): Plan = Plan(recipe, 0, emptyList(), emptyList(), 0.0, 0.0, 0.0, capacity, false, fresh, false, reason)
        if (recipe.items.none { !it.optional } || recipe.items.any { !it.amount.value.isFinite() || it.amount.value <= 0 || catalog[it.ingredient] == null }) return unavailable(Unavailable.amount)
        if (recipe.items.any { item -> catalog.lineage(item.ingredient).any { catalog[it]?.kind == IngredientKind.dairy || it in setOf("irish_cream", "cream_of_coconut") } }) return unavailable(Unavailable.dairy)
        if (recipe.method in setOf(Method.blend, Method.muddle, Method.layer, Method.whipShake) || recipe.ice == Ice.hot) return unavailable(Unavailable.technique)
        fun atServing(item: RecipeItem): Boolean = item.optional || sparkling(item.ingredient, catalog) || item.amount.unit == AmountUnit.pinch && catalog[item.ingredient]?.kind == IngredientKind.pantry
        val later = recipe.items.filter(::atServing)
        val inBottle = recipe.items.filterNot(::atServing)
        if (inBottle.isEmpty() || inBottle.any { it.amount.millilitres == null || catalog[it.ingredient]?.kind == IngredientKind.pantry && !it.amount.unit.isMillilitres }) return unavailable(Unavailable.amount)
        val rawML = inBottle.sumOf { it.amount.millilitres ?: 0.0 }
        if (!rawML.isFinite() || rawML < 5) return unavailable(Unavailable.amount)
        val estimate = StrengthEstimator(catalog).estimate(recipe.copy(items = inBottle))
        val waterPerGlass = if (recipe.method == Method.stir && later.all { it.optional }) max(0.0, estimate.volume - rawML) * (if (recipe.ice == Ice.none) 1.0 else 0.5) else 0.0
        val perGlass = rawML + waterPerGlass
        if (!perGlass.isFinite() || perGlass <= 0) return unavailable(Unavailable.amount)
        val maximum = floor((capacity * 0.95 / perGlass).coerceIn(0.0, 200.0)).toInt()
        val servings = minOf(requested ?: maximum, maximum).coerceAtLeast(0)
        if (servings <= 0) return unavailable(Unavailable.capacity)
        var total = 0.0
        val lines = inBottle.mapIndexed { index, item ->
            val volume = (item.amount.millilitres ?: 0.0) * servings
            total += volume
            Line(index, item.ingredient, Amount(volume, AmountUnit.ml), total)
        }
        val water = waterPerGlass * servings
        return Plan(recipe, servings, lines, later, water, total + water, perGlass, capacity, recipe.method == Method.shake, fresh, requested?.let { servings < it } ?: false, null)
    }
    fun sparkling(id: String, catalog: Catalog): Boolean = catalog.lineage(id).any { catalog[it]?.kind == IngredientKind.soda || it in setOf("sparkling_wine", "moscato", "beer", "cider") }
}
