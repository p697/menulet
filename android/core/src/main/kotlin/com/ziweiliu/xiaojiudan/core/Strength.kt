package com.ziweiliu.xiaojiudan.core

import kotlin.math.roundToInt

data class Strength(val abv: Double, val alcoholGrams: Double, val volume: Double) {
    val percent: Int get() = (abv * 100).roundToInt()
    enum class Level { gentle, medium, strong }
    val level: Level get() = when { abv < 0.1 -> Level.gentle; abv < 0.2 -> Level.medium; else -> Level.strong }
}

class StrengthEstimator(val catalog: Catalog) {
    fun estimate(recipe: Recipe): Strength {
        var alcohol = 0.0
        var volume = 0.0
        for (item in recipe.items) {
            if (catalog[item.ingredient]?.kind == IngredientKind.pantry && !item.amount.unit.isMillilitres) continue
            val ml = item.amount.millilitres ?: continue
            volume += ml
            alcohol += ml * (catalog.lineage(item.ingredient).firstNotNullOfOrNull { catalog[it]?.abv } ?: 0.0)
        }
        if (volume <= 0) return Strength(0.0, 0.0, 0.0)
        val finalVolume = volume * (1 + dilution(recipe.method, recipe.ice, alcohol / volume))
        return Strength(alcohol / finalVolume, alcohol * 0.789, finalVolume)
    }
    companion object {
        fun dilution(method: Method, ice: Ice, startingABV: Double): Double = when (method) {
            Method.shake -> 1.567 * startingABV * startingABV + 1.742 * startingABV + 0.203
            Method.whipShake -> 0.1
            Method.stir -> -1.21 * startingABV * startingABV + 1.246 * startingABV + 0.145
            Method.blend -> 0.5
            Method.build, Method.muddle -> if (ice == Ice.none || ice == Ice.hot) 0.0 else 0.12
            Method.layer -> 0.0
        }
    }
}
