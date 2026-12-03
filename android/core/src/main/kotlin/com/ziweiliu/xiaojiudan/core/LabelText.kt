package com.ziweiliu.xiaojiudan.core

import java.text.Normalizer
import kotlin.math.hypot

/** Text normalization and geometry are independent of the OCR provider. */
internal class FoldedText(raw: String) {
    val words: List<String>
    val offsets: List<Int>
    val characters: String
    val boundaries: Set<Int>
    val hasCJK: Boolean
    val length: Int get() = characters.length
    val isDistinctive: Boolean get() = if (hasCJK) length >= 3 else characters.count { it.isLetter() } >= 4
    init {
        val folded = Normalizer.normalize(L10n.searchKey(raw), Normalizer.Form.NFC)
        val words = mutableListOf<String>(); val word = StringBuilder(); var wordIsCJK = false
        for (char in folded) {
            if (char in apostrophes) continue
            if (!char.isLetterOrDigit()) {
                if (word.isNotEmpty()) words += word.toString()
                word.clear(); continue
            }
            val cjk = isCJK(char)
            if (cjk != wordIsCJK && word.isNotEmpty()) { words += word.toString(); word.clear() }
            wordIsCJK = cjk; word.append(char)
        }
        if (word.isNotEmpty()) words += word.toString()
        this.words = words
        var offset = 0
        offsets = words.map { val current = offset; offset += it.length; current }
        characters = words.joinToString("")
        fun singleLetter(word: String) = word.length == 1 && !isCJK(word.first())
        boundaries = words.indices.filter { it == 0 || !(singleLetter(words[it - 1]) && singleLetter(words[it])) }.map { offsets[it] }.toSet() + characters.length
        hasCJK = characters.any(::isCJK)
    }
    fun units(span: TextSpan): Int = words.zip(offsets).sumOf { (word, start) ->
        val overlap = minOf(start + word.length, span.end) - maxOf(start, span.start)
        when { overlap <= 0 -> 0; isCJK(word.first()) -> overlap; else -> 1 }
    }
    fun share(span: TextSpan): Double = units(span).toDouble() / units(TextSpan(0, length)).coerceAtLeast(1)
    fun ranges(phrase: FoldedText): List<TextSpan> {
        if (phrase.length == 0 || phrase.length > length) return emptyList()
        return (0..length - phrase.length).mapNotNull { start ->
            val end = start + phrase.length
            if ((phrase.hasCJK || start in boundaries && end in boundaries) && characters.regionMatches(start, phrase.characters, 0, phrase.length)) TextSpan(start, end) else null
        }
    }
    companion object {
        fun isCJK(char: Char): Boolean = char.isLetter() && char.code >= 0x2E80
        private val apostrophes = setOf('\'', '\u2019', '\u2018', '\u02BC', '`')
    }
}

internal data class TextSpan(val start: Int, val end: Int) {
    fun covers(other: TextSpan): Boolean = start <= other.start && other.end <= end
    fun overlaps(other: TextSpan): Boolean = start < other.end && other.start < end
}

/** Corners use one uniformly scaled coordinate system; it may be rotated or have either y direction. */
data class LabelLine(val text: String, val frame: Frame? = null) {
    data class Point(val x: Double, val y: Double) {
        operator fun plus(other: Point) = Point(x + other.x, y + other.y)
        operator fun minus(other: Point) = Point(x - other.x, y - other.y)
        operator fun div(value: Double) = Point(x / value, y / value)
        fun dot(other: Point): Double = x * other.x + y * other.y
        val length: Double get() = hypot(x, y)
    }
    data class Frame(val origin: Point, val along: Point, val up: Point)
    internal fun isNear(other: LabelLine): Boolean {
        val a = frame ?: return false; val b = other.frame ?: return false
        val length = a.along.length; val height = a.up.length; val otherLength = b.along.length
        if (length <= 0 || height <= 0 || otherLength <= 0) return false
        val x = a.along / length; val y = a.up / height
        if (x.dot(b.along) / otherLength <= 0.9) return false
        val corners = listOf(b.origin, b.origin + b.along, b.origin + b.up, b.origin + b.along + b.up).map { it - a.origin }
        val xs = corners.map { it.dot(x) }; val ys = corners.map { it.dot(y) }
        val overlap = minOf(xs.max(), length) - maxOf(xs.min(), 0.0)
        val gap = maxOf(ys.min() - height, -ys.max())
        return overlap > 0 && gap <= 1.5 * maxOf(height, b.up.length)
    }
    companion object {
        fun box(text: String, x: Double, y: Double, width: Double, height: Double): LabelLine =
            LabelLine(text, Frame(Point(x, y), Point(width, 0.0), Point(0.0, height)))
        fun corners(text: String, bottomLeft: Point, bottomRight: Point, topLeft: Point): LabelLine =
            LabelLine(text, Frame(bottomLeft, bottomRight - bottomLeft, topLeft - bottomLeft))
    }
}

internal object LabelLexicon {
    private val listOpeners = listOf("配料", "原料", "原辅料", "含有", "过敏", "致敏", "ingredients", "ingredient", "contains", "may contain", "allergens", "allergen").map(::FoldedText)
    private val phrases = listOf("fine champagne", "grande champagne", "petite champagne", "香槟区", "蛋白质").map(::FoldedText)
    private val followers = listOf("cask", "casks", "barrel", "barrels", "wood", "finish", "vanilla", "of", "桶", "味", "风味").map(::FoldedText)
    fun opensList(line: FoldedText): Boolean = listOpeners.any { line.ranges(it).firstOrNull()?.start == 0 }
    fun runsOn(line: String): Boolean = line.trimEnd().lastOrNull() in setOf('、', ',', '，', ';', '；')
    fun describesSomethingElse(span: TextSpan, line: FoldedText): Boolean = phrases.any { line.ranges(it).any { found -> found.covers(span) } }
        || followers.any { line.ranges(it).any { found -> found.start == span.end } }
}
