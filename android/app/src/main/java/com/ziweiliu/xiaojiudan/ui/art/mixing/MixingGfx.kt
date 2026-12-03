package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import com.ziweiliu.xiaojiudan.ui.ink.InkColors
import com.ziweiliu.xiaojiudan.ui.ink.InkGeometry
import com.ziweiliu.xiaojiudan.ui.ink.InkRandom
import com.ziweiliu.xiaojiudan.ui.ink.PaperGrain
import com.ziweiliu.xiaojiudan.ui.ink.Pen
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

// The iOS mixing film is written against CoreGraphics and SwiftUI's GraphicsContext. These few value types keep the
// Kotlin port line-for-line comparable: Double geometry, CG transform order and copy-on-write drawing contexts.

internal data class Pt(val x: Double, val y: Double) {
    operator fun plus(o: Pt) = Pt(x + o.x, y + o.y)
    operator fun minus(o: Pt) = Pt(x - o.x, y - o.y)
    fun applying(t: Affine) = t.apply(this)
    val offset get() = Offset(x.toFloat(), y.toFloat())
    companion object { val zero = Pt(0.0, 0.0) }
}

internal fun Pt(x: Number, y: Number) = Pt(x.toDouble(), y.toDouble())

internal data class Rct(val x: Double, val y: Double, val width: Double, val height: Double) {
    val minX get() = x
    val minY get() = y
    val maxX get() = x + width
    val maxY get() = y + height
    val midX get() = x + width / 2
    val midY get() = y + height / 2
    fun intersects(o: Rct) = minX < o.maxX && o.minX < maxX && minY < o.maxY && o.minY < maxY
    fun insetBy(dx: Double, dy: Double) = Rct(x + dx, y + dy, width - 2 * dx, height - 2 * dy)
    val rect get() = Rect(x.toFloat(), y.toFloat(), maxX.toFloat(), maxY.toFloat())
}

internal fun Rct(x: Number, y: Number, width: Number, height: Number) = Rct(x.toDouble(), y.toDouble(), width.toDouble(), height.toDouble())

/** A CGAffineTransform: x' = a x + c y + tx, y' = b x + d y + ty. `then` applies this first. */
internal data class Affine(val a: Double, val b: Double, val c: Double, val d: Double, val tx: Double, val ty: Double) {
    fun apply(p: Pt) = Pt(a * p.x + c * p.y + tx, b * p.x + d * p.y + ty)
    fun concatenating(t: Affine) = Affine(
        a * t.a + b * t.c, a * t.b + b * t.d, c * t.a + d * t.c, c * t.b + d * t.d,
        tx * t.a + ty * t.c + t.tx, tx * t.b + ty * t.d + t.ty,
    )
    fun translatedBy(x: Double, y: Double) = translation(x, y).concatenating(this)
    fun rotated(radians: Double) = rotation(radians).concatenating(this)
    fun scaledBy(x: Double, y: Double) = scale(x, y).concatenating(this)
    fun inverted(): Affine {
        val det = a * d - b * c
        if (abs(det) < 1e-12) return this
        return Affine(d / det, -b / det, -c / det, a / det, (c * ty - d * tx) / det, (b * tx - a * ty) / det)
    }
    val matrix: Matrix by lazy(LazyThreadSafetyMode.NONE) {
        Matrix().apply {
            values[Matrix.ScaleX] = a.toFloat(); values[Matrix.SkewY] = b.toFloat()
            values[Matrix.SkewX] = c.toFloat(); values[Matrix.ScaleY] = d.toFloat()
            values[Matrix.TranslateX] = tx.toFloat(); values[Matrix.TranslateY] = ty.toFloat()
        }
    }
    companion object {
        val identity = Affine(1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
        fun translation(x: Double, y: Double) = Affine(1.0, 0.0, 0.0, 1.0, x, y)
        fun rotation(radians: Double) = Affine(cos(radians), sin(radians), -sin(radians), cos(radians), 0.0, 0.0)
        fun scale(x: Double, y: Double) = Affine(x, 0.0, 0.0, y, 0.0, 0.0)
    }
}

/** sRGB in 0…1, as iOS `RGB`; the film mixes pigments in this space. */
internal data class RGB(val r: Double, val g: Double, val b: Double) {
    fun mix(o: RGB, t: Double) = RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t)
    val color get() = Color(r.coerceIn(0.0, 1.0).toFloat(), g.coerceIn(0.0, 1.0).toFloat(), b.coerceIn(0.0, 1.0).toFloat())
    val hex: String get() = "#%02X%02X%02X".format((r.coerceIn(0.0, 1.0) * 255).toInt(), (g.coerceIn(0.0, 1.0) * 255).toInt(), (b.coerceIn(0.0, 1.0) * 255).toInt())
    companion object {
        operator fun invoke(hex: String): RGB {
            val value = hex.removePrefix("#").toLongOrNull(16) ?: 0x888888
            return RGB(((value shr 16) and 0xFF) / 255.0, ((value shr 8) and 0xFF) / 255.0, (value and 0xFF) / 255.0)
        }
    }
}

internal fun Color.opacity(value: Double) = copy(alpha = (alpha * value).toFloat().coerceIn(0f, 1f))

/** iOS `InkTheme` fields the film reads. */
internal class MixTheme(colors: InkColors, val watercolor: Boolean) {
    val paper = colors.paper
    val paperShade = colors.paperShade
    val ink = colors.ink
    val inkSoft = colors.inkSoft
    val inkFaint = colors.inkFaint
    val accent = colors.accent
    val shine = colors.shine
    val isNight = colors.night
    val illustrationPaper = if (isNight) RGB("#3B3631") else RGB("#F6F1E7")
    /** The outline pen shared by most props: a fine line, or a watercolour hairline. */
    val line get() = if (watercolor) Pens.hairline else Pens.fine
}

internal object Pens {
    val fine = Pen(width = 1.0f, wobble = .35f, taper = 4f, overshoot = .8f, pressure = .15f)
    val regular = Pen()
    val bold = Pen(width = 2.4f, wobble = .7f, taper = 9f, overshoot = 2f, pressure = .25f)
    val nib = Pen(width = .8f, wobble = .45f, wavelength = 34f, taper = 11f, overshoot = 2.6f, pressure = .5f)
    val hairline = Pen(width = .5f, wobble = .35f, wavelength = 26f, taper = 7f, overshoot = 1.8f, pressure = .35f)
}

// Path construction in the iOS vocabulary.
internal inline fun path(block: Path.() -> Unit) = Path().apply(block)
internal fun Path.move(x: Number, y: Number) = moveTo(x.toFloat(), y.toFloat())
internal fun Path.move(p: Pt) = moveTo(p.x.toFloat(), p.y.toFloat())
internal fun Path.line(x: Number, y: Number) = lineTo(x.toFloat(), y.toFloat())
internal fun Path.line(p: Pt) = lineTo(p.x.toFloat(), p.y.toFloat())
internal fun Path.quad(to: Pt, control: Pt) = quadraticBezierTo(control.x.toFloat(), control.y.toFloat(), to.x.toFloat(), to.y.toFloat())
internal fun Path.curve(to: Pt, c1: Pt, c2: Pt) = cubicTo(c1.x.toFloat(), c1.y.toFloat(), c2.x.toFloat(), c2.y.toFloat(), to.x.toFloat(), to.y.toFloat())
internal fun Path.lines(points: List<Pt>) { points.firstOrNull()?.let { move(it) }; points.drop(1).forEach { line(it) } }
internal fun Path.ellipse(r: Rct) = addOval(r.rect)
internal fun Path.rect(r: Rct) = addRect(r.rect)
internal fun Path.roundedRect(r: Rct, radius: Double) = addRoundRect(RoundRect(r.rect, CornerRadius(radius.toFloat())))
/** SwiftUI's `addArc`: angles in radians; `clockwise = false` sweeps towards larger angles (visually clockwise, y down). */
internal fun Path.arc(center: Pt, radius: Double, start: Double, end: Double, clockwise: Boolean = false) {
    val full = 2 * PI
    var sweep = end - start
    if (!clockwise) { while (sweep < 0) sweep += full } else { while (sweep > 0) sweep -= full }
    val oval = Rect((center.x - radius).toFloat(), (center.y - radius).toFloat(), (center.x + radius).toFloat(), (center.y + radius).toFloat())
    arcTo(oval, Math.toDegrees(start).toFloat(), Math.toDegrees(sweep).toFloat(), isEmpty)
}

internal fun ellipsePath(r: Rct) = path { ellipse(r) }
internal fun rectPath(r: Rct) = path { rect(r) }
internal fun roundedPath(r: Rct, radius: Double) = path { roundedRect(r, radius) }
internal fun Path.applying(t: Affine): Path = Path().also { it.addPath(this); it.transform(t.matrix) }
internal fun Path.offsetBy(dx: Double, dy: Double): Path = Path().also { it.addPath(this, Offset(dx.toFloat(), dy.toFloat())) }
internal val Path.boundingRect: Rct get() = getBounds().let { Rct(it.left.toDouble(), it.top.toDouble(), it.width.toDouble(), it.height.toDouble()) }

/** Points along each contour, as iOS `InkGeometry.polylines(of:spacing:)`. */
internal fun Path.polylines(spacing: Double = 1.5): List<Pair<List<Pt>, Boolean>> {
    val result = mutableListOf<Pair<List<Pt>, Boolean>>()
    val android = android.graphics.PathMeasure(asAndroidPathCompat(), false)
    val position = FloatArray(2)
    do {
        val length = android.length
        if (length <= 0f) continue
        val count = max(1, (length / spacing).toInt())
        val points = ArrayList<Pt>(count + 1)
        for (i in 0..count) {
            android.getPosTan(length * i / count, position, null)
            points += Pt(position[0].toDouble(), position[1].toDouble())
        }
        if (points.size > 1) result += points to android.isClosed
    } while (android.nextContour())
    return result
}

private fun Path.asAndroidPathCompat(): android.graphics.Path = (this as androidx.compose.ui.graphics.AndroidPath).internalPath

/**
 * SwiftUI `GraphicsContext` semantics on a Compose DrawScope: copies carry their own transform, opacity and clips, and
 * each drawing call applies them. Transforms compose exactly as CoreGraphics' CTM does.
 */
internal class Gfx private constructor(
    val scope: DrawScope,
    var ctm: Affine,
    var opacity: Double,
    private var clips: List<Pair<Path, Boolean>>,
    var blendMode: BlendMode,
    val inkCache: InkCache,
) {
    constructor(scope: DrawScope, inkCache: InkCache) : this(scope, Affine.identity, 1.0, emptyList(), BlendMode.SrcOver, inkCache)

    fun copy() = Gfx(scope, ctm, opacity, clips, blendMode, inkCache)
    fun translateBy(x: Double, y: Double) { ctm = Affine.translation(x, y).concatenating(ctm) }
    fun scaleBy(x: Double, y: Double) { ctm = Affine.scale(x, y).concatenating(ctm) }
    fun rotate(degrees: Double) { ctm = Affine.rotation(degrees * PI / 180).concatenating(ctm) }
    fun concatenate(t: Affine) { ctm = t.concatenating(ctm) }
    fun clip(to: Path, inverse: Boolean = false) { clips = clips + (to.applying(ctm) to inverse) }

    /** Runs `block` in this context's clip and transform, in the design space of the caller. */
    inline fun draw(crossinline block: DrawScope.() -> Unit) {
        val canvas = scope.drawContext.canvas
        canvas.save()
        applyClips()
        canvas.concat(ctm.matrix)
        scope.block()
        canvas.restore()
    }

    @PublishedApi internal fun applyClips() {
        val canvas = scope.drawContext.canvas
        for ((path, inverse) in clips) canvas.clipPath(path, if (inverse) ClipOp.Difference else ClipOp.Intersect)
    }

    fun fill(path: Path, color: Color) {
        if (opacity <= 0.0005 || color.alpha <= 0f) return
        val tint = color.opacity(opacity)
        draw { drawPath(path, tint, blendMode = blendMode) }
    }

    fun stroke(path: Path, color: Color, lineWidth: Double = 1.0, cap: StrokeCap = StrokeCap.Butt, join: StrokeJoin = StrokeJoin.Miter) {
        if (opacity <= 0.0005 || color.alpha <= 0f) return
        val tint = color.opacity(opacity)
        draw { drawPath(path, tint, style = Stroke(lineWidth.toFloat(), cap = cap, join = join), blendMode = blendMode) }
    }

    /** Every subpath as its own hand-drawn stroke (iOS `GraphicsContext.ink`). */
    fun ink(path: Path, pen: Pen, color: Color, seed: Long) {
        if (opacity <= 0.0005 || color.alpha <= 0f) return
        fill(inkCache.outline(path, pen, seed), color)
    }

    /** Risograph grain over what was just drawn inside `clip` (iOS `GraphicsContext.grain`). */
    fun grain(clip: Path, bounds: Rct, strength: Double, night: Boolean) {
        val layer = copy()
        layer.clip(clip)
        layer.opacity *= strength
        val brush = if (night) inkCache.darkGrain else inkCache.lightGrain
        val alpha = layer.opacity.toFloat()
        if (alpha <= 0.0005f) return
        layer.draw { drawRect(brush, bounds.rect.topLeft, bounds.rect.size, alpha = alpha, blendMode = if (night) BlendMode.Screen else BlendMode.Multiply) }
    }

    /** A painter written for Compose, inside this context; opacity becomes one compositing layer. */
    fun paint(bounds: Rct, block: DrawScope.() -> Unit) {
        if (opacity <= 0.0005) return
        val alpha = opacity.toFloat()
        draw {
            if (alpha >= .999f) block()
            else {
                val canvas = drawContext.canvas
                canvas.saveLayer(bounds.rect, Paint().apply { this.alpha = alpha })
                block()
                canvas.restore()
            }
        }
    }
}

/** Hand-drawn outlines depend only on the ideal path, pen and seed; props redraw them every frame. */
internal class InkCache(density: Float) {
    private val outlines = object : LinkedHashMap<Key, Path>(256, .75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Key, Path>?) = size > 700
    }
    val lightGrain: ShaderBrush = PaperGrain.brush(night = false, density = 1f)
    val darkGrain: ShaderBrush = PaperGrain.brush(night = true, density = 1f)

    private data class Key(val bounds: Rect, val length: Float, val pen: Pen, val seed: Long)

    fun outline(path: Path, pen: Pen, seed: Long): Path {
        val key = Key(path.getBounds(), PathMeasure().apply { setPath(path, false) }.length, pen, seed)
        return outlines.getOrPut(key) {
            val random = InkRandom(seed)
            Path().apply {
                for ((points, closed) in path.polylines()) {
                    InkGeometry.stroke(points.map { it.offset }, closed, pen, random.next())?.let { addPath(it) }
                }
            }
        }
    }
}

internal fun distance(a: Pt, b: Pt) = hypot(b.x - a.x, b.y - a.y)
internal fun clamp(value: Double, low: Double, high: Double) = min(max(value, low), high)
