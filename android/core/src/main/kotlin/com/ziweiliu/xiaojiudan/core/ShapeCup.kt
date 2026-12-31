package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * A drink built with a ruler and a pair of compasses (iOS `ShapeCup`): every glass is circles, straight lines and flat colour,
 * light on its left half and dark on its right. Measured in shares of a highball's height; the glass stands on y = 0 with its
 * axis on x = 0. What it looks like is here, `ShapeEasel` draws it.
 */
class ShapeCup(val glass: Glassware, val ice: Ice, val garnish: List<Garnish>, colors: List<Pigment>, look: DrinkLook?, tint: (Pigment) -> Pigment = { it }) {
    /** From the bottom of the glass up. */
    val layers: List<Pigment>
    /** Coffee has a crust of its own colour, everything else a white one. */
    val foam: Pigment?
    val bubbles = look?.bubbles ?: false
    val fill = look?.fill ?: .8

    init {
        val opacity = look?.opacity ?: .8
        val clear = opacity < .45 && colors.isNotEmpty() && colors.all { it.lab.chroma < .045 && it.lab.x > .8 }
        // A drink that is almost clear keeps a hint of its own colour, the same one it has on every other page.
        val loud = colors.map { if (clear) tint(it).lab.let { c -> paint(.9, .055, c.hue / 57.3) } else loud(it, opacity > .94) }
        val low = loud.firstOrNull() ?: Pigment.of("#E8B04A"); val high = loud.lastOrNull() ?: low
        layers = when {
            clear -> listOf(deepen(low, .07, 1.15), low, pale(high))
            loud.size < 2 -> listOf(deep(low), low, pale(low))
            loud.size == 2 -> listOf(low, low.mix(high, .62), pale(high))
            else -> loud
        }
        foam = if (look?.foam != true) null else if (high.lab.x < .42) Pigment.of("#E9B776") else high.mix(milk, .8)
    }

    /** `floor` is the lowest point of the inside, and `base` the thickness of solid glass under it. */
    class Vessel(val half: Double, val tall: Double, val floor: Double, val base: Double = 0.0, val stem: Boolean = false, val foot: Double = 0.0,
                 val wall: Pigment? = null, val ring: Triple<Double, Double, Double>? = null, val rim: Double = half)

    val vessel: Vessel = when (glass) {
        Glassware.coupe -> Vessel(.33, .92, -.57, stem = true, foot = .2)
        Glassware.martini -> Vessel(.36, 1.0, -.55, stem = true, foot = .2)
        Glassware.nickAndNora -> Vessel(.225, .92, -.535, stem = true, foot = .18)
        Glassware.margarita -> Vessel(.365, .92, -.57, stem = true, foot = .2)
        Glassware.wine -> Vessel(.285, 1.04, ball(.285, .215, 1.04) + .285, stem = true, foot = .2, rim = .215)
        Glassware.snifter -> Vessel(.315, .86, ball(.315, .2, .86) + .315, stem = true, foot = .21, rim = .2)
        Glassware.flute -> Vessel(.125, 1.1, -.46, stem = true, foot = .17)
        Glassware.hurricane -> Vessel(.21, 1.06, -.18, stem = true, foot = .18)
        Glassware.rocks -> Vessel(.3, .68, 0.0, .07)
        Glassware.highball -> Vessel(.205, 1.0, 0.0, .065)
        Glassware.collins -> Vessel(.17, 1.05, 0.0, .065)
        Glassware.shot -> Vessel(.165, .5, 0.0, .1)
        Glassware.copperMug -> Vessel(.27, .66, 0.0, .05, wall = Pigment.of("#D9753B"), ring = Triple(.27, -.35, .16))
        Glassware.julep -> Vessel(.25, .78, 0.0, .05, wall = Pigment.of("#B9C6CC"))
        Glassware.teacup -> Vessel(.32, .45, -.1, foot = .16, wall = milk, ring = Triple(.31, -.33, .1))
        Glassware.irishCoffee -> Vessel(.19, .92, -.23, stem = true, foot = .19, ring = Triple(.175, -.66, .13))
        Glassware.tiki -> Vessel(.237, .88, 0.0, rim = .2)
    }

    /** What hangs on the rim. */
    sealed class Piece(val side: Double, val top: Double) {
        class Slice(val rind: Pigment, val flesh: Pigment, val part: Part) : Piece(if (part == Part.whole) .07 else .05, if (part == Part.half) .135 else .15)
        class Peel(val color: Pigment) : Piece(.085, .17)
        class Balls(val colors: List<Pigment>) : Piece(.08, .17)
        class Leaves(val color: Pigment) : Piece(.05, .25)
        data object Crust : Piece(.02, .02)
        data object Pineapple : Piece(.07, .3)
        data object Umbrella : Piece(.12, .24)
        class Stick(val color: Pigment) : Piece(.1, .24)
        class Flower(val petal: Pigment, val heart: Pigment) : Piece(.06, .13)
        data object Berry : Piece(.06, .12)
    }
    enum class Part { whole, half, quarter }

    /** Two at most, one on each side; what floats or is not a shape of its own is drawn elsewhere. */
    val hung: List<Piece> = garnish.mapNotNull(::piece).take(2)

    /** Half the width at the widest, and the height, without what hangs on the rim. */
    val half = max(vessel.half, vessel.foot)
    val tall = vessel.tall
    /** How far a handle or a garnish reaches beyond that. */
    val left: Double; val right: Double; val top: Double

    init {
        val v = vessel
        var left = 0.0; var right = v.ring?.let { it.first + it.third + .03 - v.half } ?: 0.0
        var top = if (ice == Ice.hot) .2 else if (ice == Ice.crushed && v.wall != null) .08 else 0.0
        hung.forEachIndexed { i, piece ->
            val over = max(0.0, v.rim + piece.side - v.half)
            if (i == 0) right = max(right, over) else left = max(left, over)
            top = max(top, piece.top)
        }
        this.left = left; this.right = right; this.top = top
    }

    companion object {
        val ink = Pigment.of("#15161B"); val cream = Pigment.of("#F6EBD6"); val milk = Pigment.of("#FFF6E2")
        val red = Pigment.of("#E23A24"); val green = Pigment.of("#2F9E5B"); val yellow = Pigment.of("#F7C22E")

        /** What is drawn on `ground` so that it shows. */
        fun line(ground: Pigment): Pigment = if (ground.lab.x < .66) cream else ink
        /** Empty glass, on whatever is behind it. */
        fun clear(ground: Pigment): Pigment = ground.mix(Pigment.of("#F4F8F4"), if (ground.lab.x < .5) .8 else .62)

        /** The middle of a ball of radius `r` whose top is cut off at `mouth`. */
        fun ball(r: Double, mouth: Double, tall: Double) = -tall + sqrt(r * r - mouth * mouth)

        /** OKLab with its own weight for blue, .0515. `Pigment.lab` has .0815 there on purpose, which turns pale greens to gold after a few steps. */
        private fun lab(color: Pigment): Lab {
            fun linear(v: Double) = if (v <= .04045) v / 12.92 else ((v + .055) / 1.055).pow(2.4)
            val r = linear(color.r); val g = linear(color.g); val b = linear(color.b)
            val l = cbrt(.4122 * r + .5363 * g + .0515 * b); val m = cbrt(.2119 * r + .6807 * g + .1074 * b); val s = cbrt(.0883 * r + .2817 * g + .63 * b)
            return Lab(.2105 * l + .7936 * m - .0041 * s, 1.978 * l - 2.4286 * m + .4506 * s, .0259 * l + .7828 * m - .8087 * s)
        }
        private fun paint(light: Double, chroma: Double, hue: Double) = Lab(light, cos(hue) * chroma, sin(hue) * chroma).pigment()

        private fun loud(color: Pigment, solid: Boolean): Pigment {
            val c = lab(color); val chroma = c.chroma; val hue = atan2(c.z, c.y)
            // Pale ones become the pale of a printed poster unless they are cream through and through, and browns let the light in.
            val wanted = if (c.x > .84) (if (solid) max(.085, chroma * 2) else max(.13, chroma * 1.85)) else min(.215, max(chroma, min(chroma * 1.55, .18)))
            // A pale drink with lime in it is greener than it is yellow, or every sour would look the same.
            val lime = if (c.x > .84 && hue >= 1.69 && hue < 2.4) max(hue, min(2.14, 1.69 + (hue - 1.69) * 1.75)) else hue
            return paint(if (c.x < .62 && c.x > .36) c.x + .05 else min(c.x, .92), wanted, lime)
        }
        /** Darker without going dull: yellow leans to gold on the way down, or it would turn to mustard, and lime to leaves. */
        private fun deepen(color: Pigment, by: Double, louder: Double): Pigment {
            val c = lab(color); val hue = atan2(c.z, c.y); val yellow = max(0.0, 1 - abs(hue - 1.6) / .5) * min(1.0, c.chroma / .13)
            val lime = if (hue >= 1.72 && hue < 2.4) min(1.0, (hue - 1.72) / .12) else 0.0
            return paint(max(.1, c.x - by * (1 - yellow * .3)), c.chroma * (louder + max(yellow, lime) * .1), hue - yellow * .16 * (1 - lime) + lime * .1)
        }
        private fun deep(color: Pigment) = deepen(color, .09, if (color.lab.x > .8) 1.22 else 1.04)
        private fun pale(color: Pigment): Pigment { val c = lab(color); return Lab(min(.955, c.x + .05), c.y * .92, c.z * .92).pigment() }
        /** The half of the glass that is turned away from the light. */
        fun shade(color: Pigment): Pigment = deepen(color, color.lab.x * .13, 1.08)

        private fun piece(kind: Garnish): Piece? {
            fun c(hex: String) = Pigment.of(hex)
            val lime = c("#57A639"); val orange = c("#F2871D"); val pulp = c("#FFE07A"); val limes = c("#CFE38A"); val oranges = c("#FFB84D")
            return when (kind) {
                Garnish.lemonWheel -> Piece.Slice(yellow, pulp, Part.whole)
                Garnish.limeWheel -> Piece.Slice(lime, limes, Part.whole)
                Garnish.orangeWheel -> Piece.Slice(orange, oranges, Part.whole)
                Garnish.cucumber -> Piece.Slice(c("#2F7D46"), c("#D3EBB4"), Part.whole)
                Garnish.orangeSlice -> Piece.Slice(orange, oranges, Part.half)
                Garnish.grapefruitSlice -> Piece.Slice(c("#F2A03D"), c("#F47C6C"), Part.half)
                Garnish.appleSlice -> Piece.Slice(red, milk, Part.half)
                Garnish.passionFruit -> Piece.Slice(c("#6B2A55"), yellow, Part.half)
                Garnish.lemonWedge -> Piece.Slice(yellow, pulp, Part.quarter)
                Garnish.limeWedge -> Piece.Slice(lime, limes, Part.quarter)
                Garnish.lemonTwist -> Piece.Peel(yellow)
                Garnish.limeTwist -> Piece.Peel(lime)
                Garnish.orangeTwist -> Piece.Peel(orange)
                Garnish.grapefruitTwist -> Piece.Peel(c("#F47C6C"))
                Garnish.chili -> Piece.Peel(red)
                Garnish.cherry -> Piece.Balls(listOf(red))
                Garnish.olive -> Piece.Balls(List(2) { c("#9DAF3C") })
                Garnish.onion -> Piece.Balls(List(2) { milk })
                Garnish.lychee -> Piece.Balls(listOf(c("#F7C9CC")))
                Garnish.berries -> Piece.Balls(listOf(c("#7B2A63"), c("#C4305A")))
                Garnish.grapes -> Piece.Balls(List(2) { c("#7B4A8C") })
                Garnish.candiedGinger -> Piece.Balls(listOf(c("#E3A63C")))
                Garnish.strawberry -> Piece.Berry
                Garnish.mint, Garnish.basil, Garnish.coriander, Garnish.rosemary -> Piece.Leaves(green)
                Garnish.celery -> Piece.Stick(c("#8CBF4B"))
                Garnish.cinnamon -> Piece.Stick(c("#9A5227"))
                Garnish.pineapple -> Piece.Pineapple
                Garnish.umbrella -> Piece.Umbrella
                Garnish.flower -> Piece.Flower(c("#F08FB0"), yellow)
                Garnish.jasmine -> Piece.Flower(milk, yellow)
                Garnish.saltRim, Garnish.sugarRim -> Piece.Crust
                Garnish.coffeeBeans, Garnish.nutmeg -> null
            }
        }
    }
}
