package com.ziweiliu.xiaojiudan.core

data class BottleSuggestion(val ingredient: String, val unlocks: List<Recipe>, val nearer: List<Recipe>) {
    val id: String get() = ingredient
}

class NextBottleAdvisor(val catalog: Catalog) {
    private val matcher = Matcher(catalog)
    fun suggestions(pantry: Pantry, limit: Int = 5, includesNonAlcoholic: Boolean = false, weight: (Recipe) -> Double = { 1.0 }): List<BottleSuggestion> {
        val offMenu = if (includesNonAlcoholic) emptySet() else catalog.drinks.filter { it.isNonAlcoholic }.map { it.cocktailID }.toSet()
        val current = matcher.matchAll(pantry).filter { it.recipe.cocktailID !in offMenu }
        val alreadyMakeable = current.filter { it.canMake }.map { it.recipe.cocktailID }.toSet()
        val reachable = current.filter { match -> match.lines.none { it.status.needsConfirmation } && match.missingCount in 1..2 && match.recipe.cocktailID !in alreadyMakeable }
        val requested = mutableMapOf<String, MutableSet<String>>()
        reachable.forEach { match -> match.missing.forEach { id -> purchasable(id).forEach { requested.getOrPut(it) { mutableSetOf() }.add(id) } } }
        val scored = requested.keys.mapNotNull { candidate ->
            val index = matcher.index(pantry.copy(owned = pantry.owned + candidate))
            val after = reachable.map { it to matcher.match(it.recipe, index).missingCount }
            val unlocks = after.filter { it.second == 0 }.map { it.first.recipe }.distinctBy { it.cocktailID }
            if (unlocks.isEmpty()) return@mapNotNull null
            val unlocked = unlocks.map { it.cocktailID }.toSet()
            val nearer = after.filter { it.second > 0 && it.second < it.first.missingCount && it.first.recipe.cocktailID !in unlocked }.map { it.first.recipe }.distinctBy { it.cocktailID }
            BottleSuggestion(candidate, unlocks, nearer) to (unlocks.sumOf(weight) + 0.25 * nearer.sumOf(weight))
        }
        return scored.groupBy { it.first.unlocks.map { recipe -> recipe.cocktailID }.sorted() }.values.flatMap { members ->
            val shared = members.drop(1).fold(requested[members.first().first.ingredient].orEmpty().toSet()) { common, member -> common.intersect(requested[member.first.ingredient].orEmpty()) }
            val general = members.filter { it.first.ingredient in shared }.minWithOrNull(compareBy<Pair<BottleSuggestion, Double>> { catalog.lineage(it.first.ingredient).size }.thenBy { it.first.ingredient })
            if (members.size > 1 && general != null) listOf(general) else members
        }.sortedWith(compareByDescending<Pair<BottleSuggestion, Double>> { it.second }.thenBy { it.first.ingredient }).take(limit.coerceAtLeast(0)).map { it.first }
    }
    private fun purchasable(id: String): List<String> = (listOf(id) + catalog.descendants(id)).filterNot { it.startsWith("custom_") }
}

object Kitchen {
    fun items(region: String? = java.util.Locale.getDefault().country): List<String> = if (region in setOf("CN", "TW", "HK", "MO", "JP", "KR"))
        listOf("lemon", "lime", "mint", "sugar", "orange_juice", "pineapple_juice", "green_tea", "honey", "soda_water", "cola", "lemon_lime_soda", "tonic_water")
    else listOf("lemon", "lime", "mint", "sugar", "orange_juice", "cranberry_juice", "pineapple_juice", "honey", "soda_water", "cola", "tonic_water", "ginger_ale")
}

sealed interface KitchenHint {
    data class Adds(val count: Int): KitchenHint
    data class Pairs(val partner: String, val adds: Int): KitchenHint
}

class KitchenAdvisor(catalog: Catalog, private val pantry: Pantry, items: List<String> = Kitchen.items(), includesNonAlcoholic: Boolean = false) {
    data class Advice(val gained: Int, val hints: Map<String, KitchenHint>)
    val items = items.filter { catalog[it] != null && it !in pantry.owned }
    private val matcher = Matcher(catalog)
    private val offMenu = if (includesNonAlcoholic) emptySet() else catalog.drinks.filter { it.isNonAlcoholic }.map { it.cocktailID }.toSet()
    private val recipes = catalog.recipes.filter { it.cocktailID !in offMenu }
    private val made = makeable(matcher.index(pantry))
    private fun makeable(index: PantryIndex): Set<String> = recipes.filter { matcher.match(it, index).canMake }.map { it.cocktailID }.toSet()
    fun advice(circled: Set<String> = emptySet()): Advice {
        val base = pantry.owned + circled
        val makes = makeable(matcher.index(Pantry(base)))
        val rest = items.filterNot { it in circled }
        val everything = matcher.index(Pantry(base + rest))
        val open = recipes.filter { it.cocktailID !in makes && matcher.match(it, everything).canMake }
        val tried = mutableMapOf<Set<String>, Int>()
        fun adds(extra: Set<String>): Int = tried.getOrPut(extra) {
            val index = matcher.index(Pantry(base + extra))
            open.filter { matcher.match(it, index).canMake }.map { it.cocktailID }.distinct().size
        }
        val hints = buildMap {
            for (item in rest) {
                val alone = adds(setOf(item))
                if (alone > 0) { put(item, KitchenHint.Adds(alone)); continue }
                var bestPartner: String? = null; var bestAdds = 0; var bestGain = 0
                for (partner in rest.filterNot { it == item }) {
                    val both = adds(setOf(item, partner)); val gain = both - adds(setOf(partner))
                    if (gain > 0 && (gain > bestGain || gain == bestGain && both > bestAdds)) { bestPartner = partner; bestGain = gain; bestAdds = both }
                }
                bestPartner?.let { put(item, KitchenHint.Pairs(it, bestAdds)) }
            }
        }
        return Advice((makes - made).size, hints)
    }
}
