package com.ziweiliu.xiaojiudan.core

import java.time.Duration
import java.time.Instant
import java.time.ZoneId

/** A line of the journal, as much of it as says who it was for. */
data class JournalLine(val id: String, val recipe: String?, val at: Instant, val note: String = "")

/**
 * Which lines of the journal were written by an evening with friends, and not by the reader about themselves. Nothing marks
 * them as such: the menu of an evening is kept with its guests, and the drinks it served were written down with it.
 */
class KeptEvenings(menus: List<DrinkMenu>, private val zone: ZoneId = ZoneId.systemDefault()) {
    private class Evening(val at: Instant, val guests: List<String>, val drinks: Set<String>)

    private val evenings = menus.mapNotNull { menu ->
        val guests = menu.guests ?: return@mapNotNull null
        Evening(DrinkMenu.instant(menu.date ?: return@mapNotNull null), guests, menu.drinks.mapTo(mutableSetOf()) { it.snapshot.recipe.id })
    }

    /**
     * The ids of the lines evenings wrote. The hour tells them from the same drink the reader had that day. A menu whose
     * date was changed by hand has lost the hour, and there the names of everybody who came do.
     */
    fun lines(journal: List<JournalLine>): Set<String> {
        if (evenings.isEmpty()) return emptySet()
        val days = journal.groupBy { Day.of(it.at, zone) }
        return evenings.flatMapTo(mutableSetOf()) { evening ->
            val served = days[Day.of(evening.at, zone)].orEmpty().filter { it.recipe in evening.drinks }
            // An archive keeps its dates to the second.
            served.filter { Duration.between(it.at, evening.at).abs() <= Duration.ofSeconds(1) }
                .ifEmpty { served.filter { line -> evening.guests.isNotEmpty() && evening.guests.all { it in line.note } } }
                .map { it.id }
        }
    }
}
