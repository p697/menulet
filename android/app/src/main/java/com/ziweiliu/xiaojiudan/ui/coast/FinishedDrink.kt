package com.ziweiliu.xiaojiudan.ui.coast

import android.graphics.Bitmap
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.*
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.core.graphics.scale
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.ui.art.DrinkArtwork
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.ColorWash
import com.ziweiliu.xiaojiudan.ui.ink.InkRandom
import com.ziweiliu.xiaojiudan.ui.ink.washColor
import kotlinx.coroutines.withContext
import kotlin.math.*

/** A neighbouring page may already be composed. Start only after landing, once per guide. */
@Composable internal fun FinishedDrink(recipe: Recipe, watercolor: Boolean, active: Boolean) {
    var seen by rememberSaveable(recipe.id) { mutableStateOf(false) }
    var settled by remember(recipe.id) { mutableStateOf(seen) }
    val moving = !settled && rememberMotionAllowed()
    val progress = remember(recipe.id) { Animatable(0f) }
    val print = !watercolor && CoastPrint.supports(recipe)
    val image = if (print) rememberPrint(recipe, small = false) else null
    val mask = if (image != null && moving) produceState<ImageBitmap?>(null, image) {
        value = withContext(CoastArt.worker) { washTiming(image) }
    }.value else null
    val ready = !print || (image != null && (!moving || mask != null))
    LaunchedEffect(active, ready, moving) {
        if (!active || !ready || settled) return@LaunchedEffect
        seen = true
        try {
            if (moving) progress.animateTo(1f, tween(1640, easing = FastOutSlowInEasing))
        } finally {
            settled = true // Leaving during the animation must not replay it on return.
        }
    }
    if (!ready) return
    val bounds = Modifier.fillMaxSize().testTag("follow.done.print")
    if (image != null) {
        val finish = if (mask == null) Modifier else Modifier
            .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
            .drawWithContent {
                drawContent()
                val side = size.minDimension.roundToInt()
                // Dissolve only the plate's own pale pigment. No moving glass, duplicate halo or hard edge.
                val filter = ColorFilter.colorMatrix(ColorMatrix().apply {
                    this[3, 3] = 3.2f
                    this[3, 4] = -255f * 3.2f * progress.value
                })
                drawImage(mask, dstSize = IntSize(side, side),
                    dstOffset = IntOffset((center.x - side / 2f).roundToInt(), (center.y - side / 2f).roundToInt()),
                    colorFilter = filter, blendMode = BlendMode.DstOut)
            }
        PrintedGlass(image, bounds, finish)
    } else {
        // The vector fallback has no baked wash. Grow its existing paper layer behind the still glass.
        ColorWash(washColor(recipe.look.colors), InkRandom.hash(recipe.id),
            Modifier.size(240.dp).offset(x = 16.dp, y = 8.dp).graphicsLayer {
                val t = if (moving) progress.value else 1f
                alpha = t
                scaleX = .26f + .74f * t
                scaleY = .41f + .59f * t
            })
        DrinkArtwork(recipe, bounds, watercolor = watercolor)
    }
}

/**
 * One worker pass over 192² samples. Encode arrival time in alpha: the centre and opaque pen
 * strokes are already present. The two wet edges follow the grain at slightly different speeds.
 * The mask is discarded after the single reveal. Frames never read back or repaint the bitmap.
 */
private fun washTiming(plate: ImageBitmap): ImageBitmap {
    val n = 192
    val pixels = IntArray(n * n)
    val source = plate.asAndroidBitmap().scale(n, n)
    source.getPixels(pixels, 0, n, 0, 0, n, n)
    val grain = InkRandom(397)
    val timing = IntArray(n * n)
    for (i in pixels.indices) {
        val x = (i % n + .5f) / n - .5f
        val y = (i / n + .5f) / n - .51f
        // Keep fine rim hatching: an antialiased line is often paler than the neighbouring wash.
        var pen = pixels[i] ushr 24
        if (i in n until pixels.size - n && i % n in 1 until n - 1) {
            for (row in -1..1) for (dx in -1..1) pen = max(pen, pixels[i + n * row + dx] ushr 24)
        }
        val pigment = smooth((.89f - pen / 255f) * 3.2f)
        val foot = smooth((y - .17f) / .09f) * smooth((.27f - abs(x)) / .063f)
        val radius = sqrt(x * x + y * y * .83f)
        val tide = .052f * sin(21 * x + 9 * y) + .038f * cos(32 * y - 7 * x) + grain.value(-.045f, .045f)
        val arrival = ((radius - .11f) * 2.63f + tide).coerceIn(0f, 1f)
        timing[i] = (255 * arrival * pigment * (1f - foot) * smooth((radius - .12f) / .08f)).roundToInt() shl 24
    }
    return Bitmap.createBitmap(timing, n, n, Bitmap.Config.ARGB_8888).asImageBitmap()
}
