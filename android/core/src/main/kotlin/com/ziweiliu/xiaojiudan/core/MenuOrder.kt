package com.ziweiliu.xiaojiudan.core

/**
 * A visit refers to the menu's drink IDs, not the mutable source recipes. Removed drinks are ignored, renamed
 * recipes keep the menu's own amounts, and an approximate top-up is never combined with a measured dose.
 */
class MenuOrder(menu: DrinkMenu, counts: Map<String, Int>) {
    data class Line(val item: DrinkMenu.Drink, val count: Int) {
        val snapshot: RecipeSnapshot get() = item.snapshot.copy(servings = count)
    }
    data class Total(val id: String, val amount: Amount, val known: Ingredient?)
    val lines = menu.drinks.mapNotNull { drink ->
        counts[drink.id]?.takeIf { it > 0 }?.let { Line(drink, it.coerceAtMost(MAX_SERVINGS)) }
    }
    val size: Int = lines.sumOf { it.count }
    // Build the list only when the host opens it. Import validation caps each menu at 100 × 100 measures.
    val totals: List<Total> by lazy {
        val ingredients = menu.ingredients.associateBy { it.id }
        val values = linkedMapOf<Pair<String, AmountUnit>, Total>()
        for (line in lines) {
            val frozen = line.item.snapshot.ingredients.associateBy { it.id }
            for (measure in line.item.snapshot.recipe.items) {
                if (measure.optional) continue
                val key = measure.ingredient to measure.amount.unit
                val old = values[key]
                val value = (old?.amount?.value ?: 0.0) + measure.amount.value * line.count
                values[key] = Total(key.first, Amount(value, key.second),
                    old?.known ?: frozen[key.first] ?: ingredients[key.first])
            }
        }
        values.values.toList()
    }

    companion object { const val MAX_SERVINGS = 12 }
}
