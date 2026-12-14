package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.ui.ink.PaperGrain
import kotlin.math.*
import kotlin.random.Random

/** A warm, deckle-edged order slip behind the words. Leave the portrait half outside the paper. */
internal fun Modifier.orderSlip(portrait: Dp) = drawWithCache {
    val overlap = portrait.toPx() * .42f
    val leading = if (layoutDirection == LayoutDirection.Ltr) overlap else 0f
    val trailing = if (layoutDirection == LayoutDirection.Rtl) size.width - overlap else size.width
    val left = leading + 1.dp.toPx()
    val right = max(left + 1f, trailing - 1.dp.toPx())
    val top = 2.dp.toPx()
    val bottom = size.height - 2.dp.toPx()
    val random = Random(3746)
    val step = 4.5.dp.toPx()
    val edge = Path().apply {
        moveTo(left + 1.dp.toPx(), top)
        fun fibre(from: Offset, to: Offset) {
            val length = (to - from).getDistance()
            val count = ceil(length / step).toInt().coerceIn(2, 136)
            val normal = Offset(from.y - to.y, to.x - from.x) / max(1f, length)
            for (i in 1..count) {
                val t = i / count.toFloat()
                val wear = .75f * sin(t * 9.1f) + (random.nextFloat() - .5f) * 1.9f
                val point = from + (to - from) * t + normal * (wear * density)
                lineTo(point.x, point.y)
            }
        }
        fibre(Offset(left, top), Offset(right, top))
        fibre(Offset(right, top), Offset(right, bottom))
        fibre(Offset(right, bottom), Offset(left, bottom))
        fibre(Offset(left, bottom), Offset(left, top))
        close()
    }
    val paper = Brush.linearGradient(listOf(Color(0xFFF9EACB), Color(0xFFFFFBEE),
        Color(0xFFFFF7E5), Color(0xFFFAEDCE)))
    val grain = PaperGrain.brush(false, density)
    onDrawBehind {
        translate(.6.dp.toPx(), 1.5.dp.toPx()) { drawPath(edge, sepia.copy(alpha = .17f)) }
        drawPath(edge, paper)
        drawPath(edge, grain, alpha = .22f, blendMode = BlendMode.Multiply)
        drawPath(edge, sepia.copy(alpha = .27f), style = Stroke(.45.dp.toPx()))
    }
}

/** The gold line is the intended dose. A manual pour leaves headroom to show an overshoot. */
@Composable internal fun MeasureLine(session: BarSession, action: BarAction, compact: Boolean = false) {
    Canvas(Modifier.width(if (compact) 160.dp else 185.dp).height(if (compact) 5.dp else 9.dp)) {
        val held = action.touch?.let { it.seconds >= .28f } == true
        val ratio = (session.pouring / action.measure).coerceAtLeast(0.0).toFloat()
        val target = size.width * if (held) .78f else 1f
        val y = size.height * .5f
        val thickness = if (compact) 2.dp.toPx() else 3.dp.toPx()
        val stop = (target * ratio).coerceAtMost(size.width)
        drawLine(brass.copy(alpha = .29f), Offset(0f, y), Offset(size.width, y), thickness, StrokeCap.Round)
        if (held) {
            drawRect(pine.copy(alpha = .14f), Offset(target * .88f, 0f), Size(target * .24f, size.height))
        }
        val ink = when {
            held && ratio > 1.12f -> rust
            ratio >= .88f -> pine
            else -> brass
        }
        drawLine(ink, Offset(0f, y), Offset(stop, y), thickness, StrokeCap.Round)
        drawLine(Color(0xFFB17420), Offset(target, 0f), Offset(target, size.height), 1.65.dp.toPx(), StrokeCap.Round)
    }
}
