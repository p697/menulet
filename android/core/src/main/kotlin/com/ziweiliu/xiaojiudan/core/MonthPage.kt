package com.ziweiliu.xiaojiudan.core

import java.time.Month
import java.time.ZoneId
import java.time.format.TextStyle
import java.util.Locale
import java.util.UUID

/**
 * The drinks of one month, each once: what was poured by hand and, better, what was drunk (iOS `MonthPage`). It is what
 * the month's picture is painted from, and nothing in it is a count to keep up.
 */
data class MonthPage(
    val year: Int, val month: Int,
    /** Earliest first. */
    val glasses: List<DayMark> = emptyList(),
    /** How the month is painted. */
    val style: MenuPosterStyle = MenuPosterStyle.window,
) {
    val id: Int get() = idOf(year, month)
    val first: Day get() = Day(year, month, 1)
    val drunk: Int get() = glasses.count { it.isDrunk }
    /** Those that were really made, whoever drank them. */
    val made: Int get() = glasses.count { it.isDrunk || it.isServed }

    /** How many drinks there were, and what is known of them: friends had some of those made for an evening. */
    fun counted(words: L10n): String = when {
        made == 0 -> words.count("倒过 {0} 种", glasses.size)
        glasses.any { it.isServed } -> words.count("调过 {0} 种", made)
        else -> words.count("喝过 {0} 种", drunk)
    }

    /**
     * The glasses in the picture: those drunk, then those poured, then those served to friends, the latest first when there
     * are more than it holds.
     */
    val painted: List<DayMark> get() =
        glasses.filter { it.recipe != null }.reversed().sortedByDescending { it.standing }.take(PANES).sortedWith(earliest)

    /**
     * The month as one picture, stained glass unless another was chosen. The same drinks always give the same document, so
     * its paint is made once.
     */
    fun painting(catalog: Catalog, words: L10n, zone: ZoneId = ZoneId.systemDefault()): DrinkMenu {
        val blank = DrinkMenu.create(Month.of(month).getDisplayName(TextStyle.FULL_STANDALONE, words.locale), first.noon(zone)).copy(
            id = name("month-$id"),
            subtitle = if (words.isChinese || words.language in setOf("ja", "ko")) Month.of(month).getDisplayName(TextStyle.FULL, Locale.ENGLISH) else "",
        ).withPosterStyle(style)
        val menu = painted.mapNotNull { it.recipe }.fold(blank) { menu, recipe -> menu.adding(recipe, catalog) }
        return menu.copy(drinks = menu.drinks.map { it.copy(id = name("glass-" + it.snapshot.recipe.id)) })
    }

    companion object {
        /** As many glasses as fit in one window. */
        const val PANES = 6
        private val earliest = compareBy<DayMark> { it.day }.thenBy { it.title }

        fun idOf(year: Int, month: Int): Int = year * 12 + month

        /** Every month with something in it, newest first. A drink had twice stands on the first day it was drunk, or else poured. */
        fun pages(marks: List<DayMark>): List<MonthPage> = marks.groupBy { it.day.year to it.day.month }.map { (date, marks) ->
            val kept = linkedMapOf<String, DayMark>()
            for (mark in marks) {
                val key = mark.recipe?.cocktailID ?: ("“" + mark.title)
                val before = kept[key]
                if (before == null || (if (mark.standing != before.standing) mark.standing > before.standing else mark.day < before.day)) kept[key] = mark
            }
            MonthPage(date.first, date.second, kept.values.sortedWith(earliest))
        }.sortedByDescending { it.id }

        /** An identity that depends on nothing but the words. Each half is written low byte first, as iOS lays it out. */
        private fun name(words: String): String {
            fun hash(seed: ULong): Long = words.toByteArray().fold(seed) { hash, byte -> (hash xor byte.toUByte().toULong()) * 0x100000001B3uL }.toLong()
            return UUID(java.lang.Long.reverseBytes(hash(0xCBF29CE484222325uL)), java.lang.Long.reverseBytes(hash(0x9E3779B97F4A7C15uL))).toString().uppercase()
        }
    }
}
