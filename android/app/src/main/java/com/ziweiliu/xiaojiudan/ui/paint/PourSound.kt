package com.ziweiliu.xiaojiudan.ui.paint

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingSoundPlayer
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** The sound of filling a glass: a recorded pour whose pitch climbs with the level, as it does in the kitchen. */
internal class PourSound(private val context: Context, private val scope: CoroutineScope) {
    private class Recording(val samples: ShortArray, val rate: Int, val channels: Int)

    private val audio = context.getSystemService(AudioManager::class.java)
    private var loop: Recording? = null
    private var voice: AudioTrack? = null
    private var task: Job? = null
    private var level = 0.0

    private val isWanted get() = audio.ringerMode == AudioManager.RINGER_MODE_NORMAL &&
        context.getSharedPreferences("mixing_playback", 0).getBoolean(MixingSoundPlayer.preferenceKey, true)

    fun start(height: Double) {
        level = height
        if (!isWanted) return
        task?.cancel(); drop()
        task = scope.launch {
            val recording = loop ?: withContext(Dispatchers.IO) { runCatching { seamless(read("Sounds/Mixing/pour-2.m4a")) }.getOrNull() } ?: return@launch
            loop = recording
            voice = runCatching {
                track(recording).apply {
                    setLoopPoints(0, recording.samples.size / recording.channels, -1)
                    setVolume(.7f)
                    play()
                }
            }.getOrNull()
            fill(level)
        }
    }

    fun fill(height: Double) {
        level = height
        val recording = loop ?: return
        voice?.let { runCatching { it.playbackRate = (recording.rate * (.82 + .62 * height * height)).roundToInt() } }
    }

    fun stop() {
        task?.cancel()
        val fading = voice ?: return
        voice = null
        scope.launch {
            for (step in 1..6) { runCatching { fading.setVolume(.7f * (1 - step / 6f)) }; delay(14) }
            runCatching { fading.release() }
        }
    }

    /** The bell of a finished one. */
    fun chime() {
        if (!isWanted) return
        scope.launch {
            val ending = withContext(Dispatchers.IO) { runCatching { read("Sounds/Coast/finish.m4a") }.getOrNull() } ?: return@launch
            val bell = runCatching { track(ending).apply { setVolume(.55f); play() } }.getOrNull() ?: return@launch
            delay(ending.samples.size / ending.channels * 1000L / ending.rate + 100)
            runCatching { bell.release() }
        }
    }

    private fun drop() { voice?.let { runCatching { it.release() } }; voice = null }

    private fun track(recording: Recording): AudioTrack {
        val bytes = recording.samples.size * 2
        return AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(recording.rate)
                .setChannelMask(if (recording.channels == 1) AudioFormat.CHANNEL_OUT_MONO else AudioFormat.CHANNEL_OUT_STEREO).build())
            .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(bytes).build()
            .apply { write(recording.samples, 0, recording.samples.size) }
    }

    private fun read(asset: String): Recording {
        val extractor = MediaExtractor()
        try {
            context.assets.openFd(asset).use { extractor.setDataSource(it.fileDescriptor, it.startOffset, it.length) }
            extractor.selectTrack(0)
            val format = extractor.getTrackFormat(0)
            val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            try {
                codec.configure(format, null, null, 0)
                codec.start()
                val pcm = ByteArrayOutputStream(); val info = MediaCodec.BufferInfo(); var fed = false
                while (true) {
                    if (!fed) codec.dequeueInputBuffer(10_000).takeIf { it >= 0 }?.let { index ->
                        val size = extractor.readSampleData(codec.getInputBuffer(index)!!, 0)
                        fed = size < 0
                        codec.queueInputBuffer(index, 0, maxOf(size, 0), extractor.sampleTime.coerceAtLeast(0), if (fed) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                        extractor.advance()
                    }
                    val index = codec.dequeueOutputBuffer(info, 10_000)
                    if (index < 0) continue
                    ByteArray(info.size).also { codec.getOutputBuffer(index)!!.apply { position(info.offset) }.get(it); pcm.write(it) }
                    codec.releaseOutputBuffer(index, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                }
                val out = codec.outputFormat
                val shorts = ByteBuffer.wrap(pcm.toByteArray()).order(ByteOrder.nativeOrder()).asShortBuffer()
                return Recording(ShortArray(shorts.remaining()).also(shorts::get),
                    out.getInteger(MediaFormat.KEY_SAMPLE_RATE), out.getInteger(MediaFormat.KEY_CHANNEL_COUNT))
            } finally { codec.release() }
        } finally { extractor.release() }
    }

    /** The steady middle of the recording, its end folded over its start. */
    private fun seamless(whole: Recording): Recording {
        val n = whole.channels; val count = whole.samples.size / n
        val from = count / 5; val length = count / 2; val overlap = length / 5
        val part = ShortArray(length * n) { at ->
            val i = at / n; val c = at % n
            val dry = whole.samples[(from + i) * n + c].toFloat()
            val t = i.toFloat() / overlap
            (if (i < overlap) dry * sqrt(t) + whole.samples[(from + length + i) * n + c] * sqrt(1 - t) else dry)
                .roundToInt().coerceIn(-32768, 32767).toShort()
        }
        return Recording(part, whole.rate, n)
    }
}
