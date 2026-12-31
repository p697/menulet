package com.ziweiliu.xiaojiudan.ui.paint

import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.lerp
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventTimeoutCancellationException
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.core.graphics.createBitmap
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.ziweiliu.xiaojiudan.core.PaintDrink
import com.ziweiliu.xiaojiudan.core.PaintMotion
import com.ziweiliu.xiaojiudan.core.PaintFrame
import com.ziweiliu.xiaojiudan.core.PourGlass
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.coast.rememberPlate
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import java.nio.ShortBuffer
import androidx.compose.ui.util.lerp
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Where the plate stands on a canvas, in its pixels: the plate's middle and side, and the row below which the canvas has given
 * way to the page's paper. Two pages that work it out from the same numbers share one glass across a page turn.
 */
internal data class PaintStand(val center: Offset, val side: Float, val fade: Float) {
    fun toward(other: PaintStand, way: Float) = if (way >= 1) other else PaintStand(lerp(center, other.center, way), lerp(side, other.side, way), lerp(fade, other.fade, way))
    companion object {
        /**
         * Stands the glass (its garnish included) as large as `area` allows, its foot at the bottom. `aside` is kept free along
         * the right for a name set upright; a garnish that would reach it moves the glass over.
         */
        fun of(drink: PaintDrink?, area: Rect, fade: Float, aside: Float, density: Density): PaintStand {
            val cut = drink?.cut; val margin = with(density) { 8.dp.toPx() }
            val top = (cut?.top ?: 10.0).toFloat() / 100; val foot = (cut?.foot ?: 90.0).toFloat() / 100; val axis = (cut?.cx ?: 50.0).toFloat() / 100
            // The coloured shadow falls below the foot and still belongs to the drawing.
            var side = min(area.height / (foot - top), area.width * 1.24f)
            var x = 0f
            if (aside > 0 && cut != null) {
                val left = cut.left.toFloat() / 100; val right = cut.right.toFloat() / 100
                side = min(side, (area.width - aside - margin) / (right - left))
                x = area.center.x + (.5f - axis) * side
                val over = x + (right - .5f) * side - (area.right - aside); val spare = x + (left - .5f) * side - area.left - margin
                x -= max(0f, min(over, spare))
            } else x = area.center.x + (.5f - axis) * side
            return PaintStand(Offset(x, area.bottom - (foot - .5f) * side), side, fade)
        }
    }
}

/**
 * The page a drink is painted on. Fills its frame; the plate stands where `stand` says, which is asked again whenever the
 * canvas is drawn. `print` is what the stage is about to show.
 */
@Composable internal fun PaintCanvas(stage: PaintStage, print: PaintDrink?, modifier: Modifier = Modifier, stand: Density.(PaintDrink?, Size) -> PaintStand) {
    val night = LocalInk.current.night
    val view = LocalView.current
    val moves = rememberMotionAllowed()
    LifecycleResumeEffect(stage) {
        stage.light(night)
        stage.appear(view, still = !moves)
        onPauseOrDispose { stage.disappear() }
    }
    LaunchedEffect(moves) { stage.settle(still = !moves) }
    LaunchedEffect(night) { stage.light(night) }
    val film = remember(stage) { PaintClarity() }
    LaunchedEffect(stage) {
        while (true) {
            stage.wake.receive()
            film.start()
            while (withFrameNanos { film.frame(it); stage.tick(it) }) Unit
            film.rest()
        }
    }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) PaintFilm(stage, film, modifier, stand)
    else (stage.drink ?: print)?.let { drink ->
        val plate = rememberPlate(drink.id, small = false)
        val pencil = remember { ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) }) }
        Spacer(modifier.clearAndSetSemantics { }.drawBehind {
            stage.frame
            val at = stand(drink, size)
            if (plate == null || at.side <= 0) return@drawBehind
            val corner = Offset(at.center.x - at.side / 2, at.center.y - at.side / 2)
            fun print(alpha: Float, filter: ColorFilter? = null, mode: BlendMode = BlendMode.SrcOver) = drawImage(plate,
                dstOffset = IntOffset(corner.x.roundToInt(), corner.y.roundToInt()), dstSize = IntSize(at.side.roundToInt(), at.side.roundToInt()),
                alpha = alpha, colorFilter = filter, blendMode = mode, filterQuality = FilterQuality.High)
            val glass = stage.glass?.takeIf { it.drink.id == drink.id }
            val done = glass?.gate?.toFloat() ?: 1f
            if (done >= 1) { print(1f); return@drawBehind }
            // A pencil drawing, coloured in as far as it is poured; the rest of its colour comes up once it is full.
            print(.42f * (1 - done), pencil)
            if (done > 0) print(done)
            val poured = glass?.poured ?: 1.0
            if (poured <= 0) return@drawBehind
            val level = corner.y + drink.level(poured).toFloat() * at.side; val soft = at.side * .018f
            drawIntoCanvas { it.saveLayer(Rect(corner, Size(at.side, at.side)), Paint().apply { alpha = 1 - done }) }
            print(1f)
            drawRect(Brush.verticalGradient(listOf(Color.Transparent, Color.Black), level - soft, level + soft), corner, Size(at.side, at.side), blendMode = BlendMode.DstIn)
            drawIntoCanvas { it.restore() }
        })
    }
}

/**
 * How finely a moving picture is drawn. A phone that cannot keep up draws it a little coarser until it comes to rest, and
 * remembers that for as long as the page is up; at rest every picture is drawn whole.
 */
private class PaintClarity {
    var share by mutableFloatStateOf(1f); private set
    private var moving = 1f
    private var last = 0L
    private var late = 0
    private var seen = 0

    fun start() { last = 0; late = 0; seen = 0; share = moving }
    fun rest() { share = 1f }
    fun frame(now: Long) {
        if (last != 0L) {
            seen++
            if (now - last > 23_000_000) late++
            if (seen >= 12) {
                if (late >= 7 && moving > .5f) { moving = if (moving > .8f) .72f else .5f; share = moving }
                seen = 0; late = 0
            }
        }
        last = now
    }
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
@Composable private fun PaintFilm(stage: PaintStage, clarity: PaintClarity, modifier: Modifier, stand: Density.(PaintDrink?, Size) -> PaintStand) {
    val brush = remember { DrinkBrush() }
    Box(modifier.clearAndSetSemantics { }.onGloballyPositioned { brush.corner = it.positionInRoot() }) {
        Spacer(Modifier.layout { measurable, constraints ->
            val share = clarity.share
            val width = constraints.maxWidth; val height = constraints.maxHeight
            val placeable = measurable.measure(Constraints.fixed(max(1, (width * share).roundToInt()), max(1, (height * share).roundToInt())))
            layout(width, height) { placeable.place(0, 0) }
        }.graphicsLayer {
            val share = clarity.share
            if (share < 1) { scaleX = 1 / share; scaleY = 1 / share; transformOrigin = TransformOrigin(0f, 0f); compositingStrategy = CompositingStrategy.Offscreen }
        }.drawBehind {
            stage.frame
            val drink = stage.drink ?: return@drawBehind
            val sheet = stage.sheet ?: return@drawBehind
            val share = clarity.share
            val whole = Size(size.width / share, size.height / share)
            val at = stand(drink, whole)
            if (whole.width <= 0 || at.side <= 0) return@drawBehind
            val glass = stage.glass ?: return@drawBehind
            stage.stands(brush.corner.x + at.center.x - at.side / 2, brush.corner.y + at.center.y - at.side / 2, at.side)
            brush.set(glass, stage.pose, sheet, whole, at, share)
            drawRect(brush.paint, size = Size(size.width, min(size.height, at.fade * share)))
        })
    }
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private class DrinkBrush {
    private val shader = RuntimeShader(PaintShaders.DRINK)
    val paint = ShaderBrush(shader)
    /** Where the canvas stands in the window. */
    var corner = Offset.Zero
    private var held: Bitmap? = null
    private val frame = PaintFrame()
    /** The screen may still be reading the last one while the next is written. */
    private val waters = arrayOfNulls<Bitmap>(3)
    private var turn = 0

    fun set(glass: PourGlass, pose: PaintMotion.Pose, sheet: Bitmap, size: Size, stand: PaintStand, share: Float) {
        if (held !== sheet) {
            held = sheet
            shader.setInputBuffer("image", BitmapShader(sheet, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { filterMode = BitmapShader.FILTER_MODE_LINEAR })
        }
        val q = share.toDouble()
        frame.set(glass, pose, size.width * q, size.height * q, (stand.center.x - stand.side / 2 + pose.x * size.width) * q, (stand.center.y - stand.side / 2.0) * q,
            stand.side * q, max(size.width, size.height / 2.164f) * q, stand.fade * q, 1.0)
        turn = (turn + 1) % waters.size
        val water = waters[turn]?.takeIf { it.width == frame.wide && it.height == frame.tall }
            ?: createBitmap(frame.wide, frame.tall, Bitmap.Config.RGBA_F16).also { waters[turn] = it }
        water.copyPixelsFromBuffer(ShortBuffer.wrap(frame.dyes))
        shader.setInputBuffer("dyes", BitmapShader(water, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { filterMode = BitmapShader.FILTER_MODE_LINEAR })
        shader.setFloatUniform("a", frame.a)
        shader.setFloatUniform("marked", frame.marks)
        shader.setFloatUniform("flying", frame.drops)
        shader.setFloatUniform("fruit", frame.fruit)
        shader.setFloatUniform("ice", frame.ice)
    }
}

/** The sheet pushed up by a finger, in pixels; `speed` is given once it lets go, in pixels a second. */
internal class PaintLift(val up: Float, val speed: Float?)

/**
 * The glass answers to touch: hold to pour, tap to nudge it, draw slowly through the drink to stir it, and swipe for another
 * where there is one. A glass in flight stops under the finger: let go near its place it
 * comes home, thrown the other way it turns round. `turn` takes the direction. The hold gives up as soon as the finger travels,
 * the swipe only begins sideways, and a page underneath still scrolls.
 */
internal fun Modifier.paintTouches(stage: PaintStage, turn: ((Double) -> Unit)?, lift: ((PaintLift) -> Unit)? = null, key: Any? = null): Modifier = composed {
    val corner = remember { arrayOf(Offset.Zero) }
    onGloballyPositioned { corner[0] = it.positionInRoot() }.pointerInput(stage, key, turn != null, lift != null) {
        val give = 12.dp.toPx()
        awaitEachGesture {
            val down = awaitFirstDown()
            val tracker = VelocityTracker().apply { addPosition(down.uptimeMillis, down.position) }
            var way = Offset.Zero
            var kind = 0 // 1 hold, 2 swipe, 3 lift, 4 tap, 5 not ours
            // One caught as it left is simply held; there is nothing in it to pour into.
            val left = stage.isTurning
            val caught = turn != null && stage.grab(); val leaving = caught && left
            try {
                withTimeout(if (leaving) 60_000 else 170) {
                    while (kind == 0) {
                        val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: run { kind = 5; null } ?: break
                        if (change.isConsumed) { kind = 5; break }
                        way = change.position - down.position
                        tracker.addPosition(change.uptimeMillis, change.position)
                        if (!change.pressed) kind = 4
                        else if (way.getDistance() > give) kind = kindOf(way, turn != null, lift != null)
                    }
                }
            } catch (_: PointerEventTimeoutCancellationException) { kind = 1 }
            finally { if (caught && kind != 2) stage.endDrag() }
            if (leaving && kind != 2) return@awaitEachGesture
            val width = max(1f, size.width.toFloat())
            when (kind) {
                1 -> {
                    stage.hold(corner[0].x + down.position.x)
                    try {
                        do {
                            val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id }
                            change?.consume()
                            if (change?.pressed == true) stage.aim(corner[0].x + change.position.x)
                        } while (change?.pressed == true)
                    } finally { stage.release() }
                }
                2, 3 -> if (kind == 2 && !caught && stage.beginStir(corner[0] + down.position, tracker.calculateVelocity().x)) {
                    try {
                        while (true) {
                            val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                            tracker.addPosition(change.uptimeMillis, change.position)
                            change.consume()
                            if (!change.pressed) break
                            val speed = tracker.calculateVelocity()
                            stage.stir(corner[0] + change.position, Offset(speed.x, speed.y))
                        }
                    } finally { stage.endStir() }
                } else {
                    val start = way; var ended = false
                    if (kind == 2) stage.drag(0.0)
                    try {
                        while (true) {
                            val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                            tracker.addPosition(change.uptimeMillis, change.position)
                            way = change.position - down.position
                            if (change.positionChange() != Offset.Zero) change.consume()
                            if (!change.pressed) { ended = true; break }
                            if (kind == 2) stage.drag(((way.x - start.x) / width).toDouble()) else lift?.invoke(PaintLift(start.y - way.y, null))
                        }
                    } finally {
                        val speed = tracker.calculateVelocity()
                        if (kind == 2) {
                            if (ended) stage.endDrag(way.x / width.toDouble(), speed.x / width.toDouble())?.let { turn?.invoke(it) } else stage.endDrag()
                        } else lift?.invoke(if (ended) PaintLift(-way.y, -speed.y) else PaintLift(0f, 0f))
                    }
                }
                4 -> if (!caught) stage.nudge()
            }
        }
    }
}

private fun kindOf(way: Offset, turns: Boolean, lifts: Boolean) = when {
    turns && abs(way.x) > abs(way.y) * 1.2f -> 2
    lifts && -way.y > abs(way.x) * 1.2f -> 3
    else -> 5
}
