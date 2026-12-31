package com.ziweiliu.xiaojiudan.core

import com.ziweiliu.xiaojiudan.core.PigmentGrain.grain
import com.ziweiliu.xiaojiudan.core.PigmentGrain.smooth
import kotlin.math.*

/**
 * Great soft fields of colour on a dark ground (iOS `ColourField`): many thin glazes one over the other, each a little smaller than the
 * last, with edges like breath on glass and more light where a glass will stand. Measured in 1/1080 of the page's width.
 */
class ColourField(private val job: PrintJob.Field, width: Int, private val hurry: Boolean = false, private val keep: () -> Unit = {}) {
    /** The colours of one field at one end of it, from the bottom glaze to the light on top. */
    data class Glazes(val rim: Pigment, val deep: Pigment, val main: Pigment, val light: Pigment)
    /** `glazes` are evenly spaced colours from its left side to its right, one for a field of one colour. `lamps` are where it shines from within, around each glass. */
    class Field(val area: MenuRect, val glazes: List<Glazes>, val lamps: List<MenuRect>)

    /** Everything here is soft, so half the page's pixels are enough. */
    val width = max(1, width / 2); val height = max(1, (this.width * job.height).roundToInt())
    private val scale = this.width / 1080f
    private val paint = FloatArray(this.width * height * 3)

    init {
        val base = tint(job.ground); val air = tint(job.haze).let { FloatArray(3) { k -> it[k] - base[k] } }; val calm = job.calm.toFloat()
        PigmentGrain.rows(height, hurry) { y ->
            val far = (y + .5f) / scale; val left = (1 - smooth(calm - 200, calm, far)) * smooth(0f, 60f, far)
            for (x in 0 until this.width) {
                val haze = if (left > 0) (.10f + .16f * grain((x + .5f) / scale / 230, far / 150)) * left else 0f; val at = (y * this.width + x) * 3
                for (k in 0..2) paint[at + k] = base[k] + air[k] * haze
            }
        }
        job.fields.forEachIndexed { i, field -> keep(); glaze(field, (i * 17 + job.drinks.size * 3).toFloat()) }
    }

    private fun tint(color: Pigment) = floatArrayOf((color.r * 255).toFloat(), (color.g * 255).toFloat(), (color.b * 255).toFloat())

    private fun glaze(field: Field, own: Float) {
        val minX = field.area.x.toFloat(); val maxX = field.area.right.toFloat(); val minY = field.area.y.toFloat(); val maxY = field.area.bottom.toFloat(); val midY = (minY + maxY) / 2
        val foot = (job.height * 1080).toFloat(); val w = width; val last = field.glazes.size - 1
        val colors = field.glazes.map { arrayOf(tint(it.rim), tint(it.deep), tint(it.main), tint(it.main), tint(it.light)) }
        val lamps = field.lamps.map { floatArrayOf((it.x + it.width / 2).toFloat(), (it.y + it.height * .42).toFloat(), (it.width * .85).toFloat(), (it.height * .62).toFloat()) }
        val top = max(0, ((minY - 110) * scale).toInt()); val low = min(height - 1, ((maxY + 110) * scale).toInt() + 1)
        if (top > low) return
        PigmentGrain.rows(low - top + 1, hurry) { row ->
            val y = top + row; val fy = (y + .5f) / scale; val dy = min(fy - minY, maxY - fy); val upper = fy < midY; val high = if (upper) 0f else 5f; val above = (1 - smooth(foot - 70, foot - 4, fy)) * smooth(-14f, 46f, fy)
            for (x in 0 until w) {
                val fx = (x + .5f) / scale; val dx = min(fx - minX, maxX - fx); val side = if (fx < 540) 3.5f else 9.5f
                if (min(dx, dy) <= -100) continue
                // The edge breathes in slow waves. It is crisp above, where the light comes from, and sinks away below.
                val ex = (dx + (grain(fy / 120 + own, side) - .5f) * 34 + (grain(fy / 60 + own, side + 10) - .5f) * 16) / 34
                val ey = (dy + (grain(fx / 210 + own, 1.5f + high) - .5f) * 22 + (grain(fx / 70 + own, 21.5f + high) - .5f) * 8) / if (upper) 20f else 70f
                val inside = if (ex < ROUND && ey < ROUND) ROUND - sqrt((ROUND - ex) * (ROUND - ex) + (ROUND - ey) * (ROUND - ey)) else min(ex, ey)
                val cloud = (grain(fx / 230 + own, fy / 130 + own) - .5f) * 1.2f + (grain(fx / 90 + own, fy / 46) - .5f) * .7f
                val brush = (grain(fx / 420 + own, fy / 11) - .5f) + (grain(fx / 260, fy / 4.2f + own) - .5f) * .7f
                // One colour goes over into the next slowly, and not along a straight line.
                val along = if (last == 0) 0f else smooth(.24f, .76f, (fx - minX) / (maxX - minX) + (grain(fx / 210 + own, fy / 120) - .5f) * .26f) * last
                val k = min(max(0, last - 1), along.toInt()); val part = along - k; val from = colors[k]; val to = colors[min(last, k + 1)]
                val at = (y * w + x) * 3
                fun lay(i: Int, cover: Float) { for (c in 0..2) paint[at + c] += (from[i][c] + (to[i][c] - from[i][c]) * part - paint[at + c]) * min(1f, cover) }
                for (i in 0..3) {
                    val cover = smooth(-SOFT[i], SOFT[i], inside - INSET[i] + brush * SOFT[i] * .12f) * COVER[i] * (1 + cloud * .28f) * above
                    if (cover > .003f) lay(i, cover)
                }
                var lamp = 0f
                for (place in lamps) { val u = (fx - place[0]) / place[2]; val v = (fy - place[1]) / place[3]; lamp = max(lamp, exp(-(u * u + v * v))) }
                lay(4, smooth(.4f, 3f, inside) * max(0f, .26f + cloud * .36f + lamp * .56f + brush * .12f) * above)
            }
        }
    }

    /** The darkest, middle and lightest paint under `area`, as relative luminance; the extreme tenths do not count. */
    fun light(area: MenuRect): Triple<Double, Double, Double> {
        val found = ArrayList<Double>(); var y = area.y
        while (y <= area.bottom) {
            var x = area.x
            while (x <= area.right) {
                val at = ((y * scale).toInt().coerceIn(0, height - 1) * width + (x * scale).toInt().coerceIn(0, width - 1)) * 3
                found += Pigment(paint[at] / 255.0, paint[at + 1] / 255.0, paint[at + 2] / 255.0).relativeLuminance
                x += 9
            }
            y += 9
        }
        if (found.isEmpty()) return Triple(.0, .0, .0)
        found.sort()
        return Triple(found[found.size / 10], found[found.size / 2], found[found.size - 1 - found.size / 10])
    }

    /** Dark or pale, by the paint that is really there: one ink for every name. */
    fun inks(): List<Pigment> = job.names.map { area ->
        val (low, middle, high) = light(area)
        val black = ((low + middle) / 2 + .05) / (FieldPage.dark.relativeLuminance + .05); val white = (FieldPage.pale.relativeLuminance + .05) / ((high + middle) / 2 + .05)
        if (white > 3.8 || white > black) FieldPage.pale else FieldPage.dark
    }

    /** The film as opaque pixels, `width` by `height`. */
    fun pixels() = IntArray(width * height) { i ->
        fun part(k: Int) = (paint[i * 3 + k] + .5f).coerceIn(0f, 255f).toInt()
        (255 shl 24) or (part(0) shl 16) or (part(1) shl 8) or part(2)
    }

    companion object {
        private const val ROUND = 1.6f
        // Where in the breadth of the edge each glaze ends, over how much of it it fades, and how much of what is below it covers.
        private val INSET = floatArrayOf(-.55f, -.15f, .35f, .8f); private val SOFT = floatArrayOf(.75f, .7f, .8f, 1f); private val COVER = floatArrayOf(.55f, .66f, .78f, .62f)

        /** The tooth of the canvas, laid over the whole page once the film has been spread on it, down to `calm`. */
        fun tooth(page: IntArray, width: Int, calm: Double) {
            val dice = PigmentDice(77); val scale = width / 1080f; val height = page.size / width
            for (y in 0 until height) {
                val tooth = .024f * (1 - smooth((calm - 100).toFloat(), calm.toFloat(), y / scale))
                if (tooth <= 0) break
                for (x in 0 until width) {
                    val i = y * width + x; val c = page[i]; val m = 1 + (dice.next().toFloat() - .5f) * tooth
                    fun part(shift: Int) = min(255, ((c shr shift and 255) * m + dice.next().toFloat()).toInt())
                    page[i] = (255 shl 24) or (part(16) shl 16) or (part(8) shl 8) or part(0)
                }
            }
        }

        /**
         * A glass that is only light: what is bright in its picture shines, what is dark lets the field through, and its outline is drawn
         * in light as well. A little of the light hangs in the air around it. `film` holds the glass alone, not premultiplied, `scale` pixels to a unit.
         */
        fun shine(film: IntArray, w: Int, h: Int, scale: Float, light: Pigment = FieldPage.light) {
            val alpha = FloatArray(film.size) { (film[it] ushr 24) / 255f }
            fun red(c: Int) = (c shr 16 and 255) / 255f
            fun green(c: Int) = (c shr 8 and 255) / 255f
            fun blue(c: Int) = (c and 255) / 255f
            val body = PigmentGrain.soft(FloatArray(film.size) { val c = film[it]; (red(c) * .3f + green(c) * .59f + blue(c) * .11f) * alpha[it] }, w, h, max(1, (scale * 1.2f).toInt()))
            var line = FloatArray(film.size)
            for (y in 1 until h - 1) for (x in 1 until w - 1) {
                val at = y * w + x; val gx = alpha[at + 1] - alpha[at - 1] + body[at + 1] - body[at - 1]; val gy = alpha[at + w] - alpha[at - w] + body[at + w] - body[at - w]
                line[at] = min(1f, sqrt(gx * gx + gy * gy) * 1.2f)
            }
            line = PigmentGrain.soft(line, w, h, max(1, scale.toInt()))
            val glow = PigmentGrain.soft(body, w, h, max(1, (12 * scale).toInt()))
            val tr = light.r.toFloat(); val tg = light.g.toFloat(); val tb = light.b.toFloat()
            for (at in film.indices) {
                val c = film[at]; val a = alpha[at]; val r = red(c); val g = green(c); val b = blue(c)
                // Milk is bright all over; what models it is how much brighter a place is than those around it.
                val rise = ((body[at] - .25f) / .75f).coerceIn(0f, 1f); val form = (.62f + (body[at] - glow[at]) * 2.6f).coerceIn(0f, 1f); val bright = rise * rise * (3 - 2 * rise) * a * form
                val shine = min(1f, max(bright, line[at] * .8f) + glow[at] * .2f)
                // The drink keeps its colour, turned towards the light.
                val high = max(r, max(g, b)); val low = min(r, min(g, b)); val hue = if (high > .01f) (high - low) / high else 0f; val own = hue * .75f * a; val full = max(.2f, high)
                fun part(tint: Float, v: Float) = ((tint + (v / full - tint) * own).coerceIn(0f, 1f) * 255).toInt()
                film[at] = ((min(1f, shine + hue * a * .35f) * 255).toInt() shl 24) or (part(tr, r) shl 16) or (part(tg, g) shl 8) or part(tb, b)
            }
        }
    }
}
