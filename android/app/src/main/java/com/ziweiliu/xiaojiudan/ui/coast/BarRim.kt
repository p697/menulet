package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*
import com.ziweiliu.xiaojiudan.core.BarCup
import com.ziweiliu.xiaojiudan.core.BarGlass
import com.ziweiliu.xiaojiudan.core.Garnish
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMixingSound
import kotlin.math.*

/** One projection for drawing and picking, including split landscape and RTL layouts. */
internal fun GlassProfile.zoom(size: Size) =
    min(size.width / (if (radius < 80f && glass != BarGlass.wine) 388f else 474f), size.height / 546f)

internal data class RimTarget(val center: Offset, val radius: Float, val depth: Float) {
    fun pick(at: Offset, density: Float, previous: Int?): Int? {
        val delta = at - center
        if (abs(delta.x) > radius + 39f * density || delta.y !in -54f * density..(70f * density + depth)) return null
        // A narrow dead zone at the centre prevents jitter and repeated haptics on the seam.
        return if (previous != null && abs(delta.x) < 5f * density) previous else if (delta.x < 0) -1 else 1
    }
}

internal class RimInteraction {
    var target: RimTarget? by mutableStateOf(null)
    var item: Garnish? by mutableStateOf(null)
    var pointer by mutableStateOf(Offset.Zero)
    var side: Int? by mutableStateOf(null)
    fun preview(cup: BarCup): BarCup? {
        val moving = item ?: return null
        val pinned = side
        if (pinned == null && moving !in cup.garnish) return null
        return if (cup.hasLiquid) cup.decorate(moving, pinned) else null
    }
    fun clear() { item = null; side = null }
}

private class ShelfOrigin { var at = Offset.Zero }

@Composable
internal fun Modifier.placeGesture(session: BarSession, item: Garnish, label: String): Modifier {
    val origin = remember(session, item) { ShelfOrigin() }
    val words = LocalWords.current
    val sound = rememberMixingSound()
    val tactile = LocalHapticFeedback.current
    val rim = session.rim
    return onGloballyPositioned { origin.at = it.positionInRoot() }
        .clearAndSetSemantics {
            role = Role.Button
            contentDescription = label
            testTag = "bar.add.${item.name}"
            val remove = if (item in session.cup.garnish) words.tr("删除") else null
            onClick(label = remove) { session.tap(item.name); true }
            customActions = listOf(
                CustomAccessibilityAction(words.tr("放在杯口左侧")) { session.place(item, -1); true },
                CustomAccessibilityAction(words.tr("放在杯口右侧")) { session.place(item, 1); true },
            )
        }.pointerInput(session, item) {
            awaitEachGesture {
                val down = awaitFirstDown()
                down.consume()
                if (rim.item != null) return@awaitEachGesture
                var moving = false
                try {
                    while (true) {
                        val event = awaitPointerEvent()
                        val touch = event.changes.firstOrNull { it.id == down.id } ?: break
                        if (touch.isConsumed || event.changes.any { it.id != down.id && it.pressed }) break
                        touch.consume()
                        if (!moving && (touch.position - down.position).getDistance() > viewConfiguration.touchSlop) {
                            moving = true
                            rim.item = item
                        }
                        if (moving) {
                            rim.pointer = origin.at + touch.position
                            val side = rim.target?.pick(rim.pointer, density, rim.side)
                            if (side != null && side != rim.side && sound.enabled) {
                                tactile.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            }
                            rim.side = side
                        }
                        if (!touch.pressed) {
                            if (!moving) session.tap(item.name)
                            else rim.side?.let { session.place(item, it) }
                            break
                        }
                    }
                } finally {
                    if (moving) rim.clear()
                }
            }
        }
}

/** The lifted piece floats above the thumb. Once it snaps, the actual glass draws the preview. */
@Composable
internal fun RimOverlay(session: BarSession, modifier: Modifier) {
    val rim = session.rim
    val item = rim.item ?: return
    val acceptable = rim.side != null && rim.preview(session.visible) != null
    val art = coastBitmap(CoastArt.garnishPath(item))
    val origin = remember { ShelfOrigin() }
    Canvas(modifier.onGloballyPositioned { origin.at = it.positionInRoot() }) {
        rim.target?.let { target ->
            val center = target.center - origin.at
            val radius = target.radius + 9.dp.toPx()
            val depth = target.depth + 6.dp.toPx()
            val side = rim.side
            for (sign in -1..1 step 2) {
                val active = side == sign
                val start = if (sign < 0) 155f else -25f
                val at = center - Offset(radius, depth)
                val bounds = Size(2f * radius, 2f * depth)
                drawArc(whiteInk.copy(alpha = .76f), start, 50f, false, at, bounds,
                    style = Stroke(3.6.dp.toPx(), cap = StrokeCap.Round))
                drawArc((if (active && !acceptable) rust else brass).copy(alpha = if (active) 1f else .56f), start, 50f, false, at, bounds,
                    style = Stroke(if (active) 2.35.dp.toPx() else 1.35.dp.toPx(), cap = StrokeCap.Round))
            }
        }
        if (art != null && !acceptable) {
            val r = 34.dp.roundToPx()
            val at = rim.pointer - origin.at - Offset(0f, 31.dp.toPx())
            rotate(-12f, at) {
                drawImage(art, dstOffset = IntOffset(at.x.roundToInt() - r, at.y.roundToInt() - r),
                    dstSize = IntSize(2 * r, 2 * r), alpha = .94f, filterQuality = FilterQuality.Medium)
            }
        }
    }
}
