package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * How far a glass reaches to either side at every height (iOS `CupOutline` and `CurtainCup`), so that glasses can stand close and a name
 * beside a stem. In shares of the painted part of its picture, from the top down; a row with nothing in it has no sides.
 */
class CupOutline(val sides: List<ClosedFloatingPointRange<Double>?>, /** The middle of its foot, and how wide that is. */ val axis: Double, val stance: Double, /** The drink itself, without what hangs on the rim. */ val color: Pigment,
                 /** How it is held. */ val grip: Grip = Grip(.4, .1, .1)) {
    /** Half its rim in shares of its width, and in shares of its height how far down that lies and the highest thing over its middle, where a thread comes down. */
    class Grip(val half: Double, val rim: Double, val crown: Double)

    /** Its left and right ends between two heights, when it stands in `box`; null above and below it. */
    fun reach(box: MenuRect, from: Double, to: Double): ClosedFloatingPointRange<Double>? {
        val step = box.height / ROWS; val first = max(0, ceil((from - box.y) / step - 1).toInt()); val last = min(ROWS - 1, floor((to - box.y) / step).toInt())
        var left = Double.MAX_VALUE; var right = -Double.MAX_VALUE
        for (row in first..last) sides[row]?.let { left = min(left, it.start); right = max(right, it.endInclusive) }
        return if (left > right) null else box.x + box.width * left..box.x + box.width * right
    }

    fun touches(other: CupOutline, box: MenuRect, otherBox: MenuRect, gap: Double): Boolean {
        if (box.x - gap >= otherBox.right || box.right + gap <= otherBox.x || box.y - gap >= otherBox.bottom || box.bottom + gap <= otherBox.y) return false
        return sides.withIndex().any { (row, side) ->
            val top = box.y + box.height * row / ROWS; val ends = other.reach(otherBox, top - gap, top + box.height / ROWS + gap)
            side != null && ends != null && box.x + box.width * side.start < ends.endInclusive + gap && box.x + box.width * side.endInclusive > ends.start - gap
        }
    }

    companion object {
        const val ROWS = 48
        private val known = HashMap<CupShape, CupOutline>()

        fun of(drink: PrintDrink): CupOutline = drink.cut?.let { it.shape ?: return CupOutline(List(ROWS) { 0.0..1.0 }, .5, .6, drink.colors.first()) }
            ?.let { shape -> synchronized(known) { known.getOrPut(shape) { read(shape) } } } ?: built(drink)

        private fun read(shape: CupShape): CupOutline {
            fun place(letter: Char) = (if (letter >= 'a') letter - 'a' + 26 else letter - 'A') / ROWS.toDouble()
            return CupOutline(shape.rows.chunked(2).map { if (it == "--") null else place(it[0])..place(it[1]) }, shape.axis, shape.stance, Pigment.of(shape.color),
                shape.grip.takeIf { it.size == 3 }?.let { (half, rim, crown) -> Grip(half, rim, crown) } ?: Grip(.4, .1, .1))
        }

        /** Nobody painted it, so it is built with a ruler and a pair of compasses. */
        private fun built(drink: PrintDrink): CupOutline {
            val cup = ShapeCup(drink.glass, drink.ice, drink.garnish, drink.colors, drink.look); val wide = cup.half * 2 + cup.left + cup.right; val tall = cup.tall + cup.top; val middle = (cup.left + cup.half) / wide
            fun side(half: Double) = (middle - half / wide).coerceIn(0.0, 1.0)..(middle + half / wide).coerceIn(0.0, 1.0)
            val foot = if (cup.vessel.foot > 0) cup.vessel.foot else cup.half; val bowl = -cup.vessel.floor
            return CupOutline(List(ROWS) { row ->
                val up = tall * (1 - (row + .5) / ROWS)
                when {
                    up > cup.tall * .8 -> 0.0..1.0
                    !cup.vessel.stem || up > bowl -> side(cup.half)
                    else -> side(if (up < cup.tall * .11) foot else .04)
                }
            }, middle, foot * 2 / wide, drink.colors.first().mix(drink.colors.last(), .4),
                // What hangs on the rim hangs at its sides; only steam and heaped ice stand over the middle.
                Grip(cup.vessel.rim / wide, cup.top / tall, if (drink.ice == Ice.hot || drink.ice == Ice.crushed && cup.vessel.wall != null) 0.0 else cup.top / tall))
        }
    }
}
