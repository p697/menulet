package com.ziweiliu.xiaojiudan.ui.wall

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.colors
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.PaintStroke
import com.ziweiliu.xiaojiudan.ui.upTo

/**
 * The ways a picture can be painted, as small samples in two trays: the paintings, and the plain ones (iOS
 * `DrinkMenuStylePicker`, compact). The samples are drawn, not painted, so opening the tray costs nothing. Without Plus
 * (`owned`) the ways that are part of it say so. `older` are the templates a menu may still be printed in, after the plain ones.
 */
@Composable internal fun StyleTray(chosen: MenuPosterStyle, modifier: Modifier = Modifier, owned: Boolean = true, older: List<MenuPosterStyle> = emptyList(),
    paper: (MenuPosterStyle) -> MenuPaper = { MenuPaper.ivory }, choose: (MenuPosterStyle) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val motion = rememberMotionAllowed()
    var plain by remember(chosen) { mutableStateOf(chosen !in MenuPosterStyle.scenes) }
    val styles = remember(plain, older) { PaintedStyles.deck.filter { it in if (plain) MenuPosterStyle.plain else MenuPosterStyle.scenes } + if (plain) older else emptyList() }
    Column(modifier.fillMaxWidth()) {
        Row(Modifier.padding(horizontal = 9.dp), horizontalArrangement = Arrangement.spacedBy(22.dp)) {
            for ((title, side) in listOf("画" to false, "简约" to true)) {
                val open = plain == side
                Box(Modifier.testTag(if (side) "menu.styles.plain" else "menu.styles.scenes")
                    .selectable(open, remember { MutableInteractionSource() }, null, role = Role.Tab) { plain = side }.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
                    contentAlignment = Alignment.CenterStart) {
                    Column(Modifier.width(IntrinsicSize.Max)) {
                        Text(words.tr(title), style = LocalInkType.current.caption(15f).upTo(1.6f), color = if (open) ink.ink else ink.inkSoft, maxLines = 1)
                        if (open) PaintStroke(Pigment.of(if (ink.night) "#E7986C" else "#AE4028"), 84, Modifier.fillMaxWidth().height(5.dp)) else Spacer(Modifier.height(5.dp))
                    }
                }
            }
        }
        key(plain) {
            val at = styles.indexOf(chosen)
            val list = rememberLazyListState(maxOf(0, at - 1))
            LaunchedEffect(chosen) {
                val seen = list.layoutInfo.visibleItemsInfo.firstOrNull { it.index == at }
                val whole = seen != null && seen.offset >= 0 && seen.offset + seen.size <= list.layoutInfo.viewportEndOffset
                if (at >= 0 && !whole) if (motion) list.animateScrollToItem(maxOf(0, at - 1)) else list.scrollToItem(maxOf(0, at - 1))
            }
            // A name set large takes a wider place, up to a point.
            val wide = (72 * LocalDensity.current.fontScale.coerceIn(1f, 1.8f)).dp
            LazyRow(Modifier.fillMaxWidth().selectableGroup().testTag("menu.appearance"), list, contentPadding = PaddingValues(horizontal = 6.dp), horizontalArrangement = Arrangement.spacedBy(11.dp)) {
                items(styles, key = { it.name }) { style ->
                    val on = style == chosen
                    val said = words.tr(style.sourceName)
                    Column(Modifier.width(wide).testTag("menu.style.${style.name}").selectable(on, remember { MutableInteractionSource() }, null, role = Role.RadioButton) { choose(style) }
                        .semantics { contentDescription = said }.padding(vertical = 6.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(9.dp)) {
                        Box(Modifier.size(69.dp, 86.dp).handFrame(191, if (on) ink.accent else ink.inkFaint.copy(alpha = .5f)), contentAlignment = Alignment.Center) { StyleSample(style, paper(style), Modifier.size(61.dp, 78.dp)) }
                        Box(Modifier.clearAndSetSemantics { }) { StyleName(style, on, owned) }
                    }
                }
            }
        }
    }
}

/** The name of a style, and after it, small, that it is part of Plus (iOS `PlusName`). */
@Composable private fun StyleName(style: MenuPosterStyle, on: Boolean, owned: Boolean) {
    val ink = LocalInk.current; val name = LocalWords.current.tr(style.sourceName)
    val text = buildAnnotatedString {
        append(name)
        if (!owned && style in PlusAccess.paintings) { append(' '); withStyle(SpanStyle(ink.accent, LocalInkType.current.caption(10f).upTo(1.6f).fontSize)) { append("Plus") } }
    }
    Text(text, style = LocalInkType.current.caption(13f).upTo(1.6f), color = if (on) ink.ink else ink.inkSoft, textAlign = TextAlign.Center)
}

/** A small drawing of what a style looks like, 78 by 100, on the paper it would be printed on (iOS `MenuStyleSample`). */
@Composable private fun StyleSample(style: MenuPosterStyle, sheet: MenuPaper, modifier: Modifier) {
    val paper = sheet.colors
    Canvas(modifier.background(paper.paper)) {
        withTransform({ clipRect(); scale(size.width / 78f, size.height / 100f, Offset.Zero) }) { sample(style, paper) }
    }
}

internal fun DrawScope.sample(style: MenuPosterStyle, paper: InkColors) {
    val ink = paper.ink; val soft = paper.inkFaint; val accent = paper.accent
    fun hex(value: String) = artColor(value)
    fun line(x: Float, y: Float, width: Float, color: Color, weight: Float = 1f) = drawLine(color, Offset(x, y), Offset(x + width, y), weight)
    fun centred(x: Float, y: Float, width: Float, color: Color, weight: Float = 1f) = line(x - width / 2, y, width, color, weight)
    fun block(x: Float, y: Float, w: Float, h: Float, color: String) = drawRect(hex(color), Offset(x, y), Size(w, h))
    fun shape(vararg points: Pair<Float, Float>) = Path().apply { points.forEachIndexed { i, (x, y) -> if (i == 0) moveTo(x, y) else lineTo(x, y) }; close() }
    fun wash(x: Float, y: Float, r: Float, color: String) = drawOval(hex(color).copy(alpha = .42f), Offset(x - r, y - r * .9f), Size(r * 2, r * 1.8f))
    fun glass(x: Float, y: Float, scale: Float = 1f, color: Color = hex("#E2A35B"), alpha: Float = .7f, pen: Color = ink, weight: Float = .7f) {
        val bowl = Path().apply { moveTo(x - 7 * scale, y); quadraticTo(x, y + 15 * scale, x + 7 * scale, y); close() }
        drawPath(bowl, color.copy(alpha = alpha)); drawPath(bowl, pen, style = Stroke(weight))
        drawLine(pen, Offset(x, y + 7.3f * scale), Offset(x, y + 16 * scale), weight)
        line(x - 4 * scale, y + 16 * scale, 8 * scale, pen, weight)
    }
    when (style) {
        MenuPosterStyle.dusk -> {
            listOf("#A9C5D5", "#DB4A41", "#E58E27", "#75442D").forEachIndexed { i, color ->
                block(0f, i * 20f, 78f, 21f, color); line(7f, i * 20f + 11, 27f, if (i % 2 == 0) ink else Color.White, 2.2f)
            }
            line(7f, 92f, 36f, ink, 1.9f)
        }
        MenuPosterStyle.swatch -> {
            wash(61f, 12f, 27f, "#F57922"); wash(16f, 29f, 13f, "#9FBA54"); wash(32f, 59f, 15f, "#C83121"); wash(59f, 78f, 11f, "#477BAD")
            centred(61f, 41f, 14f, ink, 1.6f); centred(16f, 44f, 14f, ink, 1.6f); centred(32f, 76f, 14f, ink, 1.6f); centred(59f, 91f, 14f, ink, 1.6f)
        }
        MenuPosterStyle.group -> {
            wash(45f, 10f, 68f, "#BA795A")
            glass(31f, 9f, 2.2f); glass(54f, 30f, 1.75f, hex("#D28255")); glass(20f, 46f, 1.9f, hex("#BE482B"))
            line(7f, 87f, 33f, ink, 2f); line(7f, 93f, 59f, soft)
        }
        MenuPosterStyle.light -> {
            line(5f, 14f, 41f, ink, 2f)
            for (i in 0 until 4) {
                val x = 10f + i * 15
                drawLine(accent.copy(alpha = .26f), Offset(x, 36f), Offset(x + 17, 90f), 10f)
                glass(x, 24f, .76f)
            }
        }
        MenuPosterStyle.window -> {
            val lead = hex("#17151B"); val lettering = hex("#FFE9B0")
            drawRect(lead, size = Size(78f, 100f))
            listOf(listOf("#2A4FC4", "#4A5FC0", "#7B1FA0"), listOf("#2F86B8", "#F0D78A", "#A8408E"), listOf("#0E8A7D", "#E9B65A", "#C2185B"), listOf("#1E6BD6", "#4B47B8", "#5A2FC0")).forEachIndexed { row, colours ->
                colours.forEachIndexed { column, color ->
                    val x = column * 26f; val y = 18f + row * 21; val lean = if ((row + column) % 2 == 0) 4f else -4f
                    val pane = shape(x to y, x + 26 to y + lean, x + 26 + lean to y + 21, x + lean to y + 21 - lean)
                    drawPath(pane, hex(color)); drawPath(pane, lead, style = Stroke(1.8f))
                }
            }
            glass(39f, 36f, 2.1f, hex("#D8402C"))
            drawRect(lead, size = Size(78f, 18f)); centred(39f, 10f, 40f, lettering, 3f)
            drawRect(lead, Offset(22f, 75f), Size(34f, 10f)); centred(39f, 80f, 22f, lettering, 2f)
            drawRect(lead, size = Size(78f, 100f), style = Stroke(6f))
        }
        MenuPosterStyle.poem -> {
            for (i in 0 until 5) for (j in 0 until 3 + i % 3) centred(14f + i * 12, 11f + j * 7 + i % 2 * 4, 5f, ink, 3f)
            glass(30f, 53f, 2.4f)
        }
        MenuPosterStyle.shape -> {
            drawRect(hex("#F1E7D3"), size = Size(78f, 100f)); block(7f, 6f, 40f, 6f, "#15161B"); block(0f, 18f, 78f, 56f, "#DB3823")
            drawPath(shape(14f to 18f, 78f to 18f, 78f to 74f), hex("#E6CF9F"))
            glass(39f, 29f, 2.5f, hex("#FFD65A"), 1f, hex("#F6EBD6"), 1.6f)
            block(0f, 74f, 26f, 26f, "#1D4FB8"); block(26f, 74f, 26f, 26f, "#F4B728"); block(52f, 74f, 26f, 26f, "#15161B")
            drawOval(hex("#F0A3B5"), Offset(5f, 79f), Size(16f, 16f))
            drawPath(shape(26f to 74f, 52f to 100f, 26f to 100f), hex("#F1E7D3"))
            drawPath(Path().apply { arcTo(Rect(52f, 87f, 78f, 113f), 180f, 180f, true); close() }, hex("#B7DAE1"))
        }
        MenuPosterStyle.field, MenuPosterStyle.night, MenuPosterStyle.curtain, MenuPosterStyle.mobile, MenuPosterStyle.impasto, MenuPosterStyle.memphis, MenuPosterStyle.lily, MenuPosterStyle.dots, MenuPosterStyle.engraving -> SampleSheet(this).draw(style)
        MenuPosterStyle.signature -> {
            wash(39f, 8f, 26f, "#E8A27A"); centred(39f, 29f, 36f, ink, 1.6f)
            for ((x, y, color) in listOf(Triple(20f, 34f, "#E8A27A"), Triple(58f, 34f, "#E4D693"), Triple(39f, 54f, "#C9A17C"), Triple(20f, 70f, "#D99AAA"), Triple(58f, 70f, "#9CC59A"))) {
                wash(x - 2, y + 6, 7f, color); glass(x, y, .8f); centred(x, y + 16, 18f, ink, 1.3f); centred(x, y + 20, 22f, soft, .7f)
            }
        }
        MenuPosterStyle.signatureList -> {
            centred(39f, 9f, 40f, ink, 2.2f)
            listOf("#E8A27A", "#9CC59A", "#C9A3D6").forEachIndexed { i, color ->
                val y = 18f + i * 28; val x = if (i == 1) 21f else 55f; val copy = if (i == 1) 35f else 6f
                wash(x - 2, y + 8, 8f, color); glass(x, y); line(copy, y + 3, 24f, ink, 1.8f); line(copy, y + 8, 30f, accent, .7f); line(copy, y + 12, 27f, soft, .7f)
            }
        }
        MenuPosterStyle.handwritten -> {
            line(20f, 9f, 38f, ink, 1.6f)
            for (row in 0 until 3) for (column in 0 until 2) {
                val x = 10f + column * 34; val y = 20f + row * 26
                glass(x + 3, y, .62f); line(x + 11, y + 2, 18f, ink, 1.4f); line(x + 11, y + 6, 20f, ink, .4f); line(x + 11, y + 10, 16f, soft, .6f); line(x + 11, y + 13, 19f, soft, .6f)
            }
        }
        MenuPosterStyle.gilded -> {
            val gold = hex(if (ink.luminance() > .5f) "#D6BA7E" else "#B08A45")
            drawRect(gold, Offset(4f, 4f), Size(70f, 92f), style = Stroke(.8f)); drawRect(gold.copy(alpha = .7f), Offset(6.5f, 6.5f), Size(65f, 87f), style = Stroke(.4f))
            centred(39f, 14f, 30f, ink, 1.6f); centred(39f, 18f, 16f, gold, .6f)
            for (row in 0 until 3) for (column in 0 until 3) { val x = 19f + column * 20; val y = 25f + row * 23; glass(x, y, .62f); centred(x, y + 14, 12f, ink, .9f) }
        }
        MenuPosterStyle.cellar -> {
            centred(39f, 10f, 30f, ink, 1.4f)
            for ((x, y, k) in listOf(Triple(18f, 22f, 1.1f), Triple(43f, 30f, .9f), Triple(63f, 20f, 1f), Triple(24f, 58f, .95f), Triple(52f, 62f, 1.15f))) { glass(x, y, k); centred(x, y + 19 * k, 12f, soft, .8f) }
            for ((x, y) in listOf(68f to 46f, 8f to 44f, 36f to 88f)) { drawOval(hex("#E7A1B0"), Offset(x, y), Size(3f, 3f)); drawOval(hex("#7C9F5B"), Offset(x + 3, y + 2), Size(2.5f, 2.5f)) }
        }
        // A painter that has just arrived shows a plain sheet until its own sample is drawn here.
        else -> {
            drawRect(soft, Offset(4f, 4f), Size(70f, 92f), style = Stroke(.5f)); line(20f, 16f, 38f, ink, 3f); line(10f, 25f, 58f, soft)
            for (y in listOf(34f, 55f, 76f)) { glass(18f, y, 1f, accent); line(33f, y + 2, 31f, ink, 2f); line(33f, y + 8, 27f, soft); line(33f, y + 13, 30f, soft) }
        }
    }
}
