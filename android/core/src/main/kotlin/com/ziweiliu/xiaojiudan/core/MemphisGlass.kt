package com.ziweiliu.xiaojiudan.core

import com.ziweiliu.xiaojiudan.core.PigmentGrain.soft
import kotlin.math.*

/**
 * A glass as a screen print (iOS `PigmentEasel.poster`): its picture in five flat inks at the most, a black line round it and a hard black
 * shadow to the lower right. What is clear in it is one more flat ink, thin enough for the shape behind it to show.
 */
object MemphisGlass {
    private const val LINE = 5.0
    private const val SHADOW = 8.0
    /** Clear film to leave around the glass, in 1/1080 of the page's width. */
    const val AIR = LINE + SHADOW + 4

    private val linear = FloatArray(1025) { val v = it / 1024.0; (if (v <= .04045) v / 12.92 else ((v + .055) / 1.055).pow(2.4)).toFloat() }

    /** `film` is straight ARGB and is changed in place; `scale` is pixels to 1/1080 of the page's width. */
    fun print(film: IntArray, w: Int, h: Int, scale: Double) {
        val all = w * h; val sharp = FloatArray(all) { (film[it] ushr 24) / 255f }
        // Broad shapes only: the grain of the watercolour goes before the inks are chosen.
        val far = max(1, (2.8 * scale).toInt()); val cover = soft(sharp, w, h, far)
        val x = soft(FloatArray(all) { (film[it] shr 16 and 255) / 255f * sharp[it] }, w, h, far); val y = soft(FloatArray(all) { (film[it] shr 8 and 255) / 255f * sharp[it] }, w, h, far); val z = soft(FloatArray(all) { (film[it] and 255) / 255f * sharp[it] }, w, h, far)
        // From here on the three planes are lightness and the two hues, as `Pigment.lab` has them, hue counting double.
        val sample = ArrayList<FloatArray>()
        for (i in 0 until all) {
            val a = cover[i]
            if (a <= .05f) { x[i] = 0f; y[i] = 0f; z[i] = 0f; continue }
            fun light(v: Float) = linear[(v / a * 1024 + .5f).toInt().coerceIn(0, 1024)]
            val r = light(x[i]); val g = light(y[i]); val b = light(z[i])
            val l = cbrt(.4122f * r + .5363f * g + .0815f * b); val m = cbrt(.2119f * r + .6807f * g + .1074f * b); val s = cbrt(.0883f * r + .2817f * g + .63f * b)
            x[i] = (.2105f * l + .7936f * m - .0041f * s) * .8f; y[i] = (1.978f * l - 2.4286f * m + .4506f * s) * 1.6f; z[i] = (.0259f * l + .7828f * m - .8087f * s) * 1.6f
            if (sharp[i] > .9f && i % 7 == 0) sample += floatArrayOf(x[i], y[i], z[i])
        }
        val inks = inks(sample, 5).sortedBy { it[0] }
        if (inks.isEmpty()) return
        // One coat for each ink, its edge pulled smooth; the last is clear glass. The thickest coat wins, and the second to it is remembered.
        val pick = ByteArray(all) { i ->
            if (sharp[i] <= .3f) -1 else if (sharp[i] <= .93f) inks.size.toByte() else {
                var best = 0; var least = Float.MAX_VALUE
                for (k in inks.indices) { val ink = inks[k]; val dx = x[i] - ink[0]; val dy = y[i] - ink[1]; val dz = z[i] - ink[2]; val d = dx * dx + dy * dy + dz * dz; if (d < least) { least = d; best = k } }
                best.toByte()
            }
        }
        val high = x; val next = y; val first = ByteArray(all); val second = ByteArray(all); high.fill(-1f); next.fill(-1f)
        for (k in 0..inks.size) {
            val coat = soft(FloatArray(all) { if (pick[it].toInt() == k) 1f else 0f }, w, h, max(1, (3.4 * scale).toInt()))
            for (i in 0 until all) { val v = coat[i]; if (v > high[i]) { next[i] = high[i]; second[i] = first[i]; high[i] = v; first[i] = k.toByte() } else if (v > next[i]) { next[i] = v; second[i] = k.toByte() } }
        }
        val flats = inks.map { ink ->
            val c = Lab(ink[0] / .8, ink[1] / 1.6, ink[2] / 1.6); val gain = if (c.chroma < .02) .6 else min(1.35, .23 / c.chroma)
            // Print is louder than watercolour; white stays white.
            Lab(if (c.x > .8) min(.99, c.x + .05) else c.x, c.y * gain, c.z * gain).pigment().let { floatArrayOf(it.r.toFloat(), it.g.toFloat(), it.b.toFloat(), 1f) }
        } + floatArrayOf(.5f, .496f, .485f, .5f)
        // How far every spot is from the glass, for the line round it.
        val body = soft(FloatArray(all) { if (sharp[it] > .3f) 1f else 0f }, w, h, max(1, (scale * 3).toInt())); val near = soft(reach(body, w, h), w, h, 1)
        val off = (SHADOW * scale).roundToInt(); val thick = (LINE * scale).toFloat(); val ink = MemphisPage.ink; val black = floatArrayOf(ink.r.toFloat(), ink.g.toFloat(), ink.b.toFloat(), 1f); val out = FloatArray(4)
        fun outer(i: Int) = (thick - near[i] + .5f).coerceIn(0f, 1f)
        for (v in 0 until h) for (u in 0 until w) {
            val i = v * w + u; val shadow = if (u >= off && v >= off) outer(i - off * w - off) else 0f; val edge = outer(i); val inside = ((body[i] - .5f) * 9 + .5f).coerceIn(0f, 1f)
            // Premultiplied from here, from the bottom up: shadow, line, inks. Where two coats are alike lies the soft line between them.
            val share = .5f + min(.5f, (high[i] - next[i]) * 4); val top = flats[first[i].toInt()]; val low = flats[second[i].toInt()]; val rim = edge * (1 - inside)
            for (c in 0..3) {
                var o = black[c] * shadow
                // The shadow does not show through the glass that throws it.
                if (edge > 0) { o = o * (1 - inside) + (low[c] + (top[c] - low[c]) * share) * inside; o = black[c] * rim + o * (1 - rim) }
                out[c] = o
            }
            val a = max(out[3], 1e-4f); fun byte(o: Float) = ((o / a).coerceIn(0f, 1f) * 255 + .5f).toInt()
            film[i] = ((min(1f, out[3]) * 255 + .5f).toInt() shl 24) or (byte(out[0]) shl 16) or (byte(out[1]) shl 8) or byte(out[2])
        }
    }

    private fun apart(a: FloatArray, b: FloatArray): Float { val x = a[0] - b[0]; val y = a[1] - b[1]; val z = a[2] - b[2]; return x * x + y * y + z * z }

    /** The few colours that stand for all of them: each next one is what the others are furthest from, then all settle. */
    private fun inks(sample: List<FloatArray>, count: Int): List<FloatArray> {
        if (sample.isEmpty()) return emptyList()
        fun middle(of: List<FloatArray>) = FloatArray(3) { c -> (of.sumOf { it[c].toDouble() } / of.size).toFloat() }
        val inks = mutableListOf(middle(sample)); val away = FloatArray(sample.size) { apart(sample[it], inks[0]) }
        while (inks.size < count) {
            // Not the one odd pixel, but something there is a little of.
            val ranked = sample.indices.sortedByDescending { away[it] }; val pick = ranked[min(ranked.size - 1, ranked.size / 60)]
            if (away[pick] <= .0012f) break
            inks += sample[pick]; for (i in sample.indices) away[i] = min(away[i], apart(sample[i], sample[pick]))
        }
        repeat(8) {
            val sums = Array(inks.size) { DoubleArray(4) }
            for (spot in sample) { var at = 0; for (k in 1 until inks.size) if (apart(spot, inks[k]) < apart(spot, inks[at])) at = k; val sum = sums[at]; for (c in 0..2) sum[c] += spot[c].toDouble(); sum[3]++ }
            for (k in inks.indices) if (sums[k][3] > 0) inks[k] = FloatArray(3) { (sums[k][it] / sums[k][3]).toFloat() }
        }
        return inks
    }

    /** How far every pixel is from the nearest one of the glass, in pixels, up to forty. */
    private fun reach(body: FloatArray, w: Int, h: Int): FloatArray {
        val far = FloatArray(w * h) { if (body[it] > .5f) 0f else 1e4f }
        for (s in intArrayOf(-1, 1)) for (j in 0 until h) for (i in 0 until w) {
            val x = if (s > 0) w - 1 - i else i; val y = if (s > 0) h - 1 - j else j; val at = y * w + x; var v = far[at]
            if (x + s in 0 until w) v = min(v, far[at + s] + 1)
            if (y + s in 0 until h) { v = min(v, far[at + s * w] + 1); if (x + s in 0 until w) v = min(v, far[at + s * w + s] + 1.414f); if (x - s in 0 until w) v = min(v, far[at + s * w - s] + 1.414f) }
            far[at] = v
        }
        for (i in far.indices) far[i] = min(far[i], 40f)
        return far
    }
}
