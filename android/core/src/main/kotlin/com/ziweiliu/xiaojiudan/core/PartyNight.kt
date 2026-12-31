package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable
import java.text.BreakIterator

/**
 * One evening with friends, from the menu to the last glass (iOS `PartyNight`). Kept on this device until it is put away.
 * Every step returns the evening after it.
 */
@Serializable
data class PartyNight(
    val menu: DrinkMenu,
    val stage: Stage = Stage.menu,
    val orders: List<Order> = emptyList(),
    /** Drinks already handed over. */
    val made: Set<String> = emptySet(),
) {
    @Serializable enum class Stage { menu, ordering, bar, closing }
    @Serializable data class Order(val id: String = menuUUID(), val guest: String, val drink: String)

    /** Hands the menu to the first friend, or goes back to the drinks already asked for. */
    fun invite(): PartyNight = copy(stage = if (orders.isEmpty()) Stage.ordering else Stage.bar)

    /** Another round of something already served is waiting again. */
    fun order(drink: String, guest: String, words: L10n): PartyNight {
        val name = guest.trim().firstCharacters(20)
        return copy(orders = orders + Order(guest = name.ifEmpty { words.tr("{0} 号朋友", orders.size + 1) }, drink = drink), made = made - drink)
    }

    fun cancel(order: Order): PartyNight = copy(orders = orders.filterNot { it.id == order.id })

    /** Ticks a drink off, or puts it back. */
    fun toggleMade(drink: String): PartyNight = copy(made = if (drink in made) made - drink else made + drink)

    /** A drink taken off the menu takes its orders with it. */
    fun withMenu(value: DrinkMenu): PartyNight {
        val drinks = value.drinks.mapTo(mutableSetOf()) { it.id }
        return copy(menu = value, orders = orders.filter { it.drink in drinks }, made = made intersect drinks)
    }

    /** Fills the menu with these instead of what was on it. */
    fun filled(recipes: List<Recipe>, catalog: Catalog): PartyNight =
        withMenu(recipes.fold(menu.copy(drinks = emptyList())) { menu, recipe -> menu.adding(recipe, catalog) })

    /** Everyone who ordered, once each. */
    val guests: List<String> get() = orders.map { it.guest }.distinct()

    data class Round(val drink: DrinkMenu.Drink, val name: String, val orders: List<Order>) {
        val id: String get() = drink.id
        val count: Int get() = orders.size
        val snapshot: RecipeSnapshot get() = drink.snapshot.copy(servings = count)
    }

    /** The same drinks together, the light ones first. */
    fun rounds(catalog: Catalog, words: L10n): List<Round> {
        if (orders.isEmpty()) return emptyList()
        val estimator = StrengthEstimator(menu.catalog(catalog))
        val byDrink = orders.groupBy { it.drink }
        return menu.drinks.mapNotNull { drink -> byDrink[drink.id]?.let { Round(drink, menu.drinkName(drink, words), it) } }
            .sortedBy { estimator.estimate(it.drink.snapshot.recipe).abv }
    }

    /** What was really made: everything ordered, unless the host kept track. */
    fun served(catalog: Catalog, words: L10n): List<Round> =
        rounds(catalog, words).let { rounds -> if (made.isEmpty()) rounds else rounds.filter { it.id in made } }

    /** What the menu asks for that is not at home. */
    fun lacking(catalog: Catalog, pantry: Pantry): List<Ingredient> {
        val builder = MenuBuilder(menu.catalog(catalog))
        return menu.drinks.flatMap { builder.summary(it.snapshot.recipe, pantry).missing }.distinctBy { it.id }
    }

    data class Supply(val ingredient: String, val name: String, val amount: Amount)

    companion object {
        /**
         * Everything the rounds need. Summed before rounding to the reader's unit; a dash and a millilitre never become one
         * quantity. Garnishes and other optional lines are left to the recipe.
         */
        fun supplies(rounds: List<Round>, catalog: Catalog, words: L10n): List<Supply> {
            val supplies = linkedMapOf<Pair<String, AmountUnit>, Supply>()
            for (round in rounds) {
                val saved = round.drink.snapshot.ingredients
                for (line in round.drink.snapshot.recipe.items) {
                    if (line.optional) continue
                    val key = line.ingredient to line.amount.unit
                    val before = supplies[key]
                    val value = (before?.amount?.value ?: 0.0) + line.amount.value * round.count
                    supplies[key] = before?.copy(amount = Amount(value, key.second)) ?: Supply(line.ingredient,
                        (saved.firstOrNull { it.id == line.ingredient } ?: catalog[line.ingredient])?.let(words::ingredientName) ?: line.ingredient, Amount(value, key.second))
                }
            }
            return supplies.values.toList()
        }
    }
}

/** What the menu calls a drink: the reader's own name for it on this menu, or the recipe's. */
fun DrinkMenu.drinkName(drink: DrinkMenu.Drink, words: L10n): String =
    designOptions.copyFor(drink.id)?.name?.takeIf(String::isNotBlank) ?: words.recipeName(drink.snapshot.recipe)

/** Counted as a reader counts them, so an emoji is never cut in half. */
internal fun String.firstCharacters(count: Int): String {
    val edges = BreakIterator.getCharacterInstance().also { it.setText(this) }
    val end = edges.next(count)
    return if (end == BreakIterator.DONE) this else substring(0, end)
}
