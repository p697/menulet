package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import com.ziweiliu.xiaojiudan.core.*
import kotlin.math.*
import kotlin.random.Random

/** Each dash gets one flight and one synchronized spot of colour and feedback on impact. */
internal fun dashFall(t: Float, i: Int) = (t - .327f - i * .38f) / .289f

internal fun sugarHeight(p: GlassProfile, sugar: BarSugar?) = when {
    sugar != BarSugar.Cube -> 11f
    p.glass == BarGlass.flute -> 25f
    p.glass == BarGlass.rocks -> 49f
    else -> 42f
}

private val amber = Color(0xFFAF4E1B)
private val dye = ColorFilter.tint(Color(0xFFC06131), BlendMode.Modulate)
private class Crystal(seed: Random) {
    val angle = seed.nextFloat() * 6.2832f
    val radius = sqrt(seed.nextFloat())
    val x = cos(angle) * radius
    val h = sin(angle) * radius
    val offset = Offset(seed.nextFloat() * 4f - 2f, seed.nextFloat() * 3.2f - 1.6f)
    val light = seed.nextInt(4) != 0
    val warmth = Color(when (seed.nextInt(3)) {
        0 -> 0xFFFFE8B8
        1 -> 0xFFDA9C61
        else -> 0xFFFFFAE3
    })
    val width = .8f + seed.nextFloat() * 1.86f
}
private val grains = Random(3141).let { seed -> Array(80) { Crystal(seed) } }

/** The solid sits on the dry heel of the glass. Only adding liquid changes the waterline. */
internal fun DrawScope.sweetness(
    p: GlassProfile, cup: BarCup, materials: StageMaterials, f: BarFrame, level: Float, sparkling: Boolean,
) {
    val sugar = cup.sugar ?: return
    val cube = sugar == BarSugar.Cube
    val art = materials.sugar
    val dropping = f.motion == Motion.Drop && f.effect == sugar.key
    val height = sugarHeight(p, sugar)
    val base = p.floor - if (p.glass == BarGlass.flute) 5f else 0f
    val x = 240f - p.width(base - height) * .08f
    val wet = smooth((p.floor - level) / 13f)
    val crush = when {
        f.motion == Motion.Muddle -> f.crush
        cup.pressed -> 1f
        else -> 0f
    }
    val stain = when {
        f.dashes > 0 -> (f.blend * (cup.amount(f.effect.orEmpty()) / 1.6).toFloat()).coerceIn(0f, 1f)
        cup.has("angostura_bitters") || cup.has("peychauds_bitters") || cup.has("orange_bitters") -> 1f
        else -> 0f
    }
    if (cube && crush < 1f && art != null) {
        val t = if (dropping) (f.phase / .77f).coerceAtMost(1f) else 1f
        val hop = if (dropping && f.phase > .77f) 7f * sin((f.phase - .77f) * 13.66f) else 0f
        val heel = (-36f).mixTo(base, t * t) - hop
        val width = height * (1f + .25f * crush)
        val high = height * (1f - .88f * crush)
        val center = Offset(x - 10f * (1f - t), heel - high * .45f)
        val fade = (1f - smooth((crush - .43f) / .54f)) * (1f - wet * .44f)
        drawOval(sepia.copy(alpha = .19f * t * fade), Offset(x - width * .55f, base - 5), Size(width * 1.12f, 10f))
        withTransform({
            translate(center.x, center.y)
            rotate(-8f + 84f * (1 - t), Offset.Zero)
            scale(width * 1.29f / art.width, high * 1.24f / art.height, Offset.Zero)
            translate(-art.width * .5f, -art.height * .5f)
        }) {
            drawImage(art, alpha = fade, filterQuality = FilterQuality.Medium)
            if (stain > 0f) drawImage(art, alpha = stain * fade * .44f, colorFilter = dye, filterQuality = FilterQuality.Medium)
        }
        if (stain > 0f) {
            val centerSpot = center - Offset(1f, high * .21f)
            val bleed = height * (.12f + stain * .22f)
            drawCircle(Brush.radialGradient(listOf(amber.copy(alpha = stain * fade), Color.Transparent), centerSpot, bleed),
                bleed, centerSpot)
        }
    }
    if (!cube && dropping && art != null) {
        val arrive = smooth(f.phase * 6f)
        val leave = smooth((f.phase - .63f) / .34f)
        val angle = 3f - 33f * smooth(f.phase * 4f) + 8f * sin(f.phase * 18f)
        withTransform({
            translate(x + (1f - arrive + leave) * 228f, p.rim - 42f - leave * 80f)
            rotate(angle, Offset.Zero)
            scale(.73f, .73f, Offset.Zero)
            translate(-art.width * .27f, -art.height * .75f)
        }) { drawImage(art, alpha = arrive * (1f - leave), filterQuality = FilterQuality.Medium) }
    }
    if (!cube || crush > .05f) {
        val count = if (sugar == BarSugar.Spoon) 54 else grains.size
        val spread = min(p.width(base - 3f) * .76f, 22f + 8f * sugar.count + 24f * crush)
        val dissolve = wet * if (cup.stirredThrough > 0) .96f else if (cup.pressed) .84f else .42f
        if (stain > 0f && (!cube || crush > .05f)) {
            val origin = Offset(x, base - 3f)
            val ink = amber.copy(alpha = .78f * stain * (1f - dissolve) * (if (cube) crush else 1f))
            val r = spread * 1.27f
            scale(1f, .36f, origin) {
                drawCircle(Brush.radialGradient(listOf(ink, ink.copy(alpha = ink.alpha * .70f), Color.Transparent), origin, r), r, origin)
            }
        }
        for (i in 0 until count) {
            val c = grains[i]
            val delay = if (sugar == BarSugar.TwoSpoons && i >= count / 2) .22f else 0f
            val t = if (dropping) ((f.phase - .17f - delay - (i % 12) * .013f) / .44f).coerceIn(0f, 1f) else 1f
            if (t <= 0f) continue
            val xOffset = spread * c.x * t + 4f * c.h
            val y = base - 4f - (1f - c.radius) * (15f - 9f * crush) + c.h * 8f
            val pnt = Offset(x + xOffset, (p.rim - 30f).mixTo(y, t * t))
            val color = if (stain > 0f && c.light) c.warmth else if (c.light) whiteInk else if (stain > 0) amber else sepia
            val opacity = (1f - dissolve) * (if (cube) crush else 1f) * (if (c.light) .95f else .48f)
            drawLine(color.copy(alpha = opacity), pnt, pnt + c.offset, c.width * 1.24f, cap = StrokeCap.Round)
        }
    }
    if (sparkling && cube && !cup.pressed && level < base - height) {
        for (i in 0 until 16) {
            val c = grains[i]
            val t = ((f.flow * (.35f + .17f * c.radius) + i * .618f) % 1f)
            val y = (base - height).mixTo(level, t)
            val center = Offset(x + 7f * c.x + sin(8f * t + c.angle) * (2f + 3f * t), y)
            val radius = .7f + t * c.width
            drawCircle(sepia.copy(alpha = .24f), radius, center, style = Stroke(.6f))
            drawCircle(whiteInk.copy(alpha = .87f), radius * .58f, center - Offset(.25f, .43f))
        }
    }
}
