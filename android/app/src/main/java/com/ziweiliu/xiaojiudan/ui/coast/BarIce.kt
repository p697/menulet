package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.mix
import kotlin.math.*
import kotlin.random.Random

/**
 * Small chipped prisms. The footprint is constrained by the actual wall at rest and at the surface.
 * Ice below the meniscus gets a second refracted projection, with a little colour spilling into its facets.
 */
internal class IceCuts(private val p: GlassProfile, type: Ice) {
    private data class Chip(val row: Int, val wall: Float, val angle: Float, val scale: Float, val depth: Float)
    private val large = type == Ice.bigCube || type == Ice.sphere
    private val crushed = type == Ice.crushed
    private val chips = when {
        type == Ice.none -> emptyList()
        crushed -> {
            val random = Random(817)
            val across = if (p.glass in setOf(BarGlass.highball, BarGlass.collins)) 4 else 5
            val rows = when (p.glass) {
                BarGlass.highball, BarGlass.collins -> 9
                BarGlass.coupe -> 3
                else -> 6
            }
            List(across * rows) { i ->
                val x = (i % across).toFloat() / (across - 1f) * 1.91f - .955f
                Chip(i / across, (x + (random.nextFloat() - .5f) * .23f).coerceIn(-1f, 1f),
                    random.nextFloat() * 150f, .91f + .39f * random.nextFloat(), random.nextFloat())
            }
        }
        large -> listOf(Chip(0, -.72f, -13.6f, .95f, .62f))
        p.glass == BarGlass.rocks -> listOf(
            Chip(0, -.95f, 9f, .87f, .84f), Chip(0, .94f, -12f, .98f, .74f),
            Chip(1, -.21f, 24f, 1.08f, .55f), Chip(1, .97f, -9f, .81f, .23f),
        )
        p.glass == BarGlass.wine -> listOf(
            Chip(0, -.08f, 10f, .96f, .54f), Chip(1, -.95f, -15f, .93f, .69f),
            Chip(1, .93f, 28f, .89f, .47f), Chip(2, -.18f, -8f, 1.04f, .68f),
        )
        else -> listOf(
            Chip(0, .88f, -14f, .92f, .6f), Chip(0, -.92f, 21f, 1.08f, .9f),
            Chip(1, -.53f, -28f, .94f, .34f), Chip(1, .96f, 12f, 1.09f, .80f),
            Chip(2, -.99f, -9f, 1.05f, .69f), Chip(2, .72f, 32f, .87f, .45f),
            Chip(3, -.96f, 21f, .95f, .31f), Chip(3, .77f, -16f, 1.02f, .89f),
        )
    }
    private val edge = when {
        crushed -> if (p.glass == BarGlass.highball || p.glass == BarGlass.collins) 38f else 43f
        large -> 149f
        p.glass == BarGlass.rocks -> 89f
        p.glass == BarGlass.wine -> 64f
        else -> 67f
    }
    private val spacing = when {
        crushed -> edge * .745f
        large -> 0f
        p.glass == BarGlass.wine -> 45f
        else -> edge * .78f
    }
    private val maxRow = chips.maxOfOrNull { it.row } ?: 0

    private fun lift(level: Float): Float =
        max(0f, p.floor - (maxRow * spacing + edge * (if (large) .73f else .69f)) - level)

    /** A stream breaks against the highest exposed face before it reaches the liquid below. */
    fun impact(level: Float): Float = if (chips.isEmpty()) level
        else min(level, p.floor - maxRow * spacing - edge * (if (large) .88f else .76f) - lift(level))

    fun draw(scope: DrawScope, f: BarFrame, level: Float, tint: Color, frost: ImageBitmap?) = with(scope) {
        if (chips.isEmpty()) return@with
        val t = if (f.motion == Motion.AddIce) f.phase else 1f
        val mixAngle = if (f.motion == Motion.Stir) f.laps * 6.283f else 0f
        val mix = if (f.motion == Motion.Stir) sin(f.phase * PI.toFloat()) else 0f
        val buoyancy = lift(level)
        for ((index, chip) in chips.withIndex()) {
            val travel = ((t - index * .48f / chips.size) / .46f).coerceIn(0f, 1f)
            if (travel == 0f) continue
            val size = edge * chip.scale
            val wetDrag = if (level < p.floor - 20) .32f else .46f
            val settle = (1f - travel) * .7f * size * abs(sin(travel * 18f))
            val stagger = if (p.glass == BarGlass.highball && chip.row > 0)
                chip.wall * (if (crushed) 5f else 12f) else 0f
            val atRest = p.floor - size * (if (large) .54f else .61f) - chip.row * spacing - buoyancy + stagger +
                (chip.depth - .5f) * edge * wetDrag
            val drift = mix * sin(mixAngle + index * 1.4f) * edge * .12f
            val baseY = (atRest + drift).coerceAtLeast(p.rim + size * .42f)
            val shift = if (travel < .72f) 1 - (travel / .72f).pow(2) else 0f
            val y = baseY - (baseY + 96f) * shift - settle
            val horizontal = max(0f, p.width(max(p.rim, y)) - size * .49f - 1f)
            val x = 240 + horizontal * ((chip.wall * (1 - mix * .7f)) +
                .73f * mix * cos(mixAngle + index * 3.33f)).coerceIn(-1f, 1f)
            val rotation = chip.angle + 83 * shift + 11 * mix * sin(mixAngle + index)
            val opacity = smooth(travel * 4f)
            val wet = ((y + size * .5f - level) / size).coerceIn(0f, 1f)
            val factor = size / 100f
            fun DrawScope.paint(refracted: Boolean) {
                val hue = if (refracted) tint.mix(crystal, .17f) else crystal
                withTransform({
                    translate(x + if (refracted) 2.2f else 0f, y + if (refracted) 1.3f else 0f)
                    rotate(rotation, Offset.Zero)
                    scale(factor * if (refracted) 1.03f else 1f, factor, Offset.Zero)
                }) {
                    val transmission = if (refracted) .39f else if (large) .6f else .85f
                    val cut = index % cuts.size
                    val chipImage = if (large) null else plates?.get(cut)
                    if (chipImage == null) cuts[cut].paint(this, hue, opacity * transmission, frost)
                    else drawImage(chipImage, dstOffset = IntOffset(-56, -56), dstSize = IntSize(112, 112),
                        alpha = opacity * transmission, filterQuality = FilterQuality.Medium)
                }
            }
            fun DrawScope.drawChip() {
                if (wet == 0f || wet == 1f) return paint(wet == 1f)
                // A meniscus bends around the visible bevel. A straight screen-space cut looked like split ice.
                val waterline = level + (.5f - chip.depth) * p.depth * .82f
                val wetPart = Path().apply {
                    moveTo(x - size, waterline + size * .12f)
                    quadraticTo(x - size * .17f, waterline + size * .07f, x + size * .26f, waterline + size * .03f)
                    lineTo(x + size * .5f, waterline - size * .12f)
                    lineTo(x + size, waterline - size * .08f)
                    lineTo(x + size, 480f)
                    lineTo(x - size, 480f)
                    close()
                }
                clipPath(wetPart, ClipOp.Difference) { paint(false) }
                clipPath(wetPart) { paint(true) }
            }
            if (y < p.rim + size * .5f && travel < .8f) drawChip() else clipPath(p.body) { drawChip() }
        }
    }

    /** Shared immutable projection paths. No seeded random work on the frame callback. */
    private class Facets(seed: Int) {
        val silhouette: Path
        val shard = seed % 2 == 0
        val faces: List<Path>
        val cracks: List<Path>
        val fractures: List<Path>
        val specks: List<Offset>
        init {
            val random = Random(seed)
            fun point(x: Float, y: Float) = Offset(x + random.nextFloat() * 6f - 3, y + random.nextFloat() * 7f - 3)
            val a = point(-47f, -27f); val b = point(24f, -32f); val c = point(48f, -47f)
            val d = point(-26f, -48f); val e = point(-41f, 48f); val g = point(27f, 43f); val h = point(46f, 28f)
            fun face(a: Offset, b: Offset, c: Offset, d: Offset) = Path().apply {
                val corners = listOf(a, b, c, d)
                corners.forEachIndexed { i, corner ->
                    val prev = corners[(i + corners.size - 1) % corners.size]
                    val next = corners[(i + 1) % corners.size]
                    val enter = corner + (prev - corner) * (.05f + random.nextFloat() * .06f)
                    val leave = corner + (next - corner) * (.04f + random.nextFloat() * .08f)
                    if (i == 0) moveTo(enter.x, enter.y) else lineTo(enter.x, enter.y)
                    quadraticTo(corner.x, corner.y, leave.x, leave.y)
                }
                close()
            }
            faces = listOf(face(a,b,g,e), face(a,d,c,b), face(b,c,h,g))
            silhouette = Path().apply {
                val corners = listOf(a,d,c,h,g,e)
                for (i in corners.indices) {
                    val start = corners[i]
                    val end = corners[(i + 1) % corners.size]
                    val inner = start * .944f + corners[(i + corners.size - 1) % corners.size] * .056f
                    val outer = start * .915f + end * .085f
                    if (i == 0) moveTo(inner.x, inner.y) else lineTo(inner.x, inner.y)
                    quadraticTo(start.x, start.y, outer.x, outer.y)
                    for (j in 1..6) {
                        val u = j / 7f
                        val v = start * (1f - u) + end * u
                        lineTo(v.x + random.nextFloat() * 2.2f - 1, v.y + random.nextFloat() * 2.2f - 1)
                    }
                }
                close()
            }
            cracks = List(6) { i ->
                val start = if (i < 2) a else if (i < 4) b else g
                Path().apply {
                    moveTo(start.x, start.y)
                    for (n in 1..4) lineTo(start.x * (1f - n * .16f) + random.nextFloat() * 11f - 5,
                        start.y * (1f - n * .14f) + random.nextFloat() * 14f - 7)
                }
            }
            fractures = List(7) {
                val x = random.nextFloat() * 43f - 31
                val y = random.nextFloat() * 50f - 21
                val start = point(x, y)
                face(start, point(x + 5f, y - 6f), point(x + 12, y + 3f), point(x + 16f, y + 21f))
            }
            specks = List(38) { point(-7 + random.nextFloat() * 48f - 24, -2 + random.nextFloat() * 56f - 28) }
        }

        fun paint(draw: DrawScope, hue: Color, alpha: Float, frost: ImageBitmap?) = with(draw) {
            val cold = hue.mix(Color(0xFFD8F4F6), .43f)
            val line = hue.mix(crystal, .60f)
            if (frost != null) {
                // Inclusions and caustics from the illustrated ice. Each face keeps its own lighting.
                clipPath(silhouette) {
                    drawImage(frost, srcOffset = if (shard) IntOffset(58, 188) else IntOffset(209, 200),
                        srcSize = if (shard) IntSize(143, 120) else IntSize(149, 127),
                        dstOffset = IntOffset(-54, -55), dstSize = IntSize(108, 110),
                        alpha = alpha * .82f, filterQuality = FilterQuality.Medium)
                }
                drawPath(silhouette, line.copy(alpha = .58f * alpha), style = Stroke(1.23f))
            }
            for (i in faces.indices) {
                val opacity = when (i) { 0 -> .23f; 1 -> .67f; else -> .40f }
                drawPath(faces[i], Brush.linearGradient(
                    listOf(whiteInk.copy(alpha = opacity * alpha), cold.copy(alpha = opacity * .7f * alpha),
                        whiteInk.copy(alpha = opacity * alpha)), Offset(-43f, -28f), Offset(40f, 23f)))
                drawPath(faces[i], line.copy(alpha = .24f * alpha), style = Stroke(1.23f))
                drawPath(faces[i], whiteInk.copy(alpha = .66f * alpha), style = Stroke(.94f))
                translate(1.8f, 2.2f) {
                    drawPath(faces[i], cold.copy(alpha = .33f * alpha), style = Stroke(1.5f))
                }
            }
            cracks.forEachIndexed { i, path ->
                drawPath(path, if (i % 2 == 0) whiteInk.copy(alpha = .50f * alpha) else line.copy(alpha = .31f * alpha),
                    style = Stroke(if (i == 0) 1.7f else .78f))
            }
            fractures.forEachIndexed { i, path ->
                drawPath(path, if (i % 2 == 0) whiteInk.copy(alpha = .43f * alpha) else line.copy(alpha = .105f * alpha))
            }
            specks.forEachIndexed { i, spot ->
                drawCircle(if (i % 3 == 0) line.copy(alpha = .16f * alpha) else whiteInk.copy(alpha = .33f * alpha),
                    .6f + i % 4 * .45f, spot)
            }
        }
    }
    companion object {
        private val cuts by lazy { List(7) { Facets(it * 7543 + 17) } }
        @Volatile private var plates: List<ImageBitmap>? = null
        /** At most 768 KiB, shared across cups. Only the large cube needs per-face optical tinting.
         * Computing the tiny crystals on the image worker avoids 2,400 path calls per crushed-ice frame. */
        @Synchronized fun prepare(frost: ImageBitmap) {
            if (plates != null) return
            val raster = CanvasDrawScope()
            plates = cuts.map { cut ->
                val bitmap = ImageBitmap(164, 164)
                raster.draw(Density(1f), LayoutDirection.Ltr, Canvas(bitmap), Size(164f, 164f)) {
                    scale(164f / 112, pivot = Offset.Zero) { translate(56f, 56f) { cut.paint(this, crystal, 1f, frost) } }
                }
                bitmap
            }
        }
    }
}
