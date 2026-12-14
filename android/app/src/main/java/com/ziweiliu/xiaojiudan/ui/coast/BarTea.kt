package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.ziweiliu.xiaojiudan.ui.art.mix
import kotlin.math.*

/**
 * Citrus reaches the ice first, then diffuses into the tea. The three depths follow the same
 * stream at successively greater delays. No frame history, bitmap readback or particle simulation.
 */
internal fun DrawScope.teaPlume(
    p: GlassProfile, f: BarFrame, impact: Float, surface: Float,
    tint: Color, strength: Float, stain: ImageBitmap?,
) {
    val age = f.time - .273f
    val wet = strength * smooth(age * 6.8f) * (1f - smooth(f.exit))
    if (wet <= 0f) return
    val head = p.impactX(impact, f)
    val middle = p.impactX(surface, f, f.middle)
    val tail = p.impactX(surface, f, f.wake)
    val spread = smooth(age / .77f)
    val radius = min(p.radius, p.width(surface))
    val depth = (p.floor - surface).coerceAtLeast(1f)
    val wave = f.time * 4.1f
    val violet = tint.mix(Color(0xFF9226A3), .79f)
    val ink = tint.mix(Color(0xFF67248D), .64f)
    val feather = Color(0xFFD187C5)
    clipPath(p.body) {
        // Flatten the contact stain against the surface. It cannot occupy the air above the drink.
        val glow = radius * (.20f + .18f * spread)
        val point = Offset(head, impact + glow * .32f)
        scale(1f, .35f, point) {
            drawCircle(Brush.radialGradient(listOf(feather.copy(alpha = .8f), violet.copy(alpha = .52f),
                violet.copy(alpha = 0f)), point, glow), glow, point, alpha = wet)
        }

        // On ice, let a narrow streak run down the facets before opening into a larger wash.
        val deep = (surface - impact) * smooth(age * 7f) + depth * spread * .88f
        val end = impact + deep
        val width = radius * (.18f + .64f * spread)
        val immersed = end - surface
        if (stain != null && immersed > 2f) {
            val x = middle.mixTo(tail, .32f)
            withTransform({
                translate(x, surface + immersed * .48f)
                rotate(11f * spread * sin(wave * .48f), Offset.Zero)
                scale(width / 122f, immersed / 238f, Offset.Zero)
            }) {
                drawImage(stain, dstOffset = IntOffset(-192, -144), dstSize = IntSize(384, 288),
                    alpha = wet * .73f, colorFilter = ColorFilter.tint(violet), filterQuality = FilterQuality.Medium)
            }
        }
        val path = Path()
        for (i in 0..4) {
            val sign = if (i % 2 == 0) 1f else -1f
            val t = wave * (.74f + i * .091f) + i * 2.82f
            val fall = deep * (1f - i * .083f)
            val branch = width * sign * (.18f + i * .08f)
            val startX = head + 2.4f * sin(t)
            val midX = middle + branch * (1f + .7f * sin(t - .9f))
            val tipX = tail + branch * (.88f + .89f * cos(t - 1.4f))
            val tipY = impact + fall
            val hook = branch * (.61f + .35f * cos(t))
            path.reset()
            path.moveTo(startX, impact)
            path.cubicTo(startX - branch * .17f, impact + fall * .14f,
                midX + branch, impact + fall * .30f, midX, impact + fall * .48f)
            path.cubicTo(midX - hook, impact + fall * .65f, tipX - hook, tipY, tipX, tipY)
            path.cubicTo(tipX + hook * .61f, tipY, tipX + hook * .4f, tipY - fall * .15f,
                tipX + hook * .18f, tipY - fall * .087f)
            val hue = when (i) { 0, 2 -> ink; 4 -> feather; else -> violet }
            val pigment = Brush.verticalGradient(listOf(hue.copy(alpha = .8f), hue, hue.copy(alpha = .14f)),
                impact, max(impact + 1f, end))
            val weight = (radius / 75f).coerceIn(.5f, 1.32f) * (1.2f - .14f * i)
            drawPath(path, pigment, alpha = wet * .23f, style = Stroke(weight * 9.5f, cap = StrokeCap.Butt))
            drawPath(path, pigment, alpha = wet * .63f, style = Stroke(weight * 2.1f, cap = StrokeCap.Round))
        }
    }
}
