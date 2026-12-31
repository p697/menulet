package com.ziweiliu.xiaojiudan.ui.wall

import android.os.SystemClock
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.lerp
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.toSize
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import kotlinx.coroutines.launch
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * A picture on the wall grows into its page and goes back into its place there (iOS `inkZoom`). The two pages are never on
 * screen together: the one being left says where the picture was, and the next one carries it from there. Main thread.
 */
internal object PictureZoom {
    private val places = HashMap<String, Rect>()
    private var left: Pair<String, Rect>? = null
    private var at = 0L

    fun stands(key: String, place: Rect) { places[key] = place }
    fun gone(key: String) { places -= key }
    fun leave(key: String) { left = places[key]?.let { key to it }; at = SystemClock.uptimeMillis() }
    /** Taken once, by the page that comes straight after. */
    fun take(): Pair<String, Rect>? = left.also { left = null }?.takeIf { SystemClock.uptimeMillis() - at < 900 }
}

@Stable internal class PictureFlight(val key: String, val from: Rect) {
    /** Where it lands, once the page is laid out. */
    var to by mutableStateOf<Rect?>(null)
    var flying by mutableStateOf(true)
    val way = Animatable(0f)
    val page = Animatable(0f)
    val there = Animatable(1f)
}

private val LocalFlight = compositionLocalOf<PictureFlight?> { null }
private val settle = CubicBezierEasing(.22f, .8f, .24f, 1f)

/** Where the picture called `key` stands. It is not there while it is still on its way. */
@Composable internal fun Modifier.pictureStands(key: String): Modifier {
    val flight = LocalFlight.current?.takeIf { it.key == key }
    DisposableEffect(key) { onDispose { PictureZoom.gone(key) } }
    return onGloballyPositioned {
        val place = Rect(it.positionInRoot(), it.size.toSize())
        PictureZoom.stands(key, place)
        flight?.to = place
    }.graphicsLayer { alpha = if (flight?.flying == true) 0f else 1f }
}

/**
 * A page something may arrive in. `picture` draws what is on its way, by its key. Where the page only has something like it
 * to show, `melts` lets the traveller go as it lands.
 */
@Composable internal fun PictureStage(picture: @Composable (String) -> Unit, melts: Boolean = false, page: @Composable BoxScope.() -> Unit) {
    val motion = rememberMotionAllowed()
    val flight = remember { PictureZoom.take()?.takeIf { motion }?.let { (key, from) -> PictureFlight(key, from) } }
    var origin by remember { mutableStateOf(Offset.Zero) }
    if (flight != null) LaunchedEffect(flight) {
        launch { flight.page.animateTo(1f, tween(280)) }
        // The place it goes to is known once the page has been laid out. One that is out of sight has none.
        var frames = 0
        while (flight.to == null && frames++ < 6) withFrameNanos { }
        if (flight.to != null) flight.way.animateTo(1f, tween(440, easing = settle)) else flight.there.animateTo(0f, tween(200))
        flight.flying = false
    }
    CompositionLocalProvider(LocalFlight provides flight) {
        Box(Modifier.fillMaxSize().onGloballyPositioned { origin = it.positionInRoot() }) {
            Box(Modifier.fillMaxSize().graphicsLayer { alpha = flight?.page?.value ?: 1f }, content = page)
            if (flight?.flying == true) Box(Modifier.layout { measurable, room ->
                val drawn = measurable.measure(Constraints.fixedWidth(max(flight.from.width, flight.to?.width ?: 0f).roundToInt().coerceAtLeast(1)))
                layout(room.maxWidth, room.maxHeight) {
                    drawn.placeWithLayer(0, 0) {
                        val now = lerp(flight.from, flight.to ?: flight.from, flight.way.value)
                        transformOrigin = TransformOrigin(0f, 0f)
                        scaleX = now.width / drawn.width; scaleY = scaleX
                        translationX = now.left - origin.x; translationY = now.top - origin.y
                        alpha = if (melts) ((1f - flight.way.value) / .45f).coerceIn(0f, 1f) * flight.there.value else flight.there.value
                    }
                }
            }) { picture(flight.key) }
        }
    }
}
