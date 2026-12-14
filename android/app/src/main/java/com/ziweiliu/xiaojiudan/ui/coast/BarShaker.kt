package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.ziweiliu.xiaojiudan.ui.art.mix
import kotlin.math.*

internal data class TinPose(val position: Offset, val inertia: Offset)

/** A shallow lag on the tin and a slower one on the ice. At rest the liquid levels out. */
internal class TinMotion {
    private var vessel = Offset.Zero
    private var contents = Offset.Zero
    fun sample(target: Offset, seconds: Float): TinPose {
        vessel += (target - vessel) * (1f - exp(-seconds / .041f))
        contents += (vessel - contents) * (1f - exp(-seconds / .105f))
        return TinPose(vessel, contents - vessel)
    }
}

/** Separate Metal projections for tin, cap and open strainer, with liquid and ice clipped to the body. */
internal class Shaker(private val body: ImageBitmap, private val lid: ImageBitmap, private val open: ImageBitmap) {
    private fun wall(bottom: Float) = Path().apply {
        moveTo(-104f, 0f)
        cubicTo(-94f, -52f, 95f, -51f, 104f, 0f)
        cubicTo(116f, 139f, 88f, 245f, 68f, bottom)
        cubicTo(45f, bottom + 39f, -55f, bottom + 32f, -68f, bottom)
        cubicTo(-90f, 233f, -116f, 122f, -104f, 0f)
        close()
    }
    private val outline = wall(304f)
    private val interior = wall(289f)
    private val factor = .764f
    fun draw(
        scope: DrawScope, p: GlassProfile, f: BarFrame, fill: Float, color: Color,
        frost: ImageBitmap?, bottle: ImageBitmap?, spirit: Color, servedFill: Float, pouringAt: Float? = null,
    ) = with(scope) {
        val step = if (f.motion == Motion.Shake) f.phase else 0f
        val close = smooth((step - .10f) / .10f)
        val shake = smooth((step - .19f) / .08f) * (1f - smooth((step - .50f) / .12f))
        val lift = smooth((step - .57f) / .11f)
        val tip = smooth((step - .63f) / .15f)
        val release = smooth((step - .76f) / .14f)
        val out = smooth((step - .92f) / .08f)
        val angle = f.laps * 6.283185f
        val hand = f.hand
        val angleLag = hand?.inertia?.x ?: -sin(angle - .37f)
        val roll = if (hand == null) -37f * shake + 9f * shake * angleLag - 119f * tip
            else (-23f + 9f * hand.position.x + 13f * angleLag) * shake - 119f * tip
        val shift = cos(angle) * shake
        val displacement = if (hand == null) Offset(-75f * shake + 41f * shift, 24f * shift)
            else hand.position * smooth(step / .16f) * (1f - smooth((step - .42f) / .19f))
        val pivot = Offset(240f + (if (hand == null) displacement.x else displacement.x * 65f - 25f * shake) + 147f * tip + 380f * out,
            166f + displacement.y * (if (hand == null) 1f else 39f) - 20f * shake + (p.rim - 284f) * tip - out * 40f)
        val y = 282f - fill.coerceIn(0f, .93f) * (1f - release) * 191f
        val start = pivot + Offset(sin(roll * .01745329f), -cos(roll * .01745329f)) * (151f * factor)
        if (step in 0.735f..0.945f) {
            val head = smooth((step - .735f) / .065f)
            val tail = smooth((step - .89f) / .055f)
            if (head > tail) stream(start, Offset(235f, pouringAt ?: p.level(servedFill * release)), color, f.time, tail, head, 9f - tail * 4)
        }
        drawOval(sepia.copy(alpha = (.13f - .09f * shake) * (1 - tip)),
            Offset(157f, 405f), Size(171f, 23f))
        withTransform({
            translate(pivot.x, pivot.y)
            rotate(roll, Offset.Zero)
            scale(factor, factor, Offset.Zero)
        }) {
            drawPath(outline, whiteInk.copy(alpha = .68f))
            clipPath(interior) {
                // The free surface lags the shaker; it levels while the tin comes to rest.
                val lean = (-roll * .82f + (hand?.inertia?.x ?: sin(angle - .30f)) * shake * 14f)
                if (fill > .001f && release < 1f) rotate(lean, Offset(0f, 158f)) {
                    val wave = y + 18f * shake * (hand?.inertia?.y ?: sin(angle - .71f))
                    val liquid = color.mix(whiteInk, .15f)
                    drawRect(Brush.verticalGradient(listOf(liquid.copy(alpha = .65f), color.copy(alpha = .85f)), wave, 365f),
                        Offset(-278f, wave), Size(556f, 422f))
                    drawOval(whiteInk.copy(alpha = .37f), Offset(-114f, wave - 26), Size(228f, 52f))
                    drawOval(sepia.copy(alpha = .49f), Offset(-114f, wave - 26), Size(228f, 52f), style = Stroke(1.3f))
                }
                if (frost != null && step > 0f) {
                    repeat(5) { i ->
                        val fall = smooth((step - .012f * i) / .103f)
                        val drag = if (hand == null) cos(angle - .64f * i)
                            else hand.inertia.y * .72f + hand.inertia.x * cos(i * 1.2f) * .48f
                        val slosh = (48f + 10f * i) * shake * drag
                        val x = (i % 2 * 2 - 1) * (39f - i * 5f) - 34f * tip
                        val iy = ((255f - i * 27f) * fall + slosh) * (1 - .65f * tip)
                        val center = Offset(x, iy)
                        rotate(i * 53f + slosh, center) {
                            drawImage(frost, srcOffset = IntOffset(56, 188), srcSize = IntSize(146, 121),
                                dstOffset = IntOffset(x.toInt() - 46, iy.toInt() - 41), dstSize = IntSize(92, 82),
                                alpha = fall * .74f, filterQuality = FilterQuality.Medium)
                        }
                    }
                }
            }
            clipPath(outline) { drawImage(body, Offset(-120f, -56f)) }
            drawPath(outline, crystal.copy(alpha = .58f), style = Stroke(1.46f))
            if (lift > 0f) drawImage(open, Offset(-120f, -186f), alpha = lift)
            if (close > 0f && lift < 1f) drawImage(lid, Offset(-120f, -242f - 95f * (1 - close) - 41f * lift),
                alpha = close * (1 - lift))
        }
        if (f.motion == Motion.Pour) pour(p, f, pivot.y + y * factor, spirit, bottle, pivot.y)
    }
}

@Composable internal fun rememberShaker(): Shaker? {
    val body = coastBitmap("CoastBar/shaker.jpg")
    val lid = coastBitmap("CoastBar/top.jpg")
    val open = coastBitmap("CoastBar/strainer.jpg")
    return remember(body, lid, open) { if (body == null || lid == null || open == null) null else Shaker(body, lid, open) }
}
