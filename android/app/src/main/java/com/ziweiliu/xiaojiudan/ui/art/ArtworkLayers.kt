package com.ziweiliu.xiaojiudan.ui.art

import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.PreparationProgram
import com.ziweiliu.xiaojiudan.core.Recipe

/** Height weights, bottom to top, matching iOS DrinkSpec/DrinkLayout's layer contract. */
internal fun normalizedLayerWeights(count: Int, values: List<Double>?): List<Double> {
    if (count <= 0) return emptyList()
    if (values != null && values.size == count && values.all { it.isFinite() && it >= 0 }) {
        // Scale before summing so even large, valid user-entered proportions cannot overflow.
        val largest = values.maxOrNull() ?: 0.0
        if (largest > 0) {
            val scaled = values.map { it / largest }
            val total = scaled.sum()
            return scaled.map { it / total }
        }
    }
    return List(count) { 1.0 / count }
}

private fun validLayerWeights(count: Int, values: List<Double>?): Boolean =
    values != null && values.size == count && values.all { it.isFinite() && it >= 0 } && values.any { it > 0 }

/**
 * Resolve once when a catalogue is loaded. Explicit artwork direction wins; authored floats can
 * otherwise supply real proportions. No ingredient-name, recipe-ID or translated-text heuristics.
 * Unknown fruit/solid volumes and ambiguous batch recipes retain the original equal-height bands.
 */
fun Recipe.withArtworkLayers(program: PreparationProgram?): Recipe {
    if (!look.layered || look.colors.size < 2 || validLayerWeights(look.colors.size, look.layerWeights)) return this
    val plan = floatingLayerPlan(this, program) ?: return this
    val weights = plan.weights(requireNotNull(program)) ?: return this
    return copy(look = look.copy(layerWeights = weights))
}

/** Shared by the application and headless widgets; this never mutates the bundled source data. */
fun Catalog.withArtworkLayers(programs: Map<String, PreparationProgram>): Catalog {
    val resolved = recipes.map { it.withArtworkLayers(programs[it.id]) }
    return if (resolved == recipes) this else Catalog(ingredients.values, products, resolved, famous)
}

internal data class FloatingLayerPlan(val indices: List<Int>, val amounts: List<Double>) {
    /** The finished glass: everything except what was rinsed out, used up in preparation or poured on the side. */
    fun weights(program: PreparationProgram): List<Double>? {
        val floated = indices.map { amounts[it] }
        val elsewhere = program.operations.filter {
            it.kind == PreparationProgram.Kind.rinse || it.kind == PreparationProgram.Kind.prep || it.kind == PreparationProgram.Kind.rim ||
                it.target == PreparationProgram.Destination.sidecar
        }.mapNotNull { it.ingredient }.toSet()
        val served = amounts.filterIndexed { index, _ -> index !in elsewhere }.sum()
        val base = (served - floated.sum()).coerceAtLeast(0.0)
        return (listOf(base) + floated).takeIf { it.any { volume -> volume > 0.000001 } }
    }
}

internal fun floatingLayerPlan(recipe: Recipe, program: PreparationProgram?): FloatingLayerPlan? {
    if (!recipe.look.layered || recipe.look.colors.size < 2 || program == null ||
        program.signature != PreparationProgram.signature(recipe)) return null
    val amounts = recipe.items.map { item ->
        item.amount.millilitres?.takeIf { it.isFinite() && it >= 0 } ?: return null
    }
    val floats = program.operations.withIndex().filter { it.value.kind == PreparationProgram.Kind.float }
    if (floats.size != recipe.look.colors.size - 1) return null
    val indices = floats.map { (_, operation) ->
        val target = operation.target ?: if (program.vessel == PreparationProgram.Vessel.serving) PreparationProgram.Destination.serving else PreparationProgram.Destination.mixing
        val index = operation.ingredient ?: return null
        if (target != PreparationProgram.Destination.serving || index !in amounts.indices || amounts[index] <= 0) return null
        index
    }
    if (indices.distinct().size != indices.size) return null
    // A float ingredient split between the base and top, or any later mixing, needs explicit data.
    if (indices.any { ingredient -> program.operations.count { it.ingredient == ingredient } != 1 }) return null
    if (program.operations.drop(floats.first().index).any { it.kind !in setOf(PreparationProgram.Kind.float, PreparationProgram.Kind.garnish, PreparationProgram.Kind.rest) }) return null
    return FloatingLayerPlan(indices, amounts)
}

internal data class LiquidBand(val index: Int, val top: Float, val bottom: Float)

internal fun liquidBands(count: Int, values: List<Double>?, surface: Float, bottom: Float): List<LiquidBand> {
    if (!surface.isFinite() || !bottom.isFinite() || surface >= bottom) return emptyList()
    val height = bottom - surface
    var used = 0.0
    return normalizedLayerWeights(count, values).mapIndexedNotNull { index, weight ->
        val lower = bottom - (height * used).toFloat()
        used += weight
        val upper = (bottom - (height * used).toFloat()).coerceAtLeast(surface)
        if (weight <= 0) null else LiquidBand(index, upper, lower)
    }
}
