package com.ziweiliu.xiaojiudan.core

data class Pantry(val owned: Set<String> = emptySet(), val includesStaples: Boolean = true) {
    fun contains(id: String): Boolean = id in owned || includesStaples && id in Catalog.stapleIDs
}

sealed interface LineStatus {
    data class Have(val owned: String) : LineStatus
    data class Substitute(val owned: String, val note: String? = null) : LineStatus
    data class Uncertain(val owned: String) : LineStatus
    data object Missing : LineStatus
    data object OptionalMissing : LineStatus
    val needsConfirmation: Boolean get() = this is Uncertain
    val blocksMaking: Boolean get() = this is Missing || this is Uncertain
    val isSatisfied: Boolean get() = !blocksMaking
}

data class LineMatch(val item: RecipeItem, val status: LineStatus)
data class RecipeMatch(val recipe: Recipe, val lines: List<LineMatch>) {
    val id: String get() = recipe.id
    val missing: List<String> get() = lines.filter { it.status.blocksMaking }.map { it.item.ingredient }
    val missingCount: Int get() = lines.count { it.status.blocksMaking }
    val canMake: Boolean get() = missingCount == 0
    val usesSubstitute: Boolean get() = lines.any { it.status is LineStatus.Substitute }
}

class PantryIndex(val pantry: Pantry, catalog: Catalog) {
    private val cover: Map<String, String>
    internal val uncertain: Map<String, String>
    init {
        val covered = mutableMapOf<String, String>()
        val unsure = mutableMapOf<String, String>()
        val owned = pantry.owned.sorted()
        owned.forEach { covered[it] = it }
        owned.forEach { id -> catalog[id]?.provides.orEmpty().forEach { provided ->
            (listOf(provided) + catalog.descendants(provided)).forEach { covered.putIfAbsent(it, id) }
        } }
        owned.forEach { id ->
            catalog.descendants(id).forEach { unsure.putIfAbsent(it, id) }
            catalog.lineage(id).drop(1).forEach { covered.putIfAbsent(it, id) }
        }
        if (pantry.includesStaples) Catalog.stapleIDs.forEach { covered[it] = it }
        cover = covered
        uncertain = unsure
    }
    fun covering(id: String): String? = cover[id]
}

/** Specific bottles cover generic requirements; the reverse requires the user's confirmation. */
class Matcher(val catalog: Catalog) {
    fun index(pantry: Pantry): PantryIndex = PantryIndex(pantry, catalog)
    fun match(recipe: Recipe, pantry: Pantry): RecipeMatch = match(recipe, index(pantry))
    fun match(recipe: Recipe, index: PantryIndex): RecipeMatch = RecipeMatch(recipe, recipe.items.map { LineMatch(it, status(it, index, recipe.isNonAlcoholic)) })
    fun matchAll(pantry: Pantry): List<RecipeMatch> { val index = index(pantry); return catalog.recipes.map { match(it, index) } }
    fun status(item: RecipeItem, index: PantryIndex, alcoholFree: Boolean = false): LineStatus {
        index.covering(item.ingredient)?.let { return LineStatus.Have(it) }
        if (!item.optional) index.uncertain[item.ingredient]?.let { return LineStatus.Uncertain(it) }
        for (candidate in catalog[item.ingredient]?.substitutes.orEmpty()) {
            val owned = index.covering(candidate.id) ?: continue
            if (alcoholFree && (catalog.containsAlcohol(candidate.id) || catalog.containsAlcohol(owned))) continue
            return LineStatus.Substitute(owned, candidate.note)
        }
        return if (item.optional) LineStatus.OptionalMissing else LineStatus.Missing
    }
}
