package com.ziweiliu.xiaojiudan.ui.ink

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.roundToInt

enum class InkButtonKind { Primary, Secondary, Quiet }

/**
 * iOS `InkButtonStyle`: primary is a filled ink blob whose edge wobbles slightly, secondary a hand-drawn capsule, quiet
 * just the words. All are at least a finger tall. `mark` is a small drawing before the words, in place of an icon.
 */
@Composable fun InkButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, kind: InkButtonKind = InkButtonKind.Primary,
    icon: ImageVector? = null, iconTrailing: Boolean = false, enabled: Boolean = true, mark: (@Composable () -> Unit)? = null) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) .97f else 1f, tween(180), label = "press")
    val content = when {
        kind != InkButtonKind.Primary -> ink.ink
        enabled -> ink.paper
        else -> ink.ink.copy(alpha = .4f)
    }
    val quiet = kind == InkButtonKind.Quiet
    Row(modifier
        .graphicsLayer { scaleX = scale; scaleY = scale; alpha = if (enabled) (if (pressed) .7f else 1f) else if (kind == InkButtonKind.Primary) 1f else .35f }
        .then(when (kind) {
            InkButtonKind.Primary -> Modifier.inkBlob(if (enabled) ink.ink else ink.ink.copy(alpha = .1f).compositeOver(ink.paper))
            InkButtonKind.Secondary -> Modifier.inkStroke(Pen(1.5f, .6f, 60f, 6f, 0f, .2f), 17, ink.ink) { (w, h) ->
                val inset = 1.5.dp.toPx()
                listOf(InkShapes.capsule(w - inset * 2, h - inset * 2).let { line -> Polyline(line.points.map { it + Offset(inset, inset) }, true) })
            }
            InkButtonKind.Quiet -> Modifier
        })
        .clickable(interaction, null, enabled = enabled, role = Role.Button, onClick = onClick)
        .defaultMinSize(minHeight = 44.dp)
        .padding(horizontal = if (quiet) 12.dp else 22.dp, vertical = if (quiet) 8.dp else 13.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically) {
        val glyph = @Composable { icon?.let { Icon(it, null, Modifier.size(if (quiet) 16.dp else 18.dp), tint = content) } }
        mark?.invoke()
        if (!iconTrailing) glyph()
        Text(text, style = type.item(if (quiet) 16f else 18f), color = content, textAlign = TextAlign.Center)
        if (iconTrailing) glyph()
    }
}

private fun Color.compositeOver(background: Color) = Color(
    red * alpha + background.red * (1 - alpha), green * alpha + background.green * (1 - alpha), blue * alpha + background.blue * (1 - alpha), 1f)

/** A filled capsule whose edge wobbles slightly, as iOS `InkBlob`. */
private fun Modifier.inkBlob(color: Color, seed: Long = 31) = drawWithCache {
    val outline = InkShapes.capsule(size.width, size.height, steps = 24).points
    val wobble = Wobble(seed)
    val centre = Offset(size.width / 2, size.height / 2)
    val path = Path().apply {
        outline.forEachIndexed { i, point ->
            val d = point - centre
            val length = max(hypot(d.x, d.y), .001f)
            val shifted = point + d / length * (wobble(i.toFloat() / outline.size * 6) * .9f * density)
            if (i == 0) moveTo(shifted.x, shifted.y) else lineTo(shifted.x, shifted.y)
        }
        close()
    }
    onDrawBehind { drawPath(path, color) }
}

/** A small open circle: "not yet". */
@Composable fun HandRing(modifier: Modifier = Modifier, color: Color? = null) {
    Spacer(modifier.inkStroke(Pen(1.3f, .35f, 46f, 3f, 0f, .15f), 21, color ?: LocalInk.current.ink) { (w, h) ->
        listOf(InkShapes.ellipse(w * .76f, h * .76f).let { line -> Polyline(line.points.map { it + Offset(w * .12f, h * .12f) }, true) })
    })
}

/** A quick pen line through a word: crossed off a list. */
@Composable fun HandStrike(modifier: Modifier = Modifier, progress: Float = 1f) {
    Spacer(modifier.inkStroke(Pen(1.7f, .5f, 40f, 6f, 1.5f, .25f), 23, LocalInk.current.ink.copy(alpha = .85f), progress) { (w, h) ->
        listOf(Polyline(InkShapes.quad(Offset(0f, h / 2 + 1.5f * density), Offset(w / 2, h / 2 + 3 * density), Offset(w, h / 2 - .5f * density))))
    })
}

/** A pen circle that gets ticked: "bought it". */
@Composable fun TickCircle(isOn: Boolean, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    val progress by animateFloatAsState(if (isOn) 1f else 0f, tween(300), label = "tick")
    Box(modifier.size(24.dp).clearAndSetSemantics { }) {
        HandRing(Modifier.matchParentSize(), if (isOn) ink.ink else ink.ink.copy(alpha = .6f))
        HandCheck(Modifier.matchParentSize().padding(5.dp).padding(start = 1.dp), progress = progress)
    }
}

/** An icon inside a pen ring, 36 dp in a 44 dp target: a small round action beside a row. */
@Composable fun RingIconButton(label: String, icon: ImageVector, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    Box(modifier.size(44.dp).clickable(role = Role.Button, onClickLabel = label, onClick = onClick), contentAlignment = Alignment.Center) {
        HandRing(Modifier.size(36.dp), ink.ink.copy(alpha = .6f))
        Icon(icon, label, Modifier.size(17.dp), tint = ink.ink)
    }
}

/** "✓ 已在清单": the quiet state of anything that adds to the shopping list. */
@Composable fun OnListMark(text: String, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    Row(modifier.defaultMinSize(minHeight = 44.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        HandCheck(Modifier.size(13.dp), ink.inkSoft)
        Text(text, style = LocalInkType.current.item(15f), color = ink.inkSoft)
    }
}

/** A hand-drawn plank bottles stand on: a faint face, a little grain, fine edges and a bold top line (iOS `ShelfPlank`). */
@Composable fun ShelfPlank(modifier: Modifier = Modifier, seed: Long = 61) {
    val ink = LocalInk.current
    // The strokes are worked out once per size, not on every frame of a scroll.
    Spacer(modifier.fillMaxWidth().height(PLANK_HEIGHT.dp).clearAndSetSemantics { }.drawWithCache {
        val d = density
        val top = PLANK_SURFACE * d
        val bottom = size.height - 2 * d
        val w = size.width
        val random = InkRandom(seed)
        val grain = mutableListOf<Polyline>()
        var x = random.value(10f, 40f) * d
        while (x < w - 30 * d) {
            val length = random.value(18f, 46f) * d
            val y = top + random.value(2.6f, (bottom - top) / d - 2.2f) * d
            grain += InkShapes.line(Offset(x, y), Offset(minOf(x + length, w - 8 * d), y + random.value(-.4f, .4f) * d))
            x += length + random.value(26f, 70f) * d
        }
        val grainPath = InkGeometry.outline(grain, Pen(.7f, .25f, 46f, 6f, 0f, .2f).scaled(d, .6f), random.next())
        val edges = Polyline(listOf(Offset(1.5f * d, top + .5f * d), Offset(2 * d, bottom), Offset(w - 2 * d, bottom + .3f * d), Offset(w - 1.5f * d, top + .5f * d)))
        val edgePath = InkGeometry.outline(listOf(edges), Pen(.9f, .35f, 80f, 5f, .6f, .15f).scaled(d, .6f), random.next())
        val surface = InkGeometry.outline(listOf(InkShapes.line(Offset(0f, top), Offset(w, top))), Pen(1.5f, .6f, 90f, 10f, 1.2f, .25f).scaled(d), random.next())
        onDrawBehind {
            drawRect(ink.ink.copy(alpha = if (ink.night) .07f else .045f), Offset(d, top), Size(w - 2 * d, bottom - top))
            drawPath(grainPath, ink.inkFaint.copy(alpha = .9f))
            drawPath(edgePath, ink.ink.copy(alpha = .55f))
            drawPath(surface, ink.ink.copy(alpha = .85f))
        }
    })
}

/** Distance from the top of a plank to the line bottles stand on, and its whole height, in dp. */
const val PLANK_SURFACE = 2f
const val PLANK_HEIGHT = 11f

/** Paper fading in over the page's edge, under a bar pinned to the bottom. */
fun Modifier.paperFade(colors: InkColors, length: Float = 28f) = drawWithCache {
    val fade = length * density
    val brush = Brush.verticalGradient(listOf(colors.paper.copy(alpha = 0f), colors.paper), startY = -fade, endY = 0f)
    val grain = PaperGrain.brush(colors.night, density)
    onDrawBehind {
        drawRect(brush, Offset(0f, -fade), Size(size.width, fade))
        drawPaper(colors, grain)
    }
}

/** A faint hand-drawn line that inks itself in as `progress` grows: how far through the steps. */
@Composable fun InkProgress(progress: Float, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    val shown by animateFloatAsState(progress.coerceIn(0f, 1f), tween(400), label = "progress")
    Box(modifier.height(8.dp).clearAndSetSemantics { }) {
        val line: Density.(Size) -> List<Polyline> = { (w, h) -> listOf(InkShapes.line(Offset(0f, h / 2), Offset(w, h / 2))) }
        Spacer(Modifier.matchParentSize().inkStroke(Pen(1f, .5f, 90f, 10f, 0f, .2f), 81, ink.inkFaint, geometry = line))
        Spacer(Modifier.matchParentSize().inkStroke(Pen(2f, .5f, 90f, 6f, 0f, .25f), 82, ink.ink, shown, geometry = line))
    }
}

/**
 * Writing on the page itself: no box, the words on faint ruled lines, the placeholder in faint ink. `minLines` lines are
 * always ruled, and more appear as the text grows.
 */
@Composable fun InkTextField(value: String, onValueChange: (String) -> Unit, placeholder: String, modifier: Modifier = Modifier,
    style: androidx.compose.ui.text.TextStyle = LocalInkType.current.body(17f), enabled: Boolean = true, singleLine: Boolean = false, minLines: Int = 1,
    keyboardOptions: androidx.compose.foundation.text.KeyboardOptions = androidx.compose.foundation.text.KeyboardOptions.Default,
    placeholderColor: Color = LocalInk.current.inkFaint) {
    val ink = LocalInk.current
    // The rules are the text's own line pitch, so every line of writing sits on one.
    val pitch = style.fontSize * 1.9f
    val lined = style.copy(color = ink.ink, lineHeight = pitch)
    androidx.compose.foundation.text.BasicTextField(value, onValueChange, modifier.fillMaxWidth(), enabled, textStyle = lined, singleLine = singleLine,
        minLines = minLines, keyboardOptions = keyboardOptions, cursorBrush = androidx.compose.ui.graphics.SolidColor(ink.accent)) { inner ->
        Box(Modifier.fillMaxWidth().drawBehind {
            // One rule under every line of writing, the last one always on the field's foot.
            val lines = maxOf(1, (size.height / pitch.toPx()).roundToInt())
            for (line in 1..lines) {
                val y = size.height * line / lines - 1.dp.toPx()
                drawLine(ink.inkFaint.copy(alpha = .7f), Offset(0f, y), Offset(size.width, y), .7f * density)
            }
        }) {
            if (value.isEmpty()) Text(placeholder, Modifier.fillMaxWidth(), style = lined.copy(color = placeholderColor))
            inner()
        }
    }
}
