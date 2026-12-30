package com.ziweiliu.xiaojiudan.ui.paint

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.Ice
import com.ziweiliu.xiaojiudan.core.PaintDrink
import com.ziweiliu.xiaojiudan.core.PaintRandom
import com.ziweiliu.xiaojiudan.core.Pigment
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

internal val Pigment.color get() = Color(r.toFloat(), g.toFloat(), b.toFloat())

/**
 * A stroke of paint, as long as its measure. What has gone into the glass has left the brush: `left` is how much is still on
 * it, asked again as the stroke is drawn.
 */
@Composable internal fun PaintStroke(color: Pigment, seed: Int, modifier: Modifier, left: () -> Float = { 1f }) {
    val ink = LocalInk.current
    Spacer(modifier.clearAndSetSemantics { }.drawWithCache {
        val own = (seed * 7_919L + 17).toULong(); val clear = color.low > .82
        val deep = color.mix(Pigment(0.0, 0.0, 0.0), .22).color; val paint = color.color; val water = ink.inkFaint
        val shape = strokeShape(own, size, density)
        // Loaded where it lands, spent where it lifts.
        val load = Brush.horizontalGradient(0f to paint.copy(alpha = .98f), .45f to paint.copy(alpha = .80f), 1f to paint.copy(alpha = .62f))
        val d = density; val w = size.width; val h = size.height
        fun DrawScope.brush() {
            val random = PaintRandom(own)
            fun next() = random.next().toFloat()
            if (clear && !ink.night) drawPath(shape, water.copy(alpha = .13f)) else drawPath(shape, load)
            clipPath(shape) {
                // Paint runs to the lower edge and gathers in pools.
                if (!clear) {
                    drawRect(deep.copy(alpha = .20f), Offset(0f, h * .6f), Size(w, h * .4f))
                    repeat(max(1, (w / d / 60).toInt())) {
                        val wide = (14 + 34 * next()) * d
                        drawOval(deep.copy(alpha = .13f), Offset((w - wide) * next(), h * .2f), Size(wide, h))
                    }
                }
                // The hairs part as it dries.
                if (w > 34 * d) for (hair in 0 until 5) {
                    val from = w * (.55f + .32f * next()); val y = h * (.16f + .16f * hair + .06f * next())
                    val to = Offset(min(w, from + w * (.10f + .4f * next())), y + (next() - .5f) * 1.4f * d)
                    drawLine(Color.Black.copy(alpha = .5f + .4f * next()), Offset(from, y), to, (.4f + .7f * next()) * d, StrokeCap.Round, blendMode = BlendMode.DstOut)
                }
            }
            // A clear one leaves only the mark of its water.
            if (clear && !ink.night) drawPath(shape, water.copy(alpha = .75f), style = Stroke(.7f * d))
        }
        val whole = Rect(Offset.Zero, size)
        fun DrawScope.layer(alpha: Float) = drawIntoCanvas { canvas ->
            canvas.saveLayer(whole, Paint().also { it.alpha = alpha }); brush(); canvas.restore()
        }
        onDrawBehind {
            val kept = left().coerceIn(0f, 1f) * w
            scale(if (layoutDirection == LayoutDirection.Rtl) -1f else 1f, 1f) {
                if (kept > 0) clipRect(right = kept) { layer(1f) }
                // The brush leaves a dry trace where its paint was.
                if (kept < w) clipRect(left = kept) { layer(.14f) }
            }
        }
    })
}

private fun strokeShape(seed: ULong, size: Size, density: Float): Path {
    val random = PaintRandom(seed); val h = size.height; val middle = h / 2; val steps = max(3, (size.width / density / 13).toInt())
    val top = ArrayList<Offset>(); val bottom = ArrayList<Offset>()
    for (i in 0..steps) {
        val t = i.toFloat() / steps; val x = size.width * t
        // The brush lands full, thins as it travels and lifts off ragged.
        val press = .96f - .46f * t + .12f * sin(t * 9 + (seed % 7uL).toFloat())
        top += Offset(x, middle - h * .5f * press * (.82f + .3f * random.next().toFloat()))
        bottom += Offset(x, middle + h * .5f * press * (.86f + .28f * random.next().toFloat()))
    }
    return Path().apply {
        moveTo(h * .12f, middle)
        fun run(points: List<Offset>, end: Offset) = points.forEachIndexed { i, point ->
            val next = points.getOrElse(i + 1) { end }
            quadraticTo(point.x, point.y, (point.x + next.x) / 2, (point.y + next.y) / 2)
        }
        run(top, Offset(size.width, middle - h * .05f)); run(bottom.asReversed(), Offset(0f, middle))
        close()
    }
}

/** How much of paint `index` is still on the brush. A glass that is full puts the paint back. */
@Composable private fun paintLeft(stage: PaintStage?, drink: PaintDrink): (Int) -> Float {
    val here = stage?.takeIf { it.drink?.id == drink.id } ?: return { 1f }
    val full by remember(here) { derivedStateOf { here.poured >= 1 } }
    val back by animateFloatAsState(if (full) 1f else 0f, tween(500), label = "brush")
    return { index -> here.poured.let { if (it < 1) 1 - drink.share(index, it).toFloat() else back } }
}

/** One ingredient's paint, as long as its measure beside the longest. */
@Composable internal fun PaintMeasure(stage: PaintStage?, drink: PaintDrink, index: Int, share: Float, modifier: Modifier = Modifier) {
    val left = paintLeft(stage, drink)
    PaintStroke(drink.paints[index].color, index + drink.id.length, modifier.fillMaxWidth(share.coerceIn(.045f, 1f)).height(11.dp)) { left(index) }
}

/** The whole recipe as one line: its ice, its paints, each as wide as its part, and what goes on last. */
@Composable internal fun PaintBar(stage: PaintStage, drink: PaintDrink, modifier: Modifier = Modifier) {
    val left = paintLeft(stage, drink)
    val here = stage.drink?.id == drink.id
    val full by remember(stage) { derivedStateOf { stage.poured >= 1 } }
    val ice = animateFloatAsState(if (!here || full || stage.hasIceWaiting) 1f else .3f, tween(300), label = "ice")
    val fruit = animateFloatAsState(if (stage.isGarnishing) .3f else 1f, tween(300), label = "fruit")
    Row(modifier.fillMaxWidth().height(20.dp).clearAndSetSemantics { }, horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        if (drink.hasIce) IceMark(drink.iceKind, Modifier.size(19.dp).graphicsLayer { alpha = ice.value })
        Row(Modifier.weight(1f).height(11.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            drink.paints.forEachIndexed { index, paint ->
                PaintStroke(paint.color, index + drink.id.length, Modifier.weight(max(paint.volume, 3.0).toFloat()).fillMaxHeight()) { left(index) }
            }
        }
        if (here && stage.fruit.isNotEmpty()) Row(Modifier.graphicsLayer { alpha = fruit.value }, horizontalArrangement = Arrangement.spacedBy(3.dp), verticalAlignment = Alignment.CenterVertically) {
            stage.fruit.forEach { piece ->
                val k = min(22f / piece.width, 20f / piece.height)
                Image(piece, null, Modifier.size((piece.width * k).dp, (piece.height * k).dp), filterQuality = FilterQuality.High)
            }
        }
    }
}

/** The ice of a drink, small enough for a line of text (iOS `IceMark`). */
@Composable private fun IceMark(kind: Ice, modifier: Modifier) {
    val ink = LocalInk.current
    Spacer(modifier.drawBehind {
        val line = ink.inkSoft; val fill = if (ink.night) Color.White.copy(alpha = .16f) else Color(.86f, .90f, .91f, .7f)
        fun lump(x: Float, y: Float, side: Float, angle: Float) = translate(x, y) {
            rotate(angle, Offset.Zero) {
                val corner = Offset(-side / 2, -side / 2); val round = CornerRadius(if (kind == Ice.sphere) side / 2 else side * .24f)
                drawRoundRect(fill, corner, Size(side, side), round)
                drawRoundRect(line.copy(alpha = .75f), corner, Size(side, side), round, Stroke(.9f * density))
                drawLine(line.copy(alpha = .45f), Offset(-side * .22f, -side * .20f), Offset(side * .12f, -side * .24f), .8f * density, StrokeCap.Round)
            }
        }
        val side = size.minDimension
        if (kind == Ice.crushed) {
            lump(side * .28f, side * .64f, side * .42f, -14f)
            lump(side * .72f, side * .70f, side * .38f, 20f)
            lump(side * .52f, side * .27f, side * .36f, 8f)
        } else lump(side / 2, side / 2, side * .74f, if (kind == Ice.sphere) 0f else -12f)
    })
}
