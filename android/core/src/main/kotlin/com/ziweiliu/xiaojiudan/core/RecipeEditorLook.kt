package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/** Direct port of Ink/Illustration/SuggestedLook.swift: volume-weighted dye absorption, haze and foam. */
object RecipeEditorLook {
    val clear = DrinkLook(colors = listOf("#EEF2EC"), opacity = .3)
    fun suggested(items: List<RecipeItem>, method: Method, catalog: Catalog): DrinkLook? {
        val liquids = items.mapNotNull { item ->
            val ingredient = catalog[item.ingredient] ?: return@mapNotNull null
            val ml = item.amount.millilitres?.takeIf { it > 0 } ?: return@mapNotNull null
            if (ingredient.kind == IngredientKind.pantry && !item.amount.unit.isMillilitres) null else ingredient to ml
        }
        val total = liquids.sumOf { it.second }; if (total <= 0) return null
        val density = DoubleArray(3); var cream = 0.0; var haze = 0.0
        for ((ingredient, ml) in liquids) {
            val color = rgb(ingredient.color); val high = color.max(); val low = color.min()
            val dyed = ingredient.kind in setOf(IngredientKind.liqueur, IngredientKind.syrup) && high > 0 && (high - low) / high > .7
            val share = ml / total; val strength = share * if (dyed) 1.5 else 1.0
            color.forEachIndexed { i, value -> density[i] += strength * -ln(max(value, .02)) }
            if (ingredient.kind == IngredientKind.dairy) cream += share
            haze += share * when (ingredient.kind) { IngredientKind.juice -> .8; IngredientKind.fruit -> .6; IngredientKind.pantry -> .5; IngredientKind.tea -> .3; IngredientKind.syrup -> .2; else -> 0.0 }
        }
        val milk = rgb("#F7F0E1")
        val mixed = density.mapIndexed { i, d -> exp(-.9 * d).let { it + (milk[i] - it) * min(cream, 1.0) } }
        val luminance = mixed[0] * .2126 + mixed[1] * .7152 + mixed[2] * .0722
        val opacity = (.35 + .55 * haze + 1.6 * cream + .5 * (1 - luminance)).coerceIn(.35, 1.0)
        val ids = liquids.flatMap { catalog.lineage(it.first.id) }.toSet()
        val layered = method == Method.layer && liquids.size > 1
        return DrinkLook(colors = if (layered) liquids.map { it.first.color } else listOf("#" + mixed.joinToString("") { "%02X".format(floor(it.coerceIn(0.0, 1.0) * 255 + .5).toInt()) }),
            layered = layered, opacity = floor(opacity * 100 + .5) / 100,
            foam = method in setOf(Method.shake, Method.whipShake) && ids.any { it in setOf("egg_white", "egg", "pineapple_juice", "espresso") },
            bubbles = liquids.any { it.first.kind == IngredientKind.soda } || ids.any { it in setOf("sparkling_wine", "beer") },
            fill = if (items.any { it.amount.unit == AmountUnit.topUp }) .86 else .8,
            layerWeights = if (layered) liquids.map { it.second / total } else null)
    }
    private fun rgb(hex: String): List<Double> = (hex.removePrefix("#").toLongOrNull(16) ?: 0x888888).let { value -> listOf((value shr 16 and 255) / 255.0, (value shr 8 and 255) / 255.0, (value and 255) / 255.0) }
}
