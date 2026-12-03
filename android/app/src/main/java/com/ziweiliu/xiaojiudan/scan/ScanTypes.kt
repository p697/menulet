package com.ziweiliu.xiaojiudan.scan

import com.ziweiliu.xiaojiudan.core.LabelLine
import com.ziweiliu.xiaojiudan.core.LabelMatch
import com.ziweiliu.xiaojiudan.core.ListReading
import com.ziweiliu.xiaojiudan.core.L10n
import java.io.IOException

enum class RecognitionScript { LATIN, CHINESE }
enum class ScanMode { BOTTLE_LABELS, CABINET_LIST }
enum class HanNormalization { SYSTEM_ICU, CATALOG_VOCABULARY }
enum class ScanNotice { PARTIAL_SCRIPT_FAILURE, OVERLAPPING_ALTERNATIVES, CATALOG_HAN_FALLBACK }

data class TextBounds(val left: Double, val top: Double, val right: Double, val bottom: Double) {
    val width: Double get() = (right - left).coerceAtLeast(0.0)
    val height: Double get() = (bottom - top).coerceAtLeast(0.0)
    fun overlapsSameLine(other: TextBounds): Boolean {
        val area = minOf(width * height, other.width * other.height)
        if (area <= 0) return false
        val overlap = (minOf(right, other.right) - maxOf(left, other.left)).coerceAtLeast(0.0) *
            (minOf(bottom, other.bottom) - maxOf(top, other.top)).coerceAtLeast(0.0)
        return overlap / area >= 0.7
    }
}

/** Original OCR wording stays available even when two script passes produce competing readings. */
data class RecognizedLine(
    val text: String,
    val script: RecognitionScript,
    val imageIndex: Int,
    val bounds: TextBounds? = null,
    val corners: List<LabelLine.Point> = emptyList(),
    val confidence: Float? = null,
) {
    fun asLabelLine(): LabelLine = if (corners.size == 4) {
        // ML Kit returns clockwise: top-left, top-right, bottom-right, bottom-left.
        LabelLine.corners(text, bottomLeft = corners[3], bottomRight = corners[2], topLeft = corners[0])
    } else bounds?.let { LabelLine.box(text, it.left, it.top, it.width, it.height) } ?: LabelLine(text)
}

data class ImageReadout(
    val imageIndex: Int,
    val originalWidth: Int,
    val originalHeight: Int,
    val processedWidth: Int,
    val processedHeight: Int,
    val exifOrientation: Int,
    val originalLines: List<RecognizedLine>,
    val lines: List<RecognizedLine>,
    val completedScripts: Set<RecognitionScript>,
    val failedScripts: Set<RecognitionScript>,
)

/** This adapter has no repository dependency and never writes inventory or keeps photos. */
data class ScanResult(
    val mode: ScanMode,
    val images: List<ImageReadout>,
    val lines: List<RecognizedLine>,
    val matches: List<LabelMatch>,
    val listReading: ListReading?,
    val hanNormalization: HanNormalization,
    val notices: Set<ScanNotice>,
) {
    val requiresUserConfirmation: Boolean get() = true
}

class ScanImageException(val reason: Reason, cause: Throwable? = null) : IOException(reason.name, cause) {
    enum class Reason { UNSUPPORTED_URI, TOO_LARGE, UNREADABLE, INVALID_IMAGE }
}

class ScanRecognitionException(cause: Throwable? = null) : IOException("No text recognition model completed", cause)

/** Exact same-position duplicates collapse; differing readings remain visible for confirmation. */
internal object RecognitionMerge {
    fun lines(raw: List<RecognizedLine>): List<RecognizedLine> {
        val found = mutableListOf<RecognizedLine>()
        val keys = mutableListOf<String>()
        for (line in raw.filter { it.text.isNotBlank() }) {
            val key = L10n.searchKey(line.text)
            val existing = found.indices.firstOrNull { found[it].imageIndex == line.imageIndex && keys[it] == key &&
                found[it].bounds?.let { bounds -> line.bounds?.let(bounds::overlapsSameLine) } == true }
            if (existing == null) { found += line; keys += key }
            else if ((line.confidence ?: -1f) > (found[existing].confidence ?: -1f)) found[existing] = line
        }
        return found.sortedWith(compareBy<RecognizedLine> { it.imageIndex }.thenBy { it.bounds?.top ?: Double.MAX_VALUE }.thenBy { it.bounds?.left ?: Double.MAX_VALUE })
    }
    fun hasAlternatives(lines: List<RecognizedLine>): Boolean {
        val keys = lines.map { L10n.searchKey(it.text) }
        return lines.indices.any { i ->
            (i + 1 until lines.size).any { j ->
                val a = lines[i]; val b = lines[j]
                a.imageIndex == b.imageIndex && a.script != b.script && keys[i] != keys[j] &&
                    a.bounds?.let { box -> b.bounds?.let(box::overlapsSameLine) } == true
            }
        }
    }
}

internal object ScanImagePolicy {
    const val maximumBytes = 24 * 1024 * 1024
    const val maximumPixels = 4_000_000L
    const val maximumEdge = 2560
    const val maximumImages = 10
    data class Plan(val sampleSize: Int)
    fun plan(width: Int, height: Int): Plan {
        if (width <= 0 || height <= 0) throw ScanImageException(ScanImageException.Reason.INVALID_IMAGE)
        if (width > 50_000 || height > 50_000 || width.toLong() * height > 200_000_000) throw ScanImageException(ScanImageException.Reason.TOO_LARGE)
        var sample = 1
        fun decoded(value: Int): Long = (value.toLong() + sample - 1) / sample
        while (decoded(width) * decoded(height) > maximumPixels || maxOf(decoded(width), decoded(height)) > maximumEdge) sample *= 2
        return Plan(sample)
    }
}
