package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * Oil paint on canvas (iOS `OilPaint`). Every pixel holds a colour and how thick the paint lies there; a stroke drags both along under
 * the hairs of a flat brush, and one low light from the upper left shows them when the page is done. In 1/1080 of the page's width.
 */
internal class OilPaint(draft: PaintFilm, private val width: Int, private val height: Int, private val hurry: Boolean = false, private val keep: () -> Unit = {}) {
    /**
     * `reach` and `breadth` are half of its length and of its width, `bend` how far both ends curl away from the straight line. The brush
     * carries two colours that were never quite mixed. `first` is the hair it begins with, of 1.
     */
    class Stroke(val x: Double, val y: Double, val reach: Double, val breadth: Double, val angle: Double, val color: Tint, val other: Tint,
                 val bend: Double = 0.0, val body: Double = 1.0, val relief: Double = 1.0, val first: Double = 0.0)

    private val scale = width / 1080f
    /** Red, green, blue, thickness. */
    private val wet = FloatArray(width * height * 4)
    private val waiting = ArrayList<Laid>()

    /** Rows in groups: the strokes of a page have to go down in order, but no row looks at another. */
    private fun bands(body: (Int, Int) -> Unit) { val tall = 40; PigmentGrain.rows((height + tall - 1) / tall, hurry) { keep(); body(it * tall, min(height, (it + 1) * tall) - 1) } }

    // It starts from the draft itself, so nothing bare shows between the strokes.
    init {
        val across = draft.width / width.toFloat(); val down = draft.height / height.toFloat()
        bands { from, to -> for (y in from..to) {
            val v = max(0f, (y + .5f) * down - .5f); val top = min(v.toInt(), draft.height - 1); val low = min(top + 1, draft.height - 1); val q = v - top
            for (x in 0 until width) {
                val u = max(0f, (x + .5f) * across - .5f); val left = min(u.toInt(), draft.width - 1); val right = min(left + 1, draft.width - 1); val p = u - left
                val a = draft.ink[top * draft.width + left]; val b = draft.ink[top * draft.width + right]; val c = draft.ink[low * draft.width + left]; val d = draft.ink[low * draft.width + right]; val i = (y * width + x) * 4
                for (k in 0..2) { val s = 16 - k * 8; val e = (a shr s and 255) * (1 - p) + (b shr s and 255) * p; val f = (c shr s and 255) * (1 - p) + (d shr s and 255) * p; wet[i + k] = e * (1 - q) + f * q }
                wet[i + 3] = BED
            }
        } }
    }

    /** Lays what is painted on clear film over the paint: glasses that show the water behind them. */
    fun lay(film: PaintFilm) {
        flush()
        for (i in film.ink.indices) {
            val c = film.ink[i]; if (c ushr 24 == 0) continue
            val left = 1 - (c ushr 24) / 255f; val at = i * 4
            wet[at] = wet[at] * left + (c shr 16 and 255); wet[at + 1] = wet[at + 1] * left + (c shr 8 and 255); wet[at + 2] = wet[at + 2] * left + (c and 255); wet[at + 3] = wet[at + 3] * left + BED * (1 - left)
        }
    }

    /** A stroke with everything it needs worked out once. */
    private class Laid(val stroke: Stroke, val cx: Float, val cy: Float, val reach: Float, val breadth: Float, val c: Float, val s: Float, val bend: Float, val left: Int, val right: Int, val top: Int, val low: Int)

    fun lay(stroke: Stroke) {
        val cx = stroke.x.toFloat() * scale; val cy = stroke.y.toFloat() * scale; val reach = max(1f, stroke.reach.toFloat() * scale); val breadth = max(.8f, stroke.breadth.toFloat() * scale)
        val c = cos(stroke.angle).toFloat(); val s = sin(stroke.angle).toFloat(); val bend = stroke.bend.toFloat() * scale
        val wide = abs(c) * reach + abs(s) * (breadth + abs(bend)) + 1; val high = abs(s) * reach + abs(c) * (breadth + abs(bend)) + 1
        val left = max(0, (cx - wide).toInt()); val right = min(width - 1, (cx + wide).toInt() + 1); val top = max(0, (cy - high).toInt()); val low = min(height - 1, (cy + high).toInt() + 1)
        if (left > right || top > low) return
        waiting += Laid(stroke, cx, cy, reach, breadth, c, s, bend, left, right, top, low)
        if (waiting.size >= 6_000) flush()
    }

    private fun flush() {
        if (waiting.isEmpty()) return
        bands { from, to -> for (laid in waiting) if (laid.top <= to && laid.low >= from) drag(laid, max(from, laid.top), min(to, laid.low)) }
        waiting.clear()
    }

    private fun drag(laid: Laid, from: Int, to: Int) {
        val stroke = laid.stroke; val first = (stroke.first * 256).toInt(); val c = laid.c; val s = laid.s; val reach = laid.reach; val breadth = laid.breadth; val bend = laid.bend; val body = stroke.body.toFloat(); val relief = stroke.relief.toFloat()
        val r = stroke.color.r.toFloat(); val g = stroke.color.g.toFloat(); val b = stroke.color.b.toFloat(); val dr = stroke.other.r.toFloat() - r; val dg = stroke.other.g.toFloat() - g; val db = stroke.other.b.toFloat() - b
        // One hair is about two pixels wide; the edge is soft over one.
        val count = max(1.5f, breadth * .55f); val hairs = hairs; val wet = wet
        for (y in from..to) {
            val dy = y - laid.cy
            for (x in laid.left..laid.right) {
                val dx = x - laid.cx; val t = (dx * c + dy * s) / reach
                if (t <= -1 || t >= 1) continue
                val v = (dy * c - dx * s - bend * t * t) / breadth; val away = 1 - abs(v)
                if (away <= 0) continue
                val hair = hairs[((first + ((v + 1) * count).toInt() and 255) shl 6) or ((t + 1) * 31.9f).toInt()]; val side = (1 - away) * (1 - away)
                // It lands full and runs dry, hair by hair, towards the end; the corners are rubbed off.
                val start = (1 + t) * 5 - side * .8f; val end = (1 - t) * 2.6f - (1 - hair) * 1.25f - (1 - away) * .5f
                val cover = min(1f, max(0f, min(start, end))) * min(1f, away * breadth) * body
                if (cover <= .01f) continue
                val k = min(1f, max(0f, (hair - .3f) * 1.9f)); val i = (y * width + x) * 4
                wet[i] += (r + dr * k - wet[i]) * cover; wet[i + 1] += (g + dg * k - wet[i + 1]) * cover; wet[i + 2] += (b + db * k - wet[i + 2]) * cover
                wet[i + 3] += (BED + ((hair - .4f) * .6f + side * .5f) * relief - wet[i + 3]) * cover
            }
        }
    }

    /** Dry, with the light on it. `thick` is how much of the paint's relief shows. */
    fun finish(thick: Float = 34f): IntArray {
        flush()
        val out = IntArray(width * height)
        bands { from, to -> for (y in from..to) {
            val up = max(0, y - 1) * width; val down = min(height - 1, y + 1) * width
            for (x in 0 until width) {
                val i = (y * width + x) * 4; val rise = (wet[(down + min(width - 1, x + 1)) * 4 + 3] - wet[(up + max(0, x - 1)) * 4 + 3]) * thick
                // Lit ridges are warm, their shadows violet.
                val lit = rise > 0; val high = if (lit) min(rise, 34f) else max(rise, -30f)
                out[y * width + x] = PaintFilm.pack(255f, wet[i] + high * if (lit) 1f else .95f, wet[i + 1] + high * if (lit) .95f else 1f, wet[i + 2] + high * if (lit) .84f else .74f)
            }
        } }
        return out
    }

    private companion object {
        /** How thick the paint lies where nothing was done to it. */
        const val BED = .4f
        /** How much paint each hair of a brush holds, 256 hairs by 64 steps along the stroke. */
        val hairs: FloatArray by lazy {
            val dice = PigmentDice(41); val hairs = FloatArray(256 * 64)
            for (hair in 0 until 256) {
                val load = dice.next().toFloat(); val marks = FloatArray(9) { dice.next().toFloat() }
                for (step in 0 until 64) { val t = step / 8f; val i = t.toInt(); val p = t - i; hairs[hair * 64 + step] = load * .62f + (marks[i] * (1 - p) + marks[i + 1] * p) * .38f }
            }
            hairs
        }
    }
}
