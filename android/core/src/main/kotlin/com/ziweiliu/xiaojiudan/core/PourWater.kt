package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * The drink as it runs (iOS `PourWater`): a small grid of moving water and, twice as fine, the colour it carries. Colour is
 * kept as what it takes from white light (red, green, blue), so two paints that meet make the one they would make on paper;
 * the fourth number says whether that bit sinks or rises.
 */
class PourWater(cut: PaintCut, cells: Int = 58) {
    val across = cells
    val down: Int; val wide: Int; val tall: Int
    /** The grid's corner and the size of its cells, in sides of the print. */
    val x0: Double; val y0: Double; val cell: Double
    /** Four numbers to each fine cell. */
    var ink: FloatArray; private set
    /** How fast the water runs, on the whole. */
    var energy = 0.0; private set
    private var ink1: FloatArray
    private var u: FloatArray; private var v: FloatArray; private var u1: FloatArray; private var v1: FloatArray
    private val press: FloatArray; private val div: FloatArray
    private val solid: BooleanArray; private val room: BooleanArray
    /** The first and last fine cell inside the wall, row by row; an empty row has first > last. */
    private val first: IntArray; private val last: IntArray

    /** Where [flow] was last asked: the way the water runs there, and how it turns. */
    var runX = 0.0; private set
    var runY = 0.0; private set
    var runTurn = 0.0; private set

    init {
        val profile = cut.profile; val end = profile.last(); val widest = profile.maxOf { it[1] } / 100; val middle = cut.cx / 100
        val top = profile[0][0] / 100 - profile[0][3] * profile[0][1] / 100 - .03; val low = end[0] / 100 + end[3] * end[1] / 100 + .012
        cell = 2 * (widest + .01) / cells
        down = max(8, ceil((low - top) / cell).toInt())
        x0 = middle - widest - .01
        y0 = top
        wide = across * FINE; tall = down * FINE
        val n = across * down; val m = wide * tall
        u = FloatArray(n); v = FloatArray(n); u1 = FloatArray(n); v1 = FloatArray(n); press = FloatArray(n); div = FloatArray(n)
        ink = FloatArray(m * 4); ink1 = FloatArray(m * 4)
        solid = BooleanArray(n); room = BooleanArray(m)
        fun isInside(x: Double, y: Double): Boolean {
            val floor = end[0] / 100
            if (y > floor) {
                val r = end[1] / 100; val z = (y - floor) / max(1e-4, end[3] * r)
                return z < 1 && abs(x - end[2] / 100) < r * sqrt(1 - z * z)
            }
            return abs(x - cut.middle(y * 100) / 100) < cut.halfWidth(y * 100) / 100 + .002
        }
        for (j in 0 until down) for (i in 0 until across) solid[j * across + i] = !isInside(x0 + (i + .5) * cell, y0 + (j + .5) * cell)
        val small = cell / FINE
        first = IntArray(tall) { 1 }; last = IntArray(tall)
        for (j in 0 until tall) {
            var a = -1; var b = -2
            for (i in 0 until wide) {
                val within = isInside(x0 + (i + .5) * small, y0 + (j + .5) * small)
                room[j * wide + i] = within
                if (within) { if (a < 0) a = i; b = i }
            }
            if (a >= 0) { first[j] = a; last[j] = b }
        }
    }

    fun clear() { ink.fill(0f); energy = 0.0; u.fill(0f); v.fill(0f) }

    /** As the finished picture has it, from the surface down. */
    fun fill(rows: List<DoubleArray>, top: Double, floor: Double) {
        val c = DoubleArray(3)
        for (j in 0 until tall) {
            row(rows, y0 + (j + .5) * cell / FINE, top, floor, c)
            for (i in 0 until wide) { val n = (j * wide + i) * 4; for (e in 0 until 3) ink[n + e] = c[e].toFloat(); ink[n + 3] = 0f }
        }
    }

    fun flow(x: Double, y: Double) {
        val i = ((x - x0) / cell).toInt().coerceIn(1, across - 2); val j = ((y - y0) / cell).toInt().coerceIn(1, down - 2); val n = j * across + i
        runX = u[n].toDouble(); runY = v[n].toDouble(); runTurn = (v[n + 1] - v[n - 1]).toDouble()
    }

    /** Something moves the water: a stream, a finger, a lump of ice. */
    fun push(x: Double, y: Double, dx: Double, dy: Double, r: Double, amount: Double) {
        val i0 = max(0, ((x - r * 2 - x0) / cell).toInt()); val i1 = min(across - 1, ((x + r * 2 - x0) / cell).toInt())
        val j0 = max(0, ((y - r * 2 - y0) / cell).toInt()); val j1 = min(down - 1, ((y + r * 2 - y0) / cell).toInt())
        for (j in j0..j1) for (i in i0..i1) {
            val a = ((i + .5) * cell + x0 - x) / r; val b = ((j + .5) * cell + y0 - y) / r; val w = (exp(-a * a - b * b) * amount).toFloat(); val n = j * across + i
            u[n] += (dx.toFloat() - u[n]) * w
            v[n] += (dy.toFloat() - v[n]) * w
        }
    }

    /** Colour let into the water at a point. */
    fun stain(x: Double, y: Double, colour: DoubleArray, weight: Double, r: Double, amount: Double) {
        val small = cell / FINE
        val i0 = max(0, ((x - r * 2.4 - x0) / small).toInt()); val i1 = min(wide - 1, ((x + r * 2.4 - x0) / small).toInt())
        val j0 = max(0, ((y - r * 2.4 - y0) / small).toInt()); val j1 = min(tall - 1, ((y + r * 2.4 - y0) / small).toInt())
        for (j in j0..j1) for (i in i0..i1) {
            val p = ((i + .5) * small + x0 - x) / r; val q = ((j + .5) * small + y0 - y) / r; val w = min(1.0, exp(-p * p - q * q) * amount).toFloat(); val n = (j * wide + i) * 4
            for (e in 0 until 3) ink[n + e] += (colour[e].toFloat() - ink[n + e]) * w
            ink[n + 3] += (weight.toFloat() - ink[n + 3]) * w
        }
    }

    class Mood {
        /** What the glass holds, evenly stirred, and how fast it gets there. */
        var target = DoubleArray(3); var settle = .3
        /** The finished picture's own colours from the top down, and how far the drink has come round to them. */
        var rows: List<DoubleArray> = emptyList(); var toward = 0.0
        /** A layer keeps to itself: what goes in is not evened out. */
        var isLayered = false
        /** What floats lies above this row, in this colour, and leaves alone what is under it. */
        var floatRow = 0.0; var floatColour: DoubleArray? = null
        var damp = .55
        var top = 0.0; var floor = 1.0
    }

    fun step(dt: Double, level: Double, mood: Mood) {
        val t = dt.toFloat(); val nx = across; val ny = down; val top = floor((level - y0) / cell).toInt().coerceIn(1, ny - 2)
        val u = u; val v = v; val press = press; val div = div; val solid = solid
        // The heavy goes down and the light comes up.
        for (j in top until ny - 1) for (i in 1 until nx - 1) {
            val n = j * nx + i
            if (solid[n]) { u[n] = 0f; v[n] = 0f } else v[n] += ink[(j * FINE * wide + i * FINE) * 4 + 3] * t * 1.5f
        }
        // A grid this coarse would iron the small eddies flat.
        for (j in 1 until ny - 1) for (i in 1 until nx - 1) { val n = j * nx + i; div[n] = (v[n + 1] - v[n - 1] - u[n + nx] + u[n - nx]) * .5f }
        for (j in max(2, top) until ny - 2) for (i in 2 until nx - 2) {
            val n = j * nx + i
            if (solid[n]) continue
            val a = abs(div[n + 1]) - abs(div[n - 1]); val b = abs(div[n + nx]) - abs(div[n - nx]); val long = sqrt(a * a + b * b) + 1e-5f
            u[n] += b / long * div[n] * t * 9
            v[n] -= a / long * div[n] * t * 9
        }
        // As much runs into every cell as out of it.
        press.fill(0f); div.fill(0f)
        for (j in top until ny - 1) for (i in 1 until nx - 1) { val n = j * nx + i; if (!solid[n]) div[n] = (u[n + 1] - u[n - 1] + v[n + nx] - v[n - nx]) * .5f }
        for (round in 0 until 26) for (j in top until ny - 1) {
            var n = j * nx + 1 + (j + round and 1); val end = j * nx + nx - 1; val isTop = j - 1 < top
            while (n < end) {
                if (!solid[n]) {
                    val c = press[n]; val l = if (solid[n - 1]) c else press[n - 1]; val r = if (solid[n + 1]) c else press[n + 1]
                    val a = if (isTop) c else press[n - nx]; val b = if (solid[n + nx]) c else press[n + nx]
                    press[n] = c + ((l + r + a + b - div[n]) * .25f - c) * 1.6f
                }
                n += 2
            }
        }
        val damp = exp(-dt * mood.damp).toFloat()
        for (j in top until ny - 1) for (i in 1 until nx - 1) {
            val n = j * nx + i
            if (solid[n]) { u[n] = 0f; v[n] = 0f; continue }
            val c = press[n]; val l = if (solid[n - 1]) c else press[n - 1]; val r = if (solid[n + 1]) c else press[n + 1]
            val a = if (j - 1 < top) c else press[n - nx]; val b = if (solid[n + nx]) c else press[n + nx]
            u[n] = (u[n] - (r - l) * .5f) * damp
            v[n] = (v[n] - (b - a) * .5f) * damp
            if (solid[n - 1] && u[n] < 0 || solid[n + 1] && u[n] > 0) u[n] *= .4f
            if (j == top && v[n] < 0) v[n] *= .1f
            if (solid[n + nx] && v[n] > 0) v[n] *= .1f
        }
        carry(t, top)
        dye(dt, level, mood)
    }

    private fun at(a: FloatArray, x: Float, y: Float): Float {
        val i = min(across - 2, max(0, x.toInt())); val j = min(down - 2, max(0, y.toInt()))
        val f = min(1f, max(0f, x - i)); val g = min(1f, max(0f, y - j)); val n = j * across + i
        return (a[n] * (1 - f) + a[n + 1] * f) * (1 - g) + (a[n + across] * (1 - f) + a[n + across + 1] * f) * g
    }

    private fun carry(t: Float, top: Int) {
        val scale = t / cell.toFloat(); var sum = 0f
        for (j in 0 until down) for (i in 0 until across) {
            val n = j * across + i
            if (j < top || solid[n]) { u1[n] = 0f; v1[n] = 0f; continue }
            val x = i - u[n] * scale; val y = max(top.toFloat(), j - v[n] * scale)
            u1[n] = at(u, x, y)
            v1[n] = at(v, x, y)
            sum += u1[n] * u1[n] + v1[n] * v1[n]
        }
        u = u1.also { u1 = u }
        v = v1.also { v1 = v }
        energy = sqrt(sum / max(1, (down - top) * across)).toDouble()
    }

    private val want = FloatArray(3)
    private val drawn = DoubleArray(3)
    private val less = FloatArray(3)

    /** The colour goes where the water goes, and in time comes to rest. */
    private fun dye(dt: Double, level: Double, mood: Mood) {
        val small = cell / FINE; val top = floor((level - y0) / small).toInt().coerceIn(0, tall - 2); val scale = (dt / small).toFloat()
        val ink = ink; val out = ink1; val wide = wide
        var sum0 = 0f; var sum1 = 0f; var sum2 = 0f; var count = 0
        for (j in top until tall) for (i in first[j]..last[j]) {
            val d = (j * wide + i) * 4; val gx = (i + .5f) / FINE - .5f; val gy = (j + .5f) / FINE - .5f
            val x = min(wide - 1.001f, max(0f, i - at(u, gx, gy) * scale)); val y = min(tall - 1.001f, max(top.toFloat(), j - at(v, gx, gy) * scale))
            val a = x.toInt(); val b = y.toInt(); val f = x - a; val g = y - b; val n = b * wide + a
            var w0 = if (room[n]) (1 - f) * (1 - g) else 0f; var w1 = if (room[n + 1]) f * (1 - g) else 0f
            var w2 = if (room[n + wide]) (1 - f) * g else 0f; var w3 = if (room[n + wide + 1]) f * g else 0f
            val w = w0 + w1 + w2 + w3
            if (w < 1e-4f) { for (e in 0 until 4) out[d + e] = ink[d + e] } else {
                w0 /= w; w1 /= w; w2 /= w; w3 /= w
                val p = n * 4; val q = p + wide * 4
                for (e in 0 until 4) out[d + e] = ink[p + e] * w0 + ink[p + 4 + e] * w1 + ink[q + e] * w2 + ink[q + 4 + e] * w3
            }
            sum0 += out[d]; sum1 += out[d + 1]; sum2 += out[d + 2]
            count++
        }
        val calm = (1 - exp(-dt * mood.settle)).toFloat(); val lose = exp(-dt * .9).toFloat(); val quick = (1 - exp(-dt * 5)).toFloat(); val toward = mood.toward.toFloat()
        val even = if (mood.isLayered || count == 0) 0f else ((1 - exp(-dt * 2.2)) * (1 - mood.toward)).toFloat()
        val aim = mood.target; val share = 1f / max(1, count)
        less[0] = (aim[0].toFloat() - sum0 * share) * even; less[1] = (aim[1].toFloat() - sum1 * share) * even; less[2] = (aim[2].toFloat() - sum2 * share) * even
        val floats = mood.floatColour
        for (j in top until tall) {
            if (first[j] > last[j]) continue
            var settle = calm; val y = y0 + (j + .5) * small
            for (e in 0 until 3) want[e] = aim[e].toFloat()
            if (floats != null) {
                val over = ((mood.floatRow + .012 - y) / .024).coerceIn(0.0, 1.0).toFloat()
                for (e in 0 until 3) want[e] = floats[e].toFloat()
                settle = quick * over + calm * toward * (1 - over)
            }
            if (mood.toward > 0 && mood.rows.size > 1) {
                row(mood.rows, y, mood.top, mood.floor, drawn)
                val part = if (floats != null && y > mood.floatRow + .012) 1f else toward
                for (e in 0 until 3) want[e] += (drawn[e].toFloat() - want[e]) * part
            }
            for (i in first[j]..last[j]) {
                val d = (j * wide + i) * 4
                for (e in 0 until 3) { val c = out[d + e]; out[d + e] = max(0f, c + less[e] + (want[e] - c) * settle) }
                out[d + 3] *= lose
            }
            // A little past the wall, so that no white shows along it.
            val from = (j * wide + first[j]) * 4; val to = (j * wide + last[j]) * 4
            for (i in 0 until first[j]) out.copyInto(out, (j * wide + i) * 4, from, from + 4)
            for (i in last[j] + 1 until wide) out.copyInto(out, (j * wide + i) * 4, to, to + 4)
        }
        // And past the surface and the floor.
        val line = wide * 4; val from = min(tall - 1, top + 1)
        for (j in 0 until from) out.copyInto(out, j * line, from * line, (from + 1) * line)
        val low = (tall - 1 downTo from).firstOrNull { first[it] <= last[it] }
        if (low != null) for (j in low + 1 until tall) out.copyInto(out, j * line, low * line, (low + 1) * line)
        ink1 = ink
        this.ink = out
    }

    private companion object {
        const val FINE = 2

        /** What the picture shows at a height, from the surface down. */
        fun row(rows: List<DoubleArray>, y: Double, top: Double, floor: Double, out: DoubleArray) {
            val at = ((y - top) / max(1e-4, floor - top)).coerceIn(0.0, 1.0) * (rows.size - 1); val i = min(rows.size - 2, at.toInt())
            for (e in 0 until 3) out[e] = rows[i][e] + (rows[i + 1][e] - rows[i][e]) * (at - i)
        }
    }
}
