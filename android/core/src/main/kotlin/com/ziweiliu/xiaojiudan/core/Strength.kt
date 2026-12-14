package com.ziweiliu.xiaojiudan.core

import kotlin.math.roundToInt

data class Strength(val abv: Double, val alcoholGrams: Double, val volume: Double, val isKnown: Boolean = true) {
    val trace get() = isKnown && abv > 0 && abv < .01
    val compact: String get() = when {
        !isKnown -> "—"
        trace -> "<1%"
        else -> "$percent%"
    }

    fun text(words: L10n, labeled: Boolean = false): String = when {
        !isKnown -> words.tr("酒精度待确认")
        trace -> if (words.isRTL) "\u2066<1%\u2069" else "<1%"
        labeled -> words.tr("约 {0}% 酒精度", percent)
        else -> words.tr("约 {0}%", percent)
    }
    val percent: Int get() = (abv * 100).roundToInt()
    enum class Level { gentle, medium, strong }
    val level: Level get() = when { abv < 0.1 -> Level.gentle; abv < 0.2 -> Level.medium; else -> Level.strong }
}

class StrengthEstimator(val catalog: Catalog) {
    fun estimate(recipe: Recipe): Strength {
        var alcohol = 0.0
        var volume = 0.0
        var certain = true
        for (item in recipe.items) {
            if (!known(item.ingredient)) certain = false
            if (catalog[item.ingredient]?.kind == IngredientKind.pantry && !item.amount.unit.isMillilitres) continue
            val ml = item.amount.millilitres
            if (ml == null) {
                if (catalog.containsAlcohol(item.ingredient)) certain = false
                continue
            }
            volume += ml
            alcohol += ml * (catalog.lineage(item.ingredient).firstNotNullOfOrNull { catalog[it]?.abv } ?: 0.0)
        }
        return estimate(recipe.method, recipe.ice, volume, alcohol, certain)
    }

    fun known(id: String): Boolean {
        val ingredient = catalog[id] ?: return false
        return when (ingredient.kind) {
            IngredientKind.spirit, IngredientKind.liqueur, IngredientKind.wine, IngredientKind.bitters ->
                catalog.lineage(id).any { catalog[it]?.abv != null }
            else -> true
        }
    }

    internal fun estimate(method: Method, ice: Ice, volume: Double, alcohol: Double, certain: Boolean = true): Strength {
        if (volume <= 0) return Strength(0.0, 0.0, 0.0, certain)
        val finalVolume = volume * (1 + dilution(method, ice, alcohol / volume))
        return Strength(alcohol / finalVolume, alcohol * 0.789, finalVolume, certain)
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
