package com.ziweiliu.xiaojiudan.ui.ink

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** Small deterministic generator (SplitMix64), the same family as iOS `InkRandom`: same seed, same drawing. */
class InkRandom(seed: Long) {
    private var state = seed + GOLDEN

    fun next(): Long {
        state += GOLDEN
        var z = state
        z = (z xor (z ushr 30)) * -0x40a7b892e31b1a47L
        z = (z xor (z ushr 27)) * -0x6b2fb644ecceee15L
        return z xor (z ushr 31)
    }

    /** Uniform value in `from..to`. */
    fun value(from: Float, to: Float): Float = from + ((next() ushr 11).toDouble() / (1L shl 53)).toFloat() * (to - from)

    companion object {
        private const val GOLDEN = -0x61c8864680b583ebL

        /** Stable FNV-1a hash, so a string seeds the same stroke on every launch. */
        fun hash(text: String): Long {
            var hash = -0x340d631b7bdddcdbL
            for (byte in text.encodeToByteArray()) {
                hash = hash xor (byte.toLong() and 0xff)
                hash *= 0x100000001b3L
            }
            return hash
        }
    }
}

/** Smooth 1D value noise in about -1..1: makes lines wobble like a hand. */
internal class Wobble(seed: Long, count: Int = 64) {
    private val values = InkRandom(seed).let { random -> FloatArray(count) { random.value(-1f, 1f) } }

    operator fun invoke(t: Float): Float {
        val n = values.size
        val x = ((t % n) + n) % n
        val i = x.toInt() % n
        val f = x - x.toInt()
        val smooth = f * f * (3 - 2 * f)
        return values[i] * (1 - smooth) + values[(i + 1) % n] * smooth
    }
}

/** How a hand-drawn line behaves; lengths are in pixels of the final drawing (see `scaled`). */
data class Pen(
    val width: Float = 1.6f,
    val wobble: Float = .55f,
    val wavelength: Float = 46f,
    val taper: Float = 7f,
    val overshoot: Float = 1.6f,
    val pressure: Float = .22f,
) {
    /** The pen for a drawing `factor` times larger than the design space (density, for dp designs). */
    fun scaled(factor: Float, minimumWidth: Float = .9f) = copy(
        width = max(width * factor, minimumWidth), wobble = wobble * factor, wavelength = wavelength * factor,
        taper = taper * factor, overshoot = overshoot * factor,
    )
}

/** One stroke's ideal centreline. */
class Polyline(val points: List<Offset>, val closed: Boolean = false)

/** Ideal geometry → hand-drawn ink outlines, ported from iOS `InkGeometry`. */
object InkGeometry {
    /** The filled outline of `lines`, each drawn only up to `progress` of its length. */
    fun outline(lines: List<Polyline>, pen: Pen, seed: Long, progress: Float = 1f): Path {
        val result = Path()
        val random = InkRandom(seed)
        for (line in lines) {
            val strokeSeed = random.next()
            val points = if (progress >= 1f) line.points else prefix(line.points, progress)
            stroke(points, line.closed && progress >= 1f, pen, strokeSeed)?.let { result.addPath(it) }
        }
        return result
    }

    /**
     * Closed shapes start somewhere, go round and overlap their start a little; open strokes overshoot their ends.
     * The width tapers at both ends and swells gently with pressure.
     */
    fun stroke(points: List<Offset>, closed: Boolean, pen: Pen, seed: Long): Path? {
        var line = resample(points, max(pen.width * .6f, .8f))
        if (line.size <= 2) return null
        val random = InkRandom(seed)
        if (closed) {
            if (line.first() == line.last()) line = line.dropLast(1)
            val offset = (random.value(0f, 1f) * line.size).toInt().coerceIn(0, line.size - 1)
            line = line.subList(offset, line.size) + line.subList(0, offset)
            val overlap = max(2, (line.size * random.value(.03f, .06f)).toInt())
            line = line + line.take(overlap)
        } else if (pen.overshoot > 0) {
            line = extend(line, pen.overshoot * random.value(.4f, 1.2f), atStart = true)
            line = extend(line, pen.overshoot * random.value(.6f, 1.4f), atStart = false)
        }
        val drift = Wobble(random.next())
        val swell = Wobble(random.next())
        val phase = random.value(0f, 30f)
        val lengths = cumulative(line)
        val total = lengths.last()
        if (total <= 0) return null
        val closingDrift = if (closed) random.value(-1f, 1f) * pen.wobble * .9f else 0f
        val left = ArrayList<Offset>(line.size)
        val right = ArrayList<Offset>(line.size)
        for (i in line.indices) {
            val s = lengths[i]
            val normal = normal(line, i)
            val t = s / max(pen.wavelength, 1f)
            val shift = drift(t + phase) * pen.wobble + closingDrift * (s / total)
            val centre = line[i] + normal * shift
            val taperIn = smoothstep(min(s / max(pen.taper, .001f), 1f))
            val taperOut = smoothstep(min((total - s) / max(pen.taper, .001f), 1f))
            val width = pen.width * (.35f + .65f * min(taperIn, taperOut)) * (1 + pen.pressure * swell(t * 1.7f + phase))
            val half = max(width, .2f) / 2
            left += centre + normal * half
            right += centre - normal * half
        }
        return Path().apply {
            moveTo(left[0].x, left[0].y)
            for (point in left.drop(1)) lineTo(point.x, point.y)
            cap(left.last(), right.last())
            for (point in right.asReversed().drop(1)) lineTo(point.x, point.y)
            cap(right[0], left[0])
            close()
        }
    }

    private fun Path.cap(a: Offset, b: Offset) {
        val centre = (a + b) / 2f
        val radius = (a - b).getDistance() / 2
        if (radius <= .05f) { lineTo(b.x, b.y); return }
        val start = atan2(a.y - centre.y, a.x - centre.x)
        for (step in 1..6) {
            val angle = start - PI.toFloat() * step / 6
            lineTo(centre.x + cos(angle) * radius, centre.y + sin(angle) * radius)
        }
    }

    private fun prefix(points: List<Offset>, progress: Float): List<Offset> {
        if (progress <= 0f || points.size < 2) return emptyList()
        val lengths = cumulative(points)
        val goal = lengths.last() * progress
        val end = lengths.indexOfFirst { it >= goal }.takeIf { it > 0 } ?: return points
        val a = points[end - 1]; val b = points[end]
        val segment = lengths[end] - lengths[end - 1]
        val t = if (segment > 0) (goal - lengths[end - 1]) / segment else 0f
        return points.subList(0, end) + lerp(a, b, t)
    }

    private fun resample(points: List<Offset>, spacing: Float): List<Offset> {
        if (points.size < 2) return points
        val result = mutableListOf(points[0])
        var carry = 0f
        for (i in 1 until points.size) {
            val a = points[i - 1]; val b = points[i]
            val segment = (b - a).getDistance()
            if (segment <= 0) continue
            var d = spacing - carry
            while (d <= segment) { result += lerp(a, b, d / segment); d += spacing }
            carry = segment - (d - spacing)
        }
        if ((result.last() - points.last()).getDistance() > spacing * .3f) result += points.last()
        return result
    }

    private fun extend(line: List<Offset>, amount: Float, atStart: Boolean): List<Offset> {
        if (line.size <= 2 || amount <= 0) return line
        val tip = if (atStart) line[0] else line[line.size - 1]
        val previous = if (atStart) line[2] else line[line.size - 3]
        val d = (tip - previous).getDistance()
        if (d <= 0) return line
        val extra = tip + (tip - previous) / d * amount
        return if (atStart) listOf(extra) + line else line + extra
    }

    private fun cumulative(line: List<Offset>): FloatArray {
        val lengths = FloatArray(line.size)
        for (i in 1 until line.size) lengths[i] = lengths[i - 1] + (line[i] - line[i - 1]).getDistance()
        return lengths
    }

    private fun normal(line: List<Offset>, i: Int): Offset {
        val a = line[max(i - 1, 0)]; val b = line[min(i + 1, line.size - 1)]
        val length = max(hypot(b.x - a.x, b.y - a.y), .0001f)
        return Offset(-(b.y - a.y) / length, (b.x - a.x) / length)
    }

    private fun smoothstep(x: Float) = x * x * (3 - 2 * x)
}

internal fun lerp(a: Offset, b: Offset, t: Float) = Offset(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)

/** Ideal shapes as centrelines, sampled finely enough for the pen. */
internal object InkShapes {
    fun line(from: Offset, to: Offset) = Polyline(listOf(from, to))

    fun quad(from: Offset, control: Offset, to: Offset, steps: Int = 24) = List(steps + 1) { i ->
        val t = i.toFloat() / steps
        lerp(lerp(from, control, t), lerp(control, to, t), t)
    }

    /** An ellipse filling `width` × `height`, as one closed stroke. */
    fun ellipse(width: Float, height: Float, steps: Int = 64) = Polyline(List(steps) { i ->
        val a = i.toFloat() / steps * 2 * PI.toFloat()
        Offset(width / 2 + cos(a) * width / 2, height / 2 + sin(a) * height / 2)
    }, closed = true)

    /** A capsule (a rounded rectangle with round ends) filling `width` × `height`, as one closed stroke. */
    fun capsule(width: Float, height: Float, steps: Int = 14): Polyline {
        val r = min(width, height) / 2
        fun arc(cx: Float, cy: Float, from: Float) = List(steps + 1) { i ->
            val a = from + i.toFloat() / steps * PI.toFloat()
            Offset(cx + cos(a) * r, cy + sin(a) * r)
        }
        return Polyline(arc(width - r, height / 2, -PI.toFloat() / 2) + arc(r, height / 2, PI.toFloat() / 2), closed = true)
    }

    /** iOS `HandCircle`: a slightly tilted ellipse that over-runs its start, as a quick hand would. */
    fun looseCircle(width: Float, height: Float): Polyline {
        val cx = width / 2; val cy = height / 2; val rx = width / 2; val ry = height / 2
        return Polyline(List(81) { i ->
            val t = i / 80f
            val a = -2.2f + t * 1.12f * 2 * PI.toFloat()
            val grow = 1 + .06f * t
            Offset(cx + cos(a) * rx * grow, cy + sin(a) * ry * grow - t * ry * .08f)
        })
    }
}
