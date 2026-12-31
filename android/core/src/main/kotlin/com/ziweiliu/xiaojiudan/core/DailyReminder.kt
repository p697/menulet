package com.ziweiliu.xiaojiudan.core

import java.time.Duration
import java.time.Instant
import java.time.ZoneId

/**
 * One quiet line a day with the name of the day's drink (iOS `DailyReminder`). Off until the reader picks an hour. It speaks
 * of the week the app was last opened in and no further, so whoever stops opening the app stops hearing from it.
 *
 * iOS hands the system a week of lines at once. Android wakes the app for one at a time, and the drink is only looked up
 * then, so what the line names is always what the first page would show.
 */
data class DailyReminder(
    /** The hour of the reader's own day; null while it is off. */
    val hour: Int?,
    /** When the app was last in front of the reader, or the hour picked. */
    val opened: Instant?,
    /** The last day a line was shown for. */
    val said: Day? = null,
) {
    /** When to wake next, or null when there is nothing left to say. An hour already past waits for tomorrow. */
    fun next(now: Instant, zone: ZoneId): Instant? {
        val today = Day.of(now, zone)
        // One more than the week, for a day whose hour is gone.
        return (0..DAYS).map(today::adding).filter { speaks(it, zone) }.firstNotNullOfOrNull { day -> time(day, zone)?.takeIf { it > now } }
    }

    /**
     * The day to speak of now that the phone has been woken, or null. `poured` are the days with something in them. A phone
     * that slept through the hour may still say it for a while, never on another day, and not to a reader who has been in
     * the app since.
     */
    fun due(now: Instant, zone: ZoneId, poured: Set<Day>): Day? {
        val day = Day.of(now, zone)
        val time = time(day, zone) ?: return null
        val late = Duration.between(time, now)
        return day.takeIf { speaks(day, zone) && time > opened && day !in poured && !late.isNegative && late <= LATE }
    }

    private fun time(day: Day, zone: ZoneId): Instant? = hour?.let { day.date.atTime(it, 0).atZone(zone).toInstant() }

    /**
     * Within the week of the last visit, and not said before. A phone carried west can live a day twice, so the day before
     * counts too; further back the clock was simply wrong, and what was noted under it holds nobody back.
     */
    private fun speaks(day: Day, zone: ZoneId): Boolean {
        val visit = Day.of(opened ?: return false, zone)
        return day >= visit.adding(-1) && day < visit.adding(DAYS) && (said == null || day > said || day < said.adding(-1))
    }

    /** What a line says: the drink and its own words, and nothing else. */
    data class Note(val day: Day, val title: String, val body: String)

    companion object {
        /** What the reader can choose from. */
        val hours = listOf(17, 19, 21)
        /** As many days as the first page plans. */
        const val DAYS = 7
        private val LATE: Duration = Duration.ofHours(3)

        fun note(pick: DailyPick, catalog: Catalog, words: L10n): Note? =
            catalog.recipe(pick.recipe)?.let { Note(pick.day, words.recipeName(it), words.recipeContent(it, it.tagline)) }
    }
}
