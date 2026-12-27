package com.ziweiliu.xiaojiudan.core

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max

data class BarFinish(val key: String, val after: BarCup)
data class BarDiscovery(val recipe: Recipe, val missing: Dose?, val relativeError: Double, val finish: BarFinish? = null) {
    val exact: Boolean get() = missing == null && relativeError <= .025 + 1e-9
    val label: String get() = when {
        missing != null -> "再添一味"
        exact -> "同款配比"
        else -> "同款用料"
    }
}

/** A classic whose print can stand for the cup, the cup once finished, and the ice and garnish that would finish it. */
data class BarOriginal(val recipe: Recipe, val complete: BarCup, val ice: Ice?, val garnish: List<Garnish>)

/**
 * The offline catalog indexes exact ingredient sets and sets missing a single measured ingredient.
 * One committed cup sorts at most six IDs. One lookup yields at most six recipes of up to six doses.
 * Only measured ingredients participate. Garnish, user cupboards and drinking records are never changed.
 */
class BarDiscoveries(private val official: Catalog, private val index: Map<String, List<String>>) {
    fun find(round: BarRound): BarDiscovery? {
        val cup = round.cup
        if (round.orderID != null || round.letterID != null || round.trialID != null || cup.mint || cup.sugar != null ||
            cup.doses.size !in 2..6) return null
        val amounts = cup.doses.associate { it.id to it.ml }
        val candidates = index[amounts.keys.sorted().joinToString("+")] ?: return null
        val dry = amounts.keys.none(official::containsAlcohol)
        var best: BarDiscovery? = null
        for (id in candidates.take(6)) {
            val recipe = official.recipe(id)?.takeUnless(Recipe::isPersonal) ?: continue
            val match = compare(recipe, amounts, cup, dry) ?: continue
            val old = best
            if (old == null || match.missing == null && old.missing != null ||
                (match.missing == null) == (old.missing == null) && match.relativeError < old.relativeError - 1e-9
            ) best = match
        }
        return best
    }

    private fun compare(recipe: Recipe, amounts: Map<String, Double>, cup: BarCup, dry: Boolean): BarDiscovery? {
        val measured = mutableMapOf<String, Double>()
        for (line in recipe.items) {
            if (line.optional) continue
            val ml = line.amount.millilitres?.takeIf { it.isFinite() && it > 0.0 } ?: return null
            if (official[line.ingredient]?.let(BarCup::accepts) != true || measured.put(line.ingredient, ml) != null) return null
        }
        if (measured.size !in 2..6 || measured.size !in amounts.size..amounts.size + 1) return null
        val standard = amounts.keys.sumOf { measured[it] ?: return null }
        val scale = cup.ml / standard
        if (!scale.isFinite() || scale <= 0) return null
        var error = 0.0
        for ((id, amount) in amounts) {
            val expected = measured.getValue(id) * scale
            error = max(error, abs(amount - expected) / expected)
        }
        if (measured.size == amounts.size) return BarDiscovery(recipe, null, error)
        val missing = measured.keys.first { it !in amounts }
        if (error > .45 + 1e-9 || dry && official.containsAlcohol(missing)) return null
        val ml = measured.getValue(missing)
        val pour = floor(ml * scale * 10 + .5) / 10
        if (pour < .1 || pour > cup.room + 1e-6 || pour > 1.5 * ml + 1e-6) return null
        return BarDiscovery(recipe, Dose(missing, pour), error)
    }
}
