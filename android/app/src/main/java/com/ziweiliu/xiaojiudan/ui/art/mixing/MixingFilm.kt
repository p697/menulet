package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.ui.coast.CoastPerformance
import com.ziweiliu.xiaojiudan.ui.coast.FilmProjection
import com.ziweiliu.xiaojiudan.ui.coast.FilmShelf

import android.animation.ValueAnimator
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.database.ContentObserver
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.edit
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.VolumeOff
import androidx.compose.material.icons.automirrored.outlined.VolumeUp
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.outlined.Replay
import androidx.compose.material.icons.outlined.SkipNext
import androidx.compose.material.icons.outlined.SkipPrevious
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Canvas as ComposeCanvas
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.ziweiliu.xiaojiudan.core.Ingredient
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.art.mix
import com.ziweiliu.xiaojiudan.ui.ink.HandRule
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import com.ziweiliu.xiaojiudan.ui.ink.LocalInkType
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/** Wall time is consulted only while playing. A pause commits the exact position before backgrounding. */
@Stable
internal class MixingPlayback(position: Double, val bounds: ClosedFloatingPointRange<Double>) {
    var position by mutableDoubleStateOf(clamp(position, bounds.start, bounds.endInclusive))
        private set
    var started by mutableStateOf<Long?>(null)
        private set

    fun time(now: Long): Double = clamp(position + (started?.let { max(now - it, 0L) / 1e9 } ?: 0.0), bounds.start, bounds.endInclusive)
    fun play(now: Long) {
        if (position >= bounds.endInclusive - 0.001) position = bounds.start
        started = now
    }
    fun pause(now: Long) { position = time(now); started = null }
    fun seek(value: Double, now: Long) {
        position = clamp(value, bounds.start, bounds.endInclusive)
        if (started != null) started = now
    }
    val key get() = position to started
}

/** The same finite film drives the full preview and the relevant excerpt in a preparation step (iOS `MixingFilm`). */
@Composable
internal fun MixingFilm(
    plan: MixingPlan, ingredient: (String) -> Ingredient?, modifier: Modifier = Modifier,
    interval: ClosedFloatingPointRange<Double>? = null, compact: Boolean = false, active: Boolean = true,
    initialTime: Double? = null, replayRequest: Int? = null, completionChanged: ((Boolean) -> Unit)? = null,
) {
    val board = plan.storyboard
    val words = LocalWords.current
    val context = LocalContext.current
    val captions = remember(board, words) { MixingCaptions(board, words) }
    val bounds = interval ?: 0.0..board.duration
    val playback = remember(board, bounds) { MixingPlayback(initialTime ?: bounds.start, bounds) }
    var now by remember { mutableLongStateOf(System.nanoTime()) }
    var scrubbing by remember { mutableStateOf(false) }
    val motion = rememberMotionAllowed()
    val resumed = rememberResumed()
    val sound = rememberMixingSound()
    var audio by remember(board) { mutableStateOf<MixingSoundPlayer?>(null) }
    val time = playback.time(now)
    val playing = playback.started != null

    fun pause() { playback.pause(System.nanoTime()); audio?.stop() }

    DisposableEffect(audio) { val owned = audio; onDispose { owned?.release() } }
    DisposableEffect(Unit) { onDispose { audio?.stop() } }
    PauseWhenAudioBecomesNoisy { pause() }
    LaunchedEffect(active, motion) {
        if (!active) return@LaunchedEffect
        if (!motion) { playback.seek(bounds.endInclusive, System.nanoTime()); return@LaunchedEffect }
        val initial = playback.key
        if (audio == null) audio = try { MixingSoundPlayer.prepare(context, board) } catch (cancelled: CancellationException) { throw cancelled } catch (_: Exception) { null }
        delay(250)
        // Loading Foley must not undo a play/pause/seek made during preparation.
        if (resumed && playback.key == initial) playback.play(System.nanoTime())
    }
    LaunchedEffect(playing, active, resumed) {
        if (!playing) return@LaunchedEffect
        if (!active || !resumed) { pause(); return@LaunchedEffect }
        while (true) withFrameNanos { now = System.nanoTime() }
    }
    LaunchedEffect(replayRequest) {
        if (replayRequest == null || replayRequest == 0 || !active || !motion) return@LaunchedEffect
        playback.seek(bounds.start, System.nanoTime())
        playback.play(System.nanoTime())
    }
    val finished = time >= bounds.endInclusive
    val completion by rememberUpdatedState(completionChanged)
    LaunchedEffect(finished) {
        completion?.invoke(finished)
        if (finished && playback.started != null) pause()
    }
    SideEffect { audio?.update(time, playing && active && sound.enabled && !scrubbing && motion && resumed) }

    val scene = @Composable { sceneModifier: Modifier ->
        val bounds = sceneModifier.testTag("mixing.scene")
        if (remember(board) { FilmProjection.supports(board) }) {
            CoastPerformance(board, { playback.time(now) }, bounds)
        } else {
            com.ziweiliu.xiaojiudan.ui.coast.FolioDrink(plan.recipe, bounds.aspectRatio(1.07f))
        }
    }
    if (compact) {
        Column(modifier) {
            Box(Modifier.fillMaxWidth().height(225.dp), contentAlignment = Alignment.Center) { scene(Modifier.height(225.dp)) }
            CompactControls(board, playback, time, motion, sound)
        }
        return
    }
    val index = remember(board) { FilmProjection.supports(board) }
    val parts = @Composable {
        MixingCaption(captions, time, animate = playing && motion && !scrubbing, Modifier.padding(horizontal = 20.dp))
        Stages(board, playback, time, motion, Modifier.padding(horizontal = 20.dp))
        Row(Modifier.padding(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            if (motion) {
                if (replayRequest != null && finished) Spacer(Modifier.size(44.dp))
                else PlaybackButton(playback, time, iconOnly = true)
            }
            Progress(board, playback, time, Modifier.weight(1f), onScrub = { scrubbing = it })
        }
        if (index) FilmShelf(board, board.frame(time).beat, playback, motion, ingredient)
    }
    // A narrow film stacks its captions below the scene; a wide film places them beside the bar.
    BoxWithConstraints(modifier) {
        if (maxWidth >= 780.dp) Row(horizontalArrangement = Arrangement.spacedBy(30.dp)) {
            scene(Modifier.weight(.62f))
            Column(Modifier.weight(.38f), verticalArrangement = Arrangement.spacedBy(10.dp)) { parts() }
        } else FittedFilm(constraints.minHeight, { scene(Modifier) }) { parts() }
    }
}

/**
 * The scene above its captions and shelf. On a short screen the scene gives up height so the whole film, down to the
 * measures under the bottles, shows without scrolling; it never shrinks below [smallestScene], and then the page scrolls.
 */
@Composable
private fun FittedFilm(viewport: Int, scene: @Composable () -> Unit, parts: @Composable () -> Unit) {
    Layout(listOf(scene, { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { parts() } })) { (scenes, columns), constraints ->
        val width = constraints.maxWidth
        val gap = 10.dp.roundToPx()
        val below = columns.first().measure(Constraints(minWidth = width, maxWidth = width))
        val room = if (viewport > 0) max(viewport - below.height - gap, smallestScene.roundToPx()) else Constraints.Infinity
        val above = scenes.first().measure(Constraints(maxWidth = width, maxHeight = room))
        layout(width, above.height + gap + below.height) {
            above.placeRelative((width - above.width) / 2, 0)
            below.placeRelative(0, above.height + gap)
        }
    }
}

private val smallestScene = 240.dp

@Composable
private fun MixingCaption(captions: MixingCaptions, time: Double, animate: Boolean, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    val style = LocalInkType.current.body(20f)
    val reading = captions.cue(time)
    val different = animate && reading.current.text != reading.previous.text
    val leave = MixingStoryboard.ease(min(1.0, reading.age / 0.14))
    val delay = if (reading.previous.text.isEmpty()) 0.0 else 0.14
    val enter = if (different) MixingStoryboard.ease(clamp((reading.age - delay) / 0.30, 0.0, 1.0)) else 1.0
    val label = @Composable { text: String, alpha: Float, offset: Float ->
        Text(text, Modifier.fillMaxWidth().graphicsLayer { this.alpha = alpha; translationY = offset * density }, style = style, color = ink.ink, textAlign = TextAlign.Center)
    }
    Box(modifier.fillMaxWidth().heightIn(min = 44.dp).testTag("mixing.caption").clearAndSetSemantics { contentDescription = reading.current.text },
        contentAlignment = Alignment.Center) {
        // Long ingredient names and large text reserve a stable height.
        captions.cues.forEach { label(it.text, 0f, 0f) }
        if (different && leave < 1) label(reading.previous.text, (1 - leave).toFloat(), (-5 * leave).toFloat())
        label(reading.current.text, enter.toFloat(), (7 * (1 - enter)).toFloat())
    }
}

@Composable
private fun Stages(board: MixingStoryboard, playback: MixingPlayback, time: Double, motion: Boolean, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val selected = board.stage(time)
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.Top) {
        for (stage in board.stages) {
            val on = selected == stage.id
            // A chapter is a location in the same film, not a separate player or a new playback session.
            Column(Modifier.weight(1f).heightIn(min = 44.dp).clickable {
                playback.seek(if (motion) stage.start else max(stage.start, stage.end - 0.001), System.nanoTime())
            }.semantics { this.selected = on }.testTag("mixing.stage.${stage.id}"), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                HandRule(seed = 910L + stage.id, color = if (on) ink.accent else ink.inkFaint)
                Text(stage.title, style = type.caption(14f), color = if (on) ink.accent else ink.inkSoft)
            }
        }
    }
}

@Composable
private fun PlaybackButton(playback: MixingPlayback, time: Double, iconOnly: Boolean) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val playing = playback.started != null
    val finished = time >= playback.bounds.endInclusive
    val title = words.tr(if (playing) "暂停" else if (finished) "再看一遍" else "播放")
    val icon = if (playing) Icons.Filled.Pause else if (finished) Icons.Outlined.Replay else Icons.Filled.PlayArrow
    val toggle = { if (playing) playback.pause(System.nanoTime()) else playback.play(System.nanoTime()) }
    val tag = if (playing) "mixing.pause" else "mixing.play"
    if (iconOnly) IconButton(onClick = toggle, modifier = Modifier.size(44.dp).testTag(tag)) { Icon(icon, title, tint = ink.ink) }
    else Row(Modifier.heightIn(min = 44.dp).clickable(onClick = toggle).padding(horizontal = 12.dp).testTag(tag),
        horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, Modifier.size(18.dp), tint = ink.ink)
        Text(title, style = type.body(14f), color = ink.ink)
    }
}

@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun Progress(board: MixingStoryboard, playback: MixingPlayback, time: Double, modifier: Modifier, onScrub: (Boolean) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val bounds = playback.bounds
    Column(modifier, verticalArrangement = Arrangement.spacedBy(3.dp)) {
        // The iOS film's thin accent track and round paper thumb.
        Slider(value = time.toFloat(), onValueChange = { onScrub(true); playback.seek(it.toDouble(), System.nanoTime()) },
            onValueChangeFinished = { onScrub(false) }, valueRange = bounds.start.toFloat()..bounds.endInclusive.toFloat(),
            modifier = Modifier.fillMaxWidth().testTag("mixing.progress").semantics { contentDescription = words.tr("演示进度") },
            thumb = {
                Box(Modifier.size(24.dp).shadow(2.dp, CircleShape).background(ink.shine, CircleShape).border(.5.dp, ink.inkFaint.copy(alpha = .6f), CircleShape))
            },
            track = { state ->
                val span = state.valueRange.endInclusive - state.valueRange.start
                val fraction = if (span > 0) ((state.value - state.valueRange.start) / span).coerceIn(0f, 1f) else 0f
                Canvas(Modifier.fillMaxWidth().height(4.dp)) {
                    val y = size.height / 2
                    drawLine(ink.inkFaint.copy(alpha = .55f), Offset(0f, y), Offset(size.width, y), size.height, StrokeCap.Round)
                    if (fraction > 0) drawLine(ink.accent, Offset(0f, y), Offset(size.width * fraction, y), size.height, StrokeCap.Round)
                }
            })
        Row(Modifier.fillMaxWidth()) {
            val total = ceil(board.duration).toInt()
            Text("${if (time >= bounds.endInclusive) total else time.toInt()} / $total", style = type.caption(13f), color = ink.inkSoft, modifier = Modifier.testTag("mixing.time"))
            Spacer(Modifier.weight(1f))
            Text(words.tr("动作示意"), style = type.caption(13f), color = ink.inkSoft)
        }
    }
}

@Composable
private fun CompactControls(board: MixingStoryboard, playback: MixingPlayback, time: Double, motion: Boolean, sound: MixingSoundPreference) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically) {
        if (!motion) {
            fun skip(direction: Int) {
                val current = board.frame(time).beat
                val target = (current + direction).coerceIn(0, board.beats.lastIndex)
                // Reduced motion uses each action's settled keyframe, never a continuously moving loop.
                val end = board.start(target) + board.beats[target].duration
                playback.pause(System.nanoTime())
                playback.seek(end - 0.001, System.nanoTime())
            }
            IconButton(onClick = { skip(-1) }, modifier = Modifier.testTag("mixing.previous")) { Icon(Icons.Outlined.SkipPrevious, words.tr("上一个动作"), tint = ink.ink) }
            Text(words.tr("逐步看动作"), style = type.caption(14f), color = ink.ink)
            IconButton(onClick = { skip(1) }, modifier = Modifier.testTag("mixing.next")) { Icon(Icons.Outlined.SkipNext, words.tr("下一个动作"), tint = ink.ink) }
        } else {
            PlaybackButton(playback, time, iconOnly = false)
            MixingSoundToggle(sound)
        }
    }
}

@Stable
internal class MixingSoundPreference(private val context: Context) {
    private val preferences = context.getSharedPreferences("mixing_playback", 0)
    var enabled by mutableStateOf(preferences.getBoolean(MixingSoundPlayer.preferenceKey, true))
        private set
    fun toggle() { enabled = !enabled; preferences.edit { putBoolean(MixingSoundPlayer.preferenceKey, enabled) } }
}

/** One preference shared by the screen's toggle and every film on it. */
@Composable
internal fun rememberMixingSound(): MixingSoundPreference {
    val context = LocalContext.current
    return remember(context) { soundPreferences.getOrPut(context.applicationContext) { MixingSoundPreference(context.applicationContext) } }
}

private val soundPreferences = mutableMapOf<Context, MixingSoundPreference>()

@Composable
internal fun MixingSoundToggle(sound: MixingSoundPreference = rememberMixingSound()) {
    val words = LocalWords.current
    val ink = LocalInk.current
    IconButton(onClick = sound::toggle, modifier = Modifier.size(44.dp).testTag("mixing.sound").semantics { selected = sound.enabled }) {
        Icon(if (sound.enabled) Icons.AutoMirrored.Outlined.VolumeUp else Icons.AutoMirrored.Outlined.VolumeOff,
            words.tr(if (sound.enabled) "关闭音效" else "开启音效"), tint = ink.ink)
    }
}

/** The system "remove animations" setting is the Android counterpart of Reduce Motion. */
@Composable
internal fun rememberMotionAllowed(): Boolean {
    val context = LocalContext.current
    var allowed by remember { mutableStateOf(ValueAnimator.areAnimatorsEnabled()) }
    DisposableEffect(context) {
        val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) { allowed = ValueAnimator.areAnimatorsEnabled() }
        }
        context.contentResolver.registerContentObserver(Settings.Global.getUriFor(Settings.Global.ANIMATOR_DURATION_SCALE), false, observer)
        onDispose { context.contentResolver.unregisterContentObserver(observer) }
    }
    return allowed
}

@Composable
private fun rememberResumed(): Boolean {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var resumed by remember(lifecycle) { mutableStateOf(lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) }
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, _ -> resumed = lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED) }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    return resumed
}

/** Unplugged headphones pause the film, as an iOS route change does. */
@Composable
private fun PauseWhenAudioBecomesNoisy(onNoisy: () -> Unit) {
    val context = LocalContext.current
    val current by rememberUpdatedState(onNoisy)
    DisposableEffect(context) {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = current()
        }
        val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
        if (Build.VERSION.SDK_INT >= 33) context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        else context.registerReceiver(receiver, filter)
        onDispose { context.unregisterReceiver(receiver) }
    }
}
