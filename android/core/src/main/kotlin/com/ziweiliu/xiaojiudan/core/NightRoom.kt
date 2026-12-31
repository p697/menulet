package com.ziweiliu.xiaojiudan.core

import com.ziweiliu.xiaojiudan.core.PigmentGrain.grain
import com.ziweiliu.xiaojiudan.core.PigmentGrain.smooth
import kotlin.math.*

/** A dark room with one warm lamp behind the drinks, and the polished counter they stand on (iOS `NightRoom`). In 1/1080 of the page's width. */
object NightRoom {
    /** One drink, from the back of the room to the front. `light` is 1 in the front row, a little less further back. */
    class Seat(val drink: Int, val light: Double)

    /**
     * A picture cut to a part of the page, in pixels: the drink as it looks in the dark, not premultiplied, and in the alpha of `cover` the
     * same picture with everything inside its outline covered.
     */
    class Glass(val left: Int, val top: Int, val width: Int, val height: Int, val ink: IntArray, val cover: IntArray)

    /** `glass` lends one drink at a time, its painted part and a little air around it. */
    fun paint(job: PrintJob.Night, width: Int, hurry: Boolean = false, keep: () -> Unit = {}, glass: (Int) -> Glass): IntArray {
        val height = (width * job.height).roundToInt(); val room = room(job, width, height, hurry, keep); val page = room.copyOf()
        val sheet = Sheet(page, width, height, width / 1080f); val before = mutableListOf<MenuRect>()
        for (seat in job.seats) {
            keep()
            val body = job.cups[seat.drink].let { MenuRect(it.x * 1080, it.y * 1080, it.width * 1080, it.height * 1080) }; val cut = glass(seat.drink); val light = seat.light.toFloat()
            sheet.mirror(cut, body, .46f * light)
            // Through a glass one sees the room, and only a hint of the drinks behind it.
            if (before.any { it.x < body.right && body.x < it.right && it.y < body.bottom && body.y < it.bottom }) sheet.clear(cut, room)
            before += body
            // The lamp shines through the drink onto the counter.
            val x = body.x + body.width / 2
            sheet.pool(x, body.bottom + 12, body.width * .62, body.width * .15, voice(job.drinks[seat.drink]), .22f * light, screen = true)
            sheet.pool(x, body.bottom - 5, body.width * .36, body.width * .05, Pigment(.0, .02, .02), .62f, screen = false)
            sheet.lay(cut, light)
        }
        sheet.close(job.ground)
        return page
    }

    /** What shines through a drink. */
    fun voice(drink: PrintDrink) = MenuPictures.rich(drink.colors.first().mix(drink.colors.last(), .4), 1.9)

    /** Wall, lamp light, arc and counter, pixel by pixel: so much dark needs a grain, or it falls into bands. */
    private fun room(job: PrintJob.Night, w: Int, h: Int, hurry: Boolean, keep: () -> Unit): IntArray {
        val unit = 1080f / w; val tall = (job.height * 1080).toFloat(); val edge = job.edge.toFloat(); val radius = job.radius.toFloat(); val crown = job.crown.toFloat(); val middle = crown + radius; val lamp = job.lamp.toFloat()
        val wall = floatArrayOf(10 / 255f, 41 / 255f, 33 / 255f); val wood = floatArrayOf(7 / 255f, 25 / 255f, 21 / 255f); val end = floatArrayOf(job.ground.r.toFloat(), job.ground.g.toFloat(), job.ground.b.toFloat())
        val glow = floatArrayOf(1f, .58f, .24f); val gold = floatArrayOf(.95f, .75f, .42f)
        fun bell(v: Float) = if (abs(v) > 4) 0f else exp(-v * v)
        val out = IntArray(w * h)
        PigmentGrain.rows(h, hurry) { row ->
            if (row % 32 == 0) keep()
            val y = (row + .5f) * unit; val under = smooth(edge - 1.2f, edge + 1.2f, y); val depth = max(0f, (y - edge) / max(1f, tall - edge)); val lip = bell((y - edge) / 1.5f) * .4f
            val last = smooth(tall - 130, tall - 4, y); val down = y - lamp; val turn = y - middle; val high = .62f + .38f * smooth(middle, crown, y); val dim = exp(-depth * 1.5f) * .25f; val deep = 1.25f - .45f * depth
            for (column in 0 until w) {
                val x = (column + .5f) * unit; val across = x - 540; var shade = 0f; var warm = 0f; var arc = 0f
                if (under < 1) {
                    val plaster = grain(x / 210, y / 150) * .6f + grain(x / 64 + 40, y / 47) * .27f + grain(x / 21, y / 17 + 90) * .13f - .5f
                    val far = (across * across + down * down) / (radius * radius); val light = exp(-far * 2.1f) * .43f + exp(-far * .55f) * .045f
                    // Where the lamp is, its gold takes the place of the green instead of turning it to olive.
                    shade = (1.28f - .86f * smooth(0f, 1.15f, sqrt(across * across / 672_400 + down * down / 1_102_500))) * (1 + plaster * .5f) * (1 - light * 1.5f)
                    val ring = sqrt(across * across + turn * turn) - radius
                    if (abs(ring) < 46) arc = (bell(ring / 1.22f) * .74f + bell(ring / 11.4f) * .085f) * high
                    warm = light * (1 + plaster * .32f) + if (ring < 1) .022f else 0f
                }
                val sheen = if (under > 0) bell(across / (radius * 1.02f)) * dim * (.72f + .56f * grain(x / 420, y / 6)) else 0f
                val rim = if (lip > .001f) lip * bell(across / (radius * 1.3f)) else 0f
                val speck = (PigmentGrain.speckle(row * w + column + row / 60 * 977) - .5f) * 2.6f * (1 - last) + .5f
                var ink = 255
                for (k in 0..2) {
                    var c = (wall[k] * shade + glow[k] * warm + gold[k] * arc) * (1 - under) + (wood[k] * deep + glow[k] * sheen) * under + gold[k] * rim
                    c = c * (1 - last) + end[k] * last
                    ink = (ink shl 8) or (c * 255 + speck).toInt().coerceIn(0, 255)
                }
                out[row * w + column] = ink
            }
        }
        return out
    }

    /** The photograph as it is put together. */
    private class Sheet(val page: IntArray, val w: Int, val h: Int, val scale: Float) {
        private inline fun blend(at: Int, alpha: Float, color: (Int, Int) -> Float) {
            val under = page[at]; var ink = 255
            for (k in 0..2) { val d = under shr (16 - k * 8) and 255; ink = (ink shl 8) or (d + (color(k, d) - d) * alpha + .5f).toInt().coerceIn(0, 255) }
            page[at] = ink
        }

        fun lay(glass: Glass, light: Float) = over(glass) { at, own ->
            val c = glass.ink[own]; val a = c ushr 24
            if (a > 0) blend(at, a / 255f) { k, _ -> (c shr (16 - k * 8) and 255) * light }
        }
        fun clear(glass: Glass, room: IntArray) = over(glass) { at, own ->
            val a = glass.cover[own] ushr 24
            if (a > 0) { val c = room[at]; blend(at, a / 255f * .74f) { k, _ -> (c shr (16 - k * 8) and 255).toFloat() } }
        }
        private inline fun over(glass: Glass, body: (Int, Int) -> Unit) {
            for (y in max(0, -glass.top) until min(glass.height, h - glass.top)) for (x in max(0, -glass.left) until min(glass.width, w - glass.left)) body((glass.top + y) * w + glass.left + x, y * glass.width + x)
        }

        /** The upper part fades first, and the wood blurs what is left. */
        fun mirror(glass: Glass, body: MenuRect, alpha: Float) {
            val foot = (body.bottom * scale).toFloat(); val from = ((body.bottom - 5) * scale).roundToInt(); val deep = min(body.height, 240.0).toFloat() * scale; val run = min(deep, (body.height * .46).toFloat() * scale)
            val reach = max(1, (1.4f * scale).roundToInt()); val parts = FloatArray(4)
            for (y in 0 until run.toInt()) {
                val row = from + y; val away = (y + .5f) / run; val fade = alpha * if (away < .5f) 1 - .58f * away * 2 else .42f * (2 - away * 2); val source = (foot - y - .5f).toInt() - glass.top
                if (row !in 0 until h || source !in 0 until glass.height) continue
                for (x in max(0, -glass.left) until min(glass.width, w - glass.left)) {
                    parts.fill(0f); var seen = 0
                    for (j in max(0, source - reach)..min(glass.height - 1, source + reach)) for (i in max(0, x - reach)..min(glass.width - 1, x + reach)) {
                        val c = glass.ink[j * glass.width + i]; val a = (c ushr 24) / 255f; seen++
                        if (a > 0) { parts[3] += a; for (k in 0..2) parts[k] += (c shr (16 - k * 8) and 255) * a }
                    }
                    if (parts[3] > 0) blend(row * w + glass.left + x, parts[3] / seen * fade) { k, _ -> parts[k] / parts[3] }
                }
            }
        }

        fun pool(x: Double, y: Double, wide: Double, high: Double, color: Pigment, alpha: Float, screen: Boolean) {
            val cx = (x * scale).toFloat(); val cy = (y * scale).toFloat(); val rx = (wide * scale).toFloat(); val ry = (high * scale).toFloat(); val parts = floatArrayOf(color.r.toFloat() * 255, color.g.toFloat() * 255, color.b.toFloat() * 255)
            for (row in max(0, (cy - ry).toInt()) until min(h, ceil(cy + ry).toInt())) for (column in max(0, (cx - rx).toInt()) until min(w, ceil(cx + rx).toInt())) {
                val u = (column + .5f - cx) / rx; val v = (row + .5f - cy) / ry; val r = sqrt(u * u + v * v)
                if (r < 1) blend(row * w + column, alpha * if (r < .5f) 1 - 1.1f * r else .9f * (1 - r)) { k, d -> if (screen) parts[k] + d - parts[k] * d / 255 else parts[k] }
            }
        }

        /** The counter goes dark before the page ends, whatever is still mirrored in it. */
        fun close(ground: Pigment) {
            val parts = floatArrayOf(ground.r.toFloat() * 255, ground.g.toFloat() * 255, ground.b.toFloat() * 255); val tall = h / scale
            for (row in max(0, ((tall - 64) * scale).toInt()) until h) { val a = (((row + .5f) / scale - tall + 64) / 62).coerceIn(0f, 1f); for (x in 0 until w) blend(row * w + x, a) { k, _ -> parts[k] } }
        }
    }
}
