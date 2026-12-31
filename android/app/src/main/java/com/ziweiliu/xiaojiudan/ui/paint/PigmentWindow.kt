package com.ziweiliu.xiaojiudan.ui.paint

import android.graphics.*
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.*
import java.util.stream.IntStream
import kotlin.math.*

/**
 * 彩窗 (iOS `PigmentPress.window` and `pigmentLead`). The page is cut into pieces of glass, and every piece takes the colour of
 * what stood behind it. Painted by the processor on every device, so it needs no graphics context to come out right.
 */
internal object PigmentWindow {
    private const val DRAFT = 540
    private const val LEAD = 0xFF18161A.toInt()

    /** The loose grid the pieces grow from: one point in every square, the colour it took, and how its glass was drawn. */
    private class Pieces(val gap: Float, val across: Int, val down: Int) {
        val x = FloatArray(across * down); val y = FloatArray(across * down); val ink = FloatArray(across * down * 3)
        /** Which way the glass ran when it was made, and where in the melt this piece was cut. */
        val cos = FloatArray(across * down); val sin = FloatArray(across * down); val shift = FloatArray(across * down)
    }

    /** `cups` are the drinks' pictures, each with where the whole of it lies in page widths. */
    fun paint(job: PrintJob.Window, cups: List<Pair<Bitmap, RectF>>, width: Int, keep: () -> Unit): Bitmap {
        val w = DRAFT; val h = (w * job.height).roundToInt()
        val scene = createBitmap(w, h); val glass = createBitmap(w, h)
        Canvas(scene).run {
            drawColor(job.ground.argb())
            val light = Paint(Paint.ANTI_ALIAS_FLAG or Paint.DITHER_FLAG)
            job.lights { x, y, r, color ->
                light.shader = RadialGradient((x * w).toFloat(), (y * w).toFloat(), (r * w).toFloat(), color.argb(), color.argb() and 0xFFFFFF, Shader.TileMode.CLAMP)
                drawPaint(light)
            }
            cups.forEach { (image, frame) -> stand(image, frame, w.toFloat(), true) }
        }
        Canvas(glass).run { cups.forEach { (image, frame) -> stand(image, frame, w.toFloat(), false) } }
        val seen = IntArray(w * h).also { scene.getPixels(it, 0, w, 0, 0, w, h) }; scene.recycle()
        val outline = IntArray(w * h).also { glass.getPixels(it, 0, w, 0, 0, w, h) }; glass.recycle()
        for (i in outline.indices) outline[i] = outline[i] ushr 24
        settle(outline, w, h)
        keep()
        val dice = PigmentDice(job.seed)
        val big = pieces(job.coarse, job.height, seen, outline, w, h, false, dice); val small = pieces(job.fine, job.height, seen, outline, w, h, true, dice)
        return lead(job, big, small, outline, w, h, width, keep)
    }

    /** The glass, over a pale shape of itself so that the drink in it is lit from behind. */
    private fun Canvas.stand(image: Bitmap, frame: RectF, unit: Float, lit: Boolean) {
        val at = RectF(frame.left * unit, frame.top * unit, frame.right * unit, frame.bottom * unit); val paint = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
        if (lit) {
            paint.colorFilter = PorterDuffColorFilter(Color.WHITE, PorterDuff.Mode.SRC_IN); paint.alpha = 140
            drawBitmap(image, null, at, paint)
            paint.colorFilter = null; paint.alpha = 255
        }
        drawBitmap(image, null, at, paint)
    }

    /** Watercolour frays at the rim, lead does not: close what is only thin glass, and even out the edge the strip will follow. */
    private fun settle(a: IntArray, w: Int, h: Int) {
        // Glass that lets the wall through is still glass.
        for (i in a.indices) a[i] = min(255, a[i] * 3)
        val b = IntArray(a.size)
        for (turn in 0 until 2) {
            for (y in 0 until h) for (x in 0 until w) { val i = y * w + x; b[i] = (a[if (x > 0) i - 1 else i] + a[i] + a[if (x < w - 1) i + 1 else i]) / 3 }
            for (y in 0 until h) for (x in 0 until w) { val i = y * w + x; a[i] = (b[if (y > 0) i - w else i] + b[i] + b[if (y < h - 1) i + w else i]) / 3 }
        }
    }

    /** Each piece averages nine places around its point. Inside a glass only the glass counts, so its colour stays its own. */
    private fun pieces(gap: Double, tall: Double, scene: IntArray, outline: IntArray, w: Int, h: Int, inside: Boolean, dice: PigmentDice): Pieces {
        val all = Pieces(gap.toFloat(), ceil(1 / gap).toInt() + 3, ceil(tall / gap).toInt() + 3)
        fun at(x: Double, y: Double) = (y * w).roundToInt().coerceIn(0, h - 1) * w + (x * w).roundToInt().coerceIn(0, w - 1)
        for (j in 0 until all.down) for (i in 0 until all.across) {
            val x = (i - 1 + .12 + dice.next() * .76) * gap; val y = (j - 1 + .12 + dice.next() * .76) * gap; val light = .86 + dice.next() * .26
            var r = 0.0; var g = 0.0; var b = 0.0; var count = 0
            fun take(spot: Int) { val c = scene[spot]; r += c shr 16 and 255; g += c shr 8 and 255; b += c and 255; count++ }
            for (k in 0 until 9) {
                val spot = at(x + (k % 3 - 1) * gap * .3, y + (k / 3 - 1) * gap * .3)
                if (!inside || outline[spot] >= 110) take(spot)
            }
            if (count == 0) take(at(x, y))
            r /= count; g /= count; b /= count
            val grey = (r + g + b) / 3; val n = j * all.across + i
            all.x[n] = x.toFloat(); all.y[n] = y.toFloat()
            fun ink(v: Double) = ((grey + (v - grey) * 1.5) * light / 255).coerceIn(0.0, 1.0).toFloat()
            all.ink[n * 3] = ink(r); all.ink[n * 3 + 1] = ink(g); all.ink[n * 3 + 2] = ink(b)
            // Its own hash and not the dice, so the pieces lie as they do on iOS.
            val turn = speckle((i * 37 + j * 101 + if (inside) 17 else 0) and 65535) * PI
            all.cos[n] = cos(turn).toFloat(); all.sin[n] = sin(turn).toFloat(); all.shift[n] = speckle((i * 59 + j * 23 + 7) and 65535) * 200
        }
        return all
    }

    private val speckles = PigmentDice(5).let { dice -> FloatArray(65_536) { dice.next().toFloat() } }
    private fun speckle(i: Int) = speckles[i]
    /** Smooth noise, 0 to 1. */
    private fun grain(x: Float, y: Float): Float {
        val fx = floor(x); val fy = floor(y); val u = x - fx; val v = y - fy; val i = fx.toInt(); val j = fy.toInt()
        val s = u * u * (3 - 2 * u); val t = v * v * (3 - 2 * v); val top = (j and 255) shl 8; val low = (j + 1 and 255) shl 8; val left = i and 255; val right = i + 1 and 255
        val a = speckles[top or left]; val c = speckles[low or left]
        return (a + (speckles[top or right] - a) * s) * (1 - t) + (c + (speckles[low or right] - c) * s) * t
    }
    private fun step(a: Float, b: Float, v: Float): Float { val t = ((v - a) / (b - a)).coerceIn(0f, 1f); return t * t * (3 - 2 * t) }

    private fun lead(job: PrintJob.Window, big: Pieces, small: Pieces, outline: IntArray, w: Int, h: Int, width: Int, keep: () -> Unit): Bitmap {
        val height = (width * job.height).roundToInt(); val unit = 1 / 1080f; val rim = 4.2f * unit; val scale = w.toFloat() / width
        /** How much of a glass covers a spot, in page widths. */
        fun cover(x: Float, y: Float): Float {
            val u = (x * w - .5f).coerceIn(0f, w - 1.001f); val v = (y * w - .5f).coerceIn(0f, h - 1.001f); val i = u.toInt(); val j = v.toInt(); val s = u - i; val t = v - j; val at = j * w + i
            val a = outline[at]; val c = outline[at + w]
            return (a + (outline[at + 1] - a) * s) * (1 - t) + (c + (outline[at + w + 1] - c) * s) * t
        }
        // Where a strip of lead can lie: most of the page is nowhere near one, and is not asked.
        val near = BooleanArray(w * h)
        for (y in 3 until h - 3) for (x in 3 until w - 3) {
            val i = y * w + x; val a = outline[i] > 122
            if (a != outline[i + 3] > 122 || a != outline[i - 3] > 122 || a != outline[i + 3 * w] > 122 || a != outline[i - 3 * w] > 122 ||
                a != outline[i + 2 + 2 * w] > 122 || a != outline[i + 2 - 2 * w] > 122 || a != outline[i - 2 + 2 * w] > 122 || a != outline[i - 2 - 2 * w] > 122) near[i] = true
        }
        val image = createBitmap(width, height); val bands = (height + 63) / 64
        val lock = Any()
        IntStream.range(0, bands).parallel().forEach { band ->
            keep()
            val from = band * 64; val count = min(64, height - from); val out = IntArray(width * count)
            for (row in 0 until count) for (column in 0 until width) {
                val x = (column + .5f) / width; val y = (row + from + .5f) / width
                val i = min(h - 1, ((row + from) * scale).toInt()) * w + min(w - 1, (column * scale).toInt())
                var bar = 1f
                val inside: Boolean
                if (near[i]) {
                    val here = cover(x, y); inside = here > 122
                    // How far the edge is, from how fast the cover falls away.
                    val dx = cover(x + rim, y) - cover(x - rim, y); val dy = cover(x, y + rim) - cover(x, y - rim)
                    val slope = hypot(dx, dy) / (2 * rim)
                    if (slope > 4000) bar = step(rim * .82f, rim * 1.18f, abs(here - 122) / slope)
                } else inside = outline[i] > 122
                val g = if (inside) small else big
                val hx = floor(x / g.gap).toInt() + 1; val hy = floor(y / g.gap).toInt() + 1
                var a = 9f; var b = 9f; var best = 0
                for (v in max(0, hy - 1)..min(g.down - 1, hy + 1)) for (u in max(0, hx - 1)..min(g.across - 1, hx + 1)) {
                    val n = v * g.across + u; val ex = x - g.x[n]; val ey = y - g.y[n]; val e = ex * ex + ey * ey
                    if (e < a) { b = a; a = e; best = n } else if (e < b) b = e
                }
                val gap = sqrt(b) - sqrt(a)
                bar *= if (inside) step(1.6f * unit, 4.4f * unit, gap) else step(3.6f * unit, 7.4f * unit, gap)
                // Long streaks along the way the glass was drawn, and a few seeds.
                val along = (x * g.cos[best] + y * g.sin[best]) * 1080 + g.shift[best]; val across = (y * g.cos[best] - x * g.sin[best]) * 1080 + g.shift[best] * 3
                val bend = grain(along / 150, across / 60) * 26
                val streak = .80f + .24f * grain(along / 170, (across + bend) / 15) + .12f * grain(along / 90, (across + bend) / 5.2f) + .06f * grain(x * 1080 / 3, y * 1080 / 3)
                val glow = min(1f, gap / g.gap) * .077f
                fun part(k: Int, lead: Int): Int { val c = min(1f, g.ink[best * 3 + k] * streak + glow) * 255; return (lead + (c - lead) * bar + .5f).toInt() }
                out[row * width + column] = (255 shl 24) or (part(0, LEAD shr 16 and 255) shl 16) or (part(1, LEAD shr 8 and 255) shl 8) or part(2, LEAD and 255)
            }
            synchronized(lock) { image.setPixels(out, 0, width, 0, from, width, count) }
        }
        return image
    }
}

internal fun Pigment.argb(alpha: Double = 1.0): Int = ((alpha * 255).roundToInt() shl 24) or rgb
