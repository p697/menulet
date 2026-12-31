package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/** A colour by how light it is, how strong, and its hue in degrees (iOS `DrinkVoice`). */
class DrinkVoice(val light: Double, val strength: Double, hue: Double) {
    val hue = (hue + 720) % 360

    constructor(lab: Lab) : this(lab.x, lab.chroma, Math.toDegrees(atan2(lab.z, lab.y)))
    constructor(color: Pigment) : this(color.oklab)

    val lab get() = Lab(light, strength * cos(Math.toRadians(hue)), strength * sin(Math.toRadians(hue)))
    val color get() = lab.pigment()

    fun with(light: Double = this.light, strength: Double = this.strength, hue: Double = this.hue) = DrinkVoice(light, strength, hue)

    /** Almost clear or milky, and almost black: a glass that has a hue but hardly any colour. */
    val pale get() = light > .8 && strength < .075
    val dark get() = light < .42 && strength < .07

    /**
     * The hue a drink is painted in, in every style and wherever it stands on the menu: the one in its glass. Of the greenish ones the
     * clearest are a little cooler, or a martini would be the green of a margarita.
     */
    val painted get() = if (pale && hue >= 105 && hue < 150) hue + 14 * max(0.0, 1 - strength / .05) else hue

    /** How a page turns the colour of a drink into paint. Only how light and how strong it gets is up to the page. */
    class Taste(val light: ClosedFloatingPointRange<Double>, val lift: Double, val strength: ClosedFloatingPointRange<Double>, val gain: Double, val dark: Pair<Double, Double>)

    fun painted(taste: Taste): DrinkVoice = when {
        // The clearer the drink, the thinner its paint. Yellow is only yellow while it is light.
        pale -> DrinkVoice(.90 - strength * (if (hue < 107) .9 else 1.8), .06 + strength * 1.6, painted)
        dark -> DrinkVoice(taste.dark.first, taste.dark.second, hue)
        else -> DrinkVoice((light + taste.lift).coerceIn(taste.light), (strength * taste.gain).coerceIn(taste.strength), hue)
    }

    companion object {
        /** How far apart two hues are, in degrees. */
        fun turn(a: Double, b: Double) = abs((a - b + 540) % 360 - 180)
    }
}

/** The clearest colour in the glass. */
val PrintDrink.voice: DrinkVoice get() = colors.map(::DrinkVoice).maxByOrNull { it.strength } ?: DrinkVoice(.9, .03, 80.0)
