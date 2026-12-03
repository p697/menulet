package com.ziweiliu.xiaojiudan.ui.art.mixing

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/**
 * Axial transport through the complete sealed chamber. A continuous depth profile moves
 * the liquid mass, instead of flipping a hydrostatic plane across 90 degrees. Calibrating
 * its depth conserves cross-sectional volume during both travel and the return to gravity.
 */
internal class MixingSloshSurface(
    polygon: List<Pt>, angle: Double, fraction: Double,
    travel: Double, speed: Double, activity: Double,
) {
    val points: List<Pt>
    val fill: List<Pt>
    val filledArea: Double

    init {
        val top = polygon.minOfOrNull { it.y } ?: 0.0
        val bottom = polygon.maxOfOrNull { it.y } ?: 0.0
        val count = 64
        // Include corners so the trapezoidal integration follows the actual chamber walls.
        // (`+ 0.0` folds -0.0 into 0.0, as Swift's Set treats them as one value.)
        val ys = ((0..count).map { top + (bottom - top) * it / count.toDouble() } + polygon.map { it.y })
            .map { it + 0.0 }.toSet().sorted()
        val walls = ys.map { y ->
            val xs = mutableListOf<Double>()
            for (i in polygon.indices) {
                val a = polygon[i]
                val b = polygon[(i + 1) % polygon.size]
                if (abs(a.y - y) < 0.00001) xs += a.x
                if ((a.y - y) * (b.y - y) <= 0 && a.y != b.y) {
                    xs += a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y)
                }
            }
            (xs.minOrNull() ?: 0.0) to (xs.maxOrNull() ?: 0.0)
        }
        val calm = MixingLiquidSurface(polygon, angle, fraction)
        val sine = sin(angle * PI / 180)
        val cosine = cos(angle * PI / 180)
        val weight = min(1.0, max(0.0, activity))
        val center = (top + bottom) / 2 - (bottom - top) * 0.50 * travel
        val depths = ys.indices.map { i ->
            val y = ys[i]
            val width = max(0.001, walls[i].second - walls[i].first)
            val rest = if (abs(sine) < 0.0001) {
                if (y * cosine >= calm.level) 1.0 else 0.0
            } else {
                min(1.0, max(0.0, (walls[i].second - (calm.level - cosine * y) / sine) / width))
            }
            // A longer trailing shoulder follows the moving mass; the leading edge compresses
            // into the wall. No extra oscillation clock or detached random splashes.
            val behind = (y - center) * speed > 0
            val spread = 27 + (if (behind) 13 * abs(speed) else 0.0)
            val pulse = exp(-0.5 * ((y - center) / spread).pow(2))
            rest * (1 - weight) + pulse * weight
        }
        fun depth(i: Int, gain: Double): Double = min(1.0, max(0.0, depths[i] * gain))
        fun area(gain: Double): Double = (0 until ys.size - 1).fold(0.0) { sum, i ->
            val a = (walls[i].second - walls[i].first) * depth(i, gain)
            val b = (walls[i + 1].second - walls[i + 1].first) * depth(i + 1, gain)
            sum + (a + b) * (ys[i + 1] - ys[i]) / 2
        }
        val target = MixingLiquidSurface.area(polygon) * min(0.95, max(0.0, fraction))
        var low = 0.0
        var high = 1.0
        while (area(high) < target && high < 1e12) high *= 2
        repeat(20) {
            val mid = (low + high) / 2
            if (area(mid) < target) low = mid else high = mid
        }
        val gain = (low + high) / 2
        points = ys.indices.map { i ->
            Pt(walls[i].second - (walls[i].second - walls[i].first) * depth(i, gain), ys[i])
        }
        fill = points + ys.indices.reversed().map { Pt(walls[it].second, ys[it]) }
        filledArea = MixingLiquidSurface.area(fill)
    }
}
