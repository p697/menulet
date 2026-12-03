package com.ziweiliu.xiaojiudan.ui.art.mixing

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * A gravity-level liquid plane, projected through the vessel's cross section. The renderer
 * gives that plane an elliptical meniscus; volume calculations remain independent of decoration.
 */
internal class MixingLiquidSurface(polygon: List<Pt>, angle: Double, fraction: Double) {
    val level: Double
    val left: Double
    val right: Double

    init {
        val rotation = Affine.rotation(angle * PI / 180)
        val rotated = polygon.map { it.applying(rotation) }
        val target = area(rotated) * min(max(fraction, 0.0), 1.0)
        var low = rotated.minOfOrNull { it.y } ?: 0.0
        var high = rotated.maxOfOrNull { it.y } ?: 0.0
        repeat(14) {
            val y = (low + high) / 2
            val clipped = clip(rotated, Pt(0.0, 1.0), y)
            if (area(clipped) > target) low = y else high = y
        }
        level = (low + high) / 2
        val xs = mutableListOf<Double>()
        for (i in rotated.indices) {
            val a = rotated[i]
            val b = rotated[(i + 1) % rotated.size]
            if ((a.y - level) * (b.y - level) <= 0 && a.y != b.y) {
                xs += a.x + (b.x - a.x) * (level - a.y) / (b.y - a.y)
            }
        }
        left = xs.minOrNull() ?: 0.0
        right = xs.maxOrNull() ?: 0.0
    }

    companion object {
        fun area(points: List<Pt>): Double {
            if (points.size <= 2) return 0.0
            return abs(points.indices.fold(0.0) { sum, i ->
                val next = points[(i + 1) % points.size]
                sum + points[i].x * next.y - next.x * points[i].y
            }) / 2
        }

        /** Clip against an inward half-plane; shared by the liquid plane and ice immersion. */
        fun clip(polygon: List<Pt>, normal: Pt, minimum: Double): List<Pt> {
            if (polygon.isEmpty()) return emptyList()
            val result = mutableListOf<Pt>()
            for (i in polygon.indices) {
                val a = polygon[i]
                val b = polygon[(i + 1) % polygon.size]
                val da = a.x * normal.x + a.y * normal.y - minimum
                val db = b.x * normal.x + b.y * normal.y - minimum
                if (da >= 0) result += a
                if ((da >= 0) != (db >= 0)) {
                    val t = da / (da - db)
                    result += Pt(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)
                }
            }
            return result
        }

        fun retained(polygon: List<Pt>, outlet: Pt, angle: Double): Double {
            val rotation = Affine.rotation(angle * PI / 180)
            val rotated = polygon.map { it.applying(rotation) }
            return area(clip(rotated, Pt(0.0, 1.0), outlet.applying(rotation).y)) / max(0.001, area(polygon))
        }

        fun spillAngle(polygon: List<Pt>, outlet: Pt, fraction: Double): Double {
            var low = 0.0
            var high = 115.0
            repeat(18) {
                val mid = (low + high) / 2
                if (retained(polygon, outlet, -mid) > fraction) low = mid else high = mid
            }
            return (low + high) / 2
        }
    }
}
