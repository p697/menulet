package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/** A drink on the colour card: what it looks like at its foot and at its head, and whether the reader has had it. */
data class ColourDrop(val id: String, val low: Pigment, val high: Pigment, val had: Boolean) {
    constructor(id: String, colors: List<String>, had: Boolean) :
        this(id, Pigment.of(colors.firstOrNull() ?: BARE), Pigment.of(colors.lastOrNull() ?: BARE), had)

    /**
     * Hue and lightness as the eye spaces them (OKLab). The turn runs from blue round to violet, with the clear ones first.
     */
    private fun tone(): Pair<Double, Double> {
        fun linear(c: Double) = if (c <= .04045) c / 12.92 else ((c + .055) / 1.055).pow(2.4)
        val mean = low.mix(high, .5)
        val r = linear(mean.r); val g = linear(mean.g); val b = linear(mean.b)
        val l = cbrt(.4122214708 * r + .5363325363 * g + .0514459929 * b)
        val m = cbrt(.2119034982 * r + .6806995451 * g + .1073969566 * b)
        val s = cbrt(.0883024619 * r + .2817188376 * g + .6299787005 * b)
        val light = .2104542553 * l + .7936177850 * m - .0040720468 * s
        val x = 1.9779984951 * l - 2.4285922050 * m + .4505937099 * s
        val y = .0259040371 * l + .7827717662 * m - .8086757660 * s
        if (hypot(x, y) < .035) return (if (light > .6) -1.0 else 2.0) to light
        val hue = (atan2(y, x) * 180 / PI + 360) % 360
        return ((290 - hue + 360) % 360 / 360) to light
    }

    companion object {
        private const val BARE = "#E9E4D6"
        /** The empty ring at the end of the card, for a drink nobody has made yet. */
        val blank = ColourDrop("", emptyList(), false)

        /**
         * Down the card the colours turn: clear, blue, green, yellow, amber, red, pink. Across it they deepen. Two rows share
         * one step of the turn, so neighbours stay close both ways.
         */
        fun arranged(drops: List<ColourDrop>, columns: Int): List<ColourDrop> {
            if (columns <= 0) return drops
            val turned = drops.map { it to it.tone() }.sortedWith(compareBy({ it.second.first }, { it.first.id }))
            return turned.chunked(columns * 2).flatMap { step ->
                val deepening = step.sortedWith(compareByDescending<Pair<ColourDrop, Pair<Double, Double>>> { it.second.second }.thenBy { it.first.id }).map { it.first }
                deepening.filterIndexed { i, _ -> i % 2 == 0 } + deepening.filterIndexed { i, _ -> i % 2 == 1 }
            }
        }
    }
}

/** How a card of drops fills a page: as many columns as make them largest while all still fit. */
data class ColourGrid(val columns: Int, val rows: Int, val cell: Float, val x: Float, val y: Float) {
    fun centerX(index: Int) = x + (index % columns + .5f) * cell
    fun centerY(index: Int) = y + (index / columns + .5f) * cell

    /** The drop under a finger, or the nearest one along the ragged last row. */
    fun index(px: Float, py: Float, count: Int): Int? {
        val column = floor((px - x) / cell).toInt(); val row = floor((py - y) / cell).toInt()
        if (count <= 0 || column !in -1..columns || row !in -1..rows) return null
        return min(count - 1, row.coerceIn(0, rows - 1) * columns + column.coerceIn(0, columns - 1))
    }

    /** An unlit ring has no destination. Give a nearby lit drop a small touch allowance. */
    fun nearest(px: Float, py: Float, drops: List<ColourDrop>, filtered: Boolean, inset: Float): Int? {
        if (cell <= 0 || px < x - inset || py < y - inset ||
            px > x + columns * cell + inset || py > y + rows * cell + inset) return null
        val at = index(px, py, drops.size) ?: return null
        if (!filtered) return at.takeIf { hypot(px - centerX(at), py - centerY(at)) <= cell + inset }
        if (drops[at].had) return at
        var distance = cell * 1.35f
        var closest: Int? = null
        for (row in -1..1) for (column in -1..1) {
            val i = at + row * columns + column
            if (i !in drops.indices || !drops[i].had) continue
            val delta = hypot(px - centerX(i), py - centerY(i))
            if (delta < distance) { distance = delta; closest = i }
        }
        return closest
    }

    data class Focus(val x: Float, val y: Float, val side: Float) {
        val radius: Float get() = side * .51f
    }

    /** The print and the opening in the pigment must share a centre, including at the edges. */
    fun focus(px: Float, py: Float, density: Float): Focus {
        val width = cell * columns
        val height = cell * rows
        val gap = min(32 * density, height * .08f)
        val side = minOf(220 * density, width * .54f, height * .5f - gap)
        val left = (px - side / 2).coerceIn(x, x + width - side)
        val top = if (py - y >= side + gap) py - gap - side else py + gap
        return Focus(left + side / 2, top.coerceIn(y, y + height - side) + side / 2, side)
    }

    companion object {
        fun fit(count: Int, left: Float, top: Float, width: Float, height: Float): ColourGrid {
            var columns = 1; var cell = 0f
            for (n in 1..count.coerceIn(1, 64)) {
                val size = min(width / n, height / max(1, (count + n - 1) / n))
                if (size > cell) { columns = n; cell = size }
            }
            val rows = (count + columns - 1) / columns
            return ColourGrid(columns, rows, cell, left + (width - columns * cell) / 2, top + max(0f, height - rows * cell) / 2)
        }

        /** Where a point on the swollen sheet lies on the flat one. The same swelling as in the card's shader. */
        fun flat(px: Float, py: Float, touchX: Float, touchY: Float, lift: Float, cell: Float): Pair<Float, Float> {
            val dx = px - touchX; val dy = py - touchY; val reach = cell * 4.6f
            val near = max(0f, 1 - (dx * dx + dy * dy) / (reach * reach)); val swell = 1 + lift * .78f * near * near
            return touchX + dx / swell to touchY + dy / swell
        }
    }
}
