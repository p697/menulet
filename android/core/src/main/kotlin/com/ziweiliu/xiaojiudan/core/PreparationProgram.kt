package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable

/** Shared authored choreography. It identifies actions, not a substitute for a native renderer. */
@Serializable
data class PreparationProgram(
    val vessel: Vessel, val signature: String, val operations: List<Operation>,
    val garnishes: List<Garnish>? = null, val servingStep: Int? = null,
) {
    @Serializable enum class Vessel { serving, shaker, mixingGlass, blender, saucepan, bowl, pitcher }
    @Serializable enum class Destination { mixing, serving, sidecar }
    @Serializable enum class Kind { pour, dose, add, float, rinse, rim, ice, seal, shake, open, fitStrainer, strain, dump, stir, muddle,
        blend, heat, whisk, roll, rest, chill, returnToMixing, discardIce, garnish, prep, decant }
    @Serializable enum class Technique { coffeeFilter, coolAndStrain, cutFruit, discardMeltwater, returnPulp, rinseTool,
        simmerSpices, strainSolids, swirlGlass, warmMilk, whipCream, whipEggWhite, coffeeDrip, cool, refrigerate, simmer, soak, steep,
        chillGlass, warmGlass, doubleStrain, alongSpoon, swizzle, caramelize, taste, peel, straw, clapHerb }
    @Serializable data class Operation(val kind: Kind, val step: Int, val vessel: Vessel? = null, val ingredient: Int? = null,
        val target: Destination? = null, val portion: Double? = null, val measured: Boolean? = null, val technique: Technique? = null)
    /** A single signature and index check for both the guided film and its playable recipe. */
    fun matchesArtwork(recipe: Recipe): Boolean =
        operations.isNotEmpty() && signature == Companion.signature(recipe) && operations.all {
            it.step in recipe.steps.indices && (it.ingredient?.let { index -> index in recipe.items.indices } != false) &&
                (it.portion?.let { portion -> portion.isFinite() && portion in 0.0..1.0 } != false)
        }

    companion object {
        fun load(json: String): Map<String, PreparationProgram> = Catalog.json.decodeFromString(json)
        fun signature(recipe: Recipe): String {
            val fields = listOf(recipe.method.name, recipe.glass.name, recipe.ice.name) + recipe.items.map { "${it.ingredient}:${it.amount.unit.name}" } + recipe.steps + recipe.garnish.map { it.name }
            var hash = 14695981039346656037uL
            fields.joinToString("\n").toByteArray(Charsets.UTF_8).forEach { hash = (hash xor it.toUByte().toULong()) * 1099511628211uL }
            return hash.toString(16)
        }
    }
}
