package com.ziweiliu.xiaojiudan.core

import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.ZoneId

class DailyReminderTest {
    private val catalog = Fixture.catalog
    private val shanghai = ZoneId.of("Asia/Shanghai")
    private val today = Day(2026, 12, 30)
    private fun at(day: Day, hour: Int, minute: Int = 0, zone: ZoneId = shanghai): Instant = day.date.atTime(hour, minute).atZone(zone).toInstant()
    private val evening = DailyReminder(19, at(today, 12))
    private fun DailyReminder.next(now: Instant) = next(now, shanghai)
    private fun DailyReminder.due(now: Instant, vararg poured: Day) = due(now, shanghai, poured.toSet())

    @Test fun nothingIsSaidUntilAnHourIsPicked() {
        val off = evening.copy(hour = null)
        assertNull(off.next(at(today, 12))); assertNull(off.due(at(today, 19)))
        assertNull("Never opened", evening.copy(opened = null).next(at(today, 12)))
    }

    @Test fun anHourAlreadyPastWaitsForTomorrow() {
        assertEquals(at(today, 19), evening.next(at(today, 12)))
        assertEquals(at(today.adding(1), 19), evening.next(at(today, 19)))
        assertEquals(at(today.adding(1), 19), evening.next(at(today, 22)))
        assertEquals("Another hour picked", at(today, 21), evening.copy(hour = 21).next(at(today, 20)))
    }

    @Test fun aDayAlreadyPouredIsLeftAlone() {
        assertEquals(today, evening.due(at(today, 19)))
        assertNull(evening.due(at(today, 19), today))
        assertEquals("Yesterday's glass says nothing about today", today, evening.due(at(today, 19), today.adding(-1)))
    }

    @Test fun aDayIsSpokenOfOnce() {
        val said = evening.copy(said = today)
        assertNull(said.due(at(today, 19, 5)))
        assertEquals(at(today.adding(1), 19), said.next(at(today, 19, 5)))
        assertEquals("A later hour the same evening", at(today.adding(1), 21), said.copy(hour = 21).next(at(today, 20)))
    }

    @Test fun aPhoneThatSleptMayStillSayItForAWhile() {
        assertNull(evening.due(at(today, 18, 59)))
        assertEquals(today, evening.due(at(today, 21, 50)))
        assertNull(evening.due(at(today, 22, 30)))
        assertNull("Last night is over", evening.copy(hour = 21).due(at(today.adding(1), 0, 10)))
    }

    @Test fun nobodyIsToldWhatTheyHaveJustSeen() {
        assertNull("In the app since", evening.copy(opened = at(today, 19, 2)).due(at(today, 19, 10)))
        assertNull("The hour was picked after it had passed", evening.copy(hour = 17, opened = at(today, 18)).due(at(today, 18, 30)))
    }

    @Test fun itFallsSilentWithinAWeekOfTheLastVisit() {
        var now = at(today, 12); val days = mutableListOf<Day>(); var reminder = evening
        while (true) {
            now = reminder.next(now) ?: break
            val day = reminder.due(now) ?: break
            days += day; reminder = reminder.copy(said = day)
        }
        assertEquals((0..6).map(today::adding), days)
        assertEquals("Opened again", at(today.adding(20), 19), reminder.copy(opened = at(today.adding(20), 8)).next(at(today.adding(20), 8)))
    }

    @Test fun theHourIsTheOneOnTheReadersOwnClock() {
        val losAngeles = ZoneId.of("America/Los_Angeles")
        // Said in Shanghai on the 30th; it is still the 30th, and then the 29th, further west.
        val said = evening.copy(said = today)
        assertNull(said.due(at(today, 19, zone = losAngeles), losAngeles, emptySet()))
        assertEquals(at(today.adding(1), 19, zone = losAngeles), said.next(at(today.adding(-1), 21, zone = losAngeles), losAngeles))
        // Not said yet: the alarm moves with the clock.
        assertEquals(at(today, 19, zone = losAngeles), evening.next(at(today, 12, zone = losAngeles), losAngeles))
        // The night the clocks go forward, seven in the evening is still seven.
        val spring = Day(2027, 3, 14)
        assertEquals(Instant.parse("2027-03-15T02:00:00Z"), DailyReminder(19, at(spring, 1, zone = losAngeles)).next(at(spring, 1, zone = losAngeles), losAngeles))
    }

    @Test fun aClockThatWasWrongHoldsNobodyBack() {
        assertEquals(at(today, 19), evening.copy(said = Day(2031, 1, 1)).next(at(today, 12)))
        assertNull("Opened under the wrong clock", evening.copy(opened = at(Day(2031, 1, 1), 9)).next(at(today, 12)))
    }

    @Test fun theLineNamesTheDrinkAndItsOwnWordsOnly() {
        val negroni = catalog.recipe("negroni")!!
        assertEquals(DailyReminder.Note(today, negroni.name, negroni.tagline), DailyReminder.note(DailyPick(today, "negroni", DailyReason.Known), catalog, L10n()))
        assertNull(DailyReminder.note(DailyPick(today, "gone", DailyReason.Known), catalog, L10n()))
    }
}
