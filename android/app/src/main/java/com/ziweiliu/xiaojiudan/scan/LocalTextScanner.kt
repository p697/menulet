package com.ziweiliu.xiaojiudan.scan

import android.content.Context
import android.net.Uri
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.Text
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.LabelLine
import com.ziweiliu.xiaojiudan.core.LabelMatcher
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.core.matchList
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import java.util.concurrent.Executor
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * Bundled Latin + Chinese OCR. Images and recognized text are never sent to our server or stored here.
 * ML Kit's own performance/usage telemetry is separate; see README.md for the disclosure boundary.
 * Keep one instance per active catalog/language; cancel the calling Job when the review is dismissed.
 */
class LocalTextScanner(
    context: Context,
    private val catalog: Catalog,
    private val l10n: L10n = L10n(),
    private val traditionalTranslations: Map<String, String> = emptyMap(),
) {
    private val resolver = context.applicationContext.contentResolver
    private val normalizer by lazy { AndroidHanNormalizer.create(catalog, traditionalTranslations) }
    private val matcher by lazy { LabelMatcher(catalog, l10n, normalizer::simplify) }
    private val oneScan = Semaphore(1)

    suspend fun scan(uri: Uri, mode: ScanMode = ScanMode.BOTTLE_LABELS): ScanResult = scan(listOf(uri), mode)

    suspend fun scan(uris: List<Uri>, mode: ScanMode = ScanMode.CABINET_LIST): ScanResult = oneScan.withPermit {
        require(uris.isNotEmpty() && uris.size <= ScanImagePolicy.maximumImages) { "Select between 1 and 10 images" }
        withContext(Dispatchers.Default) {
            val readouts = mutableListOf<ImageReadout>()
            for ((index, uri) in uris.withIndex()) {
                currentCoroutineContext().ensureActive()
                // Decode and OCR one image at a time; a 10-image import never holds 10 bitmaps.
                readouts += withTimeout(60_000) { readImage(uri, index) }
            }
            currentCoroutineContext().ensureActive()
            val lines = readouts.flatMap { it.lines }
            require(lines.size <= 5000 && lines.sumOf { it.text.toByteArray(Charsets.UTF_8).size.toLong() } <= 1_000_000) { "Recognition output exceeds its supported size" }
            val reading = if (mode == ScanMode.CABINET_LIST) matcher.matchList(lines.map { it.text }) else null
            // Spatial evidence is never shared between two photos.
            val matches = reading?.matches ?: ScanReview.mergePhotoMatches(readouts.flatMap { image -> matcher.matchLabels(image.lines.map { it.asLabelLine() }) })
            val notices = buildSet {
                if (readouts.any { it.failedScripts.isNotEmpty() }) add(ScanNotice.PARTIAL_SCRIPT_FAILURE)
                if (RecognitionMerge.hasAlternatives(lines)) add(ScanNotice.OVERLAPPING_ALTERNATIVES)
                if (normalizer.mode == HanNormalization.CATALOG_VOCABULARY) add(ScanNotice.CATALOG_HAN_FALLBACK)
            }
            currentCoroutineContext().ensureActive()
            ScanResult(mode, readouts, lines, matches, reading, normalizer.mode, notices)
        }
    }

    suspend fun pastedList(text: String) = withContext(Dispatchers.Default) {
        require(text.toByteArray().size <= 1_000_000)
        val lines = com.ziweiliu.xiaojiudan.core.PastedList.lines(text)
        lines to matcher.matchList(lines)
    }

    private suspend fun readImage(uri: Uri, index: Int): ImageReadout {
        val decoded = ScanImageDecoder.decode(resolver, uri)
        try {
            val raw = mutableListOf<RecognizedLine>(); val completed = mutableSetOf<RecognitionScript>(); val failed = mutableSetOf<RecognitionScript>()
            var lastFailure: Exception? = null
            val scripts = if (l10n.isChinese) listOf(RecognitionScript.CHINESE, RecognitionScript.LATIN) else listOf(RecognitionScript.LATIN, RecognitionScript.CHINESE)
            for (script in scripts) {
                currentCoroutineContext().ensureActive()
                try { raw += recognize(decoded.lease, script, index); completed += script }
                catch (cancelled: CancellationException) { throw cancelled }
                catch (failure: Exception) { failed += script; lastFailure = failure }
            }
            if (completed.isEmpty()) throw ScanRecognitionException(lastFailure)
            currentCoroutineContext().ensureActive()
            return ImageReadout(index, decoded.originalWidth, decoded.originalHeight, decoded.lease.bitmap.width, decoded.lease.bitmap.height,
                decoded.orientation, raw, RecognitionMerge.lines(raw), completed, failed)
        } finally { decoded.lease.release() }
    }

    private suspend fun recognize(lease: BitmapLease, script: RecognitionScript, index: Int): List<RecognizedLine> {
        nativeSlot.acquire()
        return suspendCancellableCoroutine { continuation ->
            if (!continuation.isActive) { nativeSlot.release(); return@suspendCancellableCoroutine }
            val recognizer: TextRecognizer = try {
                when (script) {
                    RecognitionScript.LATIN -> TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                    RecognitionScript.CHINESE -> TextRecognition.getClient(ChineseTextRecognizerOptions.Builder().build())
                }
            } catch (failure: Exception) { nativeSlot.release(); continuation.resumeWithException(failure); return@suspendCancellableCoroutine }
            lease.retain()
            try {
                recognizer.process(InputImage.fromBitmap(lease.bitmap, 0)).addOnCompleteListener(directExecutor) { task ->
                    try {
                        if (continuation.isActive) {
                            when {
                                task.isCanceled -> continuation.cancel()
                                !task.isSuccessful -> continuation.resumeWithException(task.exception ?: ScanRecognitionException())
                                else -> continuation.resume(toLines(task.result, script, index))
                            }
                        }
                    } catch (failure: Exception) {
                        if (continuation.isActive) continuation.resumeWithException(failure)
                    } finally {
                        runCatching { recognizer.close() }
                        lease.release(); nativeSlot.release()
                    }
                }
                // ML Kit process() exposes no cancellation token. Cancelled callers resume promptly;
                // native work may finish in the background, holding this lease until its completion callback.
            } catch (failure: Exception) {
                runCatching { recognizer.close() }; lease.release(); nativeSlot.release()
                if (continuation.isActive) continuation.resumeWithException(failure)
            }
        }
    }

    private fun toLines(text: Text, script: RecognitionScript, index: Int): List<RecognizedLine> {
        val lines = text.textBlocks.flatMap { it.lines }
        require(lines.size <= 5000 && text.text.toByteArray(Charsets.UTF_8).size <= 1_000_000) { "Recognition output exceeds its supported size" }
        return lines.map { line ->
            RecognizedLine(line.text, script, index,
                bounds = line.boundingBox?.let { TextBounds(it.left.toDouble(), it.top.toDouble(), it.right.toDouble(), it.bottom.toDouble()) },
                corners = line.cornerPoints?.map { LabelLine.Point(it.x.toDouble(), it.y.toDouble()) }.orEmpty(),
                confidence = line.confidence.takeIf { it.isFinite() && it in 0f..1f })
        }
    }
    companion object {
        private val directExecutor = Executor { it.run() }
        // Activity recreation creates a new scanner; cancelled ML Kit work may still own its bitmap.
        // Share the native slot so repeated rotations cannot stack uninterruptible recognizers.
        private val nativeSlot = Semaphore(1)
    }
}
