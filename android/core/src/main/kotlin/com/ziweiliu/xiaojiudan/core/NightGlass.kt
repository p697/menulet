package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * The print of a drink as it would stand in the dark (iOS `NightRoom.lit`). Its paint stays paint, lit from behind. Glass was drawn with
 * grey lines on white paper: here the lines are the light on its edges, and the white between them is the room. A `solid` cup is all paint.
 */
object NightGlass {
    /**
     * `paint` and `mask` are the print and its matte, `w` by `h` pixels cut out of an `n` wide square at `left` and `top`. Returns the drink,
     * not premultiplied, and in the alpha of the other one everything inside its outline.
     */
    fun develop(paint: IntArray, mask: IntArray, w: Int, h: Int, left: Int, top: Int, n: Int, cut: PaintCut, crushed: Boolean, solid: Boolean): Pair<IntArray, IntArray> {
        val side = n / 100f; val count = w * h; val surface = cut.profile.first(); val floor = cut.profile.last()
        fun part(c: Int, k: Int) = c shr (16 - k * 8) and 255
        fun step(a: Float, b: Float, v: Float) = PigmentGrain.smooth(a, b, v)
        fun soft(values: FloatArray, reach: Int) = PigmentGrain.soft(values, w, h, reach)
        /** Distances were written for a print 632 across. */
        fun reach(at632: Int) = max(1, (at632 * n / 632f).roundToInt())
        val area = (n / 632f).pow(2)
        val cover = FloatArray(count) { step(.4f, .9f, max(part(mask[it], 0), part(mask[it], 2)) / 255f) }
        val bright = FloatArray(count) { val c = paint[it]; (part(c, 0) * .3f + part(c, 1) * .59f + part(c, 2) * .11f) / 255 }
        val chroma = FloatArray(count) { val c = paint[it]; val r = part(c, 0); val g = part(c, 1); val b = part(c, 2); (max(r, max(g, b)) - min(r, min(g, b))) / 255f }

        // The room inside the wall, from the surface of the drink to its floor.
        val across = surface[1].toFloat(); val arch = max(.6f, (surface[1] * surface.getOrElse(3) { .2 }).toFloat() * .9f); val level = surface[0].toFloat(); val center = surface[2].toFloat(); val bottom = floor[0].toFloat()
        val room = FloatArray(count)
        for (y in 0 until h) {
            val v = (y + top) / side; val half = cut.halfWidth(v.toDouble()).toFloat(); val middle = cut.middle(v.toDouble()).toFloat()
            val below = step(level - arch * .5f, level + .8f, v) * (1 - step(bottom - .5f, bottom + 2, v))
            for (x in 0 until w) {
                val u = (x + left) / side; val p = (u - center) / max(1f, across); val q = (v - level) / arch
                room[y * w + x] = max(step(-1.2f, .8f, half - abs(u - middle)) * below, 1 - step(.85f, 1.1f, p * p + q * q))
            }
        }
        val inside = soft(room, reach(1))
        var held = 0f; var all = 0f
        for (i in 0 until count) { val v = inside[i] * cover[i]; held += chroma[i] * v; all += v }
        // How nearly the drink is water. Water holds light, not milk.
        val clear = 1 - step(.125f, .15f, held / max(1f, all))

        // White paper that runs on from the outside between a garnish and the rim is the room as well; cream and ice are less white.
        val rim = ((level * side).toInt() - top).coerceIn(0, h)
        val bare = FloatArray(count); val piece = IntArray(count)
        fun white(i: Int) = min(part(paint[i], 0), min(part(paint[i], 1), part(paint[i], 2)))
        /** Everything joined to `start` that `joins`; returns how much. What it runs into goes to `edge`, the page's own edge as -1. */
        fun flood(start: Int, seen: BooleanArray, limit: Int, joins: (Int) -> Boolean, edge: (Int) -> Unit): Int {
            var length = 1; var at = 0
            piece[0] = start; seen[start] = true
            while (at < length) {
                val i = piece[at++]; val x = i % w
                for (turn in 0..3) {
                    val j = when (turn) { 0 -> if (x > 0) i - 1 else -1; 1 -> if (x < w - 1) i + 1 else -1; 2 -> i - w; else -> i + w }
                    if (j < 0 || j >= limit) { edge(-1); continue }
                    if (joins(j)) { if (!seen[j]) { seen[j] = true; piece[length++] = j } } else edge(j)
                }
            }
            return length
        }
        if (!solid) {
            val seen = BooleanArray(count)
            for (start in 0 until rim * w) if (!seen[start] && cover[start] >= .5f && white(start) > 240) {
                var open = false
                val length = flood(start, seen, rim * w, { cover[it] >= .5f && white(it) > 240 }) { if (it >= 0 && cover[it] < .5f) open = true }
                if (open && (length < 150 * area || (0 until length).count { white(piece[it]) > 252 } > length * if (crushed && length > 300 * area) .6 else .44)) for (k in 0 until length) bare[piece[k]] = 1f
            }
        }
        // The outline was cut on white paper, where nobody saw the holes it has in cream and in white cups. A hole that has
        // garnish round it, over crushed ice, is a real one.
        val cream = FloatArray(count); val known = BooleanArray(count) { cover[it] >= .5f }
        for (start in 0 until count) if (!known[start]) {
            var open = false; var round = 0; var pale = 0
            val length = flood(start, known, count, { cover[it] < .5f }) { if (it < 0) open = true else { round++; if (bright[it] > .72f && chroma[it] < .3f) pale++ } }
            if (!open && (!crushed || pale * 4 > round * 3)) for (k in 0 until length) { val i = piece[k]; if (i < rim * w && abs((i % w + left) / side - center) < across) { cover[i] = 1f; bare[i] = 0f; cream[i] = 1f } }
        }
        val whipped = soft(cream, reach(2)); val paper = soft(bare, reach(1))

        val colored = FloatArray(count) { step(.09f, .26f, chroma[it]) }; val about = soft(colored, reach(1))
        // Salt on the rim is paint too, however white; so is ice that is heaped over it.
        val salt = soft(FloatArray(count) { part(mask[it], 2) / 255f }, reach(1))
        val heap = if (crushed) heap(bright, chroma, cover, soft(bright, reach(2)), w, h, rim, n / 632f) { x -> val p = ((x + left) / side - center) / max(1f, across); arch * sqrt(max(0f, 1 - p * p)) * side } else FloatArray(w) { h.toFloat() }
        val fine = soft(bright, reach(1)); val hue = Array(3) { k -> soft(FloatArray(count) { part(paint[it], k) / 255f }, reach(7)) }

        val out = IntArray(count); val whole = IntArray(count); val c = FloatArray(3)
        for (i in 0 until count) if (cover[i] > 0) {
            for (k in 0..2) c[k] = part(paint[i], k) / 255f
            val above = 1 - step(level - 1, level + 2, (i / w + top) / side)
            var body = if (solid) 1f else max(max(max(colored[i], about[i]), inside[i] * (1 - clear)), max(step(.2f, .6f, salt[i]), step(-3f, 3f, i / w - heap[i % w])) * above * .96f)
            body = max(body, min(1f, whipped[i] * 3)) * (1 - paper[i])
            // Glass: ivory light along the lines, with a breath of whatever colour they were drawn in.
            val line = step(.03f, .6f, 1 - fine[i]).pow(.75f); val shine = .94f - .2f * line; val breath = step(0f, .12f, chroma[i]) * .35f; val most = max(.01f, max(c[0], max(c[1], c[2])))
            val water = inside[i] * clear; var veil = .045f + .955f * line; var depth = 0f; var middle = 0f
            if (water > 0) {
                // Its shadows are the room and its lights the lamp: the painting as it is, with far more between dark and pale,
                // on the way from amber over pale gold to white.
                depth = bright[i].pow(2.9f); middle = (hue[0][i] + hue[1][i] + hue[2][i]) / 3
                veil = veil * (1 - water) + (.55f + .4f * depth) * water
            }
            val grey = (c[0] + c[1] + c[2]) / 3; val through = (1 - body) * (1 - paper[i]) * veil; val alpha = body + through; var ink = (min(1f, alpha * cover[i]) * 255).toInt()
            for (k in 0..2) {
                var glass = IVORY[k] * (shine * (1 - breath)) + c[k] * (shine * breath / most)
                if (water > 0) {
                    val tint = HONEY[k] + (PALE[k] - HONEY[k]) * min(1f, depth / .62f) + (IVORY[k] - PALE[k]) * max(0f, (depth - .62f) / .38f) + (hue[k][i] - middle) * .8f
                    glass = glass * (1 - water) + tint.coerceIn(0f, 1f) * water
                }
                val warm = ((c[k] - grey) * 1.2f + grey) * LAMP[k]
                ink = (ink shl 8) or (((warm * body + glass * through) / max(.001f, alpha)).coerceIn(0f, 1f) * 255).toInt()
            }
            out[i] = ink; whole[i] = (cover[i] * 255).toInt() shl 24
        }
        return out to whole
    }

    /** How high crushed ice is heaped in every column: up to where the white lies still. `scale` is the size of the print beside one 632 across. */
    private fun heap(bright: FloatArray, chroma: FloatArray, cover: FloatArray, near: FloatArray, w: Int, h: Int, rim: Int, scale: Float, arch: (Int) -> Float): FloatArray {
        val calm = max(2, (12 * scale).roundToInt()); val more = max(1, (7 * scale).roundToInt())
        val tops = FloatArray(w) { x ->
            var y = (rim - arch(x).toInt()).coerceIn(0, h); var still = 0
            while (y > 0 && still < calm && cover[(y - 1) * w + x] > .5f) { y--; val i = y * w + x; still = if (bright[i] > .8f && abs(bright[i] - near[i]) < .012f) still + 1 else 0 }
            // Cream has still places as well, with more cream over them.
            var top = y + still; var run = 0
            while (y > 0 && cover[(y - 1) * w + x] > .5f) { y--; val i = y * w + x; run = if (bright[i] > .7f && chroma[i] > .14f && chroma[i] < .4f) run + 1 else 0; if (run > more) top = y }
            top.toFloat()
        }
        // A few columns that found no end to it do not make a tower.
        val wide = max(2, (24 * scale).roundToInt()); val level = FloatArray(w) { x -> tops.copyOfRange(max(0, x - wide), min(w, x + wide + 1)).sortedArray().let { it[it.size * 2 / 3] } }
        val even = max(1, (9 * scale).roundToInt())
        return FloatArray(w) { x -> var sum = 0f; val from = max(0, x - even); val to = min(w - 1, x + even); for (k in from..to) sum += level[k]; sum / (to - from + 1) }
    }

    private val IVORY = floatArrayOf(1f, .955f, .86f)
    private val PALE = floatArrayOf(.98f, .87f, .57f)
    private val HONEY = floatArrayOf(.28f, .20f, .08f)
    private val LAMP = floatArrayOf(1.03f, .985f, .925f)
}
