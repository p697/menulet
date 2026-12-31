package com.ziweiliu.xiaojiudan.core

/**
 * How wide a line runs in the heaviest sans, in its own type size. A page is composed before any text is measured, and where names decide
 * how large the glasses can be, a guess by the number of letters would be a third off for some.
 */
internal object BoldType {
    /** Instrument Sans Bold, from the space to the tilde, in thousandths. */
    private val letters = intArrayOf(190, 306, 482, 732, 652, 786, 774, 268, 456, 456, 441, 551, 285, 486, 285, 445, 682, 385, 563, 582, 622, 585, 623, 575, 606, 624, 285, 285, 551, 551, 551, 587,
        874, 736, 649, 750, 756, 626, 590, 763, 720, 254, 413, 722, 590, 894, 720, 798, 672, 815, 668, 652, 672, 700, 736, 1086, 716, 712, 635, 456, 445, 456, 551, 486,
        354, 571, 628, 562, 628, 574, 378, 628, 619, 270, 270, 569, 270, 950, 619, 604, 628, 628, 398, 504, 421, 611, 543, 816, 605, 543, 522, 456, 230, 456, 551)

    fun ems(text: String): Double = java.text.Normalizer.normalize(text, java.text.Normalizer.Form.NFD).codePoints().toArray().sumOf { c ->
        when {
            Character.getType(c) == Character.NON_SPACING_MARK.toInt() -> .0
            c in 32..126 -> letters[c - 32] / 1000.0
            c >= 0x2E80 -> 1.03
            else -> .62
        }
    }

    /** The widest part of a text that has to go on two lines, broken between words, or after half its letters where there are none. */
    fun longest(text: String): Double {
        val whole = ems(text); val count = text.codePointCount(0, text.length)
        return text.indices.filter { text[it] == ' ' && it > 0 && it < text.length - 1 }.minOfOrNull { maxOf(ems(text.take(it)), ems(text.drop(it + 1))) }
            ?: (whole * ((count + 1) / 2) / maxOf(1, count))
    }
}
