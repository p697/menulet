package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import kotlin.math.*

internal fun Float.during(a: Float, b: Float) = smooth((this - a) / (b - a))

/** The lip is the pivot. Moving the bottle away must not drag the last thread of liquid sideways. */
internal class FilmTools(
    private val bottles: List<ImageBitmap?>, private val jigger: ImageBitmap?,
    private val espresso: ImageBitmap?, private val lime: ImageBitmap?,
) {
    private val outline = Path().apply {
        moveTo(23f, 29f)
        cubicTo(26f, 11f, 128f, 7f, 132f, 30f)
        lineTo(96f, 150f)
        lineTo(132f, 238f)
        cubicTo(136f, 265f, 34f, 263f, 38f, 243f)
        lineTo(64f, 154f)
        close()
    }

    fun pour(
        scope: DrawScope, board: MixingStoryboard, frame: MixingStoryboard.Frame, hue: Color,
        rim: Float, level: Float, time: Float,
    ) = with(scope) {
        val action = board.beats[frame.beat].action
        val id = action.ingredient ?: return@with
        val t = frame.progress.toFloat()
        if (action is Action.Add) {
            if (lime != null) {
                val t0 = t.during(.05f, .51f)
                val t1 = t.during(.68f, .96f)
                val at = Offset(240f, rim - 66f - 142f * (1f - t0 + t1))
                val squeeze = sin(t.during(.29f, .8f) * PI.toFloat())
                withTransform({
                    translate(at.x, at.y)
                    rotate(24f * (1f - t0) - 58f, Offset.Zero)
                    scale(1f, 1f - .25f * squeeze, Offset.Zero)
                }) {
                    drawImage(lime, dstOffset = IntOffset(-56, -56), dstSize = IntSize(112, 112),
                        filterQuality = FilterQuality.Medium)
                }
                for (i in 0..3) drop(t, .30f + .092f * i, at + Offset(i * 6f - 8f, 29f), level, hue)
            }
            return@with
        }
        val measured = action is Action.Pour && action.measured
        val dose = action is Action.Dose
        val late = if (measured) .43f else if (dose) .86f else .78f
        val early = if (measured) .22f else if (dose) .37f else .30f
        val approach = t.during(0f, early - .03f)
        val retreat = t.during(late, late + if (measured) .11f else .19f)
        val target = when {
            measured -> Offset(70f, rim - 76f)
            action is Action.Float -> Offset(281f, level)
            else -> Offset(238f, level)
        }
        val lip = Offset(target.x + 21f, rim - if (measured) 134f else 82f)
        if (dose) {
            for (i in 0 until action.count) {
                drop(t, .29f + .48f * i / action.count, lip, level, hue)
            }
        } else {
            val head = t.during(early - .035f, early + .027f)
            val tail = t.during(late - .024f, late + .03f)
            if (head > tail) stream(lip, target, hue, time, tail, head, 6.6f - 4.8f * tail)
        }
        bottles.getOrNull(id)?.let { bottle ->
            val angle = 19f - approach * (if (dose) 84f else 49f) + 52f * retreat
            val shift = 1f - approach + retreat
            val size = if (dose) .92f else 1.7f
            withTransform({
                translate(lip.x + 540f * shift.pow(2), lip.y + shift * 37f)
                rotate(angle, Offset.Zero)
                scale(size, size, Offset.Zero)
            }) { drawImage(bottle, Offset(-16f, -65f)) }
        }
        if (measured && jigger != null) {
            val ready = t.during(.418f, .575f)
            val finish = t.during(.77f, .954f)
            val turn = ready * (1f - finish)
            val retreatLeft = 1f - t.during(0f, .155f) + t.during(.852f, 1f)
            // A short downward roll followed by a slower recovery, without the unsupported whiplash.
            val wrist = sin(t.during(.69f, .84f) * PI.toFloat())
            val angle = 112f * turn + wrist * 8f
            val at = Offset(70f + 149f * turn - 232f * retreatLeft,
                rim - 76f - 25f * sin(turn * PI.toFloat()) + wrist * 6f)
            val lipAngle = angle * PI.toFloat() / 180f
            val start = at + Offset(cos(lipAngle), sin(lipAngle)) * 30f
            val head = t.during(.519f, .588f)
            val tail = t.during(.746f, .812f)
            if (head > tail) stream(start, Offset(235f, level), hue, time, tail, head, 7.2f - 4f * tail)
            withTransform({
                translate(at.x, at.y)
                rotate(angle, Offset.Zero)
                scale(.54f, .54f, Offset.Zero)
                translate(-78f, -30f)
            }) {
                drawPath(outline, whiteInk)
                clipPath(outline) { drawImage(jigger) }
                val filled = t.during(.22f, .43f) * (1f - t.during(.52f, .67f))
                if (filled > 0f) drawOval(hue.copy(alpha = .87f * filled), Offset(30f, 20f),
                    Size(97f, 23f), style = Fill)
                drawOval(sepia.copy(alpha = .63f), Offset(24f, 14f), Size(108f, 30f), style = Stroke(2f))
            }
        }
    }

    private fun DrawScope.drop(t: Float, begin: Float, lip: Offset, level: Float, hue: Color) {
        val life = ((t - begin) / .106f).coerceIn(0f, 1f)
        if (life <= 0f || life >= 1f) return
        val point = Offset(lip.x - 6 * life, lip.y.mixTo(level, life * life))
        drawOval(sepia.copy(alpha = .68f), point - Offset(4f, 6f), Size(8f, 12f))
        drawOval(hue, point - Offset(3f, 4f), Size(6f, 9f))
        drawCircle(whiteInk, 1.3f, point - Offset(.8f, 2f))
    }

    fun coffee(scope: DrawScope, time: Float) = with(scope) {
        espresso?.let {
            drawImage(it, dstOffset = IntOffset(65, 64), dstSize = IntSize(350, 350), filterQuality = FilterQuality.Medium)
        }
        for (i in 0..3) {
            val t = (time * .47f + i * .23f) % 1f
            val center = Offset(185f + i * 27f, 128f - t * 123f)
            val path = Path().apply {
                moveTo(center.x, center.y)
                relativeCubicTo(-26f, -30f, 32f, -40f, 12f, -72f)
            }
            drawPath(path, sepia.copy(alpha = .25f * sin(t * PI.toFloat())), style = Stroke(2f, cap = StrokeCap.Round))
        }
    }

}

internal class FizzHead(private val foam: ImageBitmap) {
    private val crown = Path().apply {
        moveTo(38f, 182f)
        cubicTo(31f, 69f, 44f, 25f, 140f, 31f)
        cubicTo(224f, 31f, 248f, 46f, 240f, 181f)
        cubicTo(245f, 232f, 39f, 231f, 38f, 182f)
        close()
    }

    /** Growth follows the last pour of soda. The front edge hides the submerged end of the straw. */
    fun draw(scope: DrawScope, p: GlassProfile, amount: Float, straw: Float, fill: Float) = with(scope) {
        if (amount <= .002f) return@with
        val height = amount * 95f
        val foundation = p.rim.mixTo(p.level(fill), 1f - smooth(amount * 2.9f))
        val point = Offset(240f + p.radius * .69f, foundation - height * .81f)
        if (straw > 0f) {
            val low = point + Offset(15f, -179f) * (1 - straw)
            val high = low + Offset(9f, -78f)
            drawLine(crystal, high, low, 5.3f, StrokeCap.Round)
            drawLine(whiteInk.copy(alpha = .61f), high, low, 1.4f)
        }
        withTransform({
            translate(240f, foundation)
            scale((p.radius - 3f) / 101f, (.1f + height / 159f), Offset.Zero)
            translate(-140f, -182f)
        }) {
            clipPath(crown) { drawImage(foam, alpha = smooth(amount * 4f), filterQuality = FilterQuality.Medium) }
        }
    }
}
