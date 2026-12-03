package com.ziweiliu.xiaojiudan.ui.ink

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.layout.AlignmentLine
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import kotlin.math.max
import kotlin.math.min

/** Draws `geometry` (in px for the given size) as a hand-inked stroke, revealed up to `progress`. */
fun Modifier.inkStroke(pen: Pen, seed: Long, color: Color, progress: Float = 1f, geometry: Density.(Size) -> List<Polyline>): Modifier =
    drawWithCache {
        val path = if (progress <= 0f) Path() else InkGeometry.outline(geometry(size), pen.scaled(density), seed, progress)
        onDrawBehind { drawPath(path, color) }
    }

/** A loose pen circle drawn around its content: the app's "selected" mark. */
@Composable fun HandCircle(modifier: Modifier = Modifier, progress: Float = 1f, color: Color? = null, seed: Long = 3) {
    Spacer(modifier.inkStroke(Pen(1.7f, .9f, 40f, 8f, 0f, .3f), seed, color ?: LocalInk.current.ink, progress) {
        listOf(InkShapes.looseCircle(it.width, it.height))
    })
}

/** Hand-drawn tick. */
@Composable fun HandCheck(modifier: Modifier = Modifier, color: Color? = null, progress: Float = 1f) {
    Spacer(modifier.inkStroke(Pen(1.9f, .3f, 46f, 4f, .6f, .2f), 11, color ?: LocalInk.current.ink, progress) { (w, h) ->
        val first = InkShapes.quad(Offset(w * .08f, h * .55f), Offset(w * .28f, h * .7f), Offset(w * .38f, h * .92f))
        val second = InkShapes.quad(Offset(w * .38f, h * .92f), Offset(w * .55f, h * .35f), Offset(w * .96f, h * .06f))
        listOf(Polyline(first + second.drop(1)))
    })
}

/** Wavy hand-drawn rule between sections. */
@Composable fun HandRule(modifier: Modifier = Modifier, seed: Long = 5, color: Color? = null) {
    Spacer(modifier.fillMaxWidth().height(6.dp).inkStroke(Pen(1.1f, .8f, 70f, 10f, 0f, .25f), seed, color ?: LocalInk.current.ink) { (w, h) ->
        listOf(InkShapes.line(Offset(0f, h / 2), Offset(w, h / 2)))
    })
}

/** Menu-style dotted leader that fills the space between a name and its value. */
@Composable fun LeaderDots(modifier: Modifier = Modifier) {
    val faint = LocalInk.current.inkFaint
    Canvas(modifier.height(6.dp).clearAndSetSemantics { }) {
        val random = InkRandom(9)
        val step = 6.dp.toPx()
        var x = 2.dp.toPx()
        while (x < size.width - 2.dp.toPx()) {
            val r = random.value(.7f, 1.05f) * density
            drawCircle(faint, r, Offset(x, size.height / 2 + random.value(-.3f, .3f) * density))
            x += step
        }
    }
}

/**
 * `leading` … dotted leader … `trailing`, on one shared baseline, filling the width: the trailing value never wraps,
 * the leading part wraps if it must and keeps room for at least a few dots.
 */
@Composable fun LeaderLine(modifier: Modifier = Modifier, leading: @Composable () -> Unit, trailing: @Composable () -> Unit) {
    Layout({ Box { leading() }; Box { trailing() }; LeaderDots() }, modifier) { measurables, constraints ->
        val gap = 7.dp.roundToPx(); val minLeader = 10.dp.roundToPx()
        val end = measurables[1].measure(Constraints(maxWidth = constraints.maxWidth))
        val start = measurables[0].measure(Constraints(maxWidth = (constraints.maxWidth - end.width - gap * 2 - minLeader).coerceAtLeast(0)))
        val dots = measurables[2].measure(Constraints.fixedWidth((constraints.maxWidth - start.width - end.width - gap * 2).coerceAtLeast(0)))
        fun Placeable.baseline() = get(FirstBaseline).takeIf { it != AlignmentLine.Unspecified } ?: height
        val baseline = max(start.baseline(), end.baseline())
        val height = max(start.height + baseline - start.baseline(), end.height + baseline - end.baseline())
        layout(constraints.maxWidth, height) {
            start.placeRelative(0, baseline - start.baseline())
            dots.placeRelative(start.width + gap, baseline + 2.dp.roundToPx() - dots.height)
            end.placeRelative(constraints.maxWidth - end.width, baseline - end.baseline())
        }
    }
}

/** A sketched rectangle whose corners overshoot: only for a page's one featured card. */
fun Modifier.handFrame(seed: Long, color: Color): Modifier = inkStroke(Pen(1.4f, .7f, 80f, 9f, 3f, .2f), seed, color) { (w, h) ->
    val i = 2.dp.toPx(); val o = 1.dp.toPx()
    listOf(
        InkShapes.line(Offset(i + o, i), Offset(w - i, i + o)),
        InkShapes.line(Offset(w - i, i - o), Offset(w - i - o, h - i)),
        InkShapes.line(Offset(w - i + o, h - i), Offset(i, h - i - o)),
        InkShapes.line(Offset(i, h - i + o), Offset(i + o, i)),
    )
}

/** A word you can circle. Selection draws a vermilion pen circle around it. */
@Composable fun CircleChoice(title: String, selected: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier, size: Float = 17f) {
    val ink = LocalInk.current
    val haptics = LocalHapticFeedback.current
    val progress by animateFloatAsState(if (selected) 1f else 0f, tween(350), label = "circle")
    Box(modifier
        .semantics { this.selected = selected }
        .clickable(role = Role.Tab) { if (!selected) haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove); onClick() }
        .defaultMinSize(minHeight = 44.dp), contentAlignment = Alignment.Center) {
        HandCircle(Modifier.matchParentSize().padding(vertical = 2.dp), progress, ink.accent, InkRandom.hash(title))
        Text(title, Modifier.padding(horizontal = 14.dp, vertical = 9.dp), style = LocalInkType.current.item(size),
            color = if (selected) ink.ink else ink.inkSoft)
    }
}

/** A line of words to circle that scrolls sideways: nothing circled until one is picked; picking it again lets it go. */
@Composable fun <T> CircleChoiceRow(options: List<T>, selected: T?, name: (T) -> String, modifier: Modifier = Modifier, pick: (T?) -> Unit) {
    Row(modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        options.forEach { option -> CircleChoice(name(option), selected == option, { pick(if (selected == option) null else option) }) }
    }
}

/** Soft organic blob of colour behind an illustration, like a watercolour wash. */
@Composable fun ColorWash(hex: String, seed: Long, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    Spacer(modifier.drawWithCache {
        val blob = washBlob(size, seed)
        val paint = ink.paper.mixWith(vivid(hex), if (ink.night) .22f else .3f)
        val grain = PaperGrain.brush(ink.night, density)
        onDrawBehind {
            drawPath(blob, paint)
            drawPath(blob, grain, alpha = .35f, blendMode = if (ink.night) BlendMode.Screen else BlendMode.Multiply)
        }
    }.clearAndSetSemantics { })
}

/** The colour a drink's wash takes: its most saturated one (iOS `ColorWash.signature`). */
fun washColor(colors: List<String>): String = colors.maxByOrNull { hex ->
    val v = hex.removePrefix("#").toLongOrNull(16) ?: 0
    val high = max((v shr 16 and 255), max(v shr 8 and 255, v and 255)).toFloat()
    val low = min((v shr 16 and 255), min(v shr 8 and 255, v and 255)).toFloat()
    if (high == 0f) 0f else (high - low) / high
} ?: "#E8D5A8"

/** A round, slightly lumpy blob filling `size`, like a drop of paint. */
internal fun washBlob(size: Size, seed: Long): Path {
    val random = InkRandom(seed)
    val c = Offset(size.width / 2, size.height / 2)
    val r = min(size.width, size.height) / 2
    val count = 9
    val points = List(count) { i ->
        val a = i.toFloat() / count * 2 * Math.PI.toFloat()
        val rr = r * random.value(.82f, 1f)
        Offset(c.x + kotlin.math.cos(a) * rr, c.y + kotlin.math.sin(a) * rr)
    }
    return Path().apply {
        val start = lerp(points[count - 1], points[0], .5f)
        moveTo(start.x, start.y)
        for (i in 0 until count) {
            val next = points[(i + 1) % count]
            val end = lerp(points[i], next, .5f)
            quadraticTo(points[i].x, points[i].y, end.x, end.y)
        }
        close()
    }
}

internal fun Color.mixWith(other: Color, t: Float) =
    Color(red + (other.red - red) * t, green + (other.green - green) * t, blue + (other.blue - blue) * t, 1f)

/** The same hue pushed to a clearly visible saturation and lightness, for washes behind pale drinks (iOS `RGB.vivid`). */
internal fun vivid(hex: String): Color {
    val value = hex.removePrefix("#").toLongOrNull(16) ?: return Color(0xFFE2C79A)
    val r = (value shr 16 and 255) / 255f; val g = (value shr 8 and 255) / 255f; val b = (value and 255) / 255f
    val high = max(r, max(g, b)); val low = min(r, min(g, b))
    if (high - low <= .02f) return Color(0xFFE2C79A)
    val saturation = max(if (high == 0f) 0f else (high - low) / high, .45f)
    val target = min(max(high, .55f), .92f)
    fun channel(c: Float) = target * (1 - saturation) + target * saturation * ((c - low) / (high - low))
    return Color(channel(r), channel(g), channel(b))
}
