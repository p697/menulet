package com.ziweiliu.xiaojiudan.ui.shelf

import com.ziweiliu.xiaojiudan.core.*

/** What the card can be read in (iOS `ColourLight`): every drop keeps its place, and what a light has nothing to say about dries. */
internal enum class ColourLight(val title: String) { All("全部"), Ready("家里能调"), Mine("喝过"), Liked("喜欢"), Creations("我调的"), Zero("没有酒精") }

/**
 * One edition of the card. A drop stands for a drink, not for one of its recipes: `Recipe.colourKey` names it, so the version
 * that can be made, or the one that was saved, opens from the same place.
 */
internal class ColourLights(ready: List<DrinkSummary>, drinks: List<Recipe>, favorites: List<Recipe>, private val had: Set<String>) {
    private val made = ready.associate { it.recipe.colourKey to it.recipe }
    private val liked = favorites.distinctBy(Recipe::colourKey).associateBy(Recipe::colourKey)
    /** Every drop there is, whatever light is on. A saved drink kept off the menu still has its own. */
    val drinks: List<Recipe> = (drinks + favorites).distinctBy(Recipe::colourKey)
    private val own = this.drinks.associateBy(Recipe::colourKey)
    /** What could be made, but not in the colour it is painted in. */
    val faded: Set<String> = ready.filter { it.losesColour }.mapTo(mutableSetOf()) { it.recipe.colourKey }

    /** The drops that answer in this light; null for all of them. */
    private val answers: Map<ColourLight, Set<String>> = mapOf(
        ColourLight.Ready to made.keys.intersect(own.keys), ColourLight.Mine to had.intersect(own.keys), ColourLight.Liked to liked.keys,
        ColourLight.Creations to own.filterValues(Recipe::isPersonal).keys, ColourLight.Zero to own.filterValues(Recipe::isNonAlcoholic).keys)

    fun included(light: ColourLight): Set<String>? = answers[light]
    /** Whose paint shows. A drink that can be made, but not in its own colour, is only a ring; it is there to be held like the rest. */
    fun lit(light: ColourLight): Set<String>? = included(light)?.let { if (light == ColourLight.Ready) it - faded else it }
    fun count(light: ColourLight) = included(light)?.size ?: drinks.size

    /** The recipe a drop opens in this light, or null where it does not answer. */
    fun recipe(light: ColourLight, key: String): Recipe? {
        if (included(light)?.contains(key) == false) return null
        return when (light) { ColourLight.Ready -> made[key]; ColourLight.Liked -> liked[key]; else -> null } ?: own[key]
    }
    fun shown(light: ColourLight): List<Recipe> = drinks.mapNotNull { recipe(light, it.colourKey) }
}
