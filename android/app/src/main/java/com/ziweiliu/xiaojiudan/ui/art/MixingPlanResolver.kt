package com.ziweiliu.xiaojiudan.ui.art

import com.ziweiliu.xiaojiudan.core.*

/** Authored choreography bound to the current amounts and saved instruction text, never a generated recipe. */
data class ResolvedMixingPlan(val recipe: Recipe, val program: PreparationProgram, val referenceID: String, val reference: Recipe)

/**
 * Mirrors iOS MixingPlan.catalogPlan/recognizesSteps. The reference catalog must be the bundled catalog,
 * not a user overlay that could replace the audited source recipe. No arbitrary custom recipe is inferred.
 *
 * A personal ratio may freeze translated instructions (including inline oz measurements). After every
 * ingredient identity, unit, technique and instruction has matched, the score is rebound to that exact
 * saved text. Ingredient indices and authored operations are unchanged; the scene reads current amounts.
 * Pass current matching lines when resolving from a preparation workspace to reject stale quantities.
 */
fun resolveMixingPlan(
    recipe: Recipe,
    bundledCatalog: Catalog,
    programs: Map<String, PreparationProgram>,
    translations: Map<String, Map<String, String>> = emptyMap(),
    lines: List<LineMatch>? = null,
): ResolvedMixingPlan? {
    val source = recipe.sourceRecipeID ?: recipe.id
    val reference = bundledCatalog.recipe(source) ?: return null
    val program = programs[source] ?: return null
    if (!program.matchesArtwork(reference) || program.servingStep?.let { it !in reference.steps.indices } == true) return null
    if (recipe.method != reference.method || recipe.glass != reference.glass || recipe.ice != reference.ice || recipe.garnish != reference.garnish) return null
    if (recipe.items.size != reference.items.size || recipe.items.zip(reference.items).any { (current, original) ->
            current.ingredient != original.ingredient || current.amount.unit != original.amount.unit
        }) return null
    if (recipe.items.any { it.amount.value <= 0 || !it.amount.value.isFinite() || bundledCatalog[it.ingredient] == null }) return null
    // Native drawing uses floats. Corrupt, astronomically large input must not reach a NaN canvas transform.
    val volumes = recipe.items.map { (it.amount.millilitres ?: 0.0).toFloat() }
    if (volumes.any { !it.isFinite() } || !volumes.sum().isFinite()) return null
    if (lines != null && (lines.size != recipe.items.size || lines.zip(recipe.items).any { (line, item) -> line.item != item })) return null
    if (!recognizesMixingSteps(recipe, reference, translations)) return null
    val bound = if (program.matchesArtwork(recipe)) program else program.copy(signature = PreparationProgram.signature(recipe))
    return ResolvedMixingPlan(recipe, bound, source, reference)
}

private fun recognizesMixingSteps(recipe: Recipe, reference: Recipe, translations: Map<String, Map<String, String>>): Boolean {
    if (recipe.steps == reference.steps) return true
    if (!recipe.isPersonal || recipe.steps.size != reference.steps.size) return false
    return L10n.languages.keys.any { language ->
        listOf(false, true).any { ounces ->
            val words = L10n(language, translations, ounces)
            recipe.steps == reference.steps.map { words.recipeContent(reference, it) }
        }
    }
}

/** The score still addresses this recipe's own steps, ingredients and portions. */
fun PreparationProgram.matchesArtwork(recipe: Recipe): Boolean = operations.isNotEmpty() && signature == PreparationProgram.signature(recipe) && operations.all {
    it.step in recipe.steps.indices && (it.ingredient?.let { index -> index in recipe.items.indices } != false) &&
        (it.portion?.let { portion -> portion.isFinite() && portion in 0.0..1.0 } != false)
}
