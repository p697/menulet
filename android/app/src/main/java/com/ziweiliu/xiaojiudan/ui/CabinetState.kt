package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import kotlinx.serialization.json.*
import java.util.Locale

internal enum class CabinetStock(val label: String) { HAVE("有"), LOW("快用完"), GONE("没有") }
internal data class CabinetBrand(val name: String, val stock: CabinetStock) {
    val key: String get() = name.trim().lowercase(Locale.ROOT)
}

/** A shelf represents one ingredient; stock is low only after its last full bottle is low. */
internal fun cabinetBrands(items: List<CabinetItem>): List<CabinetBrand> = items
    .groupBy { it.brand.orEmpty().trim().lowercase(Locale.ROOT) }
    .map { (_, bottles) -> CabinetBrand(bottles.first().brand.orEmpty().trim(),
        if (bottles.all { it.isRunningLow }) CabinetStock.LOW else CabinetStock.HAVE) }

/** Apply only edited brands. Unseen brands or stock changed elsewhere while this editor was open survive. */
internal fun AppState.applyCabinetBrands(ingredient: String, initial: List<CabinetBrand>, draft: List<CabinetBrand>): AppState {
    val original = initial.associateBy { it.key }
    val changes = draft.distinctBy { it.key }.filter { original[it.key] != it }
    var bottles = cabinet
    changes.forEach { brand ->
        val existing = bottles.filter { it.ingredient == ingredient && it.brand.orEmpty().trim().lowercase(Locale.ROOT) == brand.key }
        if (brand.stock == CabinetStock.GONE) bottles = bottles - existing.toSet()
        else {
            val bottle = existing.firstOrNull()?.copy(isRunningLow = brand.stock == CabinetStock.LOW)
                ?: CabinetItem(ingredient, brand = brand.name.trim().ifEmpty { null }, isRunningLow = brand.stock == CabinetStock.LOW)
            bottles = bottles - existing.toSet() + bottle
        }
    }
    return copy(cabinet = bottles)
}

internal fun cabinetDrinksLost(catalog: Catalog, owned: Set<String>, removed: Set<String>): Int {
    val matcher = Matcher(catalog)
    fun ready(ids: Set<String>) = matcher.matchAll(Pantry(ids)).filter { it.canMake }.map { it.recipe.cocktailID }.toSet()
    return (ready(owned) - ready(owned - removed)).size
}

internal data class CabinetReferenceCounts(val recipes: Int, val menus: Int, val journal: Int, val children: Int) {
    val total: Int get() = recipes + menus + journal + children
}

/** Inspect typed ingredient fields, not arbitrary note text which may happen to mention an ID. */
private fun JsonElement.refersToIngredient(id: String): Boolean = when (this) {
    is JsonArray -> any { it.refersToIngredient(id) }
    is JsonObject -> any { (key, value) ->
        (key in setOf("ingredient", "parent") && (value as? JsonPrimitive)?.contentOrNull == id) ||
            (key == "ingredients" && (value as? JsonArray)?.any { (it as? JsonObject)?.get("id")?.jsonPrimitive?.contentOrNull == id } == true) ||
            value.refersToIngredient(id)
    }
    else -> false
}

internal fun AppState.cabinetReferences(id: String) = CabinetReferenceCounts(
    personalRecipes.count { it.recipe.refersToIngredient(id) },
    drinkMenus.count { it.refersToIngredient(id) },
    journal.count { it.recipeSnapshot?.refersToIngredient(id) == true },
    customIngredients.count { it.parent == id },
)

internal fun AppState.deleteCabinetCustomIngredient(id: String): AppState {
    require(cabinetReferences(id).total == 0) { "Ingredient is still referenced" }
    return copy(customIngredients = customIngredients.filterNot { it.id == id },
        cabinet = cabinet.filterNot { it.ingredient == id }, shoppingList = shoppingList.filterNot { it.ingredient == id })
}

internal fun validCustomIngredient(name: String, percent: String): Boolean = name.trim().let {
    it.isNotEmpty() && it.codePointCount(0, it.length) <= 40 &&
        (percent.isBlank() || L10n.decimal(percent)?.let { amount -> amount in 0.0..100.0 } == true)
}

/** Same longest-term/last-occurrence rule as iOS: ginger does not become gin, coffee syrup becomes syrup. */
internal fun suggestCabinetParent(name: String, catalog: Catalog): Ingredient? {
    val text = L10n.searchKey(name)
    data class Match(val ingredient: Ingredient, val length: Int, val end: Int)
    fun latin(char: Char?) = char != null && char in 'a'..'z'
    val matches = buildList {
        catalog.ingredients.values.filter { !it.isCustom && it.id !in Catalog.stapleIDs }.forEach { ingredient ->
            (listOf(ingredient.name, ingredient.nameEn) + ingredient.aliases).forEach { raw ->
                val term = L10n.searchKey(raw)
                if (term.length >= 2) {
                    var start = text.indexOf(term)
                    while (start >= 0) {
                        val end = start + term.length
                        if (!(latin(term.firstOrNull()) && latin(text.getOrNull(start - 1))) &&
                            !(latin(term.lastOrNull()) && latin(text.getOrNull(end)))) add(Match(ingredient, term.length, end))
                        start = text.indexOf(term, start + 1)
                    }
                }
            }
        }
    }
    return matches.sortedWith(compareByDescending<Match> { it.length }.thenByDescending { it.end }.thenBy { it.ingredient.id }).firstOrNull()?.ingredient
}
