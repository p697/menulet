package com.ziweiliu.xiaojiudan.ui.art

import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import com.ziweiliu.xiaojiudan.ui.coast.coastBitmap
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlin.math.*

/** The beam pivots around the central rivet. Neither hanging pan rotates with it. */
internal object BalanceGeometry {
    val pivot = Offset(129f, 42f)
    fun degrees(verdict: TasteFix.Verdict?): Float = when (verdict) {
        TasteFix.Verdict.tooSweet -> 10f
        TasteFix.Verdict.tooStrong, TasteFix.Verdict.tooSour -> -10f
        else -> 0f
    }
    fun suspension(degrees: Float, arm: Int): Offset {
        val radians = degrees * PI.toFloat() / 180f
        return pivot + Offset(cos(radians), sin(radians)) * (88f * arm)
    }
}

private data class Pairing(val citrus: String?, val spirit: String?) {
    fun measuresStrength(choice: TasteFix.Verdict?) = citrus == null || choice == TasteFix.Verdict.tooStrong

    companion object {
        fun from(taste: FollowTaste, plan: FollowPlan): Pairing {
            val juice = (taste.fixes.firstOrNull { it.verdict == TasteFix.Verdict.tooSweet }?.remedy as? TasteFix.Remedy.Add)?.ingredient
            val fruit = juice?.let {
                val ancestors = plan.catalog.lineage(it)
                when {
                    "lime_juice" in ancestors -> "i12.webp"
                    "grapefruit_juice" in ancestors -> "i24.webp"
                    else -> "i13.webp"
                }
            }
            val bottle = if (taste.fixes.none { it.verdict == TasteFix.Verdict.tooStrong }) null else {
                val spirit = plan.snapshot.recipe.items.firstOrNull { plan.catalog[it.ingredient]?.kind == IngredientKind.spirit }
                    ?.ingredient ?: plan.snapshot.recipe.items.firstOrNull { plan.catalog.containsAlcohol(it.ingredient) }?.ingredient
                val motif = spirit?.let(plan.catalog::lineage)?.firstNotNullOfOrNull(CoastArt::motif)
                if (motif != null && motif in 0..7) "i$motif.webp" else "i1.webp"
            }
            return Pairing(fruit, bottle)
        }
    }
}

@Composable internal fun TasteBalance(taste: FollowTaste, plan: FollowPlan, selection: TasteFix.Verdict?, modifier: Modifier) {
    val motion = rememberMotionAllowed()
    val art = remember(taste, plan) { Pairing.from(taste, plan) }
    val fruit = coastBitmap(art.citrus?.let { "Coast/$it" }, 2)
    val sugar = coastBitmap(art.citrus?.let { "Coast/tool-sugarCube.webp" }, 2)
    val bottle = coastBitmap(art.spirit?.let { "Coast/$it" }, 2)
    val ice = coastBitmap(art.spirit?.let { "Coast/i19.webp" }, 2)
    val strength = art.measuresStrength(selection)
    val turn = animateFloatAsState(BalanceGeometry.degrees(selection),
        if (motion) spring(dampingRatio = .61f, stiffness = 245f) else snap(), label = "balance")
    val blend = animateFloatAsState(if (strength) 1f else 0f, if (motion) tween(220) else snap(), label = "flavour")
    val dark = LocalInk.current.night
    val painter = remember(dark) { BalancePlate(dark) }
    Canvas(modifier.aspectRatio(258f / 164f).testTag(if (strength) "taste.balance.strength" else "taste.balance.citrus")) {
        val factor = min(size.width / 258f, size.height / 164f)
        withTransform({
            translate((size.width - 258f * factor) / 2, (size.height - 164f * factor) / 2)
            scale(factor, factor, Offset.Zero)
        }) {
            painter.draw(this, turn.value, blend.value, fruit, sugar, bottle, ice)
        }
    }
}

/** Static pen work and pigments are prepared once. Only two suspension points move on each draw. */
private class BalancePlate(dark: Boolean) {
    private val umber = if (dark) Color(0xFFDEB779) else Color(0xFF613B21)
    private val deep = Color(0xFF58351D)
    private val ochre = Color(0xFFBB7B28)
    private val light = Color(0xFFFFECB4)
    private val patina = Color(0xFF735432)
    private val brass = listOf(Color(0xFF86511F), Color(0xFFE9B65D), light, Color(0xFFD39837), Color(0xFF794724))
    private val post = Brush.horizontalGradient(brass, 122f, 136f)
    private val body = Brush.verticalGradient(brass, 37f, 47f)
    private val pan = Brush.verticalGradient(listOf(Color(0xFFFCE09A), Color(0xFFC47E2E), Color(0xFF71421D)), 69f, 82f)
    private val foot = Brush.horizontalGradient(brass, 93f, 166f)
    private val washed = Brush.radialGradient(listOf(umber.copy(alpha = .19f), umber.copy(alpha = 0f)), Offset(129f, 146f), 57f)
    private val edge = Stroke(.89f, cap = StrokeCap.Round, join = StrokeJoin.Round)
    private val chain = PathEffect.dashPathEffect(floatArrayOf(1f, 1.7f))
    private val pillar = Path().apply {
        moveTo(124f, 43f)
        cubicTo(128f, 68f, 127f, 97f, 123f, 118f)
        quadraticTo(116f, 125f, 124f, 128f)
        quadraticTo(121f, 137f, 99f, 139f)
        lineTo(99f, 144f)
        quadraticTo(127f, 150f, 159f, 144f)
        lineTo(159f, 139f)
        quadraticTo(137f, 136f, 134f, 128f)
        quadraticTo(142f, 126f, 135f, 118f)
        cubicTo(131f, 93f, 131f, 64f, 134f, 43f)
        close()
    }
    private val arm = Path().apply {
        moveTo(41f, 40f)
        cubicTo(67f, 46f, 103f, 38f, 129f, 36f)
        cubicTo(161f, 40f, 184f, 45f, 217f, 40f)
        lineTo(217f, 44f)
        quadraticTo(190f, 49f, 129f, 47f)
        quadraticTo(70f, 48f, 41f, 44f)
        close()
    }
    private val bowl = Path().apply {
        moveTo(-35f, 68f)
        cubicTo(-28f, 85f, 25f, 87f, 35f, 68f)
        quadraticTo(2f, 74f, -35f, 68f)
        close()
    }
    private val needle = Path().apply {
        moveTo(126f, 41f); lineTo(129f, 8f); lineTo(132f, 41f); close()
    }
    private val collars = floatArrayOf(52f, 57f, 116f, 128f)
    private val linework = InkGeometry.outline(listOf(
        InkShapes.line(Offset(36f, 148f), Offset(215f, 148f)),
        InkShapes.line(Offset(74f, 150f), Offset(170f, 151f)),
        InkShapes.line(Offset(112f, 154f), Offset(176f, 153f))
    ), Pen(.6f, .95f, 36f, 8f, .5f, .3f), 186)
    private val engraved = InkGeometry.outline(listOf(
        InkShapes.line(Offset(46f, 43f), Offset(91f, 44f)),
        InkShapes.line(Offset(101f, 42f), Offset(127f, 40f)),
        InkShapes.line(Offset(141f, 41f), Offset(186f, 45f)),
        InkShapes.line(Offset(191f, 44f), Offset(214f, 43f))
    ), Pen(.99f, .77f, 17f, 2f, .5f, .28f), 37)
    private val streaks = InkGeometry.outline((0..17).map { index ->
        val x = -26f + index * 3f
        InkShapes.line(Offset(x, 72f), Offset(x + 2, 79f - x * x / 140f))
    }, Pen(.65f, .36f, 4f, 1f, .3f, .25f), 507)

    fun draw(scope: DrawScope, angle: Float, contrast: Float, citrus: ImageBitmap?, sugar: ImageBitmap?,
             drink: ImageBitmap?, ice: ImageBitmap?) = with(scope) {
        scale(1.47f, .21f, Offset(129f, 146f)) { drawCircle(washed, 57f, Offset(129f, 146f)) }
        drawPath(linework, umber.copy(alpha = .4f))
        drawOval(foot, Offset(93f, 137f), Size(72f, 12f))
        drawOval(umber, Offset(93f, 137f), Size(72f, 12f), style = edge)
        drawPath(pillar, post)
        drawPath(pillar, umber, style = edge)
        drawOval(foot, Offset(99f, 134f), Size(60f, 10f))
        drawOval(deep, Offset(99f, 134f), Size(60f, 10f), style = edge)
        drawOval(light.copy(alpha = .86f), Offset(105f, 135f), Size(42f, 6f), style = edge)
        for (y in collars) {
            drawOval(post, Offset(120.8f, y), Size(16.4f, 4.6f))
            drawOval(deep, Offset(120.8f, y), Size(16.4f, 4.6f), style = edge)
        }
        drawArc(umber, 224f, 92f, false, Offset(99f, 12f), Size(60f, 60f), style = edge)
        for (n in -5..5) {
            val rad = n * .146f
            val direction = Offset(sin(rad), -cos(rad))
            drawLine(umber, BalanceGeometry.pivot + direction * (if (n % 5 == 0) 24f else 27f),
                BalanceGeometry.pivot + direction * 31f, if (n % 5 == 0) 1.1f else .63f)
        }
        rotate(angle, BalanceGeometry.pivot) {
            drawPath(needle, ochre)
            drawPath(needle, deep, style = edge)
            drawPath(arm, body)
            drawPath(arm, umber, style = edge)
            drawPath(engraved, light)
        }
        stud(129f, 42f, 7f)
        for (side in -1..1 step 2) {
            val attachment = BalanceGeometry.suspension(angle, side)
            translate(attachment.x, attachment.y) {
                val left = side == -1
                drawLine(patina.copy(alpha = .68f), Offset(0f, 2f), Offset(1f, 68f), .78f)
                drawOval(ochre, Offset(-35f, 64.2f), Size(70f, 7.9f))
                drawOval(deep, Offset(-35f, 64.2f), Size(70f, 7.9f), style = edge)
                drawOval(light, Offset(-32f, 65f), Size(64f, 5f))
                drawOval(deep.copy(alpha = .36f), Offset(-24f, 66f), Size(48f, 4f))
                if (left) {
                    // The fruit and ice plates include a paper shadow below the actual contact edge.
                    translate(0f, 2.5f) { objectOnPan(citrus, 57f, 50f, 1f - contrast) }
                    translate(-1f, 0f) { objectOnPan(drink, 34f, 53f, contrast) }
                } else {
                    translate(7f, .85f) { objectOnPan(sugar, 34f, 34f, 1f - contrast) }
                    translate(-10f, 2f) { objectOnPan(sugar, 31f, 31f, 1f - contrast) }
                    translate(0f, 6f) { objectOnPan(ice, 61f, 56f, contrast) }
                }
                drawPath(bowl, pan)
                drawPath(streaks, deep.copy(alpha = .55f))
                drawPath(bowl, umber, style = edge)
                drawArc(light, 3f, 174f, false, Offset(-34f, 65f), Size(68f, 7f), style = edge)
                for (sign in -1..1 step 2) {
                    val end = Offset(31f * sign, 69f)
                    val eye = Offset(sign * 2.4f, 5f)
                    drawLine(umber, eye, end, 1.07f)
                    drawLine(light, eye + Offset(.3f, 0f), end + Offset(.38f, 0f), .66f, pathEffect = chain)
                    stud(end.x, end.y, 1.95f)
                }
                drawCircle(umber, 3f, Offset(0f, 4f), style = edge)
                stud(0f, 0f, 3.4f)
            }
        }
    }

    private fun DrawScope.stud(x: Float, y: Float, r: Float) {
        drawCircle(ochre, r, Offset(x, y))
        drawCircle(deep, r, Offset(x, y), style = edge)
        drawCircle(light, r * .55f, Offset(x, y))
        drawCircle(deep, r * .32f, Offset(x, y))
        drawCircle(light, r * .17f, Offset(x - r * .36f, y - r * .29f))
    }

    private fun DrawScope.objectOnPan(image: ImageBitmap?, width: Float, height: Float, opacity: Float) {
        if (image == null || opacity <= 0f) return
        val scale = min(width / image.width, height / image.height)
        val w = (image.width * scale).roundToInt()
        val h = (image.height * scale).roundToInt()
        drawImage(image, dstOffset = IntOffset(-w / 2, 71 - h), dstSize = IntSize(w, h),
            alpha = opacity, filterQuality = FilterQuality.Medium)
    }
}
