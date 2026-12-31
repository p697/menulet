package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/** What 孟菲斯 is put together from. Everything is an outline, so it is crisp at any size. */
sealed interface MemphisMark {
    /** A flat shape, and the pattern printed on it, cut off at its edge. */
    class Shape(val outline: List<Spot>, val color: Pigment, val pattern: List<Print> = emptyList(), val ink: Pigment = color) : MemphisMark
    class Worm(val line: List<Spot>, val weight: Double, val color: Pigment) : MemphisMark

    sealed interface Print
    class Block(val box: MenuRect) : Print
    class Dot(val at: Spot, val radius: Double) : Print
    class Curl(val line: List<Spot>, val weight: Double) : Print
}

/** Flat shapes, loud patterns and the plinths stacked from them (iOS `MemphisBrush`). In 1/1080 of the page's width. */
internal class MemphisBrush {
    val marks = mutableListOf<MemphisMark>()

    sealed interface Fill
    class Flat(val color: Pigment) : Fill
    /** The ground, the colour of what lies on it, and how large that is. */
    class Pattern(val kind: Kind, val ground: Pigment, val ink: Pigment, val step: Double) : Fill
    enum class Kind { stripes, checks, dots, squiggles }
    /** What stands behind a glass. */
    enum class Form { disc, triangle, funnel, square, arch, burst, bloom, diamond }
    /** What a glass stands on. */
    enum class Plinth { drum, box, bowl, steps, foot, tower }

    fun lay(outline: List<Spot>, fill: Fill) {
        if (fill is Flat) { marks += MemphisMark.Shape(outline, fill.color); return }
        fill as Pattern
        val box = around(outline); val step = fill.step; val prints = mutableListOf<MemphisMark.Print>()
        when (fill.kind) {
            Kind.stripes -> {
                // An odd number of stripes, so both ends look alike.
                val n = max(1, ((box.width / step - 1) / 2).toInt()) * 2 + 1; val w = box.width / n
                for (i in 0 until n step 2) prints += MemphisMark.Block(MenuRect(box.x + i * w, box.y, w, box.height))
            }
            Kind.checks -> {
                val n = max(1, (box.width / step / 2).roundToInt()) * 2; val w = box.width / n
                for (i in 0 until n) for (j in 0..(box.height / w).toInt()) if ((i + j) % 2 == 0) prints += MemphisMark.Block(MenuRect(box.x + i * w, box.y + j * w, w, w))
            }
            Kind.dots -> {
                val n = max(1, (box.width / step).roundToInt()); val w = box.width / n
                for (j in 0..(box.height / w * 2).toInt()) for (i in 0..n) prints += MemphisMark.Dot(Spot(box.x + (i + if (j % 2 == 0) .5 else .0) * w, box.y + (j * .5 + .42) * w), w * .27)
            }
            Kind.squiggles -> {
                // Whole ones only, in as many rows as fit.
                val dice = PigmentDice(31); val n = max(2, (box.width / step).roundToInt()); val w = box.width / n; val rows = max(1, (box.height / w / .84).roundToInt()); val h = box.height / rows
                for (j in 0 until rows) for (i in 0 until n - j % 2)
                    prints += MemphisMark.Curl(squiggle(Spot(box.x + (i + if (j % 2 == 0) .5 else 1.0) * w, box.y + (j + .5) * h), min(w, h) * .74, dice.next() * 6.28), w * .13)
            }
        }
        marks += MemphisMark.Shape(outline, fill.ground, prints, fill.ink)
    }

    /**
     * The glass stands at `foot`, on the top of a cap in one colour; under it a body in one or two patterns that ends at `floor`. The cap is
     * seen a little from above, as the glasses are.
     */
    fun plinth(kind: Plinth, x: Double, foot: Double, floor: Double, width: Double, stance: Double, cap: Pigment, fills: List<Fill>) {
        val half = width / 2; val deep = max(stance * .2, 20.0); val top = foot - deep * .62; val front = top + deep; val edge = 24.0; val under = front + edge
        // Shade goes warm, so that yellow turns to amber and not to mud.
        val bright = cap.mix(Pigment.white, .38); val shade = Pigment(cap.r * .84, cap.g * .68, cap.b * .62)
        fun quad(y0: Double, w0: Double, y1: Double, w1: Double) = listOf(Spot(x - w0, y0), Spot(x + w0, y0), Spot(x + w1, y1), Spot(x - w1, y1))
        /** An upright tube, round at the foot. */
        fun tube(y0: Double, y1: Double, w: Double) = listOf(Spot(x - w, y0)) + MobileWire.curve(Spot(x - w, y1), Spot(x - w, y1 + deep / 2 * 1.33), Spot(x + w, y1 + deep / 2 * 1.33), Spot(x + w, y1)) + Spot(x + w, y0)
        when (kind) {
            // Its round foot comes nearer than its sides, and ends on the floor too.
            Plinth.drum -> lay(tube(top + deep / 2, max(under, floor - deep / 2), half * .8), fills[0])
            Plinth.box -> lay(quad(under - 1, half * .84, floor, half * .84), fills[0])
            Plinth.bowl -> {
                val start = top + deep / 2; val h = floor - start
                lay(MobileWire.curve(Spot(x - half * .9, start), Spot(x - half * .9, start + h * .72), Spot(x - half * .5, floor + 4), Spot(x, floor + 4)) +
                    MobileWire.curve(Spot(x, floor + 4), Spot(x + half * .5, floor + 4), Spot(x + half * .9, start + h * .72), Spot(x + half * .9, start)).drop(1), fills[0])
            }
            Plinth.steps -> {
                // A low one has no room for a step.
                val step = if (floor - under > 110) under + (floor - under) * .45 else floor
                lay(quad(under - 1, half * .76, step, half * .76), fills[0]); if (step < floor) lay(quad(step, half * 1.02, floor, half * 1.02), fills[1])
            }
            Plinth.foot -> lay(quad(under - 1, half * .5, floor, half * 1.04), fills[0])
            Plinth.tower -> {
                // Every second storey is a thin slab.
                val slab = 26.0; val thick = (floor - under - slab * (fills.size / 2)) / ((fills.size + 1) / 2); val widths = listOf(.74, 1.0, .86, 1.12, .98); var y = under
                fills.forEachIndexed { i, fill -> val next = y + if (i % 2 == 0) thick else slab; val w = half * widths[i % widths.size]; lay(quad(y - 1, w, next, w), fill); y = next }
            }
        }
        // The cap, its lit top, and the glass's own shadow falling to one side of it.
        val round = kind == Plinth.drum || kind == Plinth.bowl; val lid = if (round) oval(x, top + deep / 2, half, deep / 2) else quad(top, half * .86, front, half)
        lay(if (round) tube(top + deep / 2, front - deep / 2 + edge, half) else quad(front - 1, half, under, half), Flat(cap)); lay(lid, Flat(bright))
        lay(within(oval(x + stance * .09, foot - deep * .24, stance * .59, deep * .32), lid), Flat(shade))
    }

    companion object {
        fun around(outline: List<Spot>): MenuRect { val x = outline.minOf { it.x }; val y = outline.minOf { it.y }; return MenuRect(x, y, outline.maxOf { it.x } - x, outline.maxOf { it.y } - y) }
        fun oval(x: Double, y: Double, rx: Double, ry: Double = rx) = List(120) { val a = it * PI / 60; Spot(x + cos(a) * rx, y + sin(a) * ry) }

        /** What of one shape lies inside another that is round or has straight sides, its corners in the order of the clock. */
        private fun within(shape: List<Spot>, frame: List<Spot>): List<Spot> {
            var rest = shape
            for (i in frame.indices) {
                val a = frame[i]; val b = frame[(i + 1) % frame.size]; val from = rest; if (from.isEmpty()) return shape
                fun side(p: Spot) = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
                rest = from.indices.flatMap { k ->
                    val p = from[k]; val q = from[(k + 1) % from.size]; val u = side(p); val v = side(q)
                    val cut = if (u >= 0 != v >= 0) (u / (u - v)).let { Spot(p.x + (q.x - p.x) * it, p.y + (q.y - p.y) * it) } else null
                    listOfNotNull(p.takeIf { u >= 0 }, cut)
                }
            }
            return rest.ifEmpty { shape }
        }

        /** A short worm, bent a little as a whole and with a wave in it. The points run along its middle. */
        fun squiggle(at: Spot, length: Double, turn: Double) = List(21) { i ->
            val t = i / 20.0 - .5; val side = sin(t * 10.4) * length * .135 + (t * t - .08) * length * .5
            Spot(at.x + cos(turn) * t * length - sin(turn) * side, at.y + sin(turn) * t * length + cos(turn) * side)
        }

        /** `r` is half of the room to the sides; `foot` is where the glass stands, and nothing here goes much below it. */
        fun shape(form: Form, c: Spot, r: Double, top: Double, foot: Double, tilt: Double): List<Spot> = when (form) {
            Form.disc -> oval(c.x, c.y, r)
            Form.triangle -> listOf(Spot(c.x, min(top, foot - r * 1.75)), Spot(c.x + r, foot), Spot(c.x - r, foot))
            Form.funnel -> listOf(Spot(c.x - r, top), Spot(c.x + r, top), Spot(c.x, max(foot, top + r * 1.75)))
            Form.square -> { val far = min(r * 1.28, (foot - top) * .67); List(4) { val a = Math.toRadians(45 + tilt * 9) + it * PI / 2; Spot(c.x + cos(a) * far, c.y + sin(a) * far) } }
            Form.diamond -> List(4) { val a = it * PI / 2; Spot(c.x + cos(a) * r * 1.06, c.y + sin(a) * r * 1.06 * 1.1) }
            Form.arch -> { val w = r * .92; listOf(Spot(c.x - w, foot)) + List(61) { val a = PI + it * PI / 60; Spot(c.x + cos(a) * w, top + w + sin(a) * w) } + Spot(c.x + w, foot) }
            Form.burst -> List(28) { val a = it * PI / 14; val d = if (it % 2 == 0) r * 1.04 else r * .8; Spot(c.x + cos(a) * d, c.y + sin(a) * d) }
            Form.bloom -> List(180) { val a = it * PI / 90; val d = r * (.94 + .09 * cos(a * 8)); Spot(c.x + cos(a) * d, c.y + sin(a) * d) }
        }
    }
}

/** Where on a page there is something already, in squares of four units. */
internal class MemphisRoom(tall: Double) {
    private val across = 270; private val down = ceil(tall / 4).toInt(); private val taken = BooleanArray(across * down)
    fun free(x: Double, y: Double) = !taken[(y / 4).toInt().coerceIn(0, down - 1) * across + (x / 4).toInt().coerceIn(0, across - 1)]
    private fun row(y: Int, from: Double, to: Double) { if (y in 0 until down) for (x in max(0, floor(from / 4).toInt())..min(across - 1, floor(to / 4).toInt())) taken[y * across + x] = true }
    fun take(box: MenuRect) { for (y in floor(box.y / 4).toInt()..floor(box.bottom / 4).toInt()) row(y, box.x, box.right) }
    fun take(outline: List<Spot>) {
        for (y in max(0, floor(outline.minOf { it.y } / 4).toInt())..min(down - 1, floor(outline.maxOf { it.y } / 4).toInt())) {
            val at = y * 4 + 2.0; val cuts = outline.indices.mapNotNull { i -> val a = outline[i]; val b = outline[(i + 1) % outline.size]; if (a.y <= at == b.y <= at) null else a.x + (b.x - a.x) * (at - a.y) / (b.y - a.y) }.sorted()
            for (i in 0 until cuts.size - 1 step 2) row(y, cuts[i], cuts[i + 1])
        }
    }
    fun take(cup: CupOutline, box: MenuRect) = cup.sides.forEachIndexed { i, side ->
        if (side != null) take(MenuRect(box.x + box.width * side.start, box.y + box.height * i / CupOutline.ROWS, box.width * (side.endInclusive - side.start), box.height / CupOutline.ROWS))
    }
}
