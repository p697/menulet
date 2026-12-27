package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import com.ziweiliu.xiaojiudan.ui.art.mix
import kotlin.math.*

/** All three points of the dye trail and the jet use this same wall-constrained landing. */
internal fun GlassProfile.impactX(level: Float, f: BarFrame, aim: Float = f.aim): Float {
    val lean = if (f.effect == "grenadine" || f.effect == "cream") .43f else -.08f
    return 240f + (lean + aim * .75f).coerceIn(-.8f, .8f) * min(width(level), radius)
}

/** The image pivots about its lip. The stream starts there, then tapers and detaches as the bottle rights itself. */
internal fun DrawScope.pour(p: GlassProfile, f: BarFrame, level: Float, hue: Color, bottle: ImageBitmap?, rim: Float = p.rim) {
    val inHand = smooth(f.time / .22f)
    val withdraw = smooth(f.exit)
    val target = Offset(p.impactX(level, f), level)
    val shift = target.x - 228f
    val lip = Offset(254 + 314f * (1f - inHand + withdraw).pow(2) + shift,
        rim - 86f + 32f * (1f - inHand) - 22f * withdraw)
    val dash = if (f.dashes > 0) 5f * sin((f.time - .25f) * 16.53f) * (1f - withdraw) else 0f
    val angle = 24f - 54f * inHand + 42f * withdraw - 2.2f * sin(f.time * 3.6f) + dash
    val head = smooth((f.time - .17f) / .125f)
    val tail = smooth(f.exit * 2.28f)
    if (f.dashes > 0) {
        val start = Offset(254 + shift, rim - 86f)
        for (i in 0 until f.dashes) {
            val u = dashFall(f.time, i)
            if (u !in 0f..1f) continue
            val point = Offset(start.x.mixTo(target.x, u), start.y.mixTo(target.y, u * u))
            val bead = Size(7.2f, 9.3f + 5f * u)
            drawOval(hue.mix(sepia, .26f), point - Offset(bead.width * .5f, bead.height * .5f), bead)
            drawCircle(whiteInk.copy(alpha = .84f), 1.2f, point - Offset(1.5f, 1.9f))
        }
    } else if (head > tail) {
        val start = Offset(254 + shift, rim - 86f)
        stream(start, target, hue, f.time, tail, head, 6.5f - tail * 4f)
    }
    if (bottle != null) {
        withTransform({
            translate(lip.x, lip.y)
            rotate(angle, Offset.Zero)
            scale(1.66f, 1.66f, Offset.Zero)
        }) { drawImage(bottle, Offset(-16f, -65f)) }
    }
}

/**
 * A loaded brush drawn from the lip down to the drink. It swells and thins as it goes, its two edges catch the tooth of
 * the paper differently, and three thin coats lie over one another a little out of register.
 */
internal fun DrawScope.stream(
    start: Offset, end: Offset, hue: Color, t: Float, tail: Float, head: Float, thickness: Float,
) {
    if (head - tail < .015f) return
    val steps = 34
    fun coat(seed: Float, wide: Float, slip: Float) = Path().apply {
        val left = ArrayList<Offset>(steps + 1); val right = ArrayList<Offset>(steps + 1)
        for (i in 0..steps) {
            val u = i / steps.toFloat(); val a = tail.mixTo(head, u)
            val x = start.x.mixTo(end.x, a.pow(.68f)) + sin(t * 9f + 9f * a) * a * 1.3f + slip
            val y = start.y.mixTo(end.y, a)
            // Full where it leaves the lip, drawn thin by the fall, gathering again where it lands.
            val load = 1.12f - .62f * smooth(a * 1.7f) + .42f * smooth((a - .62f) / .38f)
            val swell = 1f + .20f * sin(a * 11f - t * 7f + seed) + .11f * sin(a * 23f + t * 4f + seed * 2.3f)
            val ends = min(smooth(u * 9f + .35f), smooth((1f - u) * 7f + .18f))
            val half = thickness * .62f * wide * load * swell * ends
            fun tooth(side: Float) = thickness * .10f * (sin(y * .53f + seed * 5f + side) + .7f * sin(y * 1.31f + seed + side * 3f))
            left += Offset(x - max(.35f, half + tooth(1f)), y)
            right += Offset(x + max(.35f, half + tooth(4f)), y)
        }
        moveTo(left[0].x, left[0].y)
        for (i in 1..steps) lineTo(left[i].x, left[i].y)
        for (i in steps downTo 0) lineTo(right[i].x, right[i].y)
        close()
    }
    val clear = min(hue.red, min(hue.green, hue.blue)) > .72f
    val body = coat(1.7f, 1f, 0f)
    drawPath(coat(4.1f, 1.7f, thickness * .10f), hue.copy(alpha = if (clear) .34f else .20f))
    drawPath(body, hue.copy(alpha = .62f))
    // The pigment settles down one side of the stroke.
    drawPath(coat(7.3f, .52f, thickness * .24f), hue.mix(if (clear) crystal else Color.Black, if (clear) .26f else .16f)
        .copy(alpha = if (clear) .34f else .46f))
    // Clear water leaves only the mark of its edge.
    if (clear) drawPath(body, crystal.copy(alpha = .30f), style = Stroke(.8f))
    if (head > .94f) {
        for (i in 0..2) {
            val age = (t * 2.7f + i * .37f) % 1.0f
            val pos = end + Offset(cos(i * 3f + 1f) * age * 26, -sin(age * PI.toFloat()) * 13)
            val alpha = (1 - age) * (1 - tail)
            drawCircle(hue.copy(alpha = alpha * .8f), (1 - age) * 3f, pos)
            drawOval((if (clear) crystal else hue).copy(alpha = alpha * .34f), end - Offset(19f, 6f) * age,
                Size(38f, 12f) * age, style = Stroke(1.6f))
        }
    }
}

/**
 * A loose upper pivot keeps the tip circling the inside of the wall. The submerged shaft is slightly displaced
 * and washed with the liquid colour. The narrowest wall along the last quarter bounds the bowl of the spoon.
 */
internal fun DrawScope.spoon(p: GlassProfile, f: BarFrame, level: Float, hue: Color) {
    val angle = f.laps * 6.283185f
    val entry = smooth(f.phase / .17f) * (1 - smooth((f.phase - .82f) / .18f))
    val top = Offset(255 + cos(angle + .45f) * 9f, p.rim - 98f + sin(angle) * 4)
    val lowY = p.floor - (p.floor - level).coerceIn(22f, 40f) * .68f
    val orbit = min(p.radius - 18, p.width(lowY) - 15).coerceAtLeast(13f)
    val bottom = Offset(240 + cos(angle) * orbit, lowY + sin(angle) * 5f)
    val offset = Offset(11f, -bottom.y - 25f) * (1f - entry)
    val start = top + offset
    val end = bottom + offset
    val liquidCrossing = ((level - start.y) / max(1f, end.y - start.y)).coerceIn(0f, 1f)
    val cross = start + (end - start) * liquidCrossing
    val gold = Color(0xFFBA8644)
    val submerged = end.y > level
    fun drawHandle(a: Offset, b: Offset, color: Color, alpha: Float) {
        drawLine(sepia.copy(alpha = .78f * alpha), a, b, 5.2f, StrokeCap.Round)
        drawLine(color.copy(alpha = alpha), a, b, 3.5f, StrokeCap.Round)
        drawLine(whiteInk.copy(alpha = .77f * alpha), a - Offset(.9f, 0f), b - Offset(.9f, 0f), 1.2f)
    }
    drawHandle(start, cross, gold, 1f)
    for (i in 0..24) {
        val along = i / 25f
        if (along >= liquidCrossing) break
        val a = start + (end - start) * along
        drawLine(sepia.copy(alpha = .63f), a + Offset(-2f, 1f), a + Offset(2f, -1f), .88f)
    }
    drawCircle(sepia, 4.6f, start)
    drawCircle(gold, 3.8f, start)
    val front = smooth((sin(angle) + .28f) / .58f)
    val alpha = if (submerged) .06f + .49f * front else 1f
    if (submerged) drawHandle(cross, end + Offset(1f, 0f), gold.mix(hue, .52f), alpha)
    rotate(-cos(angle) * 27f, end) {
        drawOval(gold.mix(hue, 1f - alpha).copy(alpha = alpha), end - Offset(7f, 12f), Size(14f, 23f))
        drawOval(sepia.copy(alpha = alpha * .8f), end - Offset(7f, 12f), Size(14f, 23f), style = Stroke(1.3f))
        drawLine(whiteInk.copy(alpha = alpha), end + Offset(-3f, -6f), end + Offset(-4f, 2f), 1.7f, StrokeCap.Round)
    }
    if (submerged) {
        clipPath(p.body) {
            for (n in 0..1) {
                val life = (f.time * 2.1f + n * .5f) % 1f
                val r = 9f + life * 32f
                drawOval(whiteInk.copy(alpha = .72f * (1 - life)), cross - Offset(r, r * .29f),
                    Size(r * 2f, r * .58f), style = Stroke(1.1f))
            }
        }
    }
}
