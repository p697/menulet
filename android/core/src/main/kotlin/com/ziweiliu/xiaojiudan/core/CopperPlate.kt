package com.ziweiliu.xiaojiudan.core

import com.ziweiliu.xiaojiudan.core.PigmentGrain.grain
import com.ziweiliu.xiaojiudan.core.PigmentGrain.smooth
import kotlin.math.*

/**
 * A copper plate (iOS `PigmentEngraving`): laid paper, a border of fruit and herbs, and glasses drawn with nothing but lines that swell in
 * the dark and thin out in the light. Then thin watercolour, by hand and not quite inside the lines. In 1/1080 of the page's width.
 */
class CopperPlate(private val job: PrintJob.Engraving, private val width: Int, private val hurry: Boolean = false, private val keep: () -> Unit = {}) {
    private val tall = job.height * 1080
    private val height = (width * tall / 1080).roundToInt()
    private val scale = width / 1080f
    /** Red, green, blue, 0 to 1. */
    private val page = FloatArray(width * height * 3)
    /** 1 where the border may show, 0 behind a glass or a name. */
    private val open = FloatArray(width * height)
    private val bodies = job.cups.map { MenuRect(it.x * 1080, it.y * 1080, it.width * 1080, it.height * 1080) }

    /** Rows are painted side by side; none looks at another. */
    private fun rows(from: Int, to: Int, body: (Int) -> Unit) { val tall = 24; if (from < to) PigmentGrain.rows((to - from + tall - 1) / tall, hurry) { keep(); for (y in from + it * tall until min(to, from + (it + 1) * tall)) body(y) } }

    /** `scene` is the border, `cup` lends one drink's picture at a time. */
    fun paint(scene: PaintPicture, cup: (Int) -> PaintedCup): IntArray {
        // Every glass is printed by itself, with some film round it, before the leaves know where to stop.
        val films = bodies.mapIndexed { i, body ->
            keep()
            val left = ((body.x - AIR) * scale).toInt(); val top = ((body.y - AIR) * scale).toInt(); val film = PaintFilm(((body.width + AIR * 2) * scale).toInt(), ((body.height + AIR * 2) * scale).toInt(), scale)
            val (picture, at) = cup(i).let { it.picture to it.at }
            film.lay(film.size(picture, MenuRect(at.x * 1080 - left / scale, at.y * 1080 - top / scale, at.width * 1080, at.height * 1080)))
            Film(left, top, film)
        }
        clear(films); layPaper()
        print(Border(scene, ((tall - CORNER_Y + job.foot) / SIZE).roundToInt()))
        frame(); bodies.forEach(::shade)
        films.forEachIndexed { i, film -> keep(); engrave(film, i * 17f) }
        val out = IntArray(width * height)
        rows(0, height) { y -> for (i in y * width until (y + 1) * width) out[i] = PaintFilm.pack(255f, page[i * 3] * 255, page[i * 3 + 1] * 255, page[i * 3 + 2] * 255) }
        return out
    }

    private class Film(val left: Int, val top: Int, val film: PaintFilm)

    /** A little wider than the glass, as an engraver stops his leaves short of it; and round every name. */
    private fun clear(films: List<Film>) {
        for (film in films) for (turn in 0 until 9) {
            val reach = if (turn == 0) 0.0 else 5.0 * scale; val dx = film.left + (cos(turn * PI / 4) * reach).roundToInt(); val dy = film.top + (sin(turn * PI / 4) * reach).roundToInt()
            for (y in max(0, -dy) until min(film.film.height, height - dy)) for (x in max(0, -dx) until min(film.film.width, width - dx)) {
                val a = (film.film.ink[y * film.film.width + x] ushr 24) / 255f; if (a > 0) { val i = (y + dy) * width + x + dx; open[i] += a * (1 - open[i]) }
            }
        }
        for (name in job.names) {
            val box = MenuRect(name.x - 11, name.y - 2, name.width + 22, name.height + 4); val bend = min(box.width, box.height) / 2; val mx = box.x + box.width / 2; val my = box.y + box.height / 2
            for (y in max(0, (box.y * scale).toInt()) until min(height, ceil(box.bottom * scale).toInt())) for (x in max(0, (box.x * scale).toInt()) until min(width, ceil(box.right * scale).toInt())) {
                val u = max(0.0, abs((x + .5) / scale - mx) - box.width / 2 + bend); val v = max(0.0, abs((y + .5) / scale - my) - box.height / 2 + bend); val a = ((bend - hypot(u, v)) * scale + .5).coerceIn(0.0, 1.0).toFloat()
                open[y * width + x] += a * (1 - open[y * width + x])
            }
        }
        for (i in open.indices) open[i] = 1 - smooth(.1f, .3f, open[i])
    }

    // Paper

    /** Lighter in the middle, with the wires of the mould just showing. */
    private fun layPaper() {
        val wires = FloatArray(width) { ((.5 + .5 * cos(it / scale / 118 * 2 * PI)).pow(40) * .01).toFloat() }
        rows(0, height) { y ->
            val v = y / scale; val laid = (.006 * (1 + cos(v / 7.2 * 2 * PI))).toFloat()
            for (x in 0 until width) {
                val u = x / scale; val far = hypot((u - 540) / 780, (v - tall.toFloat() * .48f) / 980)
                val fibre = (grain(u / 90, v / 90) - .5f) * .02f + (grain(u / 7, v / 7) - .5f) * .018f + (grain(u / 2.2f + 40, v / 2.2f) - .5f) * .012f
                val glow = .03f * (1 - smooth(0f, .8f, far)) - .035f * smooth(.55f, 1.1f, far); val all = fibre - laid - wires[x]; val i = (y * width + x) * 3
                page[i] = PAPER[0] + all + glow * .8f; page[i + 1] = PAPER[1] + all + glow; page[i + 2] = PAPER[2] + all * 1.1f + glow * 1.5f
            }
        }
    }

    /** The margin of the plate, and the two rules around it. */
    private fun frame() {
        val margin = 14 * scale
        rows(0, height) { y -> for (x in 0 until width) {
            val inside = min(min(x, width - 1 - x), min(y, height - 1 - y)) - margin
            if (inside >= 4) continue
            val rule = max((1.6f - abs(inside - 1)).coerceIn(0f, 1f), (1 - abs(inside + 5)).coerceIn(0f, 1f) * .8f) * .85f
            for (k in 0..2) { val i = (y * width + x) * 3 + k; page[i] = (if (inside < 0) PAPER[k] else page[i]) * (1 - rule * (1 - SEPIA[k])) }
        } }
    }

    // The border

    /** Paler than the glasses, in ink and in paint, so that it stays around them. */
    private fun print(border: Border) {
        val wide = Border.ACROSS
        rows(0, height) { y ->
            val v = (y / scale - CORNER_Y) / SIZE; val j = v.toInt(); val down = v - j
            if (j < border.rows - 2) for (x in 0 until width) {
                val clear = open[y * width + x]; val u = (x / scale - CORNER_X) / SIZE; val i = u.toInt(); if (clear <= 0 || i >= wide - 3) continue
                val along = u - i; val at = j * wide + i; fun light(at: Int) = (border.light[at].toInt() and 255).toFloat()
                val above = light(at) * (1 - along) + light(at + 1) * along; val below = light(at + wide) * (1 - along) + light(at + wide + 1) * along
                val ink = ((.97f - (above * (1 - down) + below * down) / 255) * 1.02f).coerceIn(0f, 1f) * .9f * clear
                // The brush did not keep quite to the lines.
                val laid = at + wide + 2; val inside = border.inside[laid].toInt() and 255; val thick = if (inside == 0) 0f else inside / 255f * clear * .55f * (.8f + .4f * grain(u / 26 + 9, v / 26)); val paint = border.kind[laid] * 3
                for (k in 0..2) page[(y * width + x) * 3 + k] *= (1 - ink * (1 - SEPIA[k])) * (1 - thick * (1 - PAINTS[paint + k]))
            }
        }
    }

    /**
     * The border at its own size, made taller or shorter than it was drawn. Its head and foot stay whole: on either side the stems are cut
     * where they look the same as they do further on, along whatever line shows least.
     */
    internal class Border(scene: PaintPicture, val rows: Int) {
        /** 255 is bare paper; how far a spot lies inside an outline; and what grows there. */
        val light = ByteArray(ACROSS * rows) { -1 }; val inside = ByteArray(ACROSS * rows); val kind = ByteArray(ACROSS * rows)

        init {
            require(scene.width == ACROSS && scene.height == DOWN) { "${scene.width}×${scene.height}" }
            val drawn = ByteArray(ACROSS * DOWN) { val c = scene.pixels[it]; ((c shr 16 and 255) * .299f + (c shr 8 and 255) * .587f + (c and 255) * .114f + .5f).toInt().toByte() }
            val within = outlined(drawn); val kinds = kinds(); val extra = rows - DOWN; val jumps = if (extra == 0) 0 else max(1, ceil(abs(extra) / 460.0).toInt()); val jump = if (jumps == 0) 0 else extra / jumps
            for (right in listOf(false, true)) {
                val band = if (right) 800 until 1080 else 0 until 280; val seam = if (jump == 0) null else seam(drawn, band.first, jump)
                for (x in if (right) ACROSS / 2 until ACROSS else 0 until ACROSS / 2) {
                    val cut = seam?.get((x - band.first).coerceIn(0, BAND - 1)) ?: 0
                    for (y in 0 until rows) {
                        var row = y; if (seam != null) for (k in 0 until jumps) if (row >= cut) row -= jump
                        val from = row.coerceIn(0, DOWN - 1) * ACROSS + x; val to = y * ACROSS + x
                        light[to] = drawn[from]; inside[to] = within[from]; kind[to] = kinds[from]
                    }
                }
                if (seam != null) sweep(band)
            }
        }

        /** Clears away crumbs that a cut left lying on the bare paper. */
        private fun sweep(band: IntRange) {
            val seen = BooleanArray(light.size); var island = IntArray(1024); fun dark(i: Int) = (light[i].toInt() and 255) < 215
            for (y in 300 until max(300, rows - 300)) for (x in max(8, band.first) until min(ACROSS - 8, band.last + 1)) {
                val first = y * ACROSS + x; if (seen[first] || !dark(first)) continue
                var count = 1; var next = 0; island[0] = first; seen[first] = true
                while (next < count) {
                    val i = island[next++]
                    for (dy in -1..1) for (dx in -1..1) { val j = i + dy * ACROSS + dx; if (j !in light.indices || seen[j] || !dark(j)) continue; seen[j] = true; if (count == island.size) island = island.copyOf(count * 2); island[count++] = j }
                }
                // What lies on a fruit has colour all round it and belongs there.
                if (count >= 160 || intArrayOf(-14, 14, -14 * ACROSS, 14 * ACROSS).any { (inside[first + it].toInt() and 255) >= 20 }) continue
                for (n in 0 until count) for (j in intArrayOf(island[n], island[n] - 1, island[n] + 1, island[n] - ACROSS, island[n] + ACROSS)) { light[j] = -1; inside[j] = 0 }
            }
        }

        companion object {
            const val ACROSS = 1080; const val DOWN = 1440; private const val BAND = 280

            /** For each column of a band, the row from which the drawing goes on `jump` rows higher up (lower down when negative). */
            private fun seam(drawn: ByteArray, left: Int, jump: Int): IntArray {
                val reach = 70
                fun cut(middle: Int, step: Int): Pair<Float, IntArray> {
                    val columns = BAND / step; val lines = 2 * reach / step + 1; var cost = FloatArray(lines); val came = ByteArray(columns * lines)
                    for (c in 0 until columns) {
                        val next = FloatArray(lines)
                        for (l in 0 until lines) {
                            var apart = 0
                            for (y in 0 until step) {
                                val row = (middle - reach + l * step + y) * ACROSS + left + c * step
                                for (x in row until row + step) { val a = drawn[x].toInt() and 255; val b = drawn[x - jump * ACROSS].toInt() and 255; apart += abs(a - b) * 16 + 510 - a - b }
                            }
                            var least = Float.POSITIVE_INFINITY
                            for (turn in -1..1) if (l + turn in 0 until lines && cost[l + turn] + abs(turn) * 2 < least) { least = cost[l + turn] + abs(turn) * 2; came[c * lines + l] = turn.toByte() }
                            next[l] = least + apart / (16f * step * step)
                        }
                        cost = next
                    }
                    var line = cost.indices.minBy { cost[it] }; val total = cost[line] * step; val rows = IntArray(columns)
                    for (c in columns - 1 downTo 0) { rows[c] = middle - reach + line * step; line += came[c * lines + line] }
                    return total to rows
                }
                // The quiet stretch of either side, between the corners.
                val first = max(300, 300 + jump) + reach; val last = min(1130, 1130 + jump) - reach
                return cut((first..max(first, last) step 10).minBy { cut(it, 5).first }, 1).second
            }

            /** Paint runs up to the outlines: whatever the bare paper cannot reach from the middle of the page is a leaf or a fruit. */
            private fun outlined(drawn: ByteArray): ByteArray {
                val bare = FloatArray(drawn.size) { 1f }; var edge = IntArray(8192); var count = 0
                fun add(i: Int) { if (bare[i] == 0f || (drawn[i].toInt() and 255) <= 150) return; bare[i] = 0f; if (count == edge.size) edge = edge.copyOf(count * 2); edge[count++] = i }
                add(700 * ACROSS + 540); for (x in 2 until ACROSS - 2) { add(2 * ACROSS + x); add((DOWN - 3) * ACROSS + x) }; for (y in 2 until DOWN - 2) { add(y * ACROSS + 2); add(y * ACROSS + ACROSS - 3) }
                while (count > 0) {
                    val at = edge[--count]; val x = at % ACROSS
                    if (x > 0) add(at - 1); if (x < ACROSS - 1) add(at + 1); if (at >= ACROSS) add(at - ACROSS); if (at < drawn.size - ACROSS) add(at + ACROSS)
                }
                val soft = PigmentGrain.soft(bare, ACROSS, DOWN, 2)
                return ByteArray(drawn.size) { (soft[it] * 255).toInt().toByte() }
            }

            /** Each fruit and flower lies where it was drawn: middle and half size, four numbers to one. */
            private val grown = listOf(
                // Flowers and the ribbon keep the white of the paper.
                2 to intArrayOf(168, 112, 70, 60, 914, 1236, 66, 62, 1004, 476, 56, 56, 945, 632, 60, 36, 535, 128, 212, 74, 346, 165, 30, 40, 722, 165, 30, 40),
                // Lemons, a blood orange, hops.
                3 to intArrayOf(92, 190, 62, 68, 205, 212, 66, 66, 962, 1332, 68, 64, 998, 576, 60, 66), 4 to intArrayOf(832, 1326, 64, 64),
                5 to intArrayOf(838, 108, 36, 44, 880, 125, 48, 62, 922, 222, 46, 58, 990, 222, 42, 56, 50, 1362, 46, 62, 108, 1318, 38, 56, 168, 1318, 38, 56, 1040, 1340, 34, 70, 752, 1318, 32, 38),
                // Juniper, cherries, and the small spikes of flowers.
                6 to intArrayOf(300, 100, 42, 32, 104, 386, 44, 30, 680, 1362, 42, 36, 1006, 740, 36, 32),
                7 to intArrayOf(36, 896, 31, 29, 92, 868, 29, 29, 122, 838, 28, 27, 66, 852, 16, 16, 332, 1385, 29, 28, 384, 1385, 31, 28),
                8 to intArrayOf(104, 520, 34, 46, 876, 284, 40, 46, 700, 48, 60, 40, 545, 40, 60, 36))

            /** 0 and 1 are two greens. */
            private fun kinds(): ByteArray {
                val kinds = ByteArray(ACROSS * DOWN) { if (grain(it % ACROSS / 60f, it / ACROSS / 60f) < .5f) 1 else 0 }
                for ((paint, spots) in grown) for (s in spots.indices step 4) {
                    val x0 = spots[s]; val y0 = spots[s + 1]; val w = spots[s + 2]; val h = spots[s + 3]
                    for (y in max(0, y0 - h) until min(DOWN, y0 + h)) { val half = (w * sqrt(1 - ((y - y0) / h.toDouble()).pow(2))).toInt(); for (x in max(0, x0 - half) until min(ACROSS, x0 + half + 1)) kinds[y * ACROSS + x] = paint.toByte() }
                }
                return kinds
            }
        }
    }

    // The glasses

    /** A few level lines: the glass stands on something. */
    private fun shade(body: MenuRect) {
        for (line in 0 until 5) {
            val row = body.bottom - 15 + line * 4.6; val half = body.width * (.4 - .045 * abs(line - 2)); val middle = body.x + body.width * .66 + line * 3
            for (x in max(0, ((middle - half) * scale).toInt()) until min(width, ((middle + half) * scale).toInt())) {
                val away = (x / scale - middle) / half; val thick = 2.5 * max(0.0, 1 - away * away).pow(.8)
                for (y in max(0, ((row - 4) * scale).toInt()) until min(height, ((row + 4) * scale).toInt())) {
                    val ink = ((thick / 2 - abs(y / scale - row)) * scale + .5).coerceIn(0.0, 1.0).toFloat() * .75f * open[y * width + x]
                    for (k in 0..2) page[(y * width + x) * 3 + k] *= 1 - ink * (1 - SEPIA[k])
                }
            }
        }
    }

    private fun engrave(cup: Film, seed: Float) {
        val w = cup.film.width; val h = cup.film.height; val count = w * h; val left = cup.left; val top = cup.top; val film = cup.film.ink
        if (w <= 8 || h <= 8) return
        val solid = FloatArray(count); val light = FloatArray(count); val colors = Array(3) { FloatArray(count) }
        for (i in 0 until count) {
            val c = film[i]; val clear = 1 - (c ushr 24) / 255f; solid[i] = smooth(.06f, .4f, 1 - clear)
            for (k in 0..2) colors[k][i] = (c shr (16 - k * 8) and 255) / 255f + clear
            light[i] = colors[0][i] * .3f + colors[1][i] * .59f + colors[2][i] * .11f
        }
        val (middle, half) = form(solid, w, h, max(1, (12 * scale).toInt()))
        fun soft(values: FloatArray, reach: Float) = PigmentGrain.soft(values, w, h, max(1, (reach * scale).roundToInt()))
        val tones = soft(light, 1.6f); val swells = soft(light, 6f); val near = soft(solid, 2.2f); val fine = soft(light, .9f); val wide = soft(light, 3.2f)
        val red = soft(colors[0], 2f); val green = soft(colors[1], 2f); val blue = soft(colors[2], 2f)
        // The outline, and the edges of ice, fruit and foam; no strokes too short to have been meant.
        val pen = FloatArray(count) { smooth(.028f, .075f, wide[it] - fine[it]) * smooth(.1f, .6f, solid[it]) * .95f }
        sweep(pen, w, h, (70 * scale * scale).toInt())

        val unit = 1 / scale; val gap = job.pitch.toFloat(); val slip = (1.2f * scale).roundToInt() * w + (1.6f * scale).roundToInt()
        rows(max(0, top), min(height, h + top)) { row ->
            val y = row - top; val v = y * unit
            for (x in max(0, -left) until min(w, width - left)) {
                val i = y * w + x; if (near[i] <= .004f && solid[i] <= .004f) continue
                val u = x * unit

                // The drink's own colour, light enough for the lines to do the darkening.
                val from = max(0, i - slip); val r = red[from]; val g = green[from]; val b = blue[from]; val high = max(r, max(g, b)); val low = min(r, min(g, b))
                val grey = r * .3f + g * .59f + b * .11f; val lift = min(max(.02f, grey).pow(-.4f), 1 / max(.05f, high)); val pooled = .94f + .2f * (grain(u / 11 + seed, v / 11) - .5f)
                val load = smooth(.04f, .26f, max(if (high > 0) (high - low) / high else 0f, (1 - grey) * .7f)) * pooled
                fun washed(c: Float) = (1 - (1 - (grey * lift + (c * lift - grey * lift) * 1.28f)) * load).coerceIn(0f, 1f)
                var wr = washed(r); var wg = washed(g); var wb = washed(b)
                // An old paintbox has no turquoise: its blues are duller and a little green.
                val cold = smooth(.05f, .5f, (wg + wb) / 2 - wr); wr += (wr * .9f + .2f - wr) * cold; wg += (wg * .78f - wg) * cold; wb += (wb * .88f - wb) * cold
                // Laid on in a few coats, each with the edge it dried with.
                val depth = 1 - (wr * .3f + wg * .59f + wb * .11f); val coats = depth / .13f + .3f + .6f * (grain(u / 15 + seed * 3, v / 15) - .5f); val whole = floor(coats)
                val coat = max(0f, whole + smooth(.36f, .64f, coats - whole)) * .13f; val laid = .4f + .6f * min(1.35f, coat / max(.02f, depth))
                wr = (1 - (1 - wr) * laid).coerceIn(0f, 1f); wg = (1 - (1 - wg) * laid).coerceIn(0f, 1f); wb = (1 - (1 - wb) * laid).coerceIn(0f, 1f)

                // Lines go round the glass as its rim does, and lean over whatever floats in it.
                val side = (x - middle[y]) / max(4f, half[y]); val round = sqrt(max(0f, 1 - side * side)); val turn = (v - .24f * half[y] * unit * round - (1 - swells[i]) * 8) / gap; val line = floor(turn + .5f)
                val dark = .965f - tones[i] - .35f * (max(red[i], max(green[i], blue[i])) - tones[i])
                var tone = (dark / .84f).coerceIn(0f, 1f).pow(.85f)
                tone = min(1f, tone + (.3f * smooth(.4f, 1f, side) + .14f * smooth(.55f, 1f, -side)) * (1 - tone)) * solid[i]
                val hand = 1 + .25f * (grain(u / 22 + line * 7.3f + seed, line * 3.1f) - .5f)
                fun cut(thick: Float, away: Float, least: Float) = ((thick / 2 - away) * scale + .5f).coerceIn(0f, 1f) * smooth(0f, least, thick)
                var ink = cut(gap * (.1f + .52f * tone) * hand * smooth(.05f, .17f, tone), abs(turn - line) * gap, .9f)
                if (tone > .5f) {
                    val across = (u * .5f + v * .866f + (1 - swells[i]) * 6) / (gap * 1.05f)
                    ink = max(ink, cut(gap * .62f * (tone - .5f), abs(across - floor(across + .5f)) * gap * 1.05f, .7f))
                }
                val rim = smooth(.5f, .8f, near[i] * (1 - near[i]) * 4) * smooth(.35f, .55f, near[i]) * if (side > .1f) 1f else .8f
                val all = max(ink, max(pen[i], rim)); val at = (row * width + x + left) * 3
                page[at] *= wr * (1 - all * (1 - BURIN[0])); page[at + 1] *= wg * (1 - all * (1 - BURIN[1])); page[at + 2] *= wb * (1 - all * (1 - BURIN[2]))
            }
        }
    }

    private companion object {
        val PAPER = floatArrayOf(.937f, .886f, .769f); val BURIN = floatArrayOf(.13f, .08f, .05f); val SEPIA = floatArrayOf(.18f, .125f, .085f)
        /** How the border lies on the page: its size, and where its top left corner would be. It runs under the frame at the top and sides. */
        const val SIZE = 1.16f; const val CORNER_X = -86f; const val CORNER_Y = -60f
        /** Clear film round a glass. */
        const val AIR = 18.0
        val PAINTS = floatArrayOf(.74f, .83f, .62f, .80f, .84f, .58f, 1f, 1f, 1f, 1f, .84f, .42f, 1f, .74f, .40f, .86f, .88f, .55f, .66f, .72f, .86f, .88f, .42f, .38f, .88f, .78f, .88f)

        /**
         * The middle and half the width of a glass, row by row. The far side of the rim and the near side of the foot count as wide as the ring
         * they belong to, or lines would close there like a target.
         */
        fun form(solid: FloatArray, w: Int, h: Int, soft: Int): Pair<FloatArray, FloatArray> {
            val middle = FloatArray(h) { w / 2f }; val half = FloatArray(h)
            for (y in 0 until h) {
                var first = 0; while (first < w && solid[y * w + first] <= .7f) first++
                if (first == w) continue
                var last = w - 1; while (solid[y * w + last] <= .7f) last--
                middle[y] = (first + last) / 2f; half[y] = (last - first) / 2f + 1
            }
            val widest = half.max(); var rim = half.indexOfFirst { it > widest * .55f }; var foot = half.indexOfLast { it > 0 }
            if (widest <= 0 || rim < 0) return middle to half
            while (rim < h - 1 && half[rim + 1] > half[rim] * 1.004f) rim++
            while (foot > 1 && half[foot - 1] > half[foot] * 1.004f) foot--
            for (y in 0 until h) if (y < rim) { middle[y] = middle[rim]; half[y] = half[rim] } else if (y > foot) { middle[y] = middle[foot]; half[y] = half[foot] }
            return PigmentGrain.soft(middle, 1, h, soft) to PigmentGrain.soft(half, 1, h, max(1, soft * 3 / 4))
        }

        /** Clears away marks of fewer than `least` pixels. */
        fun sweep(marks: FloatArray, w: Int, h: Int, least: Int) {
            val seen = BooleanArray(marks.size); var island = IntArray(1024)
            for (start in marks.indices) {
                if (seen[start] || marks[start] <= .15f) continue
                var count = 1; var next = 0; island[0] = start; seen[start] = true
                while (next < count) {
                    val i = island[next++]; val x = i % w; val y = i / w
                    for (v in max(0, y - 1)..min(h - 1, y + 1)) for (u in max(0, x - 1)..min(w - 1, x + 1)) { val j = v * w + u; if (seen[j] || marks[j] <= .15f) continue; seen[j] = true; if (count == island.size) island = island.copyOf(count * 2); island[count++] = j }
                }
                if (count < least) for (n in 0 until count) marks[island[n]] = 0f
            }
        }
    }
}
