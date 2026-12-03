package com.ziweiliu.xiaojiudan.ui.art

import android.graphics.PathMeasure
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asAndroidPath
import kotlin.math.max
import kotlin.math.min

internal fun artPath(block: Path.() -> Unit) = Path().apply(block)
internal fun Path.m(x: Number, y: Number) = moveTo(x.toFloat(), y.toFloat())
internal fun Path.l(x: Number, y: Number) = lineTo(x.toFloat(), y.toFloat())
internal fun Path.q(cx: Number, cy: Number, x: Number, y: Number) = quadraticBezierTo(cx.toFloat(), cy.toFloat(), x.toFloat(), y.toFloat())
internal fun Path.c(ax: Number, ay: Number, bx: Number, by: Number, x: Number, y: Number) = cubicTo(ax.toFloat(), ay.toFloat(), bx.toFloat(), by.toFloat(), x.toFloat(), y.toFloat())
internal fun Path.closed() = Path().also { it.addPath(this); it.close() }
internal fun ellipse(x: Float, y: Float, rx: Float, ry: Float) = artPath { addOval(Rect(x - rx, y - ry, x + rx, y + ry)) }
internal fun artColor(hex: String, fallback: Color = Color(0xFFD49B54)): Color = runCatching { Color(android.graphics.Color.parseColor(hex)) }.getOrDefault(fallback)
internal fun Color.mix(other: Color, fraction: Float): Color {
    val t = fraction.coerceIn(0f, 1f)
    return Color(red + (other.red - red) * t, green + (other.green - green) * t, blue + (other.blue - blue) * t, alpha + (other.alpha - alpha) * t)
}

/** Same 100 × 140 design space and physical outlines as the iOS GlassGeometry. */
internal class GlassGeometry(
    val outline: Path,
    val bowl: Path,
    val rim: Offset,
    val radius: Float,
    val rimDepth: Float,
    val bottom: Float,
    val stem: List<Path> = emptyList(),
    val details: List<Path> = emptyList(),
    val bodyColor: Color? = null,
    val handle: Path? = null,
) {
    val opaque get() = bodyColor != null
    val rimPath = ellipse(rim.x, rim.y, radius, rimDepth)
    /** The shallow visible mouth is not the physical vessel used for preparation particles. */
    fun preparation(): GlassGeometry {
        if (!opaque) return this
        val bounds = outline.getBounds()
        val floor = bounds.bottom - 9
        val halfWidth = min(radius - 3, bounds.width * .35f)
        val interior = artPath {
            m(rim.x - radius + 2, rim.y); l(rim.x - halfWidth, floor - 3)
            q(rim.x, floor + 3, rim.x + halfWidth, floor - 3); l(rim.x + radius - 2, rim.y); close()
        }
        return GlassGeometry(outline, interior, rim, radius, rimDepth, floor, stem, details, bodyColor, handle)
    }
    // Sample once per remembered glass, not once per frame. Surface and ice use the actual bowl width.
    private val contour: List<Offset> = buildList {
        val measure = PathMeasure(bowl.asAndroidPath(), true)
        val position = FloatArray(2)
        val count = max(80, (measure.length / .6f).toInt())
        for (i in 0..count) {
            measure.getPosTan(measure.length * i / count, position, null)
            add(Offset(position[0], position[1]))
        }
    }

    fun widthAt(height: Float): Pair<Float, Float> {
        var left = Float.POSITIVE_INFINITY
        var right = Float.NEGATIVE_INFINITY
        for (index in 1 until contour.size) {
            val a = contour[index - 1]
            val b = contour[index]
            if ((a.y - height) * (b.y - height) <= 0 && a.y != b.y) {
                val x = a.x + (b.x - a.x) * (height - a.y) / (b.y - a.y)
                left = min(left, x); right = max(right, x)
            }
        }
        return if (left.isFinite() && right.isFinite()) left to right else (rim.x - radius) to (rim.x + radius)
    }
}

private fun stem(top: Float, foot: Float = 21f, x: Float = 50f): List<Path> = listOf(
    artPath { m(x - 1.6f, top); c(x - .8f, top + 14, x - 1.4f, 110, x - 1.2f, 125) },
    artPath { m(x + 1.6f, top); c(x + .8f, top + 14, x + 1.4f, 110, x + 1.2f, 125) },
    artPath { m(x - 1.2f, 125); q(x - 6, 128, x - foot, 129); q(x, 134.5, x + foot, 129); q(x + 6, 128, x + 1.2f, 125) },
)

internal fun glassGeometry(name: String): GlassGeometry {
    fun glass(y: Float, radius: Float, depth: Float, bottom: Float, shape: Path, foot: Float = 21f, x: Float = 50f, handle: Path? = null) =
        GlassGeometry(shape, shape.closed(), Offset(x, y), radius, depth, bottom, stem(bottom - .5f, foot, x), handle = handle)
    fun tumbler(y: Float, top: Float, base: Float, height: Float): GlassGeometry {
        val line = artPath { m(top, y); l(base, height - 2); q(50, height + 4, 100 - base, height - 2); l(100 - top, y) }
        val inner = artPath { m(top + .5f, y); l(base + .4f, height - 11.5f); q(50, height - 6.5f, 100 - base - .4f, height - 11.5f); l(100 - top - .5f, y); close() }
        val floor = artPath { m(base + .6f, height - 12); q(50, height - 7, 100 - base - .6f, height - 12) }
        return GlassGeometry(line, inner, Offset(50f, y), 50 - top, 3.8f, height - 9, details = listOf(floor))
    }
    fun opaque(y: Float, radius: Float, depth: Float, body: Path, tint: Long, x: Float = 50f, details: List<Path> = emptyList(), handle: Path? = null) =
        GlassGeometry(body, ellipse(x, y, radius - 1, depth - .6f), Offset(x, y), radius, depth, y + 1, details = details, bodyColor = Color(tint), handle = handle)
    return when (name) {
        "coupe" -> glass(34f, 37f, 4.6f, 66f, artPath { m(13, 34); c(15, 56, 34, 66, 50, 66); c(66, 66, 85, 56, 87, 34) })
        "martini" -> glass(26f, 39f, 4.4f, 75f, artPath { m(11, 26); l(50, 75); l(89, 26) })
        "nickAndNora" -> glass(28f, 25f, 3.6f, 72f, artPath { m(25, 28); c(22, 52, 33, 72, 50, 72); c(67, 72, 78, 52, 75, 28) }, 19f)
        "rocks" -> tumbler(60f, 19f, 22.5f, 131f)
        "collins" -> tumbler(12f, 31f, 33f, 134f)
        "highball" -> tumbler(22f, 27f, 31f, 132f)
        "shot" -> tumbler(80f, 35f, 38f, 131f)
        "wine" -> glass(18f, 20f, 3.2f, 76f, artPath { m(30, 18); c(18, 48, 26, 76, 50, 76); c(74, 76, 82, 48, 70, 18) })
        "flute" -> glass(10f, 12.5f, 2.4f, 84f, artPath { m(37.5, 10); c(35, 50, 40, 84, 50, 84); c(60, 84, 65, 50, 62.5, 10) }, 17f)
        "hurricane" -> glass(10f, 21f, 3.4f, 104f, artPath { m(29, 10); c(26, 26, 37, 38, 35, 52); c(31, 70, 26, 100, 48, 104); l(52, 104); c(74, 100, 69, 70, 65, 52); c(63, 38, 74, 26, 71, 10) }, 18f)
        "margarita" -> glass(30f, 41f, 4.6f, 70f, artPath { m(9, 30); c(12, 42, 24, 47, 36, 48); c(34, 60, 42, 70, 50, 70); c(58, 70, 66, 60, 64, 48); c(76, 47, 88, 42, 91, 30) })
        "snifter" -> glass(46f, 16f, 2.8f, 108f, artPath { m(34, 46); c(14, 70, 20, 108, 50, 108); c(80, 108, 86, 70, 66, 46) }, 20f)
        "irishCoffee" -> glass(18f, 21f, 3.4f, 96f, artPath { m(26, 18); c(25, 70, 30, 96, 47, 96); c(64, 96, 69, 70, 68, 18) }, 18f, 47f, artPath { m(68, 30); c(88, 30, 86, 70, 66, 70) })
        "copperMug" -> opaque(48f, 27f, 4.2f, artPath { m(19, 48); c(17, 80, 19, 112, 23, 128); q(46, 135, 69, 128); c(73, 112, 75, 80, 73, 48) }, 0xFFC4703D, 46f,
            details = (0..8).map { i -> artPath { val x = 26 + (i * 13 % 38); val y = 64 + i / 3 * 23; m(x, y); q(x + 2.5, y - 1.8, x + 5, y + .5) } },
            handle = artPath { m(73, 62); c(96, 60, 96, 110, 72, 108); m(73.5, 70); c(88, 70, 88, 100, 73, 100) })
        "julep" -> opaque(45f, 29f, 5f, artPath { m(21, 45); c(23, 76, 26, 106, 30, 119); q(50, 126, 70, 119); c(74, 106, 77, 76, 79, 45) }, 0xFFCCD0CB,
            details = listOf(artPath { m(30, 118); q(30, 122, 27, 125); q(50, 133, 73, 125); q(70, 122, 70, 118) }, artPath { m(21, 47); c(25, 54, 75, 54, 79, 47) }))
        "teacup" -> opaque(88f, 31f, 4.6f, artPath { m(19, 88); c(19.5, 106, 26, 124.5, 40, 127); l(60, 127); c(74, 124.5, 80.5, 106, 81, 88) }, 0xFFF4F1EA,
            details = listOf(artPath { m(40.5, 127); l(41.2, 130); q(50, 131.6, 58.8, 130); l(59.5, 127) }, artPath { m(21.5, 89); c(27, 94.3, 73, 94.3, 78.5, 89) }))
        "tiki" -> opaque(22f, 25f, 4f, artPath { m(25, 22); c(23, 60, 29, 96, 28, 128); q(50, 134, 72, 128); c(71, 96, 77, 60, 75, 22) }, 0xFF3E8E7E,
            details = listOf(artPath { m(26, 32); q(50, 38, 74, 32); m(26, 37); q(50, 43, 74, 37); m(31, 52); q(50, 44, 69, 52); m(29, 115); q(50, 121, 71, 115); m(29, 120); q(50, 126, 71, 120) },
                ellipse(40f, 61f, 5f, 3.5f), ellipse(60f, 61f, 5f, 3.5f), artPath { m(50, 60); q(42, 78, 45, 84); q(50, 88, 56, 84); m(36, 94); l(64, 94); l(64, 106); l(36, 106); close(); m(43, 94); l(43, 106); m(50, 94); l(50, 106); m(57, 94); l(57, 106) }))
        else -> tumbler(22f, 27f, 31f, 132f)
    }
}
