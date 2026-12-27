package com.ziweiliu.xiaojiudan.core

/**
 * Only the bundled recipe book is indexed. A new session never scans personal recipes or journal entries.
 * One recommendation compares at most 416 ingredient sets. Ties follow editorial order.
 */
class BarCollection(
    private val catalog: Catalog, private val programs: Map<String, PreparationProgram> = emptyMap(),
    combinations: Map<String, List<String>> = emptyMap(),
) {
    private val discoveries = BarDiscoveries(catalog, combinations)

    fun discover(round: BarRound): BarDiscovery? {
        val found = discoveries.find(round) ?: return null
        if (!found.exact) return found
        val original = trial(found.recipe)?.takeUnless { it.partial } ?: return found
        return found.copy(finish = finishingMove(round.cup, original))
    }

    /** At most one optional, reversible touch. An existing edition is never poured over, stripped of
     * decoration, shaken a second time or switched to a smaller glass by dropping ice. */
    private fun finishingMove(cup: BarCup, original: BarTrial): BarFinish? {
        val guide = original.guide ?: return null
        if (guide.glass != cup.glass) {
            return cup.copy(glass = guide.glass).takeIf(BarCup::fits)?.let { BarFinish("glass", it) }
        }
        val mix = !cup.layered && !cup.shaken && cup.stirredThrough == 0 && !original.prepared.layered
        for (step in guide.steps) {
            val changed = when {
                step.key == "ice" && !cup.iced -> cup.ice(guide.ice)
                step.key == "stir" && mix -> cup.stir()
                step.key == "shake" && mix -> cup.shake(catalog)
                step.garnish != null -> step.garnish?.takeUnless { it in BarCup.rims || it in cup.garnish }
                    ?.let { cup.decorate(it) }?.takeIf { it.garnish.size > cup.garnish.size }
                else -> null
            }
            if (changed != null && changed != cup) return BarFinish(step.key, changed)
        }
        return null
    }

    /**
     * The printed classic a free cup may stand for: its measures and glass, and nothing of the maker's own in it. What it
     * still lacks can only be the recipe's ice and garnish, and has to fit; otherwise the cup keeps its own drawing.
     */
    fun original(round: BarRound, found: BarDiscovery? = discover(round)): BarOriginal? {
        val cup = round.cup
        if (found?.exact != true || !cup.garnishSides.isNullOrEmpty()) return null
        val prepared = trial(found.recipe)?.takeUnless { it.partial }?.prepared ?: return null
        if (cup.glass != prepared.glass || cup.iced && cup.ice != prepared.ice || cup.garnish.any { it !in prepared.garnish }) return null
        val garnish = prepared.garnish.filterNot { it in cup.garnish }
        val iced = if (cup.iced) cup else cup.ice(prepared.ice) ?: return null
        val complete = garnish.fold(iced) { next, item -> next.decorate(item) ?: return null }.takeIf(BarCup::fits) ?: return null
        return BarOriginal(found.recipe, complete, prepared.ice.takeIf { it != cup.ice }, garnish)
    }

    /** Film signatures deliberately ignore volume. Compare the complete recipe too so a personal
     * ratio can never inherit a different garnish or lose an ingredient to a film’s side glass. */
    fun trial(recipe: Recipe, ingredients: Catalog = catalog): BarTrial? {
        val program = programs[recipe.id]?.takeIf { film ->
            !recipe.isPersonal && recipe.versionWasAdjusted != true && recipe == catalog.recipe(recipe.id) &&
                film.matchesArtwork(recipe) && film.servingStep?.let { it in recipe.steps.indices } != false
        }
        return BarTrial.create(recipe, ingredients, program)
    }

    private data class Card(val recipe: Recipe, val ids: Set<String>, val zero: Boolean)
    private val cards: Map<String, Card> = buildMap {
        for (recipe in catalog.recipes) {
            if (recipe.isPersonal || recipe.cocktailID in this && recipe.id != recipe.cocktailID) continue
            val ids = recipe.items.filterNot { it.optional }.mapTo(linkedSetOf()) { it.ingredient }
            put(recipe.cocktailID, Card(recipe, ids, recipe.isNonAlcoholic && ids.none(catalog::containsAlcohol)))
        }
    }
    val count: Int get() = cards.size
    fun card(id: String): Recipe? = cards[id]?.recipe

    fun after(source: Recipe, seen: Set<String>, onlyZero: Boolean): Recipe? {
        val stock = source.items.filterNot { it.optional }.mapTo(hashSetOf()) { it.ingredient }
        var best: Recipe? = null
        var score = 0
        for ((id, candidate) in cards) {
            if (id == source.cocktailID || id in seen || (onlyZero || source.isNonAlcoholic) && !candidate.zero) continue
            var common = 0
            for (ingredient in candidate.ids) if (ingredient in stock) common++
            if (common == 0) continue
            val value = 12 * common - candidate.ids.size + (if (candidate.recipe.method == source.method) 1 else 0)
            if (value > score) {
                score = value
                best = candidate.recipe
            }
        }
        return best
    }
}
