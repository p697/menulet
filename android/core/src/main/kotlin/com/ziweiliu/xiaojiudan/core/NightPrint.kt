package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * A print as it looks by lamplight on dark paper: the drink, fruit and bottles keep their paint, clear glass is left as the
 * light along its edges, and the wash behind glows faintly. The paper itself is gone. The same steps as iOS `NightPrint`;
 * pixels are 0xAARRGGBB and distances are written for a print 420 across.
 */
class NightPrint private constructor(private val width: Int, private val height: Int, art: IntArray) {
    private val count = width * height
    private val unit = max(width, height) / 420f
    private val red = whitened(channel(art, 16))
    private val green = whitened(channel(art, 8))
    private val blue = whitened(channel(art, 0))

    private fun lit(cut: IntArray?, outline: IntArray?, solidGlass: Boolean, brimming: Boolean, holes: List<Pair<Float, Float>>, fill: List<Double>?): IntArray {
        val lum = plane { .3f * red[it] + .59f * green[it] + .11f * blue[it] }
        val low = plane { min(red[it], min(green[it], blue[it])) }
        val chroma = plane { max(red[it], max(green[it], blue[it])) - low[it] }
        val ink = plane { 1 - low[it] }
        val object0 = cut?.let { channel(it, 16) }
        var open = box(ink, 3f)
        open = if (object0 != null) {
            // Pale foam, ice and the flesh of an apple are paint, however near the paper comes to them.
            val near = step(box(object0, 11f), .86f, .99f); val was = open
            plane { was[it] + near[it] }
        } else withoutShadow(open, chroma, paper(open))
        val pierced = through(holes, box(ink, 3f))
        val bare = paper(open).let { page -> plane { max(page[it], pierced[it]) } }
        var solid = outline?.let { channel(it, 16) } ?: flipped(spread(bare, 3f))

        // How much of the paint stays, and where glass is only its edges.
        var body = solid
        var glass = FloatArray(count)
        var wash = .5f
        if (cut != null && object0 != null) {
            var thing = object0
            val liquid = drink(channel(cut, 8), fill); val fruit = channel(cut, 0)
            val coloured = step(box(chroma, 5f), .10f, .22f); val around = step(box(chroma, 41f), .03f, .08f)
            val surface = surface(liquid) * width; val held = solid
            val garnish = plane { fruit[it] * held[it] * max(coloured[it], if (it < surface) around[it] else 0f) }
            body = plane { max(liquid[it], garnish[it]) }
            wash = .75f
            if (area(liquid) < area(thing) / 20) {
                // Metal, wood and china hide what is in them. Only the hole of a handle is seen through.
                val gap = handleGap(box(ink, 3f), thing); val wide = spread(gap, 3f); val whole = thing
                body = plane { max(garnish[it], whole[it] * held[it] * (1 - wide[it])) }
                thing = plane { whole[it] * (1 - gap[it]) }
            } else {
                val whole = thing
                // The paper leaks in where the far rim is drawn too faintly to hold it off.
                val inner = step(box(whole, 5f), .70f, .95f)
                val kept = plane { max(held[it], inner[it] * (1 - pierced[it])) }
                solid = kept
                // The drink lights the glass a little above and below itself, where there is ice or a breath of colour to light:
                // empty glass is its edges and a few lights. Colour inside the glass is always kept.
                val near = glow(liquid, 26, 9); val far = glow(liquid, 70, 70); val breath = step(box(chroma, 5f), .05f, .16f)
                val glow = plane { max(near[it], (.07f + .93f * breath[it]) * far[it]) }
                val tinted = step(box(chroma, 3f), .10f, .28f); val columns = columns(liquid)
                val base = body
                var lit = plane { max(base[it], whole[it] * kept[it] * max(glow[it], if (columns[it % width]) tinted[it] else 0f)) }
                if (brimming) { val over = standing(liquid); val was = lit; lit = plane { max(was[it], over[it] * whole[it] * kept[it]) } }
                if (solidGlass) { val was = lit; lit = plane { max(was[it], .94f * whole[it] * kept[it]) } }
                body = lit
            }
            val soft = box(lum, 13f); val paint = body; val whole = thing
            glass = plane { .8f * clip(5 * (soft[it] - lum[it])) * smooth(1 - lum[it], .04f, .13f) * whole[it] * (1 - paint[it]) }
        }
        // Wash under glass under paint, premultiplied.
        val out = IntArray(count)
        for (i in 0 until count) {
            val paint = body[i]; val edge = glass[i]
            val stain = wash * clip(1.5f * chroma[i] - .03f) * (1 - paint)
            val full = ink[i].coerceIn(.001f, 1f)
            fun channel(own: Float, lamp: Float, rim: Float): Int {
                val pigment = clip((own - (1 - full)) / full)
                val under = rim * edge + (1 - edge) * lamp * pigment * stain
                return (clip(lamp * own * paint + (1 - paint) * under) * 255).roundToInt()
            }
            val alpha = (clip(paint + (1 - paint) * (edge + (1 - edge) * stain)) * 255).roundToInt()
            // Rounding must not leave a colour brighter than its own coverage.
            out[i] = alpha shl 24 or (min(alpha, channel(red[i], .96f, .93f)) shl 16) or
                (min(alpha, channel(green[i], .892f, .88f)) shl 8) or min(alpha, channel(blue[i], .785f, .78f))
        }
        return out
    }

    private inline fun plane(value: (Int) -> Float) = FloatArray(count).also { for (i in 0 until count) it[i] = value(i) }
    private fun channel(pixels: IntArray, shift: Int) = plane { (pixels[it] shr shift and 255) / 255f }
    private fun clip(v: Float) = v.coerceIn(0f, 1f)
    private fun smooth(v: Float, from: Float, to: Float): Float { val t = clip((v - from) / (to - from)); return t * t * (3 - 2 * t) }
    private fun step(p: FloatArray, from: Float, to: Float) = plane { smooth(p[it], from, to) }
    private fun flipped(p: FloatArray) = plane { 1 - p[it] }
    private fun area(p: FloatArray): Double { var sum = 0.0; for (v in p) if (v >= .5f) sum += v; return sum }

    /** Divided by the median of the border, which is bare paper on every print. */
    private fun whitened(p: FloatArray): FloatArray {
        val border = ArrayList<Float>()
        for (y in 0 until height step 4) { border += p[y * width + 2]; border += p[y * width + width - 3] }
        for (x in 0 until width step 4) { border += p[2 * width + x]; border += p[(height - 3) * width + x] }
        border.sort()
        val by = 1 / max(.2f, border[border.size / 2])
        return plane { clip(by * p[it]) }
    }

    /** Two box blurs, close enough to a gaussian; the edge carries on outside. */
    private fun box(p: FloatArray, size: Float): FloatArray {
        val reach = (size * unit / 2).toInt()
        if (reach < 1) return p
        var from = p.copyOf(); var to = FloatArray(count)
        repeat(2) {
            run(from, to, height, width, width, 1, reach); run(to, from, width, height, 1, width, reach)
        }
        return from
    }

    private fun run(from: FloatArray, to: FloatArray, lines: Int, length: Int, line: Int, next: Int, reach: Int) {
        val share = 1f / (reach * 2 + 1)
        for (n in 0 until lines) {
            val start = n * line; val end = start + (length - 1) * next
            var sum = from[start] * (reach + 1)
            for (k in 1..reach) sum += from[start + min(k, length - 1) * next]
            for (k in 0 until length) {
                to[start + k * next] = sum * share
                sum += from[min(end, start + (k + reach + 1) * next)] - from[max(start, start + (k - reach) * next)]
            }
        }
    }

    /** Widened by half of `size`, with a soft edge. */
    private fun spread(p: FloatArray, size: Float): FloatArray { val soft = box(p, size + 1); return plane { clip(1.6f * soft[it]) } }

    /** The liquid fades out above and below itself, over so much of a print 420 high. */
    private fun glow(liquid: FloatArray, above: Int, below: Int): FloatArray {
        val rise = 1 / (above * unit); val fall = 1 / (below * unit); val up = liquid.copyOf(); val down = liquid.copyOf()
        for (i in width until count) down[i] = max(down[i], down[i - width] - fall)
        for (i in count - width - 1 downTo 0) up[i] = max(up[i], up[i + width] - rise)
        return box(plane { val v = clip(max(up[it], down[it])); v * v }, 5f)
    }

    /** The first row of the liquid, or none. */
    private fun surface(liquid: FloatArray): Int = liquid.indexOfFirst { it > .5f }.let { if (it < 0) 0 else it / width }

    /** All that is over the liquid's surface, column by column, down to where the paint takes over. */
    private fun standing(liquid: FloatArray): FloatArray {
        val over = FloatArray(count); val first = surface(liquid); val lap = (8 * unit).toInt()
        for (x in 0 until width) {
            val top = (first until height).firstOrNull { liquid[it * width + x] > .5f } ?: (first + lap)
            for (y in 0 until min(height, top + lap)) over[y * width + x] = 1f
        }
        return box(over, 5f)
    }

    /** The columns the liquid stands in: a handle is beside them. */
    private fun columns(liquid: FloatArray): BooleanArray {
        val inside = BooleanArray(width)
        for (i in 0 until count) if (liquid[i] > .5f) inside[i % width] = true
        val first = inside.indexOfFirst { it }; val last = inside.indexOfLast { it }; val margin = (6 * unit).toInt()
        return BooleanArray(width) { first >= 0 && it in first - margin..last + margin }
    }

    /** The bare paper that reaches the edge of the print. */
    private fun paper(ink: FloatArray) = regions(ink, .075f) { it.edge }

    /** What stands on the paper casts a pale shadow on it, which goes with the paper. */
    private fun withoutShadow(ink: FloatArray, chroma: FloatArray, bare: FloatArray): FloatArray {
        fun empty(y: Int) = (0 until width step 2).all { bare[y * width + it] > .5f }
        val top = (0 until height).firstOrNull { !empty(it) } ?: return ink
        val foot = (0 until height).last { !empty(it) }
        // Beside its foot, that is: under it the shadow is hidden, and clear glass is as pale as one.
        val floor = max(0, foot - (foot - top) / 8)
        val left = (0 until width).firstOrNull { bare[floor * width + it] < .5f } ?: return ink
        val right = (0 until width).last { bare[floor * width + it] < .5f }
        val result = ink.copyOf()
        for (y in floor until height) for (x in 0 until width) {
            val at = y * width + x
            if ((x < left || x > right) && result[at] < .34f && chroma[at] < .10f) result[at] = 0f
        }
        return result
    }

    /** The room inside the wall, up to the far edge of the surface. */
    private fun drink(wall: FloatArray, surface: List<Double>?): FloatArray {
        val liquid = step(wall, .49f, .51f)
        if (surface == null || surface.size < 4) return liquid
        val row = surface[0].toFloat() / 100 * height; val half = surface[1].toFloat() / 100 * width; val middle = surface[2].toFloat() / 100 * width
        for (x in 0 until width) {
            val across = (x - middle) / max(half, 1f)
            val top = row - surface[3].toFloat() * half * sqrt(max(0f, 1 - across * across))
            for (y in 0 until top.roundToInt().coerceIn(0, height)) liquid[y * width + x] = 0f
        }
        return liquid
    }

    private fun through(holes: List<Pair<Float, Float>>, ink: FloatArray): FloatArray {
        if (holes.isEmpty()) return FloatArray(count)
        val points = holes.map { (it.second / 100 * height).toInt() / 2 * (width / 2) + (it.first / 100 * width).toInt() / 2 }
        return regions(ink, .24f) { region -> points.any(region::holds) }
    }

    private fun handleGap(ink: FloatArray, thing: FloatArray): FloatArray {
        var left = width; var right = 0
        for (y in 0 until height step 2) for (x in 0 until width step 2) if (thing[y * width + x] > .5f) { left = min(left, x); right = max(right, x) }
        val least = count * .0025f; val span = max(1, right - left).toFloat()
        return regions(plane { ink[it] + 2 * (1 - thing[it]) }, .17f) {
            val at = (it.middle - left) / span
            it.size * 4 > least && (at < .16f || at > .84f)
        }
    }

    private class Region(val cells: IntArray, val size: Int, val middle: Float, val edge: Boolean) {
        /** Whether a cell of the half-size grid lies in it. */
        fun holds(cell: Int): Boolean { for (i in 0 until size) if (cells[i] == cell) return true; return false }
    }

    /** Connected patches paler than `limit`, found at half size, which is enough for a soft edge. */
    private fun regions(p: FloatArray, limit: Float, keep: (Region) -> Boolean): FloatArray {
        val columns = width / 2; val rows = height / 2
        val label = ByteArray(columns * rows) // 1 open, 2 visited, 3 kept
        for (y in 0 until rows) for (x in 0 until columns) if (p[y * 2 * width + x * 2] < limit) label[y * columns + x] = 1
        val stack = IntArray(columns * rows)
        for (seed in label.indices) {
            if (label[seed] != 1.toByte()) continue
            var size = 1; var next = 0; var sum = 0L; var edge = false
            stack[0] = seed; label[seed] = 2
            while (next < size) {
                val at = stack[next++]; val x = at % columns; val y = at / columns
                sum += x
                if (x == 0 || y == 0 || x == columns - 1 || y == rows - 1) edge = true
                if (x > 0 && label[at - 1] == 1.toByte()) { label[at - 1] = 2; stack[size++] = at - 1 }
                if (x < columns - 1 && label[at + 1] == 1.toByte()) { label[at + 1] = 2; stack[size++] = at + 1 }
                if (y > 0 && label[at - columns] == 1.toByte()) { label[at - columns] = 2; stack[size++] = at - columns }
                if (y < rows - 1 && label[at + columns] == 1.toByte()) { label[at + columns] = 2; stack[size++] = at + columns }
            }
            if (keep(Region(stack, size, sum.toFloat() / size * 2, edge))) for (i in 0 until size) label[stack[i]] = 3
        }
        return FloatArray(count).also {
            for (y in 0 until height) for (x in 0 until width)
                if (label[min(rows - 1, y / 2) * columns + min(columns - 1, x / 2)] == 3.toByte()) it[y * width + x] = 1f
        }
    }

    companion object {
        /** Where the page is seen through a print: inside a handle. One point in each hole, in hundredths. */
        private val holes = mapOf("moscow_mule" to listOf(76f to 52f), "virgin_mule" to listOf(77f to 55f))

        /**
         * Premultiplied pixels. `cut` holds object, room inside the glass and garnish in red, green and blue, and `fill` is the
         * surface as `PaintCut.profile` gives it; `outline` is for what has no cut. `brimming` drinks have foam, ice or fruit up to their rim, which hides the glass behind them.
         */
        fun make(id: String, width: Int, height: Int, art: IntArray, cut: IntArray?, outline: IntArray?, brimming: Boolean, fill: List<Double>? = null): IntArray =
            // A white crown on white paper has nothing to be told apart by.
            NightPrint(width, height, art).lit(cut, outline, id == "ramos_gin_fizz", brimming, holes[id].orEmpty(), fill)
    }
}
