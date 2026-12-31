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
        val (light, x, y) = low.mix(high, .5).shade()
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

/** A colour as the eye spaces them (OKLab): lightness, green to red, blue to yellow. */
internal fun Pigment.shade(): Lab {
    fun linear(c: Double) = if (c <= .04045) c / 12.92 else ((c + .055) / 1.055).pow(2.4)
    val r = linear(r); val g = linear(g); val b = linear(b)
    val l = cbrt(.4122214708 * r + .5363325363 * g + .0514459929 * b)
    val m = cbrt(.2119034982 * r + .6806995451 * g + .1073969566 * b)
    val s = cbrt(.0883024619 * r + .2817188376 * g + .6299787005 * b)
    return Lab(.2104542553 * l + .7936177850 * m - .0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + .4505937099 * s,
        .0259040371 * l + .7827717662 * m - .8086757660 * s)
}

/** How a card of drops fills a page: as many columns as make them largest while all still fit. */
data class ColourGrid(val columns: Int, val rows: Int, val cell: Float, val x: Float, val y: Float) {
    fun centerX(index: Int) = x + (index % columns + .5f) * cell
    fun centerY(index: Int) = y + (index / columns + .5f) * cell

    /**
     * The drop a finger means: the nearest one that can be chosen. Past the edge it is still the outermost one, until the
     * finger is `slack` away and has left the card, or `over` above and below, where the title and the tabs are the
     * way to give up. The drop already held keeps a little more than its share, so a finger resting on a border does not
     * flicker between two.
     */
    fun drop(px: Float, py: Float, count: Int, slack: Float, over: Float = slack, held: Int? = null, lit: (Int) -> Boolean = { true }): Int? {
        val right = x + columns * cell; val bottom = y + rows * cell
        if (cell <= 0 || count <= 0 || px < x - slack || px > right + slack || py < y - over || py > bottom + over) return null
        val atX = px.coerceIn(x + cell / 2, right - cell / 2); val atY = py.coerceIn(y + cell / 2, bottom - cell / 2)
        var best: Int? = null
        var nearest = cell * 2.2f
        for (index in 0 until count) {
            if (!lit(index)) continue
            val distance = hypot(centerX(index) - atX, centerY(index) - atY) - if (index == held) cell * .18f else 0f
            if (distance < nearest) { best = index; nearest = distance }
        }
        return best
    }

    /**
     * Where the glass looks while a finger holds a drop: inside that drop, slow around its middle and quick across its rim,
     * so the sheet goes from one to the next in soft steps without ever trailing the finger.
     */
    fun gaze(px: Float, py: Float, index: Int): Pair<Float, Float> {
        val half = cell / 2
        fun eased(away: Float) = (away / half).coerceIn(-1f, 1f).let { half * it * (.4f + .6f * it * it) }
        return centerX(index) + eased(px - centerX(index)) to centerY(index) + eased(py - centerY(index))
    }

    /** How many times over its own size the held drop swells: about a fingertip across, however small the card. */
    fun swell(density: Float) = (50 * density / max(cell, 1f) - 1).coerceIn(.78f, 2.4f)

    /**
     * Where on the page the swollen part stands: a little above the finger, and further in along the edges, so the outermost
     * drops open as wide as any other.
     */
    fun lens(gazeX: Float, gazeY: Float, density: Float): Pair<Float, Float> {
        val room = cell * (1 + swell(density)) / 2
        fun push(gap: Float) = max(0f, gap).let { hypot(it, room) - it }
        fun inward(at: Float, low: Float, high: Float) = if (high - low < room * 2) at
            else (at + push(at - low) - push(high - at)).coerceIn(low + room, high - room)
        return inward(gazeX, x, x + columns * cell) to inward(gazeY - min(12 * density, cell * .7f), y, y + rows * cell)
    }

    companion object {
        fun fit(count: Int, left: Float, top: Float, width: Float, height: Float): ColourGrid {
            var columns = 1; var cell = 0f
            for (n in 1..count.coerceIn(1, 64)) {
                val size = min(width / n, height / max(1, (count + n - 1) / n))
                if (size > cell) { columns = n; cell = size }
            }
            return fit(count, columns, left, top, width, height)
        }

        /**
         * The same arrangement in another area: every drop keeps its row and its column, and the sheet comes nearer or steps
         * back as one.
         */
        fun fit(count: Int, columns: Int, left: Float, top: Float, width: Float, height: Float): ColourGrid {
            val across = max(1, columns); val rows = (count + across - 1) / across
            val cell = max(0f, min(width / across, height / max(1, rows)))
            return ColourGrid(across, rows, cell, left + (width - across * cell) / 2, top + max(0f, height - rows * cell) / 2)
        }
    }
}

/**
 * The drop a finger has settled on. A fingertip rolls as it leaves the glass; the drop it slips onto in that last instant is
 * not the one that was meant.
 */
class ColourAim {
    var index: Int? = null; private set
    private var since = 0L
    private var before: Int? = null

    fun move(to: Int?, millis: Long) {
        if (to == index) return
        before = index.takeIf { millis - since > 150 }
        index = to; since = millis
    }

    fun released(millis: Long): Int? = index?.let { if (millis - since < 60) before ?: it else it }
}
