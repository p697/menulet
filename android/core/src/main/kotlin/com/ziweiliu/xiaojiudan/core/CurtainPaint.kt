package com.ziweiliu.xiaojiudan.core

import com.ziweiliu.xiaojiudan.core.PigmentGrain.grain
import com.ziweiliu.xiaojiudan.core.PigmentGrain.smooth
import kotlin.math.*

/**
 * The dyed lengths of 色幕 (iOS `PigmentEasel.hang`). Colour is laid as dye is: more of it is deeper and louder, never greyer. Measured in
 * 1/1080 of the page's width.
 */
object CurtainPaint {
    /**
     * One length from the top of the page to its foot, the glass in front of it, and the darker dye it was dipped in, up to a line just
     * behind the foot of the glass. `cup` is the painted part of its picture; `axis` is where the middle of its foot stands, `middle` the
     * same as a share of its width, and `stance` the width of the foot.
     */
    class Hanging(val drink: Int, val left: Double, val right: Double, val up: Pigment, val deep: Pigment, val cup: MenuRect, val axis: Double, val middle: Double, val stance: Double)

    /** A glass is looked at in this many rows and columns for the light that comes through it. */
    const val FINE = 48

    /** The page without its glasses, `width` pixels across. `films` are the painted parts of the drinks' pictures, `FINE` by `FINE`, not premultiplied, in the order of the menu. */
    fun hang(job: PrintJob.Curtain, width: Int, films: List<IntArray>, hurry: Boolean = false, keep: () -> Unit = {}): IntArray {
        val hangings = job.hangings; val n = hangings.size; val height = (width * job.height).roundToInt(); val unit = 1080f / width; val tall = (job.height * 1080).toFloat(); val floor = job.floor.toFloat()
        val ground = parts(job.ground); val shade = Shade(job, films)
        fun dye(color: Pigment, under: Pigment) = parts(color).let { c -> val u = parts(under); FloatArray(3) { ln(max(.01f, min(1f, c[it] / u[it]))) } }
        val thin = hangings.map { dye(it.up, job.ground) }; val strong = hangings.map { dye(it.deep, it.up) }
        // Where every length is dipped to, and where it ends, all along the page.
        val dip = FloatArray(n * width); val hem = FloatArray(n * width)
        hangings.forEachIndexed { i, hanging ->
            val own = i * 13.7f; val line = (hanging.cup.bottom - hanging.stance * hanging.cup.width * .12 - 8).toFloat()
            for (px in 0 until width) {
                val x = (px + .5f) * unit
                dip[i * width + px] = line + (grain(x * .005f + own, 3f) - .5f) * 30 + (grain(x * .017f + own, 7f) - .5f) * 9 + (grain(x * .06f, 11f + i) - .5f) * 2.5f
                hem[i * width + px] = floor - 6 + UNEVEN[i % 6] + (grain(x * .011f, i * 5f + 1) - .5f) * 8 + (grain(x * .06f, i + 40f) - .5f) * 2
            }
        }
        val page = IntArray(width * height)
        PigmentGrain.rows(height, hurry) { py ->
            if (py % 64 == 0) keep()
            val y = (py + .5f) * unit; val edges = FloatArray(n + 1) { -40f }; edges[n] = 1120f
            for (i in 1 until n) edges[i] = hangings[i].left.toFloat() + (grain(y * .006f, i * 7f) - .5f) * 6 + (grain(y * .05f, i * 9f + 3) - .5f) * 1.5f
            // The tooth of the paper ends before the page does, so that it runs into the plain strip below.
            val tooth = .03f * smooth(0f, 60f, tall - y); val top = 1.06f + .16f * (1 - smooth(0f, 420f, y)); val light = FloatArray(3); var i = 0
            for (px in 0 until width) {
                val x = (px + .5f) * unit
                while (i < n - 1 && x > edges[i + 1]) i++
                val grit = grain(x * .52f, y * .52f) * .55f + grain(x * 1.07f + 9, y * 1.07f) * .45f - .5f
                val edge = min(min(x - edges[i], edges[i + 1] - x), hem[i * width + px] - y); val cover = smooth(.9f, 2.6f, edge + grit * 1.6f)
                var dye = 0f; var deep = 0f
                if (cover > 0) {
                    val hanging = hangings[i]; val own = i * 13.7f; val cup = hanging.cup
                    val wide = grain(x * .0042f + own, y * .0031f + own * .4f); val middle = grain(x * .0115f + own * 2, y * .0085f); val small = grain(x * .034f + own, y * .03f)
                    val cloud = wide * .5f + middle * .32f + small * .18f - .5f
                    // Light comes through behind the glass.
                    val hx = (x - hanging.axis.toFloat()) / (cup.width * .72).toFloat(); val hy = (y - cup.bottom.toFloat() + (cup.height * .6).toFloat()) / (cup.height * .62).toFloat()
                    dye = top + cloud * .8f - .42f * exp(-(hx * hx + hy * hy))
                    // The rim of an old puddle, sharp on the outside.
                    val pool = wide * .62f + middle * .3f + small * .08f - .56f
                    dye += if (pool > 0) .13f * exp(-pool / .03f) - .07f * smooth(0f, .05f, pool) else if (pool > -.03f) .13f * exp(pool / .004f) else 0f
                    // Colour gathers along the edges.
                    if (edge < 90) dye += .34f * exp(-edge / 4.2f) + .07f * exp(-edge / 20)
                    val under = y - dip[i * width + px]; val drag = 1 + grit * .34f
                    if (under > -2) deep = smooth(-1.5f, 2.5f, under) * max(0f, .46f + .34f * exp(-max(0f, under) / 8) + .2f * exp(-under / 60) + cloud * .35f + .16f * smooth(floor - 180, floor, y))
                    dye = max(.2f, dye) * drag; deep *= drag
                    shade.at(x, y, light)
                }
                var ink = 255
                for (k in 0..2) {
                    var c = ground[k]
                    if (cover > 0) c += (c * exp(thin[i][k] * dye + strong[i][k] * deep) * light[k] - c) * cover
                    ink = (ink shl 8) or (c * (1 + grit * tooth) * 255 + .5f).toInt().coerceIn(0, 255)
                }
                page[py * width + px] = ink
            }
        }
        return page
    }

    private val UNEVEN = floatArrayOf(0f, 5f, -4f, 3f, -2f, 4f)
    private fun parts(c: Pigment) = floatArrayOf(c.r.toFloat(), c.g.toFloat(), c.b.toFloat())

    /** What the glasses keep of the light: soft where they touch, and beyond that their own colours lying on the table. */
    private class Shade(job: PrintJob.Curtain, films: List<IntArray>) {
        private val high = ceil(job.height * 1080 / CELL).toInt() + 1
        private var film = FloatArray(high * WIDE * 3) { 1f }

        init {
            for (hanging in job.hangings) {
                val cup = hanging.cup; val seen = films[hanging.drink]; val foot = cup.bottom; val run = max(1.0, min(.42 * cup.height, job.floor - foot)); val half = hanging.stance * cup.width / 2
                for (j in max(0, ((foot - cup.height * .1) / CELL).toInt()) until min(high, max(1, ((foot + run) / CELL).toInt() + 2))) for (i in 0 until WIDE) {
                    val x = (i + .5) * CELL; val y = (j + .5) * CELL; val along = (y - foot + cup.height * .02) / run; val at = (j * WIDE + i) * 3
                    val across = (x - hanging.axis - along * cup.height * .34) / cup.width + hanging.middle
                    if (along >= 0 && along < 1 && across >= 0 && across < 1) {
                        val c = seen[((1 - along) * (FINE - 1)).toInt() * FINE + (across * FINE).toInt()]; val strength = (c ushr 24) / 255.0 * (1 - along).pow(1.5) * .6
                        for (k in 0..2) film[at + k] *= (1 - (1 - ((c shr (16 - k * 8) and 255) / 255.0 * .75 + .05)) * strength).toFloat()
                    }
                    val ex = (x - hanging.axis - half * .1) / (half * 1.12); val ey = (y - foot + half * .1) / (half * .26 + 5); val touch = .55 * exp(-1.4 * (ex * ex + ey * ey))
                    for (k in 0..2) film[at + k] *= (1 - TOUCH[k] * touch).toFloat()
                }
            }
            repeat(2) { for (step in intArrayOf(3, WIDE * 3)) { val from = film.copyOf(); for (k in step until film.size - step) film[k] = (from[k - step] + from[k] * 2 + from[k + step]) / 4 } }
        }

        fun at(x: Float, y: Float, out: FloatArray) {
            val fx = (x / CELL.toFloat() - .5f).coerceIn(0f, WIDE - 1.001f); val fy = (y / CELL.toFloat() - .5f).coerceIn(0f, high - 1.001f); val i = fx.toInt(); val j = fy.toInt(); val u = fx - i; val v = fy - j; val at = (j * WIDE + i) * 3; val low = at + WIDE * 3
            for (k in 0..2) out[k] = (film[at + k] * (1 - u) + film[at + 3 + k] * u) * (1 - v) + (film[low + k] * (1 - u) + film[low + 3 + k] * u) * v
        }

        private companion object { const val CELL = 6.0; const val WIDE = 180; val TOUCH = doubleArrayOf(.62, .7, .72) }
    }
}
