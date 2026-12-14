package com.ziweiliu.xiaojiudan.ui.coast

import android.animation.ValueAnimator
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import android.os.SystemClock
import androidx.compose.runtime.*
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.ziweiliu.xiaojiudan.core.BarMeasure
import com.ziweiliu.xiaojiudan.core.BarNeed
import com.ziweiliu.xiaojiudan.core.IngredientKind
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMixingSound
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.*

/** Existing mixing sounds and four original short bar cues share the recipe film preference. */
private class BarFoley(context: Context) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val pool = SoundPool.Builder().setMaxStreams(2).setAudioAttributes(
        AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()).build()
    private val clips = mutableMapOf<String, Int>()
    private var playing = 0
    private val ready = mutableSetOf<Int>()
    private data class Cue(val name: String, val loop: Boolean, val time: Long)
    private var pending: Cue? = null
    private var foreground = true
    private var closed = false

    suspend fun prepare(context: Context) {
        // SoundPool.load returns an ID before decoding has completed. Honor only the current,
        // still-audible motion if its first cue arrived a moment before the decoder.
        pool.setOnLoadCompleteListener { _, id, result ->
            if (result == 0 && !closed) {
                ready += id
                begin()
            }
        }
        val groups = mapOf("Mixing" to listOf("seal", "pour-2", "ice-2", "stir", "shake"),
            "Coast" to listOf("drop", "crush", "sprinkle", "finish"))
        for ((folder, names) in groups) for (name in names) {
            val sound = withContext(Dispatchers.IO) {
                runCatching { context.assets.openFd("Sounds/$folder/$name.m4a").use { pool.load(it, 1) } }.getOrDefault(0)
            }
            if (!closed) { clips[name] = sound; begin() }
        }
    }
    fun cue(name: String, loop: Boolean = false) {
        stop()
        if (!foreground || closed) return
        pending = Cue(name, loop, SystemClock.uptimeMillis())
        begin()
    }
    private fun begin() {
        val sound = pending ?: return
        val clip = clips[sound.name]?.takeIf { it in ready } ?: return
        pending = null
        if (!foreground || closed || audio?.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        if (!sound.loop && SystemClock.uptimeMillis() - sound.time > 180) return
        val level = when (sound.name) { "stir" -> .27f; "ice-2" -> .42f; else -> .36f }
        playing = pool.play(clip, level, level, 1, if (sound.loop) -1 else 0, 1f)
    }
    fun stop() { pending = null; if (playing != 0 && !closed) pool.stop(playing); playing = 0 }
    fun active(isActive: Boolean) { foreground = isActive; if (!isActive) stop() }
    fun release() { stop(); closed = true; pool.setOnLoadCompleteListener(null); pool.release() }
}

@Composable internal fun BarPlayback(session: BarSession) {
    val context = LocalContext.current.applicationContext
    val preference = rememberMixingSound()
    val foley = remember(context) { BarFoley(context) }
    val tactile = LocalHapticFeedback.current
    val owner = LocalLifecycleOwner.current
    LaunchedEffect(foley) { foley.prepare(context) }
    DisposableEffect(owner, foley) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE) foley.active(false)
            else if (event == Lifecycle.Event.ON_RESUME) foley.active(true)
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer); foley.release() }
    }
    LaunchedEffect(preference.enabled) { if (!preference.enabled) foley.stop() }
    val accepted = session.invitationsAccepted
    LaunchedEffect(session, accepted) {
        if (accepted > 0 && preference.enabled) {
            foley.cue("seal", false)
            tactile.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        }
    }
    val action = session.action
    LaunchedEffect(session, action) {
        val reduced = !ValueAnimator.areAnimatorsEnabled()
        val flow = session.frame.flow % 32f
        if (action == null) {
            // Ease the bubbles to a stop instead of snapping back to the first frame. No idle frame loop.
            if (flow > 0f && !reduced && BarNeed.bubbles.met(session.cup, session.catalog)) {
                val began = withFrameNanos { it }
                do {
                    val t = ((withFrameNanos { it } - began) / 1_150_000_000f).coerceIn(0f, 1f)
                    session.settle(flow + 1.15f * (t - .5f * t * t))
                } while (t < 1f)
            }
            return@LaunchedEffect
        }
        val press = action.touch
        fun tick() { if (preference.enabled) tactile.performHapticFeedback(HapticFeedbackType.TextHandleMove) }
        fun play(name: String, loop: Boolean = false) { if (preference.enabled) foley.cue(name, loop) }
        var sounded = false
        var targetReached = false
        var crush = 0f
        var dropsLanded = 0
        val units = action.measure / .8
        val dashes = if (session.catalog[action.id]?.kind == IngredientKind.bitters && units in .999..6.001 &&
            abs(units - round(units)) < .001) units.roundToInt() else 0
        val maximumDashes = if (session.guide == null) floor((action.before.room + 1e-6) / .8).toInt().coerceIn(1, 6) else dashes
        var released = dashes
        var closeAt: Float? = null
        var manual = false
        var offset = 0f
        var middle = 0f
        var wake = 0f
        var previous = 0f
        val tin = if (action.motion == Motion.Shake && press != null && !reduced) TinMotion() else null
        var lastStrike = -1f
        val tea = action.after.purple && (action.id == "lemon_juice" || action.id == "lime_juice" || action.id == "pea_tea")
        val start = withFrameNanos { it }
        try {
            if (action.motion != Motion.Place) tick()
            while (true) {
                val now = withFrameNanos { it }
                val t = (now - start) / 1_000_000_000f
                val length = when (action.motion) {
                    Motion.Pour -> if (tea) .75f else .47f + .27f * min(1f, (action.measure / 80).toFloat())
                    Motion.Drop -> if (action.id == "sugarSpoon") .94f else .56f
                    Motion.Place -> .29f
                    Motion.AddIce -> .83f
                    Motion.Muddle -> 1.45f
                    Motion.Stir -> 1.25f
                    Motion.Shake -> 2.54f
                    Motion.Reveal -> 1.74f
                    else -> 0f
                }
                var phase = if (reduced) 1f else (t / length).coerceIn(0f, 1f)
                var laps = 0f
                var blend = phase
                var amount = 0.0
                var exit = 0f
                var done = phase >= 1
                var hand: TinPose? = null
                when (action.motion) {
                    Motion.Pour -> {
                        val approach = if (reduced) 0f else .26f
                        val seconds = press?.seconds ?: 0f
                        manual = manual || seconds >= .28f
                        val active = (t - approach).coerceAtLeast(0f)
                        // Lag the dye at depth, independently of the display's refresh rate.
                        val dt = t - previous
                        previous = t
                        offset = offset.mixTo(press?.aim ?: 0f, 1 - exp(-dt / .058f))
                        middle = middle.mixTo(offset, 1 - exp(-dt / .16f))
                        wake = wake.mixTo(middle, 1 - exp(-dt / .24f))
                        if (!sounded && active > 0f && dashes == 0) { play("pour-2", true); sounded = true }
                        if (dashes > 0) {
                            released = if (manual) (1 + ((seconds - .327f) / .38f).toInt()).coerceIn(1, maximumDashes) else dashes
                            var arrived = 0f
                            for (i in 0 until released) arrived += if (reduced) 1f else smooth((dashFall(t, i) - .90f) / .15f)
                            val count = floor(arrived).toInt()
                            if (count > dropsLanded) { play("drop"); tick(); dropsLanded = count }
                            amount = count * 8.0 / 10.0
                            blend = if (manual && count > 0) 1f else arrived / dashes
                            if (count == released && (press?.held != true || count == maximumDashes) && closeAt == null) closeAt = t
                        } else if (manual) {
                            val requested = (seconds - .24f).coerceAtLeast(0f)
                            val held = if (press?.held == true) min(active, requested)
                                else min(requested, max(active, requested * smooth(active / .48f)))
                            val raw = if (active == 0f) 0.0 else BarMeasure.amount(held.toDouble(), action.measure,
                                action.before.room).coerceAtLeast(min(1.0, action.measure))
                            val lifted = press?.held != true && held >= requested - .001f
                            amount = if (!lifted) round(raw * 10.0) / 10.0
                                else BarMeasure.release(raw, action.measure, action.before.room)
                            blend = if (amount == 0.0) 0f else 1f
                            if (amount >= action.measure && !targetReached) {
                                targetReached = true
                                tick()
                            }
                            if (amount > 0 && (lifted || amount >= action.before.room) && closeAt == null) closeAt = t
                        } else {
                            blend = if (reduced) 1f else smooth(active / length)
                            amount = round(action.measure * blend * 10.0) / 10.0
                            if (press?.held != true && blend >= 1f && closeAt == null) closeAt = t
                        }
                        exit = closeAt?.let { if (reduced) 1f else ((t - it) / (if (tea) .38f else .255f)).coerceIn(0f, 1f) } ?: 0f
                        if (exit > 0f && dashes == 0) foley.stop()
                        done = exit >= 1
                    }
                    Motion.Muddle -> {
                        val following = press != null && !reduced && (press.held || press.aim > .15f || closeAt != null)
                        if (following) {
                            val held = press.held && t < 5f
                            if (!held && closeAt == null) closeAt = t
                            val end = closeAt?.let { ((t - it) / .58f).coerceIn(0f, 1f) } ?: 0f
                            phase = ((t / .19f).coerceAtMost(1f) * .35f).mixTo(1f, end)
                            offset = press.aim.mixTo(1f, smooth(end * 3f))
                            done = end >= 1f
                        } else offset = .5f - .5f * cos(smooth(((phase - .16f) / .71f)) * 6f * PI.toFloat())
                        crush = max(crush, offset)
                        if (offset > .73f && !sounded) { play("crush"); tick(); sounded = true }
                    }
                    Motion.Stir, Motion.Shake -> {
                        val stirring = action.motion == Motion.Stir
                        if (tin == null && !sounded) { play(if (stirring) "stir" else "shake", true); sounded = true }
                        val turns = press?.turns ?: 0f
                        val manualTurns = press != null && (press.held || abs(turns) > .15f || tin != null)
                        if (manualTurns && !reduced) {
                            val active = press.held && t < 8f
                            if (!active && closeAt == null && (tin == null || t >= .27f)) { closeAt = t; tick() }
                            if (tin != null) {
                                val grip = if (closeAt == null) press.grip ?: Offset.Zero else Offset.Zero
                                hand = tin.sample(grip, t - previous)
                                previous = t
                                if (active && hand.inertia.getDistanceSquared() > .0025f) lastStrike = t
                                if (active && t - lastStrike < .12f && !sounded) {
                                    play("shake", true)
                                    sounded = true
                                } else if (sounded && (!active || t - lastStrike > .16f)) {
                                    foley.stop()
                                    sounded = false
                                }
                            }
                            val end = closeAt?.let { smooth((t - it) / (if (stirring) .29f else 1.08f)) } ?: 0f
                            val hold = if (stirring) .74f else .42f
                            phase = if (end > 0f) hold.mixTo(1f, end) else (t / .26f).coerceAtMost(1f) * hold
                            laps = turns + end * if (abs(turns) < 1f) .88f else .19f
                            done = end >= 1f
                        } else laps = smooth(phase) * if (stirring) 2.1f else 4.4f
                        blend = if (stirring) smooth(phase * 1.42f) else smooth((phase - .76f) / .14f)
                        if (!stirring && phase > .62f && !targetReached) {
                            play("pour-2")
                            targetReached = true
                        }
                    }
                    else -> {
                        if (!sounded && (phase >= .23f || action.motion == Motion.Reveal)) {
                            play(when {
                                action.motion == Motion.AddIce -> "ice-2"
                                action.motion == Motion.Reveal -> "finish"
                                action.id == "sugarSpoon" -> "sprinkle"
                                else -> "seal"
                            })
                            sounded = true
                        }
                        if (action.motion == Motion.AddIce) blend = smooth((phase - .18f) / .69f)
                    }
                }
                session.animate(
                    if (reduced) BarFrame() else BarFrame(action.motion, t, phase, blend, offset, exit, laps, action.id, flow + t, middle, wake, tea, hand,
                        released, crush),
                    amount, manual,
                )
                if (done) break
            }
            val wishes = session.letter?.needs.orEmpty()
            val stamped = wishes.any { !it.met(action.before, session.catalog) && it.met(session.visible, session.catalog) }
            session.complete(action)
            if (stamped) tick()
        } finally { foley.stop() }
    }
}
