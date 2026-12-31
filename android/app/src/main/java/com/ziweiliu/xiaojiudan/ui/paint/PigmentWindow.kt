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
    /** Half the lead round a glass. */
    private const val RIM = 4.2f
    private const val LEAD = 0xFF18161A.toInt()

    /** The loose grid the pieces grow from: one point in every square, the colour it took, and how its glass was drawn. */
    private class Pieces(val gap: Float, val across: Int, val down: Int) {
        val x = FloatArray(across * down); val y = FloatArray(across * down); val ink = FloatArray(across * down * 3)
        /** Which way the glass ran when it was made, and where in the melt this piece was cut. */
        val cos = FloatArray(across * down); val sin = FloatArray(across * down); val own = FloatArray(across * down)
    }

    /** `cups` are the drinks' pictures, each with where the whole of it lies in page widths. In a `hurry` it is cut from half the detail, and stays out of the press's way. */
    fun paint(job: PrintJob.Window, cups: List<Pair<Bitmap, RectF>>, width: Int, hurry: Boolean = false, keep: () -> Unit): Bitmap {
        val w = if (hurry) DRAFT / 2 else DRAFT; val h = (w * job.height).roundToInt()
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
        val shore = shore(outline, w, h)
        keep()
        val dice = PigmentDice(job.seed)
        val big = pieces(job.coarse, job.height, seen, shore, w, h, false, dice); val small = pieces(job.fine, job.height, seen, shore, w, h, true, dice)
        return lead(job, big, small, shore, w, h, width, hurry, keep)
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

    /**
     * Watercolour frays at the rim, lead does not. Fill what is only a thin place in the glass, even out the edge, and turn the
     * whole into how far every spot is from it: positive inside, in 1/1080 of the page's width.
     */
    private fun shore(a: IntArray, w: Int, h: Int): FloatArray {
        // Glass that lets the wall through is still glass; only what the page can reach from its edge is wall.
        val wall = BooleanArray(w * h); val line = IntArray(w * h); var count = 0
        fun reach(i: Int) { if (!wall[i] && a[i] < 46) { wall[i] = true; line[count++] = i } }
        for (x in 0 until w) { reach(x); reach((h - 1) * w + x) }
        for (y in 0 until h) { reach(y * w); reach(y * w + w - 1) }
        var next = 0
        while (next < count) { val i = line[next++]; val x = i % w; if (x > 0) reach(i - 1); if (x < w - 1) reach(i + 1); if (i >= w) reach(i - w); if (i < w * (h - 1)) reach(i + w) }
        val even = PigmentPlates.soft(FloatArray(w * h) { if (wall[it]) 0f else 1f }, w, h, 1)
        val far = 7; val unit = 1080f / w
        val shore = FloatArray(w * h) { if (even[it] > .5f) far * unit else -far * unit }
        for (y in 1 until h - 1) for (x in 1 until w - 1) {
            val i = y * w + x; val inside = even[i] > .5f
            if (inside == even[i + 1] > .5f && inside == even[i - 1] > .5f && inside == even[i + w] > .5f && inside == even[i - w] > .5f) continue
            // The edge runs through this spot: here is how far, and everything near measures from there.
            val dx = (even[i + 1] - even[i - 1]) / 2; val dy = (even[i + w] - even[i - w]) / 2; val slope = max(.12f, hypot(dx, dy)); val off = (.5f - even[i]) / slope
            val ex = x + dx / slope * off; val ey = y + dy / slope * off
            for (v in max(0, y - far)..min(h - 1, y + far)) for (u in max(0, x - far)..min(w - 1, x + far)) {
                val j = v * w + u; val d = hypot(u - ex, v - ey) * unit
                if (d < abs(shore[j])) shore[j] = if (even[j] > .5f) d else -d
            }
        }
        return shore
    }

    /** Each piece averages nine places around its point. Inside a glass only the glass counts, so its colour stays its own. */
    private fun pieces(gap: Double, tall: Double, scene: IntArray, shore: FloatArray, w: Int, h: Int, inside: Boolean, dice: PigmentDice): Pieces {
        val all = Pieces(gap.toFloat(), ceil(1 / gap).toInt() + 3, ceil(tall / gap).toInt() + 3)
        fun at(x: Double, y: Double) = (y * w).roundToInt().coerceIn(0, h - 1) * w + (x * w).roundToInt().coerceIn(0, w - 1)
        for (j in 0 until all.down) for (i in 0 until all.across) {
            val x = (i - 1 + .12 + dice.next() * .76) * gap; val y = (j - 1 + .12 + dice.next() * .76) * gap; val light = .86 + dice.next() * .26
            var r = 0.0; var g = 0.0; var b = 0.0; var count = 0
            fun take(spot: Int) { val c = scene[spot]; r += c shr 16 and 255; g += c shr 8 and 255; b += c and 255; count++ }
            for (k in 0 until 9) {
                val spot = at(x + (k % 3 - 1) * gap * .3, y + (k / 3 - 1) * gap * .3)
                if (!inside || shore[spot] >= 0) take(spot)
            }
            if (count == 0) take(at(x, y))
            r /= count; g /= count; b /= count
            val grey = (r + g + b) / 3; val n = j * all.across + i
            all.x[n] = x.toFloat(); all.y[n] = y.toFloat()
            fun ink(v: Double) = ((grey + (v - grey) * 1.5) * light / 255).coerceIn(0.0, 1.0).toFloat()
            all.ink[n * 3] = ink(r); all.ink[n * 3 + 1] = ink(g); all.ink[n * 3 + 2] = ink(b)
            // Its own number and not the dice, so the pieces lie as they do on iOS.
            val own = speckle(i * 37 + j * 101 + if (inside) 17 else 0); val turn = own * 2.4f - 1.9f
            all.cos[n] = cos(turn); all.sin[n] = sin(turn); all.own[n] = own * 400
        }
        return all
    }

    private val speckles = PigmentDice(5).let { dice -> FloatArray(65_536) { dice.next().toFloat() } }
    private fun speckle(i: Int) = speckles[i and 65535]
    /** Smooth noise, 0 to 1. */
    private fun grain(x: Float, y: Float): Float {
        // Everything on a page lies well above this, so cutting off is rounding down.
        val i = (x + 4096).toInt() - 4096; val j = (y + 4096).toInt() - 4096; val u = x - i; val v = y - j
        val s = u * u * (3 - 2 * u); val t = v * v * (3 - 2 * v); val top = (j and 255) shl 8; val low = (j + 1 and 255) shl 8; val left = i and 255; val right = i + 1 and 255
        val a = speckles[top or left]; val c = speckles[low or left]
        return (a + (speckles[top or right] - a) * s) * (1 - t) + (c + (speckles[low or right] - c) * s) * t
    }
    private fun step(a: Float, b: Float, v: Float): Float { val t = ((v - a) / (b - a)).coerceIn(0f, 1f); return t * t * (3 - 2 * t) }

    private fun lead(job: PrintJob.Window, big: Pieces, small: Pieces, shore: FloatArray, w: Int, h: Int, width: Int, hurry: Boolean, keep: () -> Unit): Bitmap {
        val height = (width * job.height).roundToInt(); val image = createBitmap(width, height); val tall = 48; val bands = (height + tall - 1) / tall; val lock = Any()
        IntStream.range(0, bands).let { if (hurry) it else it.parallel() }.forEach { band ->
            keep()
            val from = band * tall; val count = min(tall, height - from); val out = IntArray(width * count)
            for (row in 0 until count) glaze(out, row * width, row + from, width, big, small, shore, w, h)
            synchronized(lock) { image.setPixels(out, 0, width, 0, from, width, count) }
        }
        return image
    }

    /** One row of the page, in 1/1080 of its width. Plain arithmetic: this runs two million times. */
    private fun glaze(out: IntArray, start: Int, line: Int, width: Int, big: Pieces, small: Pieces, shore: FloatArray, w: Int, h: Int) {
        val unit = 1080f / width; val y = (line + .5f) * unit; val soft = max(.6f, unit * .7f)
        val v = (y * w / 1080 - .5f).coerceIn(0f, h - 1.001f); val j = v.toInt(); val t = v - j
        val lr = LEAD shr 16 and 255; val lg = LEAD shr 8 and 255; val lb = LEAD and 255
        for (column in 0 until width) {
            val x = (column + .5f) * unit
            val u = (x * w / 1080 - .5f).coerceIn(0f, w - 1.001f); val i = u.toInt(); val s = u - i; val at = j * w + i
            val a0 = shore[at]; val c0 = shore[at + w]
            val shoreHere = (a0 + (shore[at + 1] - a0) * s) * (1 - t) + (c0 + (shore[at + w + 1] - c0) * s) * t
            val inside = shoreHere > 0; val edge = abs(shoreHere) - RIM
            if (edge <= -soft) { out[start + column] = LEAD; continue }
            val g = if (inside) small else big; val gap = g.gap * 1080
            val hx = (x / gap).toInt() + 1; val hy = (y / gap).toInt() + 1
            var a = 1e9f; var b = 1e9f; var best = 0
            for (q in max(0, hy - 1)..min(g.down - 1, hy + 1)) { val base = q * g.across; for (p in max(0, hx - 1)..min(g.across - 1, hx + 1)) {
                val n = base + p; val ex = x - g.x[n] * 1080; val ey = y - g.y[n] * 1080; val e = ex * ex + ey * ey
                if (e < a) { b = a; a = e; best = n } else if (e < b) b = e
            } }
            val apart = sqrt(b) - sqrt(a)
            var bar = if (inside) step(1.6f, 4.4f, apart) else step(3.6f, 7.4f, apart)
            if (edge < soft) bar *= (edge + soft) / (2 * soft)
            if (bar <= 0f) { out[start + column] = LEAD; continue }
            // Blown and then rolled flat, every piece keeps the pull of it: long bent streaks, in each its own way.
            val cos = g.cos[best]; val sin = g.sin[best]; val own = g.own[best]
            val along = cos * x + sin * y + own; var across = cos * y - sin * x + own
            across += 9 * grain(along / 70, across / 70)
            val pull = grain(along / 110, across / 15) * .6f + grain(along / 60 + 31, across / 5 + 31) * .4f
            val streak = .78f + .22f * grain(along / 46, across / 46) + .28f * pull; val glow = min(1f, apart / gap) * .077f
            val r = min(1f, g.ink[best * 3] * streak + glow) * 255; val gr = min(1f, g.ink[best * 3 + 1] * streak + glow) * 255; val bl = min(1f, g.ink[best * 3 + 2] * streak + glow) * 255
            out[start + column] = (255 shl 24) or ((lr + (r - lr) * bar + .5f).toInt() shl 16) or ((lg + (gr - lg) * bar + .5f).toInt() shl 8) or (lb + (bl - lb) * bar + .5f).toInt()
        }
    }
}

internal fun Pigment.argb(alpha: Double = 1.0): Int = ((alpha * 255).roundToInt() shl 24) or rgb
