package com.ziweiliu.xiaojiudan.core

import kotlin.math.ceil

object PartyPrep {
    data class Drink(val recipe: Recipe, val servings: Int) { val id: String get() = recipe.id }
    data class Line(val id: String, val ingredient: Ingredient, val amount: Amount, val missing: Boolean,
                    val runningLow: Boolean, val consumable: Boolean, val substituted: Boolean, val grams: Double?) {
        val shouldBuy: Boolean get() = missing || runningLow || consumable
    }
    data class Plan(val guests: Int, val perGuest: Int, val drinks: List<Drink>, val ingredients: List<Line>,
                    val iceKG: Double, val icePounds: Int, val syrupWaterML: Double) {
        val shopping: List<Line> get() = ingredients.filter { it.shouldBuy }
    }
    private data class Need(val ingredient: Ingredient, var amount: Double, val unit: AmountUnit, var missing: Boolean,
                            var low: Boolean, val consumable: Boolean, var substituted: Boolean, val grams: Boolean)
    fun plan(recipes: List<Recipe>, guests: Int, perGuest: Int, pantry: Pantry, catalog: Catalog,
             alcoholFreeGuests: Int = 0, runningLow: Set<String> = emptySet()): Plan {
        val count = guests.coerceIn(1, 200); val each = perGuest.coerceIn(1, 3)
        val unique = recipes.distinctBy { it.cocktailID }
        val alcohol = unique.filterNot { it.isNonAlcoholic }.take(3)
        val zero = unique.firstOrNull { it.isNonAlcoholic }
        val zeroGuests = if (zero == null) 0 else alcoholFreeGuests.coerceIn(0, count)
        val total = (count - zeroGuests) * each
        val drinks = alcohol.mapIndexedNotNull { index, recipe ->
            val servings = total / alcohol.size + if (index < total % alcohol.size) 1 else 0
            if (servings > 0) Drink(recipe, servings) else null
        }.toMutableList()
        if (zero != null && zeroGuests > 0) drinks += Drink(zero, zeroGuests * each)
        val matcher = Matcher(catalog); val pantryIndex = matcher.index(pantry)
        val needs = mutableMapOf<String, Need>(); var syrupWater = 0.0; var ice = 0.0
        val fruits = mapOf("lemon_juice" to "lemon", "lime_juice" to "lime", "orange_juice" to "orange", "grapefruit_juice" to "grapefruit")
        for (drink in drinks) {
            val recipe = drink.recipe; val servings = drink.servings.toDouble()
            val mixingIce = if (recipe.method in setOf(Method.shake, Method.stir, Method.whipShake)) 0.18 else 0.0
            val servingIce = when (recipe.ice) { Ice.none, Ice.hot -> 0.0; Ice.crushed -> 0.25; else -> 0.16 }
            ice += (mixingIce + servingIce) * servings * 1.2
            val preparation = recipe.copy(items = recipe.items + garnishItems(recipe, catalog))
            for (line in matcher.match(preparation, pantryIndex).lines) {
                val original = line.item; val base = catalog[original.ingredient] ?: continue
                if (!original.amount.value.isFinite() || original.amount.value <= 0 || original.amount.value > 10000) continue
                var ingredient = base; var amount = original.amount.value * servings; var unit = original.amount.unit
                var missing = false; var substitute = false; var grams = false
                when (val status = line.status) {
                    is LineStatus.Have -> ingredient = catalog[status.owned] ?: base
                    is LineStatus.Substitute -> {
                        val owned = catalog[status.owned]
                        if (owned?.kind == base.kind && base.kind in setOf(IngredientKind.spirit, IngredientKind.wine, IngredientKind.juice, IngredientKind.soda)) {
                            ingredient = owned; substitute = true
                        } else missing = true
                    }
                    else -> missing = true
                }
                val fruitID = fruits[original.ingredient]; val fruit = fruitID?.let { catalog[it] }; val yield = fruit?.yieldML
                val ml = original.amount.millilitres
                if (fruit != null && yield != null && yield.isFinite() && yield > 0 && ml != null && original.ingredient !in pantry.owned) {
                    ingredient = fruit; amount = ml * servings * 1.2 / yield; unit = AmountUnit.piece
                    missing = !pantry.contains(fruit.id); substitute = false
                } else if (ingredient.yieldML != null && unit in setOf(AmountUnit.piece, AmountUnit.slice, AmountUnit.wedge)) {
                    if (unit != AmountUnit.piece) amount /= 4
                    amount *= 1.2; unit = AmountUnit.piece
                } else if (original.ingredient == "simple_syrup" && "simple_syrup" !in pantry.owned && catalog["sugar"] != null && ml != null) {
                    ingredient = catalog["sugar"]!!; amount = ml * servings * 0.62; unit = AmountUnit.ml; grams = true
                    syrupWater += amount; missing = !pantry.contains("sugar"); substitute = false
                } else if (ml != null && base.kind != IngredientKind.pantry) { amount = ml * servings; unit = AmountUnit.ml }
                if (ingredient.id == "sugar" && !grams && unit in setOf(AmountUnit.tsp, AmountUnit.barspoon, AmountUnit.cube, AmountUnit.piece)) {
                    amount *= 4; grams = true; unit = AmountUnit.ml
                }
                val consumable = ingredient.kind in setOf(IngredientKind.juice, IngredientKind.fruit, IngredientKind.herb, IngredientKind.soda, IngredientKind.dairy) || Batch.sparkling(ingredient.id, catalog) || grams
                val key = ingredient.id + ":" + if (grams) "grams" else unit.name
                val existing = needs[key]
                if (existing == null) needs[key] = Need(ingredient, amount, unit, missing, ingredient.id in runningLow, consumable, substitute, grams)
                else { existing.amount += amount; existing.missing = existing.missing || missing; existing.low = existing.low || ingredient.id in runningLow; existing.substituted = existing.substituted || substitute }
            }
        }
        val rows = needs.toSortedMap().map { (key, need) -> Line(key, need.ingredient,
            Amount(if (need.unit == AmountUnit.piece) ceil(need.amount) else need.amount, need.unit), need.missing, need.low, need.consumable, need.substituted,
            if (need.grams) ceil(need.amount) else null) }
        val pounds = ceil(ice * 2.20462).toInt()
        val bagged = when { pounds == 0 -> 0; pounds <= 7 -> 7; pounds <= 10 -> 10; else -> ((pounds + 19) / 20) * 20 }
        return Plan(count, each, drinks, rows, ceil(ice * 2) / 2, bagged, syrupWater)
    }
    private fun garnishItems(recipe: Recipe, catalog: Catalog): List<RecipeItem> {
        val explicit = recipe.items.map { it.ingredient }.toMutableSet()
        return recipe.garnish.mapNotNull { garnish ->
            val pair: Pair<String, Amount>? = when (garnish) {
                Garnish.lemonWheel, Garnish.lemonWedge, Garnish.lemonTwist -> "lemon" to Amount(1.0, AmountUnit.slice)
                Garnish.limeWheel, Garnish.limeWedge, Garnish.limeTwist -> "lime" to Amount(1.0, AmountUnit.slice)
                Garnish.orangeWheel, Garnish.orangeSlice, Garnish.orangeTwist -> "orange" to Amount(1.0, AmountUnit.slice)
                Garnish.grapefruitSlice, Garnish.grapefruitTwist -> "grapefruit" to Amount(1.0, AmountUnit.slice)
                Garnish.cherry -> "cocktail_cherry" to Amount(1.0, AmountUnit.piece)
                Garnish.olive -> "olives" to Amount(1.0, AmountUnit.piece)
                Garnish.mint -> "mint" to Amount(1.0, AmountUnit.sprig)
                Garnish.basil -> "basil" to Amount(1.0, AmountUnit.sprig)
                Garnish.coriander -> "cilantro" to Amount(1.0, AmountUnit.sprig)
                Garnish.chili -> "chili" to Amount(1.0, AmountUnit.piece)
                Garnish.passionFruit -> "passion_fruit" to Amount(0.5, AmountUnit.piece)
                Garnish.grapes -> "grapes" to Amount(3.0, AmountUnit.piece)
                Garnish.rosemary -> "rosemary" to Amount(1.0, AmountUnit.sprig)
                Garnish.cucumber -> "cucumber" to Amount(1.0, AmountUnit.slice)
                Garnish.strawberry -> "strawberry" to Amount(1.0, AmountUnit.piece)
                Garnish.pineapple -> "pineapple" to Amount(1.0, AmountUnit.wedge)
                Garnish.appleSlice -> "apple" to Amount(1.0, AmountUnit.slice)
                Garnish.lychee -> "lychee" to Amount(1.0, AmountUnit.piece)
                Garnish.cinnamon -> "cinnamon" to Amount(1.0, AmountUnit.piece)
                Garnish.nutmeg -> "nutmeg" to Amount(1.0, AmountUnit.pinch)
                Garnish.saltRim -> "salt" to Amount(1.0, AmountUnit.pinch)
                Garnish.sugarRim -> "sugar" to Amount(1.0, AmountUnit.pinch)
                else -> null
            }
            pair?.takeIf { catalog[it.first] != null && explicit.add(it.first) }?.let { RecipeItem(it.first, it.second, optional = true) }
        }
    }
}
