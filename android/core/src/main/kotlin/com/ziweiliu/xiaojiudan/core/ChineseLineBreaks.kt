package com.ziweiliu.xiaojiudan.core

/**
 * Where a short run of Chinese may break (iOS `ChineseLineBreaks`). Chinese can break between any two characters, so
 * the text is glued with word joiners where it must not: before closing punctuation, after opening punctuation, around
 * spaces and at either end of a clause. Each setting also glues every clause up to a length, longest first, so lines
 * end at punctuation whenever a clause fits on one.
 */
object ChineseLineBreaks {
    /** What to show, and the widest pieces it leaves unbreakable, to measure. */
    data class Setting(val text: String, val widest: List<String>)

    private const val closing = "，。、；：！？）」』》”’…"
    private const val opening = "（「『《“‘"
    private const val clauseEnds = "，。、；：！？"
    private const val noBreakSpace = '\u00A0'
    private const val joiner = '\u2060'

    fun settings(string: String): List<Setting> {
        val characters = string.replace(' ', noBreakSpace)
        val count = characters.length
        // glued[i]: no break between characters i and i + 1.
        val glued = BooleanArray((count - 1).coerceAtLeast(0)) { i ->
            val a = characters[i]
            val b = characters[i + 1]
            b in closing || a in opening || a == noBreakSpace || b == noBreakSpace || (narrow(a) && narrow(b)) ||
                a.isHighSurrogate()
        }
        val clauses = mutableListOf<IntRange>()
        var begin = 0
        characters.forEachIndexed { i, c -> if (c in clauseEnds) { clauses += begin..i; begin = i + 1 } }
        if (begin < count) clauses += begin until count
        // No clause leaves one of its characters alone at the end or the start of a line.
        for (clause in clauses) {
            val end = if (characters[clause.last] in clauseEnds) clause.last else clause.last + 1
            if (end - clause.first < 4) continue
            glued[clause.first] = true
            glued[end - 2] = true
        }
        val widths = clauses.map { width(characters.substring(it)) }
        return (widths.distinct().sortedDescending() + 0.0).map { limit ->
            val kept = glued.copyOf()
            clauses.forEachIndexed { index, clause -> if (widths[index] <= limit) for (i in clause.first until clause.last) kept[i] = true }
            setting(characters, kept)
        }.distinct()
    }

    private fun setting(characters: String, glued: BooleanArray): Setting {
        val text = StringBuilder()
        val piece = StringBuilder()
        val pieces = mutableListOf<String>()
        characters.forEachIndexed { i, c ->
            text.append(c)
            piece.append(c)
            if (i >= glued.size) return@forEachIndexed
            if (!glued[i]) {
                pieces += piece.toString()
                piece.clear()
            } else if (c != noBreakSpace && characters[i + 1] != noBreakSpace && !(narrow(c) && narrow(characters[i + 1])) && !c.isHighSurrogate()) {
                text.append(joiner)
            }
        }
        pieces += piece.toString()
        return Setting(text.toString(), pieces.sortedByDescending(::width).take(2))
    }

    /** Latin letters, figures and spaces: about half as wide as a Chinese character, and never broken inside a run. */
    private fun narrow(c: Char) = c.code < 128 || c == noBreakSpace

    /** Width in Chinese characters, near enough to compare pieces. */
    private fun width(characters: String) = characters.sumOf { if (narrow(it)) 0.55 else 1.0 }
}
