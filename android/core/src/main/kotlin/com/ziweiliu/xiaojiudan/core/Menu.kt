package com.ziweiliu.xiaojiudan.core

import java.time.LocalDate
import kotlin.math.ln

data class DrinkSummary(
    val recipe: Recipe,
    val strength: Strength,
    val missing: List<Ingredient>,
    val usesSubstitute: Boolean,
    val needsConfirmation: List<Ingredient> = emptyList(),
    /** Made with what is there, it would not be the colour it is painted in. */
    val losesColour: Boolean = false,
) {
    val id: String get() = recipe.id
    val neededCount: Int get() = missing.size + needsConfirmation.size
    val canMake: Boolean get() = neededCount == 0
}

/** A personal variation is a drink in its own right on the colour sheet and tonight's shelf. */
val Recipe.colourKey: String get() = if (isPersonal) id else cocktailID

class MenuBuilder(val catalog: Catalog) {
    private val matcher = Matcher(catalog)
    private val estimator = StrengthEstimator(catalog)
    data class Menu(val ready: List<DrinkSummary>, val almost: List<DrinkSummary>, val all: List<DrinkSummary>, val nonAlcoholic: List<DrinkSummary>)
    fun menu(pantry: Pantry, date: LocalDate = LocalDate.now(), preferred: Map<String, String> = emptyMap(), includesNonAlcoholic: Boolean = false, separatePersonal: Boolean = false): Menu {
        val index = matcher.index(pantry)
        // Retain the existing one-per-cocktail behaviour for recommendations, buying and search.
        val independent = separatePersonal && catalog.recipes.any(Recipe::isPersonal)
        val drinks = if (independent) {
            catalog.drinks.mapNotNull { primary ->
                if (primary.isPersonal) catalog.versions(primary.cocktailID).firstOrNull { !it.isPersonal } else primary
            } + catalog.recipes.filter(Recipe::isPersonal)
        } else catalog.drinks
        fun visible(drink: Recipe) = includesNonAlcoholic || !drink.isNonAlcoholic || (independent && drink.isPersonal)
        val listed = drinks.filter(::visible)
        val offMenu = drinks.filterNot(::visible)
        fun preferredSummary(drink: Recipe): DrinkSummary {
            val choice = catalog.preferredRecipe(drink.cocktailID, preferred)
            return summary(choice?.takeIf { !independent || it.colourKey == drink.colourKey } ?: drink, index)
        }
        fun alternatives(drink: Recipe) = if (independent && drink.isPersonal) listOf(drink)
            else catalog.versions(drink.cocktailID).filterNot { independent && it.isPersonal }
        // Reuse the visible version for this pantry. A different preferred or feasible
        // version must still be matched with its own ingredients and strength.
        val all = listed.map(::preferredSummary)
        val tonight = listed.mapIndexed { position, drink ->
            val shown = all[position]
            val desired = preferred[drink.cocktailID] ?: drink.id
            alternatives(drink).map { if (it === shown.recipe) shown else summary(it, index) }.minWith(
                compareBy<DrinkSummary> { it.neededCount }.thenBy { it.usesSubstitute }.thenBy { it.id != desired }.thenBy { it.id }
            )
        }
        return Menu(featuring(naturalOrder(tonight.filter { it.canMake }), date),
            naturalOrder(tonight.filter { it.missing.size == 1 && it.needsConfirmation.isEmpty() }), all, offMenu.map(::preferredSummary))
    }
    fun summary(recipe: Recipe, pantry: Pantry): DrinkSummary = summary(recipe, matcher.index(pantry))
    private fun summary(recipe: Recipe, index: PantryIndex): DrinkSummary {
        val match = matcher.match(recipe, index)
        return DrinkSummary(recipe, estimator.estimate(recipe), match.lines.filter { it.status == LineStatus.Missing }.mapNotNull { catalog[it.item.ingredient] },
            match.usesSubstitute, match.lines.filter { it.status.needsConfirmation }.mapNotNull { catalog[it.item.ingredient] },
            match.losesColour(catalog))
    }
    fun naturalOrder(drinks: List<DrinkSummary>): List<DrinkSummary> = drinks.sortedWith(
        compareBy<DrinkSummary> { it.usesSubstitute }.thenBy { catalog.famousRank(it.recipe.cocktailID) }.thenBy { it.recipe.difficulty }.thenBy { it.id }
    )
    companion object {
        /** Gregorian day ordinal in the common era, matching iOS's Calendar ordinal. */
        fun dayNumber(date: LocalDate): Long = date.toEpochDay() + 719163
        fun <T> featuring(ordered: List<T>, date: LocalDate = LocalDate.now()): List<T> {
            if (ordered.size < 2) return ordered
            val index = Math.floorMod(dayNumber(date), ordered.size.toLong()).toInt()
            return listOf(ordered[index]) + ordered.filterIndexed { i, _ -> i != index }
        }
    }
}

enum class Mood {
    refreshing, sweetSour, bitter, fruity, creamy, fizzy, tea, gentle, strong;
    fun matches(recipe: Recipe, strength: Strength): Boolean = when (this) {
        refreshing -> Flavor.refreshing in recipe.flavors
        sweetSour -> Flavor.sour in recipe.flavors && recipe.flavors.any { it == Flavor.sweet || it == Flavor.fruity || it == Flavor.citrus }
        bitter -> Flavor.bitter in recipe.flavors
        fruity -> recipe.flavors.any { it == Flavor.fruity || it == Flavor.tropical }
        creamy -> recipe.flavors.any { it == Flavor.creamy || it == Flavor.coffee || it == Flavor.chocolate }
        fizzy -> Flavor.fizzy in recipe.flavors || recipe.look.bubbles
        tea -> Flavor.tea in recipe.flavors
        gentle -> strength.isKnown && !recipe.isNonAlcoholic && strength.abv < 0.1
        strong -> strength.isKnown && strength.abv >= 0.2
    }
}

object SimilarDrinks {
    fun pick(recipe: Recipe, drinks: List<DrinkSummary>, catalog: Catalog, limit: Int = 3): List<DrinkSummary> {
        fun alcoholFree(recipe: Recipe): Boolean = (catalog.recipe(recipe.cocktailID) ?: recipe).isNonAlcoholic
        val pool = drinks.filter { it.recipe.cocktailID != recipe.cocktailID && alcoholFree(it.recipe) == alcoholFree(recipe) }
        fun families(recipe: Recipe): Set<String> = recipe.items.filter { !it.optional && it.ingredient !in Catalog.stapleIDs }.map { catalog.root(it.ingredient) }.toSet()
        val made = pool.map { families(it.recipe) }
        val counts = made.flatten().groupingBy { it }.eachCount()
        fun weight(id: String): Double = ln((pool.size + 1).toDouble() / ((counts[id] ?: 0) + 1)) + 0.1
        val mine = families(recipe); val flavors = recipe.flavors.toSet()
        val ranked = pool.zip(made).mapNotNull { (drink, theirs) ->
            val shared = mine.intersect(theirs)
            if (shared.isEmpty()) return@mapNotNull null
            val ingredients = shared.sumOf(::weight) / mine.union(theirs).sumOf(::weight)
            val union = flavors.union(drink.recipe.flavors).size
            val taste = if (union == 0) 0.0 else flavors.intersect(drink.recipe.flavors.toSet()).size.toDouble() / union
            val score = 0.75 * ingredients + 0.25 * taste
            (drink to score).takeIf { score >= 0.2 }
        }.sortedWith(compareByDescending<Pair<DrinkSummary, Double>> { it.second }.thenBy { it.first.id })
            .take(6).map { it.first }
        return (ranked.filter { it.canMake } + ranked.filterNot { it.canMake }).take(limit.coerceAtLeast(0))
    }
}
