package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Dry serving ice lands on the floor or a preceding cube, rather than on a suspended grid.
 * Packing is computed once by MixingServingIce; playback and scrubbing remain stateless.
 */
internal object MixingIceRest {
    private class Profile(path: Path) {
        val points: List<Pt> = path.polylines(0.8).flatMap { it.first }

        fun span(x: Double): Pair<Double, Double>? {
            var top = Double.POSITIVE_INFINITY
            var bottom = Double.NEGATIVE_INFINITY
            for ((a, b) in points.zipWithNext()) {
                if (!(a.x != b.x && (a.x - x) * (b.x - x) <= 0)) continue
                val y = a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
                top = min(top, y); bottom = max(bottom, y)
            }
            return if (top.isFinite()) top to bottom else null
        }
    }

    fun positions(pieces: List<DrinkIce.Piece>, geometry: MixGlass, crushed: Boolean): List<Pt> {
        if (pieces.isEmpty()) return emptyList()
        if (crushed) {
            val bottom = pieces.maxOf { it.bounds.maxY }
            val shift = max(0.0, geometry.liquidBottom - 0.5 - bottom)
            return pieces.map { Pt(it.center.x, it.center.y + shift) }
        }
        val shapes = pieces.map { Profile(it.shape.offsetBy(-it.center.x, -it.center.y)) }
        val bowl = Profile(geometry.bowl)
        val floorWidth = geometry.width(geometry.liquidBottom - 4)
        val halfWidth = floorWidth?.let { (it.second - it.first) / 2 } ?: geometry.rim.rx
        val layers = if (geometry.liquidBottom - geometry.liquidTop > geometry.rim.rx * 2.4) 2 else pieces.size
        val centers = mutableListOf<Pt>()
        for (i in pieces.indices) {
            val shape = shapes[i]
            val extent = shape.points.maxOf { abs(it.x) }
            val room = max(0.0, halfWidth - extent - 0.6)
            val x = 50 + min(room, max(-room, pieces[i].center.x - 50))
            var y = Double.POSITIVE_INFINITY
            for (point in shape.points) {
                val worldX = x + point.x
                val lower = shape.span(point.x)?.second ?: continue
                bowl.span(worldX)?.second?.let { floor -> y = min(y, floor - lower) }
                // Front/back pieces can overlap in projection; each depth still has support.
                for (j in centers.indices) {
                    if (j % layers != i % layers) continue
                    shapes[j].span(worldX - centers[j].x)?.let { support -> y = min(y, centers[j].y + support.first - lower) }
                }
            }
            centers += Pt(x, if (y.isFinite()) y else pieces[i].center.y)
        }
        return centers
    }
}
