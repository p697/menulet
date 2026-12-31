package com.ziweiliu.xiaojiudan.core

import com.ziweiliu.xiaojiudan.core.PigmentGrain.grain
import com.ziweiliu.xiaojiudan.core.PigmentGrain.smooth
import kotlin.math.*

/**
 * Oil paint straight from the tube, one stroke of a dry brush at a time, on bare paper (iOS `ThickPaint`): a third of it is streaks of
 * paper. Every pixel holds a colour, how well it is covered and how high the paint stands there; when the last stroke is down, one low
 * light from the upper left goes over all of it, so ridges shine, folds throw shadows and the paper lies below. In 1/1080 of the page's width.
 */
class ThickPaint(private val width: Int, tall: Double, private val hurry: Boolean = false, private val keep: () -> Unit = {}) {
    sealed interface Mark
    /**
     * The brush goes smoothly through `path`, lands full at the first and runs dry at the last. `half` is half of its breadth, `thick` how high
     * the paint stands on it, `colors` the one it was dipped in and a deeper and a lighter one that were never quite mixed in, and `full`
     * how much of its way it goes before the first hairs run out, of 1.
     */
    class Stroke(val path: List<Spot>, val half: Double, val thick: Double, val colors: List<Pigment>, val seed: Int, val full: Double = .2) : Mark {
        internal val way: List<Step> by lazy { way(path) }
        /** The middle of the stroke, as the brush went. */
        val line: List<Spot> get() = way.map { Spot(it.x.toDouble(), it.y.toDouble()) }
    }
    /** A drop that flew off the brush. */
    class Drip(val at: Spot, val radius: Double, val color: Pigment, val seed: Int) : Mark
    /** A point of the way, which way it runs there, and how far along it is. */
    internal class Step(val x: Float, val y: Float) { var dx = 0f; var dy = 0f; var s = 0f }

    val height = (width * tall / 1080).roundToInt()
    private val scale = width / 1080f
    /** Cover, red, green, blue. */
    private val paint = IntArray(width * height)
    private val relief = FloatArray(width * height)

    /** Rows in groups: strokes have to go down in order, but the rows of one do not need each other. */
    private fun bands(from: Int, to: Int, body: (Int, Int) -> Unit) { val tall = 32; if (from <= to) PigmentGrain.rows((to - from) / tall + 1, hurry) { keep(); val y = from + it * tall; body(y, min(to, y + tall - 1)) } }

    fun lay(mark: Mark) = when (mark) { is Stroke -> stroke(mark); is Drip -> drip(mark) }

    private class Ledge(val at: Float, val side: Float, val own: Float, val high: Float)

    private fun stroke(stroke: Stroke) {
        val way = stroke.way; val long = way.last().s; val dice = PigmentDice(stroke.seed)
        val a = (dice.next() * 200).toFloat(); val b = (dice.next() * 200).toFloat(); val half = stroke.half.toFloat(); val thick = stroke.thick.toFloat(); val full = stroke.full.toFloat()
        // Long ledges, where the paint folded over itself: where across the brush, facing which side, and how high.
        val ledges = Array(4) { i ->
            val v = -.7 + 1.4 * (i + .2 + dice.next() * .6) / 4; val side = if (dice.next() < .6) 1f else -1f; val own = dice.next() * 99
            Ledge(v.toFloat(), side, own.toFloat(), (.5 + dice.next() * .6).toFloat())
        }
        val wide = half * 1.12f; val ink = FloatArray(9) { val c = stroke.colors[it / 3]; (if (it % 3 == 0) c.r else if (it % 3 == 1) c.g else c.b).toFloat() * 255 }
        val top = max(0, ((way.minOf { it.y } - wide) * scale).toInt()); val low = min(height - 1, ((way.maxOf { it.y } + wide) * scale).toInt() + 1)
        bands(top, low) { from, to -> for (k in 0 until way.size - 1) piece(way[k], way[k + 1], from, to, long, half, wide, thick, full, a, b, ledges, ink) }
    }

    /** What lies between two points of the way, in some rows of the page. */
    private fun piece(p: Step, q: Step, from: Int, to: Int, long: Float, half: Float, wide: Float, thick: Float, full: Float, a: Float, b: Float, ledges: Array<Ledge>, ink: FloatArray) {
        val x1 = p.x - p.dy * wide; val x2 = p.x + p.dy * wide; val x3 = q.x - q.dy * wide; val x4 = q.x + q.dy * wide
        val y1 = p.y - p.dx * wide; val y2 = p.y + p.dx * wide; val y3 = q.y - q.dx * wide; val y4 = q.y + q.dx * wide
        val left = max(0, (min(min(x1, x2), min(x3, x4)) * scale).toInt()); val right = min(width - 1, (max(max(x1, x2), max(x3, x4)) * scale).toInt() + 1)
        val top = max(from, (min(min(y1, y2), min(y3, y4)) * scale).toInt()); val low = min(to, (max(max(y1, y2), max(y3, y4)) * scale).toInt() + 1)
        for (y in top..low) for (x in left..right) {
            // How far along the way this spot is, and how far beside it.
            val px = (x + .5f) / scale; val py = (y + .5f) / scale
            val start = (px - p.x) * p.dx + (py - p.y) * p.dy
            if (start < 0) continue
            val end = (px - q.x) * q.dx + (py - q.y) * q.dy
            if (end >= 0) continue
            val f = start / (start - end); val nx = -(p.dy + (q.dy - p.dy) * f); val ny = p.dx + (q.dx - p.dx) * f
            val off = (px - p.x - (q.x - p.x) * f) * nx + (py - p.y - (q.y - p.y) * f) * ny
            if (abs(off) > wide) continue
            val s = p.s + (q.s - p.s) * f; val side = if (off < 0) 0f else 1f

            // The outline: never quite even, a ragged heap where it lands, narrower where it leaves.
            var reach = half * (1 - .13f * grain(s / 120 + a, side * 9 + .5f) - .06f * grain(s / 31 + b, side * 7 + .5f) - .025f * grain(s / 8, side * 5 + .5f))
            if (s > long - half * .7f) { val m = (s - long + half * .7f) / (half * .7f); reach *= 1 - .45f * m * m }
            val landed = s - half * .12f + (grain(off / (half * .5f) + a, b) - .5f) * half * .36f + (grain(off / 19 + b, a) - .5f) * 11 + (grain(off / 6 + b, a) - .5f) * 3
            if (landed <= 0) continue
            if (landed < half * .62f) { val m = 1 - landed / (half * .62f); reach *= max(0f, 1 - m * m).pow(.42f) }
            val edge = min(reach - abs(off), landed * .9f)
            if (edge <= 0) continue

            // The hairs, which waver a little; and what is left in each of them.
            val hair = off + (grain(s / 210 + a, off / 120 + b) - .5f) * 22 + (grain(s / 60 + b, off / 70) - .5f) * 4
            val load = .36f * grain(hair / 30 + b, s / 2600) + .30f * grain(hair / 10 + a, s / 700) + .34f * grain(hair / 3 + a, s / 130)
            // The brush lands loaded, and soon the tooth of the paper takes only what stands highest on it.
            val run = max(0f, (s / long - full) / (1 - full))
            val dry = .36f + .13f * run + .12f * run * run * run - .40f * (1 - smooth(half * .2f, half * 1.7f, s)) + .16f * (grain(px / 2.6f, py / 2.6f) - .5f)
            val cover = min(1f, edge * .9f) * smooth(0f, .05f + .04f * run, load - dry)
            if (cover <= .01f) continue
            val fine = grain(hair / 3.7f + a, s / 260); val small = grain(hair / 7.5f + b, s / 330); val broad = grain(hair / 24 + a, s / 520 + 3)
            val wet = 1 - smooth(.25f, 1f, run)

            // How high it stands.
            var high = thick * (.34f + .5f * grain(hair / 70 + b, s / 700 + 9)) * (.35f + .65f * wet)
            high += (.5f - abs(2 * fine - 1)) * 2.2f * (.5f + wet * .5f) + (small - .5f) * 4.6f + (broad - .5f) * 5.5f
            for (ledge in ledges) {
                val tall = smooth(.38f, .62f, grain(s / 190 + ledge.own, 3.3f + ledge.own)) * thick * ledge.high * wet
                if (tall <= 0) continue
                val away = (hair - (ledge.at + (grain(s / 330 + ledge.own, ledge.own) - .5f) * .42f) * half) * ledge.side
                high += tall * exp(if (away < 0) away / 2.2f else -away / (half * .16f))
            }
            // Pressed out from under the brush, it gathers in folds along both sides.
            val lip = thick * (.45f + 1.9f * smooth(.3f, .78f, grain(s / 88 + a, side * 31 + 4))) * (1 - run * .9f); val breadth = 9 + 13 * grain(s / 70, side * 3 + b)
            val fold = 1 - abs(2 * grain((s + edge * 1.3f + 30 * grain(s / 50, edge / 20)) / 24 + b, edge / 22 + side * 17) - 1); val t = (edge - breadth) / breadth
            high += lip * exp(-t * t) * (.55f + .75f * fold)
            if (s < half * 1.3f) {
                val m = 1 - s / (half * 1.3f); val sway = (grain(s / 70 + a, off / 70 + b) - .5f) * 90
                val swirl = 1 - abs(2 * grain((s + sway) / 30 + a, (off + sway * .6f) / 75 + b) - 1); val curl = 1 - abs(2 * grain((s - sway) / 13 + b, (off + sway) / 40 + a) - 1)
                high = high * (1 - m * .55f) + thick * m * (1.7f * swirl + .5f * curl)
            }
            high = max(.6f, high * min(1f, .25f + edge / 7))

            // The colours lie side by side in streaks.
            val second = smooth(.5f, .58f, .56f * grain(hair / 40 + b * 2, s / 620) + .24f * grain(hair / 9 + a, s / 500) + .2f * fine)
            val third = smooth(.56f, .63f, .52f * grain(hair / 30 + a * 3, s / 520 + 7) + .26f * grain(hair / 8 + b, s / 420) + .22f * grain(hair / 2.4f + b, s / 200)) * .9f
            fun mixed(k: Int): Float { val c = ink[k] + (ink[k + 3] - ink[k]) * second; return c + (ink[k + 6] - c) * third }
            set(y * width + x, mixed(0), mixed(1), mixed(2), high, cover, .3f)
        }
    }

    /** New paint on whatever is there already; `under` is how much of what it lies on still lifts it. */
    private fun set(i: Int, r: Float, g: Float, b: Float, high: Float, cover: Float, under: Float) {
        val old = paint[i]; val was = old ushr 24
        fun over(k: Int, v: Float) = if (was == 0) v else (old shr k and 255).let { it + (v - it) * cover }
        paint[i] = (max(was, (cover * 255 + .5f).toInt()) shl 24) or ((over(16, r) + .5f).toInt() shl 16) or ((over(8, g) + .5f).toInt() shl 8) or (over(0, b) + .5f).toInt()
        relief[i] += (relief[i] * under + high - relief[i]) * cover
    }

    private fun drip(drip: Drip) {
        val dice = PigmentDice(drip.seed); val flat = (.75 + dice.next() * .25).toFloat(); val turn = dice.next() * 3.14; val c = cos(turn).toFloat(); val s = sin(turn).toFloat()
        val r = drip.radius.toFloat(); val x = drip.at.x.toFloat(); val y = drip.at.y.toFloat(); val seed = drip.seed.toFloat()
        val left = max(0, ((x - r * 1.4f) * scale).toInt()); val right = min(width - 1, ((x + r * 1.4f) * scale).toInt()); val top = max(0, ((y - r * 1.4f) * scale).toInt()); val low = min(height - 1, ((y + r * 1.4f) * scale).toInt())
        for (j in top..low) for (i in left..right) {
            val dx = (i + .5f) / scale - x; val dy = (j + .5f) / scale - y; val u = (dx * c + dy * s) / (r * 1.25f); val v = (dy * c - dx * s) / (r * flat)
            val away = sqrt(u * u + v * v) + (grain(i / 9f + seed, j / 9f) - .5f) * .25f
            if (away < 1) set(j * width + i, (drip.color.r * 255).toFloat(), (drip.color.g * 255).toFloat(), (drip.color.b * 255).toFloat(), r * .55f * sqrt(1 - max(0f, away) * away), min(1f, (1 - away) * r * scale), 1f)
        }
    }

    /** Puts the light on it. Bare paper takes `paper`, and the shadows on it. The painting is used up by this. */
    fun dry(paper: Pigment): IntArray {
        // Seven looks towards the light, each at a spot a little further off.
        val lookX = IntArray(7) { ((it + 1) * 1.056f * scale).roundToInt() }; val lookY = IntArray(7) { ((it + 1) * 1.2f * scale).roundToInt() }
        val sheet = floatArrayOf(paper.r.toFloat(), paper.g.toFloat(), paper.b.toFloat())
        bands(0, height - 1) { from, to -> for (y in from..to) {
            val up = max(0, y - 1) * width; val down = min(height - 1, y + 1) * width; val row = y * width
            for (x in 0 until width) {
                val i = row + x; val z = relief[i]; val spot = paint[i]; val cover = (spot ushr 24) / 255f; var over = 0f
                for (q in 0..6) if (lookX[q] <= x && lookY[q] <= y) over = max(over, relief[i - lookY[q] * width - lookX[q]] - z - (q + 1) * 1.52f)
                val shade = min(1f, over / 5) * if (cover > .5f) 1f else .55f
                var out = 255 shl 24; var gx = 0f; var gy = 0f; var n = 0f; var lit = 1f; var part = 1f; var gleam = 0f
                val painted = cover > .01f
                if (painted) {
                    gx = (relief[row + min(width - 1, x + 1)] - relief[row + max(0, x - 1)]) * scale * .5f; gy = (relief[down + x] - relief[up + x]) * scale * .5f; n = 1 / sqrt(gx * gx + gy * gy + 1)
                    val facing = max(0f, (gx * .52f + gy * .62f + .585f) * n) / .585f
                    lit = min(1.5f, .28f + .72f * facing) * (1 - .45f * shade)
                    if (lit < 1) part = max(0f, (lit - .28f) / .72f).pow(.8f)
                    // Still wet.
                    val mirror = max(0f, (gx * .30f + gy * .38f + .873f) * n)
                    if (mirror > .95f) gleam = .62f * mirror.pow(90) * smooth(.1f, .5f, sqrt(gx * gx + gy * gy)) * (1 - shade)
                }
                for (k in 0..2) {
                    var c = sheet[k] * (1 - shade * (if (k == 0) .36f else if (k == 1) .40f else .42f))
                    if (painted) {
                        val own = (spot shr (16 - k * 8) and 255) / 255f
                        // Shaded paint keeps its colour and gets deeper; lit paint goes towards white.
                        val deep = own * own * (if (k == 2) .62f else .66f) + own * .10f
                        var seen = if (lit < 1) deep + (own - deep) * part else own + (1 - own) * (lit - 1) * .55f
                        seen += (1 - seen) * gleam; c += (seen - c) * cover
                    }
                    out = out or ((c * 255 + .5f).toInt().coerceIn(0, 255) shl (16 - k * 8))
                }
                paint[i] = out
            }
        } }
        return paint
    }

    private companion object {
        fun way(path: List<Spot>): List<Step> {
            val run = path.zipWithNext { a, b -> hypot(b.x - a.x, b.y - a.y) }.sum(); val count = max(24, (run / 7).toInt()); val last = path.size - 1
            val way = List(count + 1) { i ->
                val at = min(last - 1e-6, i.toDouble() / count * last); val k = at.toInt(); val u = at - k; val a = path[max(0, k - 1)]; val b = path[k]; val c = path[k + 1]; val d = path[min(last, k + 2)]
                fun one(a: Double, b: Double, c: Double, d: Double) = (.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u * u * u)).toFloat()
                Step(one(a.x, b.x, c.x, d.x), one(a.y, b.y, c.y, d.y))
            }
            for (i in way.indices) {
                val a = way[max(0, i - 1)]; val b = way[min(count, i + 1)]; val long = max(1e-4f, hypot(b.x - a.x, b.y - a.y))
                way[i].dx = (b.x - a.x) / long; way[i].dy = (b.y - a.y) / long
                if (i > 0) way[i].s = way[i - 1].s + hypot(way[i].x - way[i - 1].x, way[i].y - way[i - 1].y)
            }
            return way
        }
    }
}
