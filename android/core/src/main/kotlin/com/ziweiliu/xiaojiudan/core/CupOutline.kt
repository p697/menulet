package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * How far a glass reaches to either side at every height (iOS `CupOutline`), so a name can stand close beside a stem. Read off what is
 * known of the drink and its glass and not off the picture: a page is composed before any picture is opened. Where it is not known, the
 * glass is as wide as its picture.
 */
class CupOutline private constructor(private val sides: List<ClosedFloatingPointRange<Double>>) {
    /** Its left and right ends between two heights, when it stands in `box`; null above and below it. */
    fun reach(box: MenuRect, from: Double, to: Double): ClosedFloatingPointRange<Double>? {
        val step = box.height / ROWS; val first = max(0, ceil((from - box.y) / step - 1).toInt()); val last = min(ROWS - 1, floor((to - box.y) / step).toInt())
        if (first > last) return null
        val rows = sides.subList(first, last + 1)
        return box.x + box.width * rows.minOf { it.start }..box.x + box.width * rows.maxOf { it.endInclusive }
    }

    fun touches(other: CupOutline, box: MenuRect, otherBox: MenuRect, gap: Double): Boolean {
        if (box.x - gap >= otherBox.right || box.right + gap <= otherBox.x || box.y - gap >= otherBox.bottom || box.bottom + gap <= otherBox.y) return false
        return sides.withIndex().any { (row, side) ->
            val top = box.y + box.height * row / ROWS; val ends = other.reach(otherBox, top - gap, top + box.height / ROWS + gap)
            ends != null && box.x + box.width * side.start < ends.endInclusive + gap && box.x + box.width * side.endInclusive > ends.start - gap
        }
    }

    companion object {
        private const val ROWS = 48
        private val whole = 0.0..1.0
        private val handled = setOf(Glassware.copperMug, Glassware.teacup, Glassware.irishCoffee)
        private val stemmed = setOf(Glassware.coupe, Glassware.martini, Glassware.wine, Glassware.flute, Glassware.nickAndNora, Glassware.margarita, Glassware.snifter)

        fun of(drink: PrintDrink): CupOutline {
            if (drink.glass in handled) return CupOutline(List(ROWS) { whole })
            val cut = drink.cut ?: return built(drink); val box = drink.box; val wide = box.right - box.left; val tall = box.foot - box.top
            val widest = cut.profile.mapNotNull { it.getOrNull(1) }.maxOrNull()?.div(100) ?: return CupOutline(List(ROWS) { whole })
            fun side(middle: Double, half: Double) = ((middle - half - box.left) / wide).coerceIn(0.0, 1.0)..((middle + half - box.left) / wide).coerceIn(0.0, 1.0)
            return CupOutline(List(ROWS) { row ->
                val at = box.top + tall * (row + .5) / ROWS
                when {
                    // Garnish and straws have the air over the drink to themselves.
                    at <= box.surface -> whole
                    at < box.floor -> side(cut.middle(at * 100) / 100, (if (drink.glass in stemmed) cut.halfWidth(at * 100) / 100 else widest) * 1.05 + .012)
                    drink.glass in stemmed -> side(box.cx, widest * if (at > box.foot - tall * .11) .72 else .16)
                    else -> side(box.cx, widest * 1.05 + .012)
                }
            })
        }

        /** Nobody painted it, so it is built with a ruler and a pair of compasses. */
        private fun built(drink: PrintDrink): CupOutline {
            val cup = ShapeCup(drink.glass, drink.ice, drink.garnish, drink.colors, drink.look); val wide = cup.half * 2 + cup.left + cup.right; val tall = cup.tall + cup.top; val middle = (cup.left + cup.half) / wide
            fun side(half: Double) = (middle - half / wide).coerceIn(0.0, 1.0)..(middle + half / wide).coerceIn(0.0, 1.0)
            return CupOutline(List(ROWS) { row ->
                val up = tall * (1 - (row + .5) / ROWS); val bowl = -cup.vessel.floor
                when {
                    up > cup.tall * .8 -> whole
                    !cup.vessel.stem || up > bowl -> side(cup.half)
                    else -> side(if (up < cup.tall * .11) cup.vessel.foot else .04)
                }
            })
        }
    }
}
