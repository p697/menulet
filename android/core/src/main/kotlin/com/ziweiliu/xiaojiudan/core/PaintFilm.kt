package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/** Red, green, blue, 0 to 255, and how much of the spot they cover. */
internal class Tint(val r: Double, val g: Double, val b: Double, val a: Double = 255.0) {
    val light get() = (r * .3 + g * .59 + b * .11) / 255
    operator fun times(k: Double) = Tint(r * k, g * k, b * k, a)
    /** `share` of the way to `other`. */
    fun to(other: Tint, share: Double) = Tint(r + (other.r - r) * share, g + (other.g - g) * share, b + (other.b - b) * share, a)
    /** Further from grey by `amount`. */
    fun loud(amount: Double): Tint { val grey = (r + g + b) / 3; return Tint(grey + (r - grey) * amount, grey + (g - grey) * amount, grey + (b - grey) * amount, a) }
    fun jitter(light: Double, hue: Double, dice: PigmentDice): Tint {
        val x = (dice.next() - .5) * light; val y = (dice.next() - .5) * hue
        return Tint((r + x + y).coerceIn(0.0, 255.0), (g + x).coerceIn(0.0, 255.0), (b + x - y).coerceIn(0.0, 255.0), a)
    }
    companion object {
        fun of(color: Pigment) = Tint(color.r * 255, color.g * 255, color.b * 255)
        fun of(hex: String) = of(Pigment.of(hex))
    }
}

/** A picture to be printed from: straight ARGB, row by row, as a bitmap hands it over. */
class PaintPicture(val pixels: IntArray, val width: Int, val height: Int) {
    /** A part of it, in its own pixels. */
    fun part(x: Int, y: Int, w: Int, h: Int) = PaintPicture(IntArray(w * h) { pixels[(y + it / w) * width + x + it % w] }, w, h)
}

/** One glass of a page: its picture, where the whole of that lies, in page widths, and which drink it is. */
class PaintedCup(val picture: PaintPicture, val at: MenuRect)

/**
 * A sheet of clear film that pictures and washes are laid on (iOS `PigmentEasel` and its drafts). Everything is measured in 1/1080 of the
 * page's width, whatever the film is printed at. Its pixels are premultiplied, so what lies on it can be mixed without thinking of its edges.
 */
internal class PaintFilm(val width: Int, val height: Int, val scale: Float) {
    val ink = IntArray(width * height)

    /** A picture at the size it is needed in: premultiplied, four numbers to a pixel, 0 to 255. */
    class Piece(val left: Int, val top: Int, val width: Int, val height: Int, val ink: FloatArray)

    /** `at` in the units of the page. A picture that gets smaller is averaged, one that grows is smooth. */
    fun size(picture: PaintPicture, at: MenuRect, turned: Boolean = false, flipped: Boolean = false): Piece? {
        val x0 = at.x * scale; val y0 = at.y * scale; val w = at.width * scale; val h = at.height * scale
        val left = max(0, floor(x0).toInt()); val right = min(width, ceil(x0 + w).toInt()); val top = max(0, floor(y0).toInt()); val low = min(height, ceil(y0 + h).toInt())
        if (left >= right || top >= low) return null
        val across = Taps(right - left, left - x0, picture.width / w, picture.width, turned); val down = Taps(low - top, top - y0, picture.height / h, picture.height, flipped)
        val rows = FloatArray(across.count * (down.last - down.first + 1) * 4)
        for (y in down.first..down.last) for (x in 0 until across.count) {
            var a = 0f; var r = 0f; var g = 0f; var b = 0f
            for (k in 0 until across.many) {
                val part = across.share[x * across.many + k]; if (part == 0f) continue
                val c = picture.pixels[y * picture.width + (across.from[x] + k).coerceIn(0, picture.width - 1)]; val alpha = (c ushr 24) * part
                a += alpha; r += (c shr 16 and 255) * alpha; g += (c shr 8 and 255) * alpha; b += (c and 255) * alpha
            }
            val i = ((y - down.first) * across.count + x) * 4; rows[i] = a; rows[i + 1] = r / 255; rows[i + 2] = g / 255; rows[i + 3] = b / 255
        }
        val out = FloatArray(across.count * down.count * 4); val line = across.count * 4
        for (y in 0 until down.count) for (k in 0 until down.many) {
            val part = down.share[y * down.many + k]; if (part == 0f) continue
            val from = ((down.from[y] + k).coerceIn(0, picture.height - 1) - down.first) * line; val to = y * line
            for (i in 0 until line) out[to + i] += rows[from + i] * part
        }
        return Piece(left, top, across.count, down.count, out)
    }

    /** Which pixels of a picture make one of the film, and how much of each. */
    private class Taps(val count: Int, start: Double, step: Double, size: Int, back: Boolean) {
        private val reach = max(1.0, step); val many = ceil(reach * 2).toInt() + 1
        val from = IntArray(count); val share = FloatArray(count * many); val first: Int; val last: Int
        init {
            for (i in 0 until count) {
                var at = (i + .5 + start) * step; if (back) at = size - at
                at -= .5; from[i] = ceil(at - reach).toInt(); var all = 0f
                for (k in 0 until many) { val part = max(0.0, 1 - abs(from[i] + k - at) / reach).toFloat(); share[i * many + k] = part; all += part }
                for (k in 0 until many) share[i * many + k] /= all
            }
            first = from.min().coerceIn(0, size - 1); last = (from.max() + many - 1).coerceIn(0, size - 1)
        }
    }

    private fun over(i: Int, a: Float, r: Float, g: Float, b: Float) {
        if (a <= 0f) return
        val c = ink[i]; val left = 1 - a / 255
        ink[i] = pack(a + (c ushr 24) * left, r + (c shr 16 and 255) * left, g + (c shr 8 and 255) * left, b + (c and 255) * left)
    }

    /** Lays a piece on the film. `mask` is how much of it there is at a spot, given in units of the page. */
    inline fun lay(piece: Piece?, mask: (Float, Float) -> Float) {
        if (piece == null) return
        for (y in 0 until piece.height) for (x in 0 until piece.width) {
            val i = (y * piece.width + x) * 4; if (piece.ink[i] <= 0f) continue
            val k = mask((piece.left + x + .5f) / scale, (piece.top + y + .5f) / scale); if (k <= 0f) continue
            over((piece.top + y) * width + piece.left + x, piece.ink[i] * k, piece.ink[i + 1] * k, piece.ink[i + 2] * k, piece.ink[i + 3] * k)
        }
    }
    fun lay(piece: Piece?) = lay(piece) { _, _ -> 1f }
    /** Its outline alone, in one colour. */
    fun silhouette(piece: Piece?, color: Pigment, alpha: Float) {
        if (piece == null) return
        for (y in 0 until piece.height) for (x in 0 until piece.width) {
            val a = piece.ink[(y * piece.width + x) * 4] * alpha
            over((piece.top + y) * width + piece.left + x, a, a * color.r.toFloat(), a * color.g.toFloat(), a * color.b.toFloat())
        }
    }

    /** From one side of the page to the other, thicker or thinner on its way from `from` to `to`; nothing above, and below that what it ended with. */
    fun shade(color: Pigment, stops: Stops, from: Double, to: Double) {
        for (y in max(0, floor(from * scale).toInt()) until height) {
            val a = stops.at((((y + .5f) / scale - from) / (to - from)).toFloat()) * 255; if (a <= 0f) continue
            for (i in y * width until (y + 1) * width) over(i, a, a * color.r.toFloat(), a * color.g.toFloat(), a * color.b.toFloat())
        }
    }
    /** The same on what is already painted between the sides of `area`, and nowhere else. */
    fun stain(color: Pigment, stops: Stops, area: MenuRect, spare: Double) {
        for (y in max(0, ((area.y - spare) * scale).toInt()) until min(height, ceil((area.bottom + spare) * scale).toInt())) {
            val k = stops.at((((y + .5f) / scale - area.y) / area.height).toFloat()); if (k <= 0f) continue
            for (x in max(0, ((area.x - spare) * scale).toInt()) until min(width, ceil((area.right + spare) * scale).toInt())) {
                val c = ink[y * width + x]; val a = (c ushr 24).toFloat(); if (a == 0f) continue
                fun one(shift: Int, v: Double) = (c shr shift and 255).let { it + (a * v.toFloat() - it) * k }
                ink[y * width + x] = pack(a, one(16, color.r), one(8, color.g), one(0, color.b))
            }
        }
    }
    /** Out from the middle of `area` to its edges, as an oval. */
    fun round(color: Pigment, stops: Stops, area: MenuRect) {
        val mx = area.x + area.width / 2; val my = area.y + area.height / 2
        for (y in max(0, (area.y * scale).toInt()) until min(height, ceil(area.bottom * scale).toInt())) for (x in max(0, (area.x * scale).toInt()) until min(width, ceil(area.right * scale).toInt())) {
            val u = ((x + .5f) / scale - mx) / (area.width / 2); val v = ((y + .5f) / scale - my) / (area.height / 2); val far = sqrt(u * u + v * v).toFloat()
            if (far >= 1) continue
            val a = stops.at(far) * 255; over(y * width + x, a, a * color.r.toFloat(), a * color.g.toFloat(), a * color.b.toFloat())
        }
    }
    /** The whole film turned over, left to right. */
    fun turn() { for (y in 0 until height) ink.reverse(y * width, (y + 1) * width) }

    /** How strong something is on its way from 0 to 1. */
    class Stops(private vararg val stops: Pair<Double, Double>) {
        fun at(t: Float): Float {
            if (t <= stops[0].first) return if (t < 0) 0f else stops[0].second.toFloat()
            for (i in 1 until stops.size) if (t <= stops[i].first) { val (a, p) = stops[i - 1]; val (b, q) = stops[i]; return (p + (q - p) * ((t - a) / (b - a))).toFloat() }
            return stops.last().second.toFloat()
        }
    }

    // Taking colours from it

    fun index(x: Double, y: Double) = (y * scale).toInt().coerceIn(0, height - 1) * width + (x * scale).toInt().coerceIn(0, width - 1)
    fun cover(x: Double, y: Double) = ink[index(x, y)] ushr 24
    fun color(x: Double, y: Double): Tint { val c = ink[index(x, y)]; return Tint((c shr 16 and 255).toDouble(), (c shr 8 and 255).toDouble(), (c and 255).toDouble(), (c ushr 24).toDouble()) }

    /** What lies at a spot between its pixels: how much, and red, green and blue as far as they cover it, 0 to 255 each. */
    inline fun sample(x: Double, y: Double, take: (Int, Double) -> Unit) {
        val u = (x * scale - .5).coerceIn(0.0, width - 1.001); val v = (y * scale - .5).coerceIn(0.0, height - 1.001); val i = u.toInt(); val j = v.toInt(); val s = u - i; val t = v - j
        val a = ink[j * width + i]; val b = ink[j * width + i + 1]; val c = ink[(j + 1) * width + i]; val d = ink[(j + 1) * width + i + 1]; if (a or b or c or d == 0) return
        for (k in 0..3) { val shift = 24 - k * 8; take(k, ((a ushr shift and 255) * (1 - s) + (b ushr shift and 255) * s) * (1 - t) + ((c ushr shift and 255) * (1 - s) + (d ushr shift and 255) * s) * t) }
    }
    /** One pixel more on top of what is there. */
    fun add(i: Int, a: Float, r: Float, g: Float, b: Float) = over(i, a, r, g, b)

    /** Which way the drawing runs at every spot, for strokes that follow it: along the edge, in radians, and how clear an edge it is, 0 to about .5. */
    class Flow(private val width: Int, private val height: Int, private val scale: Double, private val angle: FloatArray, private val strength: FloatArray) {
        private fun index(x: Double, y: Double) = (y * scale).toInt().coerceIn(0, height - 1) * width + (x * scale).toInt().coerceIn(0, width - 1)
        fun angle(x: Double, y: Double) = angle[index(x, y)].toDouble()
        fun strength(x: Double, y: Double) = strength[index(x, y)].toDouble()
    }
    fun flow(soft: Int): Flow {
        val step = max(1, (scale / .25f).roundToInt()); val w = width / step; val h = height / step
        val light = FloatArray(w * h) { val c = ink[it / w * step * width + it % w * step]; ((c shr 16 and 255) * .3f + (c shr 8 and 255) * .59f + (c and 255) * .11f) / 255 + 1 - (c ushr 24) / 255f }
        val xx = FloatArray(w * h); val yy = FloatArray(w * h); val xy = FloatArray(w * h)
        for (y in 1 until h - 1) for (i in y * w + 1 until y * w + w - 1) { val gx = light[i + 1] - light[i - 1]; val gy = light[i + w] - light[i - w]; xx[i] = gx * gx; yy[i] = gy * gy; xy[i] = gx * gy }
        val a = PigmentGrain.soft(xx, w, h, soft); val b = PigmentGrain.soft(yy, w, h, soft); val c = PigmentGrain.soft(xy, w, h, soft)
        return Flow(w, h, scale.toDouble() / step, FloatArray(w * h) { .5f * atan2(2 * c[it], a[it] - b[it]) + (PI / 2).toFloat() }, FloatArray(w * h) { sqrt(max(0f, a[it] + b[it])) })
    }

    companion object {
        fun pack(a: Float, r: Float, g: Float, b: Float) = ((a + .5f).toInt().coerceIn(0, 255) shl 24) or ((r + .5f).toInt().coerceIn(0, 255) shl 16) or ((g + .5f).toInt().coerceIn(0, 255) shl 8) or (b + .5f).toInt().coerceIn(0, 255)
        /** A film as wide as `width`, for a page `tall` units high. */
        fun of(width: Int, tall: Double) = PaintFilm(width, (width * tall / 1080).roundToInt(), width / 1080f)
    }
}
