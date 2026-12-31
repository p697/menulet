package com.ziweiliu.xiaojiudan.ui.today

import android.text.format.DateFormat
import android.view.HapticFeedbackConstants
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.color
import com.ziweiliu.xiaojiudan.ui.upTo
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** "12月31日", in the order the reader's language has it. */
internal fun Day.short(words: L10n): String = date.format(DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(words.locale, "MMMd"), words.locale))
internal fun Day.monthName(words: L10n): String = date.month.getDisplayName(TextStyle.FULL_STANDALONE, words.locale)

/**
 * The month as a row of drops, one to a day (iOS `MonthStrip`): the colour poured, larger where it was drunk. A finger along
 * it reads the days, and lifted, turns the page to that day's glass.
 */
@Composable internal fun MonthStrip(day: Day, marks: Map<Day, DayMark>, viewing: Day?,
    /** The drop that has just arrived. */
    landed: Boolean, month: (() -> Unit)?, choose: (DayMark) -> Unit, back: () -> Unit,
    /** Where today's drop is in the window, for the colour on its way to it. */
    place: (Offset) -> Unit, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val view = LocalView.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val motion = rememberMotionAllowed()
    val days = remember(day) { day.wholeMonth }
    val today = day.day - 1
    var pointed by remember(day) { mutableStateOf<Int?>(null) }
    // What the finger left stays readable while it fades.
    var read by remember(day) { mutableIntStateOf(today) }
    fun said(of: Day): String {
        val mark = marks[of] ?: return of.short(words) + words.clauseSeparator + words.tr(if (of == day) "今天还没倒" else "空着")
        return listOfNotNull(of.short(words), mark.recipe?.let(words::recipeName) ?: mark.title, if (mark.isDrunk) words.tr("喝过") else null).joinToString(words.clauseSeparator)
    }
    fun point(index: Int) {
        val next = index.coerceIn(0, today)
        if (next == pointed) return
        pointed = next; read = next
        view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
    }
    fun release() {
        val index = pointed ?: return
        pointed = null
        if (index == today) back() else marks[days[index]]?.let(choose)
    }
    Row(modifier.fillMaxWidth().height(48.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
        val open = if (month == null) Modifier.clearAndSetSemantics { } else Modifier.clickable(role = Role.Button, onClick = month).testTag("home.month")
        Box(open.widthIn(min = if (month == null) 0.dp else 40.dp).fillMaxHeight(), contentAlignment = Alignment.CenterStart) {
            Text(day.monthName(words), style = LocalInkType.current.body(14.5f).upTo(1.35f), color = ink.inkSoft, maxLines = 1, softWrap = false)
        }
        val hand by rememberUpdatedState(::release)
        Box(Modifier.weight(1f).fillMaxHeight().testTag("home.days")
            .pointerInput(day, rtl) {
                awaitEachGesture {
                    val down = awaitFirstDown()
                    fun at(x: Float) = (x / size.width * days.size).toInt().coerceIn(0, days.lastIndex).let { if (rtl) days.lastIndex - it else it }
                    down.consume()
                    point(at(down.position.x))
                    while (true) {
                        val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id }
                        // The system has taken the finger for itself.
                        if (change == null || change.isConsumed) { pointed = null; break }
                        change.consume()
                        if (!change.pressed) { hand(); break }
                        point(at(change.position.x))
                    }
                }
            }
            .clearAndSetSemantics {
                contentDescription = words.tr("这个月每天倒的酒")
                val index = pointed ?: viewing?.let(days::indexOf)?.takeIf { it >= 0 } ?: today
                stateDescription = said(days[index])
                if (today > 0) {
                    progressBarRangeInfo = ProgressBarRangeInfo(index.toFloat(), 0f..today.toFloat(), max(0, today - 1))
                    setProgress { point(it.roundToInt()); true }
                }
                onClick { if (pointed == null) pointed = index; hand(); true }
            }) {
            Row(Modifier.fillMaxSize()) {
                days.forEachIndexed { index, each ->
                    val own = if (index == today) Modifier.onGloballyPositioned { place(it.positionInRoot() + Offset(it.size.width / 2f, it.size.height / 2f)) } else Modifier
                    Drop(marks[each], each == day, each > day, each == viewing, pointed == index, landed && index == today, motion, own.weight(1f).fillMaxHeight())
                }
            }
            val shown = animateFloatAsState(if (pointed != null) 1f else 0f, tween(if (pointed != null) 90 else 220), label = "read")
            Text(said(days[read]), Modifier.layout { measurable, constraints ->
                // Above the finger, never past either end of the page.
                val name = 60.dp.roundToPx()
                val words = measurable.measure(Constraints(maxWidth = constraints.maxWidth + name)); val step = constraints.maxWidth / days.size.toFloat()
                val middle = step * ((if (rtl) days.lastIndex - read else read) + .5f)
                val first = if (rtl) 0f else -name.toFloat(); val last = (constraints.maxWidth - words.width + if (rtl) name else 0).toFloat()
                layout(constraints.maxWidth, 0) { words.place(min(last, max(first, middle - words.width / 2)).roundToInt(), -words.height - 2.dp.roundToPx()) }
            }.graphicsLayer { alpha = shown.value; shadowElevation = 0f }.shadow(5.dp, CircleShape).background(ink.paper, CircleShape).padding(horizontal = 14.dp, vertical = 6.dp),
                style = LocalInkType.current.item(16f), color = ink.ink, maxLines = 2)
        }
    }
}

@Composable private fun Drop(mark: DayMark?, isToday: Boolean, isAhead: Boolean, isViewed: Boolean, isPointed: Boolean, landed: Boolean, motion: Boolean, modifier: Modifier) {
    val ink = LocalInk.current
    val scale = animateFloatAsState(if (isPointed) 2.1f else if (landed) 2.2f else if (mark?.isDrunk == true) 1.28f else 1f,
        if (motion) spring(if (isPointed) .55f else .5f, if (isPointed) 341f else 224f) else snap(), label = "drop")
    val color = mark?.colors?.firstOrNull()?.let { Pigment.of(it).color }
    Spacer(modifier.graphicsLayer { clip = false }.drawBehind {
        val side = min(7.4f * density, size.width * .84f) * scale.value; val middle = center
        if (color != null) {
            val faint = if (mark.isDrunk) 1f else .72f
            drawCircle(color.copy(alpha = faint), side / 2, middle)
            // A pale drink still has an edge on pale paper.
            drawCircle(ink.ink.copy(alpha = .16f * faint), side / 2 - .3f * density, middle, style = Stroke(.6f * density))
        } else {
            val line = (if (isToday) 1.4f else .9f) * density
            drawCircle(if (isToday) ink.accent else ink.ink.copy(alpha = if (isAhead) .13f else .24f), side / 2 - line / 2, middle, style = Stroke(line))
        }
        if (isViewed || isToday && mark != null) drawCircle(if (isViewed) ink.ink else ink.accent, side / 2 + 3 * density, middle, style = Stroke(1.1f * density))
    })
}
