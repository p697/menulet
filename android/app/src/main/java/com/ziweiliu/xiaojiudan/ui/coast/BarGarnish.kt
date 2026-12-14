package com.ziweiliu.xiaojiudan.ui.coast

import android.graphics.Bitmap
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.IntOffset
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.mix
import kotlin.math.*
import kotlin.random.Random

internal val barGarnish = BarCup.decorations
private val citrusWash = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(.72f) })

/** Trace one bean from the trio so that the three beans can land independently. */
private object CoffeeBean {
    private val boundary = Path().apply {
        moveTo(-11f, 2f)
        cubicTo(-9f, -5f, 1f, -11f, 8f, -8f)
        cubicTo(16f, -3f, 6f, 7f, -2f, 9f)
        cubicTo(-9f, 10f, -12f, 6f, -11f, 2f)
    }
    fun draw(scope: DrawScope, image: ImageBitmap, at: Offset, angle: Float, factor: Float) = with(scope) {
        withTransform({
            translate(at.x, at.y)
            rotate(angle, Offset.Zero)
            scale(factor, factor * .88f, Offset.Zero)
        }) {
            translate(.7f, 2.4f) { drawPath(boundary, sepia.copy(alpha = .32f)) }
            clipPath(boundary) {
                drawImage(image, srcOffset = IntOffset(61, 38), srcSize = IntSize(158, 128),
                    dstOffset = IntOffset(-12, -10), dstSize = IntSize(24, 20), filterQuality = FilterQuality.Medium)
            }
            drawPath(boundary, sepia.copy(alpha = .72f), style = Stroke(.75f))
        }
    }
}

// Remove the printed cast shadow, keeping the stem just inside the rim.
private val sprig = Path().apply {
    moveTo(-65f, -71f)
    lineTo(64f, -71f)
    lineTo(64f, 24f)
    lineTo(12f, 24f)
    lineTo(17f, 41f)
    lineTo(11f, 41f)
    lineTo(1f, 23f)
    lineTo(-5f, 23f)
    cubicTo(-12f, 43f, -29f, 52f, -46f, 56f)
    lineTo(-65f, 56f)
    close()
}

private val crystals by lazy {
    val random = Random(1417)
    List(139) { i ->
        val angle = (i + .46f * random.nextFloat()) * 6.283185f / 139
        Offset(cos(angle), sin(angle)) to (.4f + 1.8f * random.nextFloat())
    }
}

/**
 * Project the resting point onto the glass lip. A third slice cannot use the unsupported centre.
 * A pin only affects its own side. Existing automatic picks keep their side as later pieces arrive.
 * At most three pieces; compute this once per change, never while drawing the moving liquor.
 */
internal class RimPlan(
    val profile: GlassProfile, val source: List<Garnish>, val sides: Map<String, Int>?,
) {
    data class Seat(
        val item: Garnish, val side: Int, val contact: Offset, val crowded: Boolean, val slot: Int,
    )
    val seats: List<Seat>

    init {
        val pieces = source.filter { it.canPlace }.take(BarCup.MAX_GARNISH)
        var balance = 0
        val pins = pieces.map { item ->
            val side = sides?.get(item.name)?.takeIf { it == -1 || it == 1 } ?: when {
                balance > 0 -> -1
                balance < 0 -> 1
                item == Garnish.mint || item == Garnish.pineapple -> -1
                else -> 1
            }
            balance += side
            side
        }
        var left = 0
        var right = 0
        seats = pieces.mapIndexed { index, item ->
            val side = pins[index]
            val slot = if (side < 0) left++ else right++
            val crowded = pins.count { it == side } > 1
            val radial = when (slot) { 0 -> .74f; 1 -> .57f; else -> .985f }
            val direction = if (slot == 0 && crowded) -1f else 1f
            val point = Offset(240f + radial * side * profile.radius,
                profile.rim + direction * sqrt(1f - radial * radial) * profile.depth)
            Seat(item, side, point, crowded, slot)
        }.sortedBy { it.contact.y }
    }
}

internal fun DrawScope.garnish(
    p: GlassProfile, list: List<Garnish>, materials: StageMaterials, f: BarFrame, level: Float,
    sides: Map<String, Int>? = null,
) {
    fun progress(item: Garnish) = if ((f.motion == Motion.Drop || f.motion == Motion.Place) && f.effect == item.name) f.phase else 1f
    val rim = list.firstOrNull { it in BarCup.rims }
    if (rim != null) {
        val count = (crystals.size * smooth(progress(rim))).roundToInt()
        for (index in 0 until count) {
            val (unit, size) = crystals[index]
            val at = Offset(240f + unit.x * (p.radius + 1.5f), p.rim + unit.y * p.depth + sin(index * 7f))
            drawCircle(crystal.copy(alpha = .32f), size + .44f, at)
            drawCircle(if (rim == Garnish.sugarRim) Color(0xFFF8DDAF) else whiteInk, size, at)
        }
    }
    if (Garnish.coffeeBeans in list) materials.decor[Garnish.coffeeBeans]?.let { beans ->
        val t = progress(Garnish.coffeeBeans)
        for (i in 0..2) {
            val age = smooth((t - i * .12f) / .71f)
            val angle = .38f + i * 2.08f
            val pos = Offset(240f + cos(angle) * 16f, level + sin(angle) * 11f - (1f - age) * (level + 80))
            CoffeeBean.draw(this, beans, pos, i * 59f + (1 - age) * 94f, .94f + .06f * i)
        }
    }
    val skewer = list.firstOrNull { it in BarCup.skewers }
    skewer?.let { item ->
        val t = smooth(progress(item))
        val y = p.rim + 2 - (1f - t) * 272f
        val r = (p.radius * .86f).roundToInt().coerceAtLeast(38)
        rotate(36f, Offset(240f, y)) {
            materials.decor[item]?.let { drawImage(it, dstOffset = IntOffset(240 - r, y.roundToInt() - r),
                dstSize = IntSize(2 * r, 2 * r), filterQuality = FilterQuality.Medium) }
        }
    }
    for (seat in materials.arrangement(p, list, sides).seats) {
        val item = seat.item
        val art = materials.decor[item] ?: continue
        val t = progress(item)
        val jump = if (f.motion == Motion.Place) 0f else 1f - smooth(t / .77f)
        val spring = when {
            f.motion == Motion.Place -> sin(t * PI.toFloat()) * 3.8f
            t > .76f -> -sin((t - .76f) / .24f * PI.toFloat()) * 5
            else -> 0f
        }
        val sign = seat.side.toFloat()
        val left = seat.side < 0
        val crowded = seat.crowded
        val size = (p.radius / 75f).coerceIn(if (crowded) .55f else .68f, 1f)
        val scaleX = if (p.radius > 90f) 1.26f else size
        val scaleY = if (p.radius > 90f) 1.16f else size
        // The pin lies inside the painted slice or on the stem, not at the centre of its bitmap.
        val pin = when (item) {
            Garnish.mint -> Offset(10f, 28f)
            Garnish.pineapple -> Offset(-21f, 33f)
            Garnish.limeWedge, Garnish.lemonWedge, Garnish.orangeSlice -> Offset(0f, -7f)
            Garnish.grapefruitSlice -> Offset(0f, 14f)
            Garnish.limeWheel, Garnish.lemonWheel, Garnish.orangeWheel -> Offset(0f, 17f)
            else -> Offset(0f, 9f)
        }
        val angle = when (item) {
            Garnish.pineapple -> -sign * 6f
            Garnish.limeWedge, Garnish.lemonWedge, Garnish.orangeSlice -> 201f + sign * 9f
            Garnish.orangeTwist, Garnish.lemonTwist, Garnish.limeTwist, Garnish.grapefruitTwist -> -19f
            else -> sign * 15f
        }
        val shift = when (seat.slot) { 1 -> -13f; 2 -> 22f; else -> 0f }
        val shrink = if (!crowded) 1f else if (seat.slot == 2) .62f else .81f
        withTransform({
            val at = seat.contact
            translate(at.x - sign * jump * 34f, at.y - (at.y + 120f) * jump + spring)
            rotate(angle + (44f * jump + shift) * sign, Offset.Zero)
            // The stem should point into the glass on either side, with the leaves fanned out.
            val flip = if (item == Garnish.mint && !left || item == Garnish.pineapple && left) -1f else 1f
            scale(flip * scaleX * shrink, scaleY * shrink, Offset.Zero)
            translate(-pin.x, -pin.y)
        }) {
            if (item == Garnish.mint) clipPath(sprig) {
                drawImage(art, dstOffset = IntOffset(-62, -68), dstSize = IntSize(124, 132), filterQuality = FilterQuality.Medium)
            } else {
                val r = when (item) {
                    Garnish.pineapple -> 66
                    Garnish.cherry, Garnish.orangeTwist, Garnish.berries -> 43
                    Garnish.limeWedge, Garnish.lemonWedge, Garnish.orangeSlice -> 55
                    else -> 49
                }
                drawImage(art, dstOffset = IntOffset(-r, -r), dstSize = IntSize(r * 2, r * 2), filterQuality = FilterQuality.Medium,
                    colorFilter = if (item == Garnish.orangeSlice || item == Garnish.orangeWheel) citrusWash else null)
            }
        }
    }
}

/**
 * A 384 × 288 alpha plate, shared by every drink. The pigment pools at the edge, broken up by noise at
 * three scales. Drawing a wash costs three textured quads, a light and 49 droplets. No pixel loop per frame.
 */
internal class Bloom {
    private val random = Random(5401)
    private class Noise(val pitch: Int, seed: Int) {
        val side = 384 / pitch + 2
        private val random = Random(seed)
        val values = FloatArray(side * side) { random.nextFloat() * 2 - 1 }
        fun at(x: Int, y: Int): Float {
            val i = (y / pitch) * side + (x / pitch)
            val tx = smooth((x % pitch) / pitch.toFloat())
            val ty = smooth((y % pitch) / pitch.toFloat())
            return values[i].mixTo(values[i + 1], tx).mixTo(values[i + side].mixTo(values[i + side + 1], tx), ty)
        }
    }
    val texture: ImageBitmap
    init {
        val coarse = Noise(47, 56)
        val fibre = Noise(8, 63)
        val vein = Noise(17, 429)
        val alpha = IntArray(384 * 288)
        for (y in 0..287) for (x in 0..383) {
            val u = (x - 192) / 192f
            val v = (y - 144) / 144f
            val grain = random.nextFloat()
            val tide = coarse.at(x, y)
            val detail = fibre.at(x, y)
            val flow = vein.at(x, y)
            val d = .753f + .124f * tide + .06f * flow + .038f * detail + .018f * grain - sqrt(u*u + v*v)
            val feather = smooth(d * 10f)
            val wetLine = (1 - smooth(abs(d - .038f) * 28f)) * .23f
            val stain = .49f + tide * .19f + detail * .10f + flow * .076f + grain * .23f
            val edge = smooth((1f - max(abs(u), abs(v))) * 15f)
            val a = ((feather * stain + wetLine) * edge * 255).roundToInt().coerceIn(0, 255)
            alpha[y * 384 + x] = (a shl 24) or 0xffffff
        }
        texture = Bitmap.createBitmap(alpha, 384, 288, Bitmap.Config.ARGB_8888).asImageBitmap()
    }
    private val drops = List(49) {
        val a = random.nextFloat() * 6.283f
        Offset(240 + cos(a) * (115 + random.nextFloat() * 180),
            205 + sin(a) * (110 + random.nextFloat() * 98)) to (1f + random.nextFloat().pow(3) * 5.4f)
    }
    fun draw(scope: DrawScope, base: Color, tint: Color, progress: Float) = with(scope) {
        val t = progress.coerceIn(0f, 1f)
        val glow = smooth(t * 2.6f)
        val dark = 1f - smooth((base.luminance() + tint.luminance()) * 1.6f)
        val ink = base.mix(Color(0xFFC78248), .16f + dark * .16f)
        val amber = Color(0xFFFFDB8C)
        drawCircle(Brush.radialGradient(listOf(amber.copy(alpha = glow * .60f), amber.copy(alpha = 0f)),
            Offset(240f, 178f), 315f * glow + 1f), 315f, Offset(240f, 178f))
        repeat(3) { i ->
            val age = smooth((t - .14f * i) / .55f)
            if (age > 0f) {
                val distance = age * (i - 1)
                withTransform({
                    translate(230f + distance * 105, 204f + distance * 48)
                    rotate(13f + i * 7, Offset.Zero)
                    scale((.91f + .19f * age) * if (i == 1) -1.1f else 1f, .7f + .28f * age, Offset.Zero)
                }) {
                    drawImage(texture, dstOffset = IntOffset(-192, -144), dstSize = IntSize(384, 288),
                        alpha = age * (.59f - dark * .29f),
                        colorFilter = ColorFilter.tint(tint.mix(ink, i * .50f)), filterQuality = FilterQuality.Medium)
                }
            }
        }
        for ((i, drop) in drops.withIndex()) {
            val age = smooth((t - .33f - (i % 11) * .042f) / .18f)
            drawCircle(if (i % 4 == 0) Color(0xFFBD812C).copy(alpha = .67f * age) else ink.copy(alpha = .59f * age),
                drop.second * age, drop.first)
        }
    }
    companion object { val shared by lazy { Bloom() } }
}
