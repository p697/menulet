package com.ziweiliu.xiaojiudan.core

import java.util.stream.IntStream

/** Small arithmetic everything that is painted by the processor is made of. The numbers are those of iOS, so the same page has the same grain. */
object PigmentGrain {
    private val speckles = PigmentDice(5).let { dice -> FloatArray(65_536) { dice.next().toFloat() } }
    fun speckle(i: Int) = speckles[i and 65535]

    /** Smooth noise, 0 to 1. */
    fun grain(x: Float, y: Float): Float {
        // Everything on a page lies well above this, so cutting off is rounding down.
        val i = (x + 4096).toInt() - 4096; val j = (y + 4096).toInt() - 4096; val u = x - i; val v = y - j
        val s = u * u * (3 - 2 * u); val t = v * v * (3 - 2 * v); val top = (j and 255) shl 8; val low = (j + 1 and 255) shl 8; val left = i and 255; val right = i + 1 and 255
        val a = speckles[top or left]; val c = speckles[low or left]
        return (a + (speckles[top or right] - a) * s) * (1 - t) + (c + (speckles[low or right] - c) * s) * t
    }
    fun smooth(a: Float, b: Float, v: Float): Float { val t = ((v - a) / (b - a)).coerceIn(0f, 1f); return t * t * (3 - 2 * t) }

    /** Averaged twice over `reach` pixels to every side, as quickly for a wide reach as for a narrow one. */
    fun soft(values: FloatArray, w: Int, h: Int, reach: Int): FloatArray {
        var from = values.copyOf(); var to = FloatArray(values.size)
        repeat(4) { turn ->
            val across = turn % 2 == 0; val along = if (across) 1 else w; val jump = if (across) w else 1; val count = if (across) w else h
            for (line in 0 until if (across) h else w) {
                val start = line * jump; var sum = 0f
                for (k in -reach..reach) sum += from[start + k.coerceIn(0, count - 1) * along]
                for (k in 0 until count) {
                    to[start + k * along] = sum / (2 * reach + 1)
                    sum += from[start + minOf(count - 1, k + reach + 1) * along] - from[start + maxOf(0, k - reach) * along]
                }
            }
            from = to.also { to = from }
        }
        return from
    }

    /** Rows of a page that do not need each other, on every processor there is; in a `hurry` one after the other, out of the way of others. */
    fun rows(count: Int, hurry: Boolean = false, body: (Int) -> Unit) = IntStream.range(0, count).let { if (hurry) it else it.parallel() }.forEach(body)
}
