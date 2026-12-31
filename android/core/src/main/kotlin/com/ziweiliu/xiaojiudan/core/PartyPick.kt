package com.ziweiliu.xiaojiudan.core

/**
 * An evening's drinks chosen from what is at home (iOS `PartyPick`): tastes, spirits and glasses as far apart as the shelf
 * allows, light before strong, and one without alcohol for whoever wants it.
 */
object PartyPick {
    /** Fewer than this is not a menu yet; the shelf needs filling first. */
    const val FEWEST = 3
    const val MOST = 7

    /** A drink that could take a place on tonight's menu; `missing` is the one thing it still needs. */
    data class Candidate(val recipe: Recipe, val missing: Ingredient? = null)

    /** `ready` is what can be made now, house recipes and the reader's own alike. The same shelf and seed give the same evening. */
    fun drinks(catalog: Catalog, ready: List<DrinkSummary>, count: Int = 5, seed: Long): List<Recipe> {
        val seen = mutableSetOf<String>()
        val pool = ready.filter { it.canMake && seen.add(it.recipe.cocktailID) }
        val (gentle, strong) = pool.partition { it.recipe.isNonAlcoholic }
        val random = SeededDraw(seed)
        // Names people know come first, by a little: enough to settle a tie, never enough to repeat a spirit.
        val leaning = strong.map { drink ->
            random.next() * 1.5 + (if (catalog.famousRank(drink.recipe.cocktailID) == Int.MAX_VALUE) 0.0 else 0.9) - drink.recipe.difficulty * 0.12
        }
        val chosen = mutableListOf<Int>()
        while (chosen.size < minOf(count - (if (gentle.isEmpty()) 0 else 1), strong.size)) {
            val beside = chosen.map { strong[it].recipe }
            chosen += strong.indices.filter { it !in chosen }.maxByOrNull { leaning[it] - likeness(strong[it].recipe, beside) } ?: break
        }
        val evening = chosen.map { strong[it] }.sortedWith(compareBy<DrinkSummary> { it.strength.abv }.thenBy { it.id }).map { it.recipe }
        val zero = gentle.map { it.recipe to random.next() * 1.4 - likeness(it.recipe, evening) }.maxByOrNull { it.second }
        return evening + listOfNotNull(zero?.first)
    }

    /** What the reader may swap in: everything that can be made, then a few that are one thing short. */
    fun candidates(all: List<DrinkSummary>): List<Candidate> {
        val seen = mutableSetOf<String>()
        val ready = all.filter { it.canMake && seen.add(it.recipe.cocktailID) }
        val near = all.filter { it.neededCount == 1 && it.missing.size == 1 && seen.add(it.recipe.cocktailID) }
        return ready.map { Candidate(it.recipe) } + near.take(12).map { Candidate(it.recipe, it.missing.first()) }
    }

    private fun likeness(recipe: Recipe, others: List<Recipe>): Double = others.fold(0.0) { sum, other ->
        sum + (if (recipe.base != null && recipe.base == other.base) 1.4 else 0.0) + (if (recipe.glass == other.glass) 0.6 else 0.0) +
            recipe.flavors.intersect(other.flavors.toSet()).size * 0.45
    }
}

/** SplitMix64, 0..<1: the draw iOS makes from the same seed. */
private class SeededDraw(seed: Long) {
    private var state = seed.toULong()
    fun next(): Double {
        state += 0x9E3779B97F4A7C15uL
        var mixed = state
        mixed = (mixed xor (mixed shr 30)) * 0xBF58476D1CE4E5B9uL
        mixed = (mixed xor (mixed shr 27)) * 0x94D049BB133111EBuL
        return ((mixed xor (mixed shr 31)) shr 11).toLong().toDouble() / (1L shl 53).toDouble()
    }
}
