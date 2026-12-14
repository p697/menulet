package com.ziweiliu.xiaojiudan.ui.coast

import com.ziweiliu.xiaojiudan.core.BarPigment
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import kotlin.math.*

/**
 * The authored ledger owns all quantities. Optical density follows the actual mix in the vessel.
 * Resolve its final colour into the recipe's canonical wash once the last ingredient is present.
 */
internal class FilmPigment(private val board: MixingStoryboard) {
    private val look = board.drink.look
    private val chips = look.colors.map(::hue)
    private val dyes = board.ingredients.map { item ->
        val value = hue(item.color)
        val potency = when (item.identity) {
            "campari", "grenadine", "espresso", "coffee_liqueur", "blue_curacao" -> 1.6
            "vodka", "soda_water", "gin", "white_rum" -> .21
            else -> .85
        }
        DoubleArray(3) { i -> -ln(max(.045, (value shr (16 - 8 * i) and 255) / 255.0)) * potency }
    }
    private val bubbles = board.ingredients.indices.filter { board.ingredients[it].identity in fizzy }
    private val top = board.beats.asReversed().firstNotNullOfOrNull { (it.action as? Action.Float)?.index }
    private val bottom = top?.takeIf { board.ingredients[it].identity == "grenadine" }
    private val total = board.frame(board.duration).liquids.sumOf { it.serving }.coerceAtLeast(1.0)
    private val foamIndex = board.ingredients.indexOfLast { it.identity == "soda_water" }

    fun head(f: MixingStoryboard.Frame): Float {
        if (look.foamRise <= 0.0 || f.strained < .995 || foamIndex < 0) return 0f
        return smooth((f.amounts[foamIndex].toFloat() - .11f) / .89f)
    }

    fun glass(f: MixingStoryboard.Frame, mixing: Boolean = false): BarPigment {
        var volume = 0.0
        var red = 0.0
        var green = 0.0
        var blue = 0.0
        for (i in f.liquids.indices) {
            val amount = if (mixing) f.liquids[i].mixing else f.liquids[i].serving
            volume += amount
            if (amount <= 0) continue
            val dye = dyes[i]
            red += dye[0] * amount
            green += dye[1] * amount
            blue += dye[2] * amount
        }
        val part = (volume / total).coerceIn(0.0, 1.0)
        val settled = smooth(((part - .66) / .34).toFloat()).toDouble()
        val layer = if (!mixing && top != null) f.liquids[top].serving else 0.0
        val edge = when {
            layer > 0 -> if (bottom != null) (layer / volume).pow(.62) else 1.0 - layer / volume
            !mixing && look.layered && chips.size > 1 && top == null ->
                (look.layerWeights?.firstOrNull() ?: .48) * settled
            else -> 0.0
        }
        fun channel(density: Double, bit: Int, target: Int): Int {
            val raw = 249 * exp(-density / max(.001, volume))
            return ((raw * (1 - settled) + (target shr bit and 255) * settled).roundToInt() shl bit)
        }
        fun mix(target: Int) = channel(red, 16, target) or channel(green, 8, target) or channel(blue, 0, target)
        val sparkling = !mixing && look.bubbles &&
            (if (bubbles.isEmpty()) part > .88 else bubbles.any { f.liquids[it].serving > 0 })
        val fill = if (mixing) (volume / 190.0).coerceAtMost(.86) else (part * look.fill).coerceIn(0.0, .96)
        return BarPigment(mix(chips.last()), mix(chips.first()), edge, fill, sparkling, look.opacity)
    }

    companion object {
        private fun hue(value: String) = value.removePrefix("#").toIntOrNull(16) ?: 0xEAE4C4
        private val fizzy = setOf("soda_water", "tonic_water", "cola", "beer", "ginger_beer", "ginger_ale",
            "champagne", "prosecco", "sparkling_water", "sparkling_wine")
    }
}
