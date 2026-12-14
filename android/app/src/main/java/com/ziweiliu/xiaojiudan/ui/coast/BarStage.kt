package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.produceState
import androidx.compose.runtime.getValue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.unit.toSize
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.IntOffset
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.art.mix
import kotlin.math.*

internal enum class Motion { Still, Pour, AddIce, Drop, Place, Stir, Shake, Muddle, Reveal }

/** Read only during drawing. The rest of the composable tree has no dependency on the frame clock. */
internal data class BarFrame(
    val motion: Motion = Motion.Still, val time: Float = 0f, val phase: Float = 1f,
    val blend: Float = 1f, val aim: Float = 0f, val exit: Float = 0f,
    val laps: Float = 0f, val effect: String? = null, val flow: Float = 0f,
    val middle: Float = 0f, val wake: Float = 0f, val tea: Boolean = false,
    val hand: TinPose? = null, val dashes: Int = 0, val crush: Float = 0f,
)

internal fun smooth(value: Float): Float = value.coerceIn(0f, 1f).let { it * it * (3 - 2 * it) }
internal fun Float.mixTo(target: Float, fraction: Float) = this + (target - this) * fraction
internal fun rgb(value: Int) = Color(value or (0xff shl 24))
internal val sepia = Color(0xFF50483A)
internal val whiteInk = Color(0xFFFFFDF1)
internal val crystal = Color(0xFF375659)
private val paper = Color(0xFFFFF9EA)

/**
 * Rim, inner wall and usable floor are in the 480-pixel projections exported from Atelier.
 * For each glass, eleven cross-sections describe its changing radius from rim to floor.
 */
internal class GlassProfile(val glass: BarGlass) {
    private class Profile(val rim: Float, val floor: Float, val depth: Float, val high: Float, vararg val wall: Int)
    private val spec = when (glass) {
        BarGlass.rocks -> Profile(168f, 381f, 39f, 183f, 119,119,118,118,117,116,116,116,115,114,114)
        BarGlass.highball -> Profile(102f, 390f, 20f, 121f, 75,75,74,74,73,73,72,72,72,71,71)
        BarGlass.collins -> Profile(84f, 390f, 17f, 100f, 66,65,64,64,64,63,64,64,63,62,62)
        BarGlass.shot -> Profile(208f, 373f, 27f, 222f, 71,70,71,69,69,69,70,70,68,69,69)
        BarGlass.wine -> Profile(80f, 291f, 18f, 110f, 79,92,100,104,105,104,101,92,80,61,16)
        BarGlass.coupe -> Profile(175f, 283f, 42f, 190f, 117,116,115,112,109,104,97,88,75,61,22)
        BarGlass.martini -> Profile(157f, 260f, 43f, 174f, 123,120,112,100,89,75,63,50,38,26,9)
        BarGlass.nickAndNora -> Profile(114f, 268f, 26f, 130f, 85,88,90,92,90,87,81,73,63,49,15)
        BarGlass.flute -> Profile(52f, 274f, 8f, 77f, 42,42,43,46,45,46,44,42,38,28,9)
        BarGlass.margarita -> Profile(132f, 285f, 38f, 148f, 138,137,130,115,82,56,50,48,43,32,14)
    }
    val rim = spec.rim
    val floor = spec.floor
    val radius = spec.wall[0].toFloat()
    val depth = spec.depth
    private val high = spec.high
    fun width(y: Float): Float {
        val section = ((y - rim) / (floor - rim)).coerceIn(0f, 1f) * 10f
        val index = section.toInt().coerceIn(0, 9)
        return spec.wall[index].toFloat().mixTo(spec.wall[index + 1].toFloat(), section - index)
    }
    private val stemmed = spec.wall.last() < 32
    private val volumes = FloatArray(65).also { table ->
        for (i in 1..64) {
            val r = width(floor.mixTo(high, (i - .5f) / 64f))
            table[i] = table[i - 1] + r * r
        }
    }
    val body = Path().apply {
        moveTo(240f - radius, rim)
        quadraticTo(240f, rim - depth * 1.92f, 240f + radius, rim)
        for (i in 1..48) {
            val y = rim.mixTo(floor, i / 48f)
            lineTo(240f + width(y), y)
        }
        if (!stemmed) quadraticTo(240f, floor + depth * 1.6f, 240f - width(floor), floor)
        for (i in 48 downTo 0) {
            val y = rim.mixTo(floor, i / 48f)
            lineTo(240f - width(y), y)
        }
        close()
    }
    fun level(fill: Float): Float {
        val ratio = (fill / .91f).coerceIn(0f, 1f)
        // Invert the integral of the bowl cross-section. The same dose rises further in a V-shaped stem.
        val volume = ratio * volumes.last()
        var lo = 0
        var hi = 64
        repeat(6) {
            val mid = (lo + hi) / 2
            if (volumes[mid] <= volume) lo = mid else hi = mid
        }
        val fraction = (volume - volumes[lo]) / (volumes[hi] - volumes[lo])
        return floor.mixTo(high, (lo + fraction) / 64f)
    }
    fun surfaceDepth(y: Float) = (depth * (width(y) / radius) *
        (1f + .27f * (y - rim) / (floor - rim))).coerceAtMost(if (stemmed) floor - y else depth * 1.24f)
}

/** Textures, paths and random grain stay outside the animation loop. */
@Composable internal fun BarStage(
    catalog: Catalog, from: BarCup, cup: BarCup, actionKey: String?, tin: Boolean, modifier: Modifier,
    rim: RimInteraction, level: @Composable (GlassProfile, Float, Float) -> Unit, frame: () -> BarFrame,
) {
    val p = remember(cup.glass) { GlassProfile(cup.glass) }
    val shaker = if (tin) rememberShaker() else null
    val glass = coastBitmap("CoastBar/${cup.glass}.webp")
    val wash = coastBitmap("CoastBar/${cup.glass}-wash.webp")
    val frost = coastBitmap("Coast/i19.webp".takeIf { cup.iced || tin })
    val coffee = coastBitmap("Coast/i18.webp".takeIf { cup.shaken && cup.coffee })
    val staged = if (tin) cup else rim.preview(cup) ?: cup
    val decor = staged.garnish.associateWith { item -> coastBitmap(CoastArt.garnishPath(item)) }
    val leaves = coastBitmap("Coast/tool-mintLeaves.webp".takeIf { cup.mint })
    val muddler = coastBitmap("Coast/tool-muddler.webp".takeIf { cup.canMuddle })
    val sugar = coastBitmap(cup.sugar?.let { "Coast/tool-${it.key}.webp" })
    val source = actionKey?.let { catalog[it] }?.takeIf(BarCup::accepts)
    val id = source?.let { catalog.lineage(it.id).firstNotNullOfOrNull(CoastArt::bottle) ?: 14 }
    val bottle = coastBitmap(id?.let { "CoastBar/bottle$it.webp" })
    val before = remember(from, catalog) { BarPigment.of(from, catalog) }
    val after = remember(cup, catalog) { BarPigment.of(cup, catalog) }
    val crown = coastBitmap("CoastBar/foam.webp".takeIf { cup.shaken && cup.has("egg_white") && cup.has("cream") })
    val bloom by produceState<Bloom?>(null) { value = withContext(Dispatchers.Default) { Bloom.shared } }
    val spirit = remember(source) { artColor(source?.color ?: "#D6EAF2") }
    val cuts = remember(cup.glass, cup.ice) { IceCuts(p, cup.ice) }
    val materials = remember(glass, wash, frost, coffee, decor, leaves, muddler, crown, sugar) {
        if (glass != null && wash != null) StageMaterials(glass, wash, frost, coffee, decor, leaves, muddler, crown?.let(::FizzHead), sugar) else null
    }
    val stage = modifier.onGloballyPositioned { layout ->
        val size = layout.size.toSize()
        val scale = p.zoom(size)
        rim.target = if (tin || scale <= 0) null else RimTarget(
            layout.positionInRoot() + Offset(size.width / 2f, size.height + (p.rim - 481f) * scale),
            p.radius * scale, p.depth * scale)
    }
    Canvas(if (tin || source != null && actionKey != "ice") stage else stage.clipToBounds()) {
        // The image never moves as an ingredient changes; extra room above is reserved for the pour.
        val scale = p.zoom(size)
        val anchor = Offset(size.width / 2f - 240f * scale, size.height - 481f * scale)
        val f = frame()
        withTransform({ translate(anchor.x, anchor.y); scale(scale, scale, Offset.Zero) }) {
            if (f.motion == Motion.Reveal) bloom?.draw(this, rgb(after.base), rgb(after.top), f.phase)
            if (materials == null) return@withTransform
            if (shaker == null) paintBarGlass(p, cuts, materials, staged, before, after, f, spirit, bottle, stain = bloom?.texture)
            else {
                val shaking = f.motion == Motion.Shake
                val fill = if (shaking) before.fill.toFloat() else before.fill.toFloat().mixTo(after.fill.toFloat(), f.blend)
                val color = if (!from.hasLiquid) rgb(after.top) else rgb(before.top).mix(rgb(after.top), f.blend)
                if (shaking && f.phase > .54f) {
                    val arrive = smooth((f.phase - .54f) / .18f)
                    translate(-385f * (1 - arrive), 0f) {
                        paintBarGlass(p, cuts, materials, cup, after.copy(fill = 0.0), after,
                            BarFrame(blend = smooth((f.phase - .76f) / .14f)))
                    }
                }
                shaker.draw(this, p, f, fill, color, materials.frost, bottle, spirit, after.fill.toFloat())
            }
        }
    }
    level(p, before.fill.toFloat(), after.fill.toFloat())
}

/** A single drawing path for the live counter, a saved recipe, the guest menu and exported PNGs. */
internal class StageMaterials(
    val glass: ImageBitmap, val wash: ImageBitmap, val frost: ImageBitmap?,
    val coffee: ImageBitmap?, val decor: Map<Garnish, ImageBitmap?>,
    val leaves: ImageBitmap? = null, val muddler: ImageBitmap? = null, val crown: FizzHead? = null,
    val sugar: ImageBitmap? = null,
) {
    // Only one layout is live per illustration. The film may add a piece while the timeline runs.
    private var rim: RimPlan? = null
    fun arrangement(profile: GlassProfile, items: List<Garnish>, sides: Map<String, Int>?) =
        rim?.takeIf { it.profile === profile && it.source == items && it.sides == sides }
            ?: RimPlan(profile, items, sides).also { rim = it }
}

internal fun DrawScope.paintBarGlass(
    p: GlassProfile, cuts: IceCuts, materials: StageMaterials, cup: BarCup,
    before: BarPigment, after: BarPigment, f: BarFrame,
    spirit: Color = Color.Transparent, bottle: ImageBitmap? = null, foam: Boolean = cup.shaken, stain: ImageBitmap? = null,
) {
    val fraction = f.blend.coerceIn(0f, 1f)
    val dye = if (f.tea && cup.purple && before.fill > 0.0 && rgb(after.top).blue > rgb(after.top).green)
        smooth((cup.amount("pea_tea") / cup.ml).toFloat() * 3f) else 0f
    val colour = fraction * (1f - dye * (1f - smooth(f.exit)) * (.88f - .54f * smooth((f.time - .48f) / .86f)))
    val top = rgb(if (before.fill > 0) before.top else after.top).mix(rgb(after.top), colour)
    val base = rgb(if (before.fill > 0) before.base else after.base).mix(rgb(after.base), colour)
    val lower = before.lowerFraction.toFloat().mixTo(after.lowerFraction.toFloat(), fraction)
    val fill = before.fill.toFloat().mixTo(after.fill.toFloat(), fraction)
    val level = p.level(fill)
    val tilt = when (f.motion) {
        Motion.Pour -> (1f - f.exit) * smooth(f.time * 4f) * 3f
        Motion.Muddle -> 6f * sin(f.phase * PI.toFloat())
        Motion.Stir -> 4f * sin(f.phase * PI.toFloat())
        Motion.Place -> 2.3f * sin(f.phase * PI.toFloat())
        Motion.AddIce, Motion.Drop -> 7f * sin(f.phase * PI.toFloat())
        else -> 0f
    }
    drawPath(p.body, paper.copy(alpha = .52f))
    drawImage(materials.glass)
    if (fill > .0001f) {
        val opacity = before.opacity.toFloat().mixTo(after.opacity.toFloat(), fraction)
        liquid(p, materials.wash, f, level, top, base, lower, tilt, after.sparkling, foam, materials.coffee, opacity,
            before.syrup || after.syrup)
    }
    val impact = if (f.motion == Motion.Pour) cuts.impact(level) else level
    if (dye > 0f && fraction > 0f) {
        // Keep the transparent facets in front of the dye, and its source directly beneath the stream.
        val acid = (cup.amount("lemon_juice") + cup.amount("lime_juice")).toFloat()
        teaPlume(p, f, impact, level, rgb(after.top), dye * (.38f + .62f * smooth(acid * fraction / 9f)), stain)
    }
    if (cup.mint) herbs(p, cup, materials, f, level)
    if (cup.sugar != null) sweetness(p, cup, materials, f, level, after.sparkling)
    if (f.motion == Motion.Muddle) muddler(p, materials, f)
    cuts.draw(this, f, level, top, materials.frost)
    if (f.motion == Motion.Stir) spoon(p, f, level, top)
    if (f.motion == Motion.Pour) {
        val surface = if (f.dashes > 0 && cup.sugar != null && !cup.pressed) min(impact, p.floor - sugarHeight(p, cup.sugar) * .78f) else impact
        pour(p, f, surface, spirit, bottle)
    }
    if (cup.iced || fill > 0f) frontGlass(p, materials.glass)
    if (after.sparkling && fill > .02f) fizz(p, f, level)
    if (before.crown > 0.0 || after.crown > 0.0) {
        val rising = before.crown.toFloat().mixTo(after.crown.toFloat(), fraction)
        val straw = if (after.crown > .35 && f.motion == Motion.Reveal) smooth((f.phase - .12f) / .64f) else 0f
        materials.crown?.draw(this, p, rising, straw, fill)
    }
    garnish(p, cup.garnish, materials, f, level, cup.garnishSides)
}

/** Recolour only the red dye of the projection plate, leaving graphite and specular highlights neutral. */
private fun tint(color: Color): ColorFilter {
    val r = (1 - color.red) * 1.11f
    val g = (1 - color.green) * 1.11f
    val b = (1 - color.blue) * 1.11f
    return ColorFilter.colorMatrix(ColorMatrix().apply {
        this[0, 0] = 1 - r
        this[0, 1] = r
        this[1, 0] = 1 - g
        this[1, 1] = g
        this[2, 0] = 1 - b
        this[2, 1] = b
        this[2, 2] = 0f
    })
}

private fun DrawScope.liquid(
    p: GlassProfile, wash: ImageBitmap, f: BarFrame, level: Float,
    top: Color, base: Color, lower: Float, tilt: Float, sparkling: Boolean, shaken: Boolean, coffee: ImageBitmap?, opacity: Float,
    syrup: Boolean,
) {
    val width = p.width(level)
    val depth = p.surfaceDepth(level)
    val slosh = tilt * cos(15f * f.time)
    val swell = tilt * sin(18f * f.time)
    val surface = Path().apply {
        moveTo(240 - width, level - slosh)
        cubicTo(240 - width * .93f, level - depth * 1.38f + swell,
            240 + width * .90f, level - depth * 1.29f - swell, 240 + width, level + slosh)
        cubicTo(240 + width * .94f, level + depth * 1.28f - swell,
            240 - width * .9f, level + depth * 1.31f + swell, 240 - width, level - slosh)
        close()
    }
    clipPath(p.body) {
        val region = Path().apply {
            moveTo(85f, level - slosh)
            lineTo(240 - width, level - slosh)
            quadraticTo(240f, level - depth * 1.75f, 240 + width, level + slosh)
            lineTo(390f, level + slosh)
            lineTo(390f, 460f)
            lineTo(85f, 460f)
            close()
        }
        clipPath(region) {
            val transmission = (.5f + .8f * opacity).coerceIn(.38f, 1f)
            val haze = smooth((opacity - .6f) / .4f) * .18f
            drawImage(wash, colorFilter = tint(top), alpha = transmission)
            if (haze > 0f) drawRect(top, Offset(86f, level - depth), Size(308f, 414f), alpha = haze)
            if (lower < .001f && top != base) {
                val gradient = Brush.verticalGradient(listOf(top.copy(alpha = 0f), base.copy(alpha = .58f)),
                    level, max(level + 1f, p.floor))
                drawRect(gradient, Offset(86f, level), Size(308f, 414f))
            }
            // Keep pale citrus and unaged spirits legible against a bright sky.
            val pale = smooth((top.luminance() - .42f) / .24f)
            if (pale > 0f) {
                drawRect(Brush.verticalGradient(listOf(
                    top.copy(alpha = .12f), top.copy(alpha = .47f), top.mix(sepia, .12f).copy(alpha = .23f)),
                    level - depth, max(level + 1f, p.floor + depth * .7f)), Offset(91f, level - depth), Size(298f, 410f), alpha = pale)
            }
            if (lower > .001f) {
                val edge = level.mixTo(p.floor, 1f - lower)
                val band = max(6f, (p.floor - level) * if (syrup) .18f else .11f)
                val swirl = if (f.motion == Motion.Stir) sin(f.phase * PI.toFloat()) * 32f else 0f
                val line = Path().apply {
                    moveTo(90f, edge)
                    for (i in 0..24) {
                        val x = 90 + 12.5f * i
                        val y = edge + 2.4f * sin(.094f * x) + cos(.021f * x + 15 * f.time) * swirl
                        lineTo(x, y)
                    }
                    lineTo(390f, 460f)
                    lineTo(90f, 460f)
                    close()
                }
                clipPath(line) {
                    drawImage(wash, colorFilter = tint(base), alpha = transmission * if (syrup) .29f else 1f)
                    if (!syrup && haze > 0f) drawRect(base, Offset(86f, edge - band), Size(308f, 414f), alpha = haze)
                }
                if (syrup) {
                    // Suspended juice takes up colour above the dense syrup, without a hard cut across the ice.
                    val glow = Brush.verticalGradient(
                        0f to top.copy(alpha = 0f), .33f to top.mix(base, .42f).copy(alpha = .39f),
                        .64f to top.mix(base, .85f).copy(alpha = .68f), 1f to base.copy(alpha = .79f),
                        startY = edge - band * 1.64f, endY = edge + band * .95f)
                    drawRect(glow, Offset(90f, edge - band * 1.64f), Size(300f, 430f), alpha = smooth(lower * 12f))
                } else {
                    drawRect(Brush.verticalGradient(listOf(top.copy(alpha = 0f), top.mix(base, .5f).copy(alpha = .66f),
                        base.copy(alpha = 0f)), edge - band, edge + band), Offset(90f, edge - band), Size(300f, 2f * band))
                }
            }
        }
        val foam = if (shaken) smooth((f.blend - .5f) * 2f) else 0f
        val hue = top.mix(whiteInk, if (sparkling) .36f else .28f)
        drawPath(surface, Brush.verticalGradient(listOf(hue.copy(alpha = .38f), hue.copy(alpha = .69f)),
            level - max(depth, .5f), level + max(depth, .5f)))
        clipPath(surface) { drawImage(wash, colorFilter = tint(hue), alpha = .22f) }
        drawPath(surface, top.mix(sepia, .62f).copy(alpha = .55f), style = Stroke(1.2f))
        if (foam > 0f) {
            // A fine bead around a pale sour. Coffee keeps a broader, warmer crema.
            val dark = top.luminance() < .2f
            val head = if (dark) top.mix(Color(0xFFF5D2A2), .72f) else top.mix(whiteInk, .56f)
            drawPath(surface, Brush.verticalGradient(listOf(head.copy(alpha = if (dark) .83f else .37f),
                head.copy(alpha = if (dark) .67f else .15f), whiteInk.copy(alpha = .55f)),
                level - max(1f, depth), level + max(1f, depth)), alpha = foam)
            if (coffee != null && depth >= 2f && dark) clipPath(surface) {
                drawImage(coffee, srcOffset = IntOffset(166, 113), srcSize = IntSize(137, 56),
                    dstOffset = IntOffset((240f - width).roundToInt(), (level - depth).roundToInt()),
                    dstSize = IntSize((width * 2f).roundToInt(), (depth * 2f).roundToInt()),
                    alpha = .27f * foam, filterQuality = FilterQuality.Medium)
            }
            for (bead in foamBeads) {
                val point = Offset(240f + width * bead.x, level + depth * bead.y)
                drawCircle(bead.color.copy(alpha = bead.alpha * foam), bead.radius, point)
            }
        }
    }
}

private data class FoamBead(val x: Float, val y: Float, val color: Color, val alpha: Float, val radius: Float)
private val foamBeads by lazy {
    val random = kotlin.random.Random(83)
    List(93) { index ->
        val angle = random.nextFloat() * 6.283f
        val radius = if (index % 3 == 1) random.nextFloat() * .72f else .68f + random.nextFloat() * .28f
        FoamBead(cos(angle) * radius, sin(angle) * radius,
            if (index % 3 == 0) sepia else whiteInk, .11f + .41f * random.nextFloat(),
            .24f + 1.04f * random.nextFloat().pow(2))
    }
}

private fun DrawScope.frontGlass(p: GlassProfile, glass: ImageBitmap) {
    // Keep the lip in front of the ice. An unbroken rim must not erase the tools where they cross the back.
    val line = Path().apply {
        moveTo(238 - p.radius, p.rim)
        cubicTo(240 - p.radius, p.rim + p.depth * 1.34f, 240 + p.radius, p.rim + p.depth * 1.34f, 242 + p.radius, p.rim)
    }
    drawPath(line, whiteInk.copy(alpha = .5f), style = Stroke(2.8f))
    drawPath(line, crystal.copy(alpha = .55f), style = Stroke(.93f))
    clipRect(top = p.rim + p.depth, right = 480f, bottom = 446f) { drawImage(glass, alpha = .16f) }
    for (sign in listOf(-1, 1)) {
        val y0 = p.rim + p.depth * .75f
        val y1 = p.rim + (p.floor - p.rim) * if (sign < 0) .58f else .4f
        val ray = Path().apply {
            moveTo(240 + (p.width(y0) - 7) * sign, y0)
            for (i in 1..13) {
                val y = y0.mixTo(y1, i / 13f)
                lineTo(240 + (p.width(y) - 7 + sin(i * .7f)) * sign, y)
            }
        }
        drawPath(ray, whiteInk.copy(alpha = .76f), style = Stroke(if (sign < 0) 2.4f else 1.5f, cap = StrokeCap.Round))
    }
}

private fun DrawScope.fizz(p: GlassProfile, f: BarFrame, level: Float) {
    clipPath(p.body) {
        repeat(23) { i ->
            val speed = (i % 5 + 4) * .03125f
            val height = max(1f, p.floor - level - 3)
            val age = (i * .618034f + f.flow * speed) % 1f
            val strength = smooth(age * 7f) * (1f - smooth((age - .82f) * 5.55f))
            val y = p.floor - 3 - age * height
            val x = 240 + p.width(y) * .78f * sin(i * 82.11f) + sin(y * .13f)
            drawCircle(whiteInk.copy(alpha = .78f * strength), .8f + (i % 7) * .21f, Offset(x, y), style = Stroke(.8f))
        }
    }
}
