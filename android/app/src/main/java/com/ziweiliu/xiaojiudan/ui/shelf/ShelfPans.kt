package com.ziweiliu.xiaojiudan.ui.shelf

import android.view.HapticFeedbackConstants
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitVerticalTouchSlopOrCancellation
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventTimeoutCancellationException
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.Ingredient
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.core.Pigment
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.PaintPan
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.PaintStroke
import kotlin.math.max
import kotlinx.coroutines.launch

/** Type this large sets every pan on a line of its own. */
internal const val LARGE_TYPE = 1.5f

/** Pans four to a phone's row, more where there is more room; a page with room to spare gets bigger pans, not empty paper. */
internal class PanLayout(width: Dp, fontScale: Float) {
    /** What a name under a pan has to stand in. */
    val cell get() = (page - 28.dp - 8.dp * (columns - 1)) / columns
    private val page = width
    val large = fontScale >= LARGE_TYPE
    val roomy = width > 700.dp
    val columns = if (large) 1 else max(4, (width.value / if (roomy) 112 else 98).toInt())
    val spacing = if (large) 2.dp else if (roomy) 14.dp else 8.dp
}

/** One thing at home, or the place for it: a pan of paint when it is there, and when it is not only the ring it would stand in. */
@Composable internal fun ShelfPan(ingredient: Ingredient, wet: Boolean, modifier: Modifier) {
    val ink = LocalInk.current
    val motion = rememberMotionAllowed()
    val wash = animateFloatAsState(if (wet) 1f else 0f, tween(if (motion) 260 else 0), label = "pan")
    Box(modifier) {
        Spacer(Modifier.matchParentSize().padding(5.dp).graphicsLayer { alpha = 1 - wash.value }
            .inkStroke(Pen(1.1f, .5f, 34f, 6f, 1.5f, .2f), InkRandom.hash(ingredient.id), ink.inkFaint) { size ->
                listOf(roundedRing(size.width, size.height, 1.dp.toPx(), size.height * .2f))
            })
        if (wet || wash.value > 0) PaintPan(ingredient, true, Modifier.matchParentSize().graphicsLayer {
            alpha = wash.value; val size = .9f + .1f * wash.value; scaleX = size; scaleY = size
        })
    }
}

/** A rounded rectangle as one closed line. */
private fun roundedRing(width: Float, height: Float, inset: Float, radius: Float): Polyline {
    val points = mutableListOf<Offset>()
    val centers = listOf(Offset(width - inset - radius, inset + radius), Offset(width - inset - radius, height - inset - radius),
        Offset(inset + radius, height - inset - radius), Offset(inset + radius, inset + radius))
    centers.forEachIndexed { corner, center ->
        for (step in 0..6) {
            val angle = (corner - 1 + step / 6f) * (Math.PI / 2).toFloat()
            points += center + Offset(kotlin.math.cos(angle), kotlin.math.sin(angle)) * radius
        }
    }
    return Polyline(points, true)
}

/** As it is written under a pan. In Chinese one name is known by a shorter form, and would else leave a single character on its second line. */
internal fun L10n.panName(ingredient: Ingredient): String = ingredientName(ingredient).let {
    if (isChinese && ingredient.id == "angostura_bitters" && it.length > 4) it.take(2) + it.takeLast(2) else it
}

/** A pan and its name. It comes up under the finger that touches it, and goes back down when it is let go. */
@Composable internal fun PanCell(ingredient: Ingredient, wet: Boolean, pointed: Boolean, layout: PanLayout, modifier: Modifier = Modifier, tap: (() -> Unit)?) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val view = LocalView.current
    val motion by rememberUpdatedState(rememberMotionAllowed())
    val scope = rememberCoroutineScope()
    val up = remember { Animatable(0f) }
    val name = words.panName(ingredient)
    val color = if (wet || pointed) ink.ink else ink.inkSoft
    val touch = if (tap == null) Modifier else Modifier.pointerInput(Unit) {
        awaitEachGesture {
            awaitFirstDown(requireUnconsumed = false)
            fun feel() { view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP) }
            if (motion) scope.launch { up.animateTo(1f, tween(100)) }
            // A finger setting off to scroll is not a touch, so it is felt only once it has stayed.
            val quick = try { withTimeout(60) { waitForUpOrCancellation() != null } } catch (_: PointerEventTimeoutCancellationException) { null }
            if (quick != false) feel()
            if (quick == null) waitForUpOrCancellation()
            scope.launch {
                if (motion && quick == true) up.animateTo(1f, tween(70))
                if (motion) up.animateTo(0f, spring(.55f, 439f)) else up.snapTo(0f)
            }
        }
    }.clickable(remember { MutableInteractionSource() }, null, role = Role.Checkbox, onClick = tap)
    val raised = Modifier.graphicsLayer {
        val size = 1 + .1f * up.value
        scaleX = size; scaleY = size; translationY = -5.dp.toPx() * up.value; transformOrigin = TransformOrigin(.5f, 1f)
    }
    if (layout.large) Row(modifier.fillMaxWidth().semantics { selected = wet }.testTag("pan." + ingredient.id).then(touch).heightIn(min = 60.dp).padding(horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        ShelfPan(ingredient, wet, Modifier.size(52.dp, 50.dp).then(raised))
        Text(name, Modifier.weight(1f), style = type.body(17f), color = color)
        if (wet) HandCheck(Modifier.size(20.dp), ink.ink)
    } else {
        val point by animateFloatAsState(if (pointed) 1f else 0f, if (motion) spring(.6f, 341f) else tween(0), label = "pointed")
        Column(modifier.fillMaxWidth().semantics { selected = wet }.testTag("pan." + ingredient.id).then(touch).then(raised)
            .graphicsLayer { val size = if (motion) 1 + .1f * point else 1f; scaleX = size; scaleY = size }, horizontalAlignment = Alignment.CenterHorizontally) {
            ShelfPan(ingredient, wet, if (layout.roomy) Modifier.size(76.dp, 72.dp) else Modifier.size(54.dp, 51.dp))
            var lines by remember { mutableIntStateOf(2) }
            val measurer = rememberTextMeasurer()
            val room = with(LocalDensity.current) { layout.cell.toPx() }
            val base = type.body(if (layout.roomy) 15f else 13f)
            // A long word gets smaller before it is broken.
            val label = remember(name, base, room) {
                val widest = name.split(' ').maxOf { measurer.measure(it, base, maxLines = 1, softWrap = false).size.width }
                base.copy(fontSize = base.fontSize * (if (name.length < 8) 1f else (room / widest.coerceAtLeast(1)).coerceIn(.8f, 1f)), lineHeight = base.fontSize * 1.28f, hyphens = Hyphens.Auto)
            }
            val line = with(LocalDensity.current) { label.lineHeight.toDp() }
            Box(contentAlignment = Alignment.BottomCenter) {
                // Both lines are kept free, so the pans of a row stand level whatever they are called.
                Text(name, Modifier.padding(top = 2.dp).semantics { contentDescription = words.ingredientName(ingredient) }, style = label,
                    color = color, textAlign = TextAlign.Center, minLines = 2, maxLines = 2, overflow = TextOverflow.Ellipsis, onTextLayout = { lines = it.lineCount })
                if (point > .01f) PaintStroke(Pigment.of(ingredient.color), 35, Modifier.offset(y = 4.dp - line * (2 - lines).coerceAtLeast(0)).width(48.dp).height(4.dp).graphicsLayer { alpha = point.coerceIn(0f, 1f) })
            }
        }
    }
}

/** Whatever scrolls under it runs out softly at the foot, instead of being cut. */
internal fun Modifier.fadingFoot(length: Dp = 30.dp) = graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent {
    drawContent()
    val fade = length.toPx()
    drawRect(Brush.verticalGradient(listOf(Color.Black, Color.Transparent), size.height - fade, size.height), Offset(0f, size.height - fade),
        size.copy(height = fade), blendMode = BlendMode.DstIn)
}

/** A finger moving the edge of the shelf, in pixels down from where it touched. */
internal sealed interface ShelfSlide {
    data class Moved(val down: Float) : ShelfSlide
    data class Let(val down: Float, val speed: Float) : ShelfSlide
}

/** What it is put on may move with the finger, so the finger is followed on the window and not on it. */
internal fun Modifier.shelfSlide(slide: ((ShelfSlide) -> Unit)?): Modifier = if (slide == null) this else composed {
    val said by rememberUpdatedState(slide)
    val place = remember { arrayOfNulls<LayoutCoordinates>(1) }
    onGloballyPositioned { place[0] = it }.pointerInput(Unit) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false)
            fun at(change: PointerInputChange) = place[0]?.takeIf { it.isAttached }?.localToWindow(change.position)?.y ?: change.position.y
            val start = at(down)
            val speed = VelocityTracker().apply { addPosition(down.uptimeMillis, Offset(0f, start)) }
            val first = awaitVerticalTouchSlopOrCancellation(down.id) { change, _ -> change.consume() } ?: return@awaitEachGesture
            var last = at(first)
            // The slop is not travelled: the edge starts from where it is.
            val from = last
            speed.addPosition(first.uptimeMillis, Offset(0f, last))
            var pressed = true
            try {
                while (pressed) {
                    val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                    pressed = change.pressed
                    last = at(change)
                    speed.addPosition(change.uptimeMillis, Offset(0f, last))
                    change.consume()
                    if (pressed) said(ShelfSlide.Moved(last - from))
                }
            } finally { said(ShelfSlide.Let(last - from, if (pressed) 0f else speed.calculateVelocity().y)) }
        }
    }
}

/** The foot of the card in the light of what is at home: the front of the shelf, and the way in. */
@Composable internal fun ShelfLedge(ingredients: List<Ingredient>, supply: ShelfSupply, modifier: Modifier = Modifier, slide: ((ShelfSlide) -> Unit)? = null, open: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val own = remember(ingredients, supply.owned) { ingredients.filter { it.id in supply.owned } }
    Column(modifier.fillMaxWidth().testTag("colours.shelf")
        .shelfSlide(slide)
        .clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClickLabel = words.tr("打开"), onClick = open).semantics(mergeDescendants = true) { }) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 19.dp).heightIn(min = 34.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(words.tr("酒架"), Modifier.alignByBaseline(), style = type.item(18f), color = ink.ink, maxLines = 1)
            Text(if (own.isEmpty()) words.tr("还空着，拍一张就能填满") else words.count("{0} 样材料", own.size), Modifier.alignByBaseline().padding(horizontal = 9.dp).weight(1f),
                style = type.body(15f), color = ink.inkSoft, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(words.tr("打开"), Modifier.alignByBaseline(), style = type.body(15f), color = ink.accent, maxLines = 1)
        }
        // Runs off the edge of the page without making the page any wider.
        Row(Modifier.fillMaxWidth().height(47.dp).graphicsLayer { clip = true }.wrapContentWidth(Alignment.Start, unbounded = true).padding(start = 14.dp),
            horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
            for (ingredient in own.ifEmpty { ingredients }.take(24)) key(ingredient.id) { ShelfPan(ingredient, own.isNotEmpty(), Modifier.size(46.dp, 43.dp)) }
        }
    }
}
