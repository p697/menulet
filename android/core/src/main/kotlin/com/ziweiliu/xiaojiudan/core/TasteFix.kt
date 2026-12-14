package com.ziweiliu.xiaojiudan.core

import kotlin.math.floor

object TasteFix {
    enum class Verdict { tooSour, tooSweet, tooStrong, justRight }
    enum class Vessel { shaker, mixingGlass, glass }
    sealed interface Remedy {
        data class Add(val ingredient: String, val perGlass: Double): Remedy
        data class MixLonger(val seconds: Int): Remedy
    }
    data class Fix(val verdict: Verdict, val remedy: Remedy?)
    data class Change(val ingredient: String, val before: Amount?, val after: Amount)
    fun fixes(recipe: Recipe, catalog: Catalog, vessel: Vessel): List<Fix> {
        if (recipe.method in setOf(Method.layer, Method.blend, Method.whipShake) || recipe.ice == Ice.hot || recipe.glass == Glassware.shot || recipe.items.any { catalog[it.ingredient]?.kind == IngredientKind.dairy }) return emptyList()
        val liquid = recipe.items.filter { it.amount.unit.isMillilitres }
        val sour = liquid.filter { it.amount.unit == AmountUnit.ml && catalog.lineage(it.ingredient).any { level -> level in setOf("lime_juice", "lemon_juice", "grapefruit_juice") } }.maxByOrNull { it.amount.value }
        val sweet = liquid.filter { it.amount.unit == AmountUnit.ml && catalog[it.ingredient]?.kind == IngredientKind.syrup && it.ingredient != "sour_mix" }.maxByOrNull { it.amount.value }
        val fixes = mutableListOf<Fix>()
        if (sour != null) {
            val moreSweet = maxOf(5.0, floor((sweet?.amount?.value ?: 0.0) / 4 / 2.5 + 0.5) * 2.5)
            fixes += Fix(Verdict.tooSour, Remedy.Add(sweet?.ingredient ?: "simple_syrup", moreSweet))
            fixes += Fix(Verdict.tooSweet, Remedy.Add(sour.ingredient, 5.0))
        }
        if (!recipe.isNonAlcoholic) {
            val remedy = when (vessel) {
                Vessel.shaker -> Remedy.MixLonger(5)
                Vessel.mixingGlass -> Remedy.MixLonger(10)
                Vessel.glass -> liquid.filter { it.ingredient != sour?.ingredient && catalog[it.ingredient]?.kind in setOf(IngredientKind.soda, IngredientKind.juice, IngredientKind.tea) }
                    .maxByOrNull { it.amount.value }?.let { Remedy.Add(it.ingredient, 30.0) }
                    ?: if (recipe.ice == Ice.none) null else Remedy.MixLonger(10)
            }
            remedy?.let { fixes += Fix(Verdict.tooStrong, it) }
        }
        return if (fixes.isEmpty()) emptyList() else fixes + Fix(Verdict.justRight, null)
    }
    fun changes(base: List<RecipeItem>, made: List<RecipeItem>): List<Change> = made.mapNotNull { item ->
        val before = base.firstOrNull { it.ingredient == item.ingredient }?.amount
        if (before == item.amount) null else Change(item.ingredient, before, item.amount)
    }
}

fun RecipeSnapshot.withItems(items: List<RecipeItem>, catalog: Catalog): RecipeSnapshot {
    if (items == recipe.items) return this
    val known = catalog(catalog)
    return copy(recipe = recipe.copy(items = items, versionWasAdjusted = true, coastMix = recipe.retainedMix(items)), ingredients = items.mapNotNull { known[it.ingredient] })
}

fun RecipeSnapshot.tasted(remedies: List<TasteFix.Remedy>, catalog: Catalog): RecipeSnapshot {
    val items = recipe.items.toMutableList()
    remedies.filterIsInstance<TasteFix.Remedy.Add>().forEach { remedy ->
        val index = items.indexOfFirst { it.ingredient == remedy.ingredient && it.amount.unit.isMillilitres }
        if (index >= 0) { val item = items[index]; items[index] = item.copy(amount = item.amount.copy(value = item.amount.value + remedy.perGlass)) }
        else items += RecipeItem(remedy.ingredient, Amount(remedy.perGlass, AmountUnit.ml))
    }
    return withItems(items, catalog)
}
