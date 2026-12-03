package com.ziweiliu.xiaojiudan.ui.art.mixing

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.isActive
import kotlinx.coroutines.withContext
import java.io.File
import kotlin.coroutines.coroutineContext
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/**
 * Small, seekable Foley cues taken from the same visible streams and ice contacts as the renderer (iOS
 * `MixingSoundScore`). Built once off the main thread; the frame loop only looks up the current cues.
 */
internal class MixingSoundScore(board: MixingStoryboard, cancelled: () -> Boolean = { false }) {
    data class Cue(val id: Int, val asset: String, val start: Double, val duration: Double) {
        val end get() = start + duration
    }

    val cues: List<Cue>

    init {
        val cues = mutableListOf<Cue>()
        fun append(asset: String, start: Double, duration: Double) {
            if (!start.isFinite() || !duration.isFinite() || duration <= 0.02) return
            cues += Cue(cues.size, asset, max(0.0, start), min(duration, board.duration - start))
        }
        var pour = 0
        var ice = 0
        val rate = 30.0
        for ((index, beat) in board.beats.withIndex()) {
            if (cancelled()) break
            val start = board.start(index)
            val duration = beat.duration
            when (val action = beat.action) {
                is Action.Pour, is Action.Float, is Action.Rinse, Action.Strain, Action.Dump, is Action.Decant,
                Action.ReturnToMixing, Action.Roll, Action.Prep(Technique.discardMeltwater) -> {
                    var opened: Double? = null
                    val samples = ceil(duration * rate).toInt()
                    for (tick in 0..samples) {
                        val offset = min(duration, tick / rate)
                        val flowing = tick < samples && MixingMotion.sample(board, start + offset).streams.any { it.strength > 0.035 }
                        if (flowing && opened == null) opened = offset
                        val from = opened
                        if (!flowing && from != null) {
                            val asset = if (action == Action.Strain || action == Action.Dump) "strain" else "pour-${pour++ % 4 + 1}"
                            append(asset, start + from, offset - from + 0.025)
                            opened = null
                        }
                    }
                }
                Action.Ice -> {
                    fun landed(time: Double) = MixingMotion.sample(board, time).ice.filter { it.landed }.map { "${it.target}:${it.id}" }.toSet()
                    var previous = landed(start)
                    for (tick in 1..ceil(duration * rate).toInt()) {
                        val offset = min(duration - 0.000001, tick / rate)
                        val now = landed(start + offset)
                        repeat((now - previous).size) {
                            append("ice-${ice % 5 + 1}", start + offset - 0.012, 0.17)
                            ice += 1
                        }
                        previous = now
                    }
                }
                // A dry shake must not play an ice-filled shaker recording.
                Action.Shake -> if (board.frame(start).mixingIce > 0.001) append("shake", start + duration * 0.18, duration * 0.64)
                Action.Stir -> append("stir", start + duration * 0.18, duration * 0.68)
                Action.Seal -> append("seal", start + duration * 0.3, min(0.52, duration * 0.7))
                Action.Unseal -> append("unseal", start + duration * 0.3, min(0.54, duration * 0.7))
                else -> Unit
            }
        }
        this.cues = cues.sortedBy { it.start }
    }

    fun active(time: Double): List<Cue> = if (!time.isFinite()) emptyList() else cues.filter { it.start <= time && time < it.end }
}

/**
 * Timeline-driven playback: seeking selects only sounds active at the new time, never replays skipped contacts, and
 * stopping releases every audible voice. Recordings come from the shared iOS Foley assets.
 */
internal class MixingSoundPlayer private constructor(
    private val audio: AudioManager, private val score: MixingSoundScore, private val players: Map<String, MediaPlayer>,
) {
    private val voices = mutableMapOf<Int, MediaPlayer>()
    private var lastTime: Double? = null

    fun update(time: Double, playing: Boolean) {
        // Like iOS's ambient session, a silenced phone stays silent.
        if (!playing || !time.isFinite() || audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) { stop(); return }
        val active = score.active(time)
        lastTime?.let { if (time < it || time - it > 0.2) stopVoices() }
        lastTime = time
        val ids = active.map { it.id }.toSet()
        voices.keys.filter { it !in ids }.forEach { id -> voices.remove(id)?.let { runCatching { it.pause() } } }
        for (cue in active) {
            val player = players[cue.asset] ?: continue
            // Retimed or very short pours can end before the recording's baked-in fade. Never amplify it;
            // soften that boundary to avoid a cut-off click.
            val volume = (min(1.0, (time - cue.start) / 0.025) * min(1.0, (cue.end - time) / 0.055)).toFloat().coerceIn(0f, 1f)
            runCatching {
                val rate = (player.duration / 1000.0 / cue.duration).coerceIn(0.5, 2.0)
                val expected = ((time - cue.start) * rate * 1000).toLong().coerceIn(0, max(0, player.duration - 1).toLong())
                if (cue.id !in voices) {
                    // One recording plays one voice; a later cue of the same asset takes it over.
                    voices.entries.filter { it.value === player }.map { it.key }.forEach(voices::remove)
                    player.seekTo(expected, MediaPlayer.SEEK_CLOSEST)
                    player.playbackParams = player.playbackParams.setSpeed(rate.toFloat())
                    player.start()
                    voices[cue.id] = player
                } else if (abs(player.currentPosition - expected) > 120) player.seekTo(expected, MediaPlayer.SEEK_CLOSEST)
                player.setVolume(volume, volume)
            }.onFailure { voices.remove(cue.id); runCatching { player.pause() } }
        }
    }

    private fun stopVoices() {
        voices.values.forEach { runCatching { it.pause() } }
        voices.clear()
    }

    fun stop() { stopVoices(); lastTime = null }
    fun release() { stop(); players.values.forEach { it.release() } }

    companion object {
        const val preferenceKey = "sound_enabled"

        suspend fun prepare(context: Context, board: MixingStoryboard): MixingSoundPlayer {
            val loaded = mutableMapOf<String, MediaPlayer>()
            try {
                return withContext(Dispatchers.Default) {
                    val job = coroutineContext
                    val score = MixingSoundScore(board) { !job.isActive }
                    job.ensureActive()
                    withContext(Dispatchers.IO) {
                        for (asset in score.cues.map { it.asset }.distinct()) {
                            coroutineContext.ensureActive()
                            loaded[asset] = load(context, asset)
                        }
                    }
                    MixingSoundPlayer(context.getSystemService(AudioManager::class.java), score, loaded)
                }
            } catch (failure: Throwable) {
                loaded.values.forEach { it.release() }
                throw failure
            }
        }

        private fun load(context: Context, asset: String): MediaPlayer {
            val player = MediaPlayer()
            try {
                player.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                val path = "Sounds/Mixing/$asset.m4a"
                val descriptor = runCatching { context.assets.openFd(path) }.getOrNull()
                if (descriptor != null) descriptor.use { player.setDataSource(it.fileDescriptor, it.startOffset, it.length) }
                else {
                    // Compressed assets cannot be opened as a descriptor; play a cached copy instead.
                    val file = File(context.cacheDir, "mixing-audio/$asset.m4a")
                    file.parentFile?.mkdirs()
                    if (!file.isFile) context.assets.open(path).use { input -> file.outputStream().use { input.copyTo(it) } }
                    player.setDataSource(file.absolutePath)
                }
                player.prepare()
                return player
            } catch (failure: Exception) {
                player.release()
                throw failure
            }
        }
    }
}
