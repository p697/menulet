package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import com.ziweiliu.xiaojiudan.core.Ice
import com.ziweiliu.xiaojiudan.ui.ink.InkRandom
import kotlin.math.PI
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/** iOS `Ice.isSinglePiece`. */
internal val Ice.isSinglePiece: Boolean get() = this == Ice.bigCube || this == Ice.sphere

/** Finished-drink ice. Layout is shared across media; tutorial particles keep their own choreography. */
internal object DrinkIce {
    class Piece(
        val center: Pt,
        val angle: Double,
        val variant: Int,
        val shape: Path,
        val top: Path,
        val sideFace: Path,
        val highlight: Path,
        val core: Path,
        val side: Double,
        val sphere: Boolean,
    ) {
        /**
         * SwiftUI's `shape.boundingRect`: the extent of the drawn outline. Android path bounds include the quad
         * control points at each rounded corner, so the outline is measured from its sampled contour.
         */
        val bounds: Rct by lazy(LazyThreadSafetyMode.PUBLICATION) { contourBounds(shape) }
    }

    fun restingSurface(spec: DrinkSpec, geometry: MixGlass): Ellipse? {
        val y = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * min(1.0, max(0.2, spec.look.fill))
        val span = geometry.width(y) ?: return null
        val (minX, maxX) = span
        return Ellipse(
            Pt((minX + maxX) / 2, y), (maxX - minX) / 2,
            max(1.4, geometry.rim.ry * (maxX - minX) / (geometry.rim.rx * 2)),
        )
    }

    private fun rounded(points: List<Pt>, radius: Double = 0.12): Path {
        val p = Path()
        for (i in points.indices) {
            val a = points[(i + points.size - 1) % points.size]
            val b = points[i]
            val c = points[(i + 1) % points.size]
            val start = Pt(b.x + (a.x - b.x) * radius, b.y + (a.y - b.y) * radius)
            val end = Pt(b.x + (c.x - b.x) * radius, b.y + (c.y - b.y) * radius)
            if (i == 0) p.move(start) else p.line(start)
            p.quad(end, b)
        }
        p.close()
        return p
    }

    fun piece(center: Pt, side: Double, angle: Double, sphere: Boolean = false, crushed: Boolean = false, variant: Int = 0): Piece {
        val a = Pt(-0.44, -0.28)
        val b = Pt(-0.18, -0.49)
        val c = Pt(0.42, -0.36)
        val d = Pt(0.47, 0.29)
        val e = Pt(0.16, 0.47)
        val f = Pt(-0.43, 0.34)
        val joint = Pt(0.15, -0.13)
        val unit: Path = if (sphere) {
            ellipsePath(Rct(-0.49, -0.5, 0.98, 1.0))
        } else if (crushed) {
            val shift = (variant % 3) * 0.045
            rounded(listOf(Pt(-0.47, 0.16), Pt(-0.28, -0.39),
                Pt(0.18 + shift, -0.46), Pt(0.48, -0.02),
                Pt(0.23, 0.42), Pt(-0.24, 0.37)), radius = 0.055)
        } else {
            rounded(listOf(a, b, c, d, e, f))
        }
        val transform = Affine.translation(center.x, center.y).rotated(angle).scaledBy(side, side)
        val glint = Path()
        if (sphere) {
            glint.arc(Pt(0.01, 0.01), 0.40, 204 * PI / 180, 258 * PI / 180, clockwise = false)
        } else {
            glint.move(Pt(-0.38, 0.07))
            glint.quad(Pt(-0.38, -0.24), Pt(-0.41, -0.11))
            glint.line(Pt(-0.18, -0.41))
        }
        val core = rounded(listOf(Pt(-0.21, -0.08), Pt(-0.04, -0.20),
            Pt(0.11, -0.09), Pt(0.16, 0.09),
            Pt(-0.03, 0.23), Pt(-0.20, 0.11)), radius = 0.3)
        return Piece(
            center, angle, variant, unit.applying(transform),
            if (sphere) Path() else rounded(listOf(a, b, c, joint), radius = 0.08).applying(transform),
            if (sphere) Path() else rounded(listOf(joint, c, d, e), radius = 0.08).applying(transform),
            glint.applying(transform), core.applying(transform),
            side, sphere,
        )
    }

    /**
     * `opaque` stands in for `geometry.opaqueBody != nil`: Swift callers that lay out ice inside an opaque cup's
     * preparation interior first set `opaqueBody = nil`, and `MixGlass` is immutable, so they pass `opaque = false`.
     */
    fun layout(spec: DrinkSpec, geometry: MixGlass, surface: Ellipse, opaque: Boolean = geometry.opaqueBody != null): List<Piece> {
        if (spec.ice == Ice.none || spec.ice == Ice.hot || opaque) return emptyList()
        val rng = InkRandom(spec.seed xor 0x1CE)
        fun value(from: Double, to: Double): Double = rng.value(from.toFloat(), to.toFloat()).toDouble()
        val floor = geometry.liquidBottom - 3
        val width = surface.rx * 2
        val depth = max(1.0, floor - surface.center.y)
        val crushed = spec.ice == Ice.crushed
        val items = mutableListOf<Piece>()
        val edges = geometry.bowl.polylines(1.0).flatMap { it.first.zipWithNext() }
        fun span(y: Double): Pair<Double, Double>? {
            val xs = edges.mapNotNull { (a, b) ->
                if (!((a.y - y) * (b.y - y) <= 0 && a.y != b.y)) null
                else a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y)
            }
            val left = xs.minOrNull() ?: return null
            val right = xs.maxOrNull() ?: return null
            return left to right
        }
        fun fitted(center: Pt, side: Double, angle: Double, index: Int): Piece {
            var size = side
            var at = center
            // Fit complete silhouettes before painting; clipping is only a final safety boundary.
            repeat(24) {
                val item = piece(at, size, angle, sphere = spec.ice == Ice.sphere, crushed = crushed, variant = index)
                val bounds = item.bounds
                val spans = (0..6).mapNotNull { i -> span(bounds.minY + bounds.height * i / 6) }
                if (spans.size == 7) {
                    val left = spans.maxOf { it.first } + 0.8
                    val right = spans.minOf { it.second } - 0.8
                    if (bounds.width <= right - left) {
                        at = Pt(at.x + max(left - bounds.minX, min(0.0, right - bounds.maxX)), at.y)
                        return piece(at, size, angle, sphere = spec.ice == Ice.sphere, crushed = crushed, variant = index)
                    }
                }
                size *= 0.95
            }
            return piece(at, size, angle, sphere = spec.ice == Ice.sphere, crushed = crushed, variant = index)
        }
        if (spec.ice.isSinglePiece) {
            val side = min(width * 0.80, (floor - geometry.rim.center.y - 2) * 0.94)
            val center = Pt(
                surface.center.x + value(-0.6, 0.6),
                min(floor - side * 0.5, max(geometry.rim.center.y + side * 0.53, surface.center.y + side * 0.36)),
            )
            return listOf(fitted(center, side, if (spec.ice == Ice.sphere) 0.0 else -0.09, 0))
        }
        if (crushed) {
            val side = min(11.0, width * 0.23)
            val columns = max(2, (width / (side * 0.76)).toInt())
            val rows = max(2, min(16, ceil(depth / (side * 0.65)).toInt()))
            for (row in (0 until rows).reversed()) {
                val y = max(geometry.rim.center.y + side * 0.55,
                    surface.center.y + row.toDouble() / max(1, rows - 1) * max(0.0, depth - side * 0.6))
                val span = span(y) ?: continue
                for (column in 0 until columns) {
                    val t = (column + 0.5) / columns
                    val x = span.first + side * 0.2 + (span.second - span.first - side * 0.4) * t
                    items += fitted(Pt(x + value(-0.8, 0.8), y + value(-0.7, 0.7)),
                        side * value(0.80, 1.20), value(-0.7, 0.7), row * columns + column)
                }
            }
        } else {
            val tall = depth / width > 1.2
            val side = min(width * (if (tall) 0.67 else 0.59), depth * (if (tall) 0.70 else 0.95))
            val count = if (tall) max(4, min(6, ceil(depth / (side * 0.66)).toInt())) else (if (depth / width > 0.65) 3 else 2)
            val top = max(geometry.rim.center.y + side * 0.53, surface.center.y + side * 0.35)
            val bottom = max(top, floor - side * 0.51)
            for (i in (0 until count).reversed()) {
                val t = i.toDouble() / max(1, count - 1)
                val y = top + (bottom - top) * t
                val x = surface.center.x + (if (i % 2 == 0) -1 else 1) * width * (if (tall) 0.13 else 0.17)
                items += fitted(Pt(x, y), side * value(0.96, 1.04),
                    (if (i % 2 == 0) -0.14 else 0.18) + value(-0.06, 0.06), i)
            }
        }
        return items
    }

    fun mound(surface: Ellipse): Path {
        val x = surface.center.x
        val y = surface.center.y
        val rx = surface.rx * 0.92
        return rounded(listOf(Pt(x - rx, y), Pt(x - rx * 0.72, y - 5),
            Pt(x - rx * 0.46, y - 8), Pt(x - rx * 0.15, y - 11),
            Pt(x + rx * 0.10, y - 9), Pt(x + rx * 0.35, y - 12),
            Pt(x + rx * 0.65, y - 6), Pt(x + rx, y),
            Pt(x + rx * 0.5, y + 4), Pt(x - rx * 0.5, y + 4)), radius = 0.035)
    }

    /**
     * Shared optical material for finished drinks and moving tutorial particles.
     * Whole ice stays clear through the center; facets and a broken edge glint carry its volume.
     */
    fun fill(piece: Piece, context: Gfx, transform: Affine, theme: MixTheme, color: RGB, frosted: Boolean) {
        val shade = color.mix(RGB("#546365"), 0.40)
        context.fill(piece.shape.applying(transform), theme.shine.opacity(if (theme.isNight) 0.13 else 0.30))
        context.fill(piece.top.applying(transform), theme.shine.opacity(0.20))
        context.fill(piece.sideFace.applying(transform), shade.color.opacity(if (theme.isNight) 0.15 else 0.12))
        if (frosted) {
            context.fill(piece.core.applying(transform), theme.shine.opacity(if (theme.isNight) 0.10 else 0.16))
        }
    }

    private fun contourBounds(path: Path): Rct {
        val points = path.polylines(0.25).flatMap { it.first }
        if (points.isEmpty()) return path.boundingRect
        val minX = points.minOf { it.x }
        val maxX = points.maxOf { it.x }
        val minY = points.minOf { it.y }
        val maxY = points.maxOf { it.y }
        return Rct(minX, minY, maxX - minX, maxY - minY)
    }
}
