package com.ziweiliu.xiaojiudan.ui.shelf

import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.animation.core.*
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import com.ziweiliu.xiaojiudan.core.ColourDrop
import com.ziweiliu.xiaojiudan.core.ColourGrid
import com.ziweiliu.xiaojiudan.core.PaintLight
import com.ziweiliu.xiaojiudan.core.PaintRandom
import com.ziweiliu.xiaojiudan.core.Pigment
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import com.ziweiliu.xiaojiudan.ui.paint.PaintShaders
import com.ziweiliu.xiaojiudan.ui.paint.color
import java.time.LocalTime
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** What a finger is doing to the card. */
@Stable internal class CardHand(private val scope: CoroutineScope) {
    var motion = true
    var chosen by mutableStateOf<Int?>(null)
    var leaving by mutableStateOf(false)
    /** Where on the flat sheet the glass looks; see `ColourGrid.gaze`. */
    val gaze = Animatable(Offset.Zero, Offset.VectorConverter)
    val lift = Animatable(0f)
    val bloom = Animatable(0f)
    private val step = spring<Offset>(.86f, 1500f)

    /** Among unlit rings the glass leaps from one lit drop to the next; everywhere else it is where the finger is. */
    fun hold(index: Int, at: Offset, grid: ColourGrid, leaps: Boolean) {
        val glides = motion && leaps && chosen != null && chosen != index
        val target = grid.gaze(at.x, at.y, index).let { Offset(it.first, it.second) }
        chosen = index
        scope.launch { if (glides) gaze.animateTo(target, step) else gaze.snapTo(target) }
        if (lift.targetValue < 1f) swell(1f)
    }
    fun calm() { chosen = null; if (lift.targetValue > 0f) swell(0f) }
    private fun swell(to: Float) { scope.launch { if (motion) lift.animateTo(to, SHEET_SPRING) else lift.snapTo(to) } }
}

/** How the sheet answers a hand: iOS `spring(response: 0.26, dampingFraction: 0.86)`. */
internal val SHEET_SPRING = spring<Float>(.86f, 584f)

/** How much paint each drop holds. Turned to other drops, those fill and the rest dry, each where it stands. */
@Stable internal class SheetPaint(first: FloatArray) {
    private var from = first
    private var to = first
    private val way = Animatable(1f)
    /** Changes with every step; read it where the sheet is drawn. */
    val step get() = way.value
    fun of(index: Int): Float = from[index] + (to[index] - from[index]) * way.value

    suspend fun turn(next: FloatArray, animated: Boolean) {
        if (next.contentEquals(to)) return
        from = FloatArray(next.size) { of(it) }; to = next
        way.snapTo(if (animated) 0f else 1f)
        if (animated) way.animateTo(1f, tween(620, easing = FastOutSlowInEasing))
    }
}

/**
 * Every drink as a drop of its own colour on one sheet. The system's shader paints it; where there is none the same drops are
 * laid out the same way, dry and still, and the held one still swells above the finger.
 */
@Composable internal fun ColourSheet(drops: List<ColourDrop>, grid: () -> ColourGrid, hand: CardHand, paint: SheetPaint, dried: () -> Float, modifier: Modifier) {
    val ink = LocalInk.current
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        val brush = remember(drops) { SheetBrush(drops) }
        Spacer(modifier.drawBehind {
            brush.set(size, grid(), hand.gaze.value, hand.lift.value, dried(), ink.night, hand.chosen, hand.bloom.value, density, paint)
            drawRect(brush.paint)
        })
    } else {
        val shapes = remember(drops) { drops.map { blob(it.id) } }
        Box(modifier) {
            Spacer(Modifier.fillMaxSize().drawBehind {
                val sheet = grid(); val unlit = dried(); paint.step
                drops.forEachIndexed { index, drop ->
                    drawDrop(drop, shapes[index], Offset(sheet.centerX(index), sheet.centerY(index)), sheet.cell * .42f, 1 - unlit * (1 - paint.of(index)), ink.inkFaint, .7f)
                }
            })
            Spacer(Modifier.fillMaxSize().drawBehind {
                val index = hand.chosen ?: return@drawBehind
                val sheet = grid(); val lift = hand.lift.value
                val at = sheet.lens(sheet.centerX(index), sheet.centerY(index), density)
                val radius = sheet.cell * .42f * (1 + lift * sheet.swell(density)); val center = Offset(at.first, at.second)
                drawCircle(ink.paper, radius * 1.22f, center)
                drawDrop(drops[index], shapes[index], center, radius, 1f, ink.ink, 1.5f)
            })
        }
    }
}

/** A drop's own uneven edge, one across. */
private fun blob(id: String): Path {
    val random = PaintRandom(id.fold(7uL) { seed, letter -> seed * 31uL + letter.code.toULong() })
    val a = random.next() * 2 * PI; val b = random.next() * 2 * PI; val size = .92 + .12 * random.next()
    return Path().apply {
        for (n in 0 until 28) {
            val angle = n / 28.0 * 2 * PI; val r = size * (1 + .05 * sin(angle * 2 + a) + .035 * sin(angle * 3 + b))
            val x = (cos(angle) * r).toFloat(); val y = (sin(angle) * r).toFloat()
            if (n == 0) moveTo(x, y) else lineTo(x, y)
        }
        close()
    }
}

private fun DrawScope.drawDrop(drop: ColourDrop, shape: Path, at: Offset, radius: Float, full: Float, line: Color, wide: Float) {
    if (radius <= 0) return
    translate(at.x, at.y) { scale(radius, radius, Offset.Zero) {
        val dry = 1 - .31f * (1 - full)
        if (full > .01f) scale(.55f + .45f * full, .55f + .45f * full, Offset.Zero) {
            drawPath(shape, Brush.verticalGradient(listOf(drop.high.color, drop.low.color), -1f, 1f), alpha = .9f * full.coerceIn(0f, 1f))
        }
        scale(dry, dry, Offset.Zero) { drawPath(shape, line, style = Stroke(wide * density / radius / dry)) }
    } }
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private class SheetBrush(private val drops: List<ColourDrop>) {
    private val shader = RuntimeShader(PaintShaders.COLOURS)
    val paint = ShaderBrush(shader)
    private val rows = (drops.size + 63) / 64
    private val a = FloatArray(22)
    // One texel per drink: its foot, its head, and how much of it is painted.
    private val pixels = IntArray(64 * maxOf(rows, 1) * 3) { -1 }
    /** The screen may still be reading the last one while the next is written. */
    private val pictures = arrayOfNulls<Bitmap>(3)
    private var turn = 0
    private var written: FloatArray? = null

    init {
        drops.forEachIndexed { index, drop ->
            pixels[index] = drop.low.rgb or (0xFF shl 24); pixels[index + 64 * rows] = drop.high.rgb or (0xFF shl 24)
        }
    }

    private fun write(held: SheetPaint) {
        held.step
        val now = FloatArray(drops.size) { held.of(it) }
        if (written?.contentEquals(now) == true) return
        written = now
        now.forEachIndexed { index, full -> pixels[index + 128 * rows] = Pigment(full.toDouble(), 1.0, 0.0).rgb or (0xFF shl 24) }
        turn = (turn + 1) % pictures.size
        val picture = pictures[turn] ?: Bitmap.createBitmap(64, maxOf(rows, 1) * 3, Bitmap.Config.ARGB_8888).also { pictures[turn] = it }
        picture.setPixels(pixels, 0, 64, 0, 0, 64, picture.height)
        shader.setInputBuffer("image", BitmapShader(picture, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { filterMode = BitmapShader.FILTER_MODE_NEAREST })
    }

    fun set(size: Size, grid: ColourGrid, gaze: Offset, lift: Float, dried: Float, night: Boolean, chosen: Int?, bloom: Float, density: Float, held: SheetPaint) {
        write(held)
        val lens = grid.lens(gaze.x, gaze.y, density)
        val sky = PaintLight.daylight(LocalTime.now().hour).sky
        floatArrayOf(size.width, size.height, grid.x, grid.y, grid.cell, grid.columns.toFloat(), drops.size.toFloat(), gaze.x, gaze.y, lift, dried,
            if (night) 1f else 0f, 1f, (chosen ?: -1).toFloat(), bloom, sky.r.toFloat(), sky.g.toFloat(), sky.b.toFloat(), rows.toFloat(),
            lens.first, lens.second, grid.swell(density)).copyInto(a)
        shader.setFloatUniform("a", a)
    }
}
