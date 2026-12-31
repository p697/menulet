package com.ziweiliu.xiaojiudan.core

import kotlin.math.hypot

/**
 * Whether what stands in for something here takes the drink's own colour away (iOS `SwapColour`): Blue Curaçao is what makes a
 * drink blue, and triple sec in its place does not. The two are of clearly different colours, the picture is closer to the one
 * that is missing, and there is enough of it to be seen.
 */
fun RecipeMatch.losesColour(catalog: Catalog): Boolean {
    val look by lazy(LazyThreadSafetyMode.NONE) { recipe.look.colors.map { Pigment.of(it).shade() } }
    return lines.any { line ->
        val stand = (line.status as? LineStatus.Substitute)?.owned ?: return@any false
        val asked = catalog[line.item.ingredient] ?: return@any false
        val used = catalog[stand] ?: return@any false
        // Fruit and herbs are drawn in their skin, which says nothing about their juice.
        if (used.kind == IngredientKind.fruit || used.kind == IngredientKind.herb || (line.item.amount.millilitres ?: 0.0) < 10) return@any false
        val from = Pigment.of(asked.color).shade(); val to = Pigment.of(used.color).shade()
        fun away(shade: Lab) = look.minOfOrNull { it.distance(shade) } ?: 0.0
        from.distance(to) > .3 && away(from) < away(to)
    }
}

private fun Lab.distance(to: Lab) = hypot(x - to.x, hypot(y - to.y, z - to.z))
