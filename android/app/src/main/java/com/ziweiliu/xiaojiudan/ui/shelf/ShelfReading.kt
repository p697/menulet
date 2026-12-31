package com.ziweiliu.xiaojiudan.ui.shelf

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.data.CabinetItem

/**
 * What one photo of the shelf at home was read as. Nothing here is on the shelf yet: the pans it lights are a proposal, and
 * [bottles] are added only when the person says so.
 */
internal data class ShelfReading(
    /** New here, first read first, with the name on the label where it says more than the kind. */
    val fresh: List<Bottle> = emptyList(),
    /** Read, but tapped away again. */
    val refused: Set<String> = emptySet(),
    val known: List<String> = emptyList(),
    val unsettled: List<Unsettled> = emptyList(),
) {
    data class Bottle(val ingredient: String, val brand: String? = null)
    /** A bottle the picture did not settle: what its label said, and the best guess there is. */
    data class Unsettled(val id: String, val label: String, val guess: String?)

    val kept: List<Bottle> get() = fresh.filterNot { it.ingredient in refused }
    val bottles: List<CabinetItem> get() = kept.map { CabinetItem(it.ingredient, brand = it.brand) }

    fun turning(id: String) = if (fresh.none { it.ingredient == id }) this else copy(refused = if (id in refused) refused - id else refused + id)

    /** The first question's answer; null skips the bottle. */
    fun answering(ingredient: Ingredient?, owned: Set<String>): ShelfReading {
        if (unsettled.isEmpty()) return this
        val rest = copy(unsettled = unsettled.drop(1))
        val id = ingredient?.id ?: return rest
        return when {
            id in Catalog.stapleIDs || id in known -> rest
            id in owned -> rest.copy(known = known + id)
            fresh.any { it.ingredient == id } -> rest.copy(refused = refused - id)
            else -> rest.copy(fresh = fresh + Bottle(id))
        }
    }

    companion object {
        /** More questions than this about one picture and it is quicker to pick by hand. */
        const val QUESTIONS = 5

        fun of(matches: List<LabelMatch>, owned: Set<String>, catalog: Catalog, words: L10n): ShelfReading {
            val usable = matches.filter { it.ingredient !in Catalog.stapleIDs && catalog[it.ingredient] != null }
            val (sure, unsure) = usable.partition { it.isConfident }
            val read = sure.distinctBy { it.ingredient }
            val settled = read.mapTo(mutableSetOf()) { it.ingredient }
            return ShelfReading(
                fresh = read.filter { it.ingredient !in owned }.map { match ->
                    val kind = catalog[match.ingredient]!!
                    val names = (listOf(words.ingredientName(kind), kind.name, kind.nameEn)).map(L10n::searchKey)
                    Bottle(match.ingredient, match.product?.brand?.trim()?.takeIf { it.isNotEmpty() && L10n.searchKey(it) !in names })
                },
                known = read.map { it.ingredient }.filter { it in owned },
                unsettled = unsure.filter { it.ingredient !in settled }.sortedByDescending { it.score }.distinctBy { it.ingredient }.distinctBy { L10n.searchKey(it.evidence) }
                    .take(QUESTIONS).mapIndexed { index, match -> Unsettled("$index:${match.ingredient}", match.evidence.trim(), match.ingredient) },
            )
        }
    }
}

/** Adds what a photo found and a person kept. What stands there already is left as it is. */
internal fun AppState.shelving(bottles: List<CabinetItem>): AppState {
    val owned = cabinetIngredientIDs + Catalog.stapleIDs
    val fresh = bottles.filter { it.ingredient !in owned }.distinctBy { it.ingredient }
    return if (fresh.isEmpty()) this else copy(cabinet = cabinet + fresh)
}

/** Takes off again what one tap put there together, but nothing that has been given a bottle of its own since. */
internal fun AppState.unstocking(ids: Collection<String>): AppState {
    val plain = cabinet.groupBy { it.ingredient }.filter { (id, bottles) -> id in ids && bottles.singleOrNull()?.isPlain == true }.keys
    return if (plain.isEmpty()) this else copy(cabinet = cabinet.filterNot { it.ingredient in plain })
}

/** Takes one thing off with everything written down about it, if that is still what the person was asked about. */
internal fun AppState.removing(ingredient: String, asked: List<CabinetItem>): AppState =
    if (cabinet.filter { it.ingredient == ingredient } != asked) this else copy(cabinet = cabinet.filterNot { it.ingredient == ingredient })

/** Nothing is written down about it but that it is there, so taking it off loses nothing. */
internal val CabinetItem.isPlain: Boolean get() = name == null && brand == null && !isRunningLow
