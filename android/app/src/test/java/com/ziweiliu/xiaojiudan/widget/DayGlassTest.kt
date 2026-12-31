package com.ziweiliu.xiaojiudan.widget

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.*
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.ZoneOffset

/** What the widget shows and the evening's line says, against what the first page would. */
class DayGlassTest {
    private val catalog = CatalogFixture.catalog
    private val zone = ZoneOffset.UTC
    private val today = Day(2026, 12, 30)
    private fun at(hour: Int, day: Day = today): Instant = day.date.atTime(hour, 0).toInstant(zone)
    private fun AppState.pour(id: String, day: Day = today) = catalog.recipe(id)!!.let { pouring(it, it.name, at(9, day), zone) }
    private fun glass(state: AppState, day: Day = today, kept: DailyPick? = null) = DayGlass.of(state, catalog, day, kept, DailyDrink.Climate.north, zone) { true }
    private fun page(state: AppState, day: Day = today, kept: DailyPick? = null) =
        dailyPicks(state, catalog, DayBook.of(state, catalog, zone = zone), day, kept, DailyDrink.Climate.north) { true }.first()
    private fun line(state: AppState, reminder: DailyReminder, day: Day = today, kept: DailyPick? = null): DailyReminder.Note? {
        val glass = glass(state, day, kept)
        return reminder.due(at(19, day), zone, glass.poured)?.let { DailyReminder.note(glass.pick!!, glass.catalog, L10n()) }
    }

    @Test fun itIsTheDrinkOfTheFirstPage() {
        val state = AppState(cabinet = listOf("gin", "lime", "sugar_syrup", "campari", "sweet_vermouth").map { CabinetItem(it) })
        for (day in (0..9).map(today::adding)) assertEquals(page(state, day), glass(state, day).pick)
        assertFalse(glass(state).isFull)
    }

    @Test fun whatWasSaidForTodayStandsAndTomorrowIsAnotherGlass() {
        val kept = DailyPick(today, "gimlet", DailyReason.Known)
        assertEquals("gimlet", glass(AppState(), kept = kept).drink?.id)
        val tomorrow = glass(AppState().pour("gimlet"), today.adding(1), kept)
        assertFalse(tomorrow.isFull); assertEquals(today.adding(1), tomorrow.pick?.day); assertNotEquals("gimlet", tomorrow.drink?.id)
    }

    @Test fun aFilledDayShowsWhatIsInItAndSaysNothing() {
        val kept = DailyPick(today, "gimlet", DailyReason.Known); val reminder = DailyReminder(19, at(12))
        val gimlet = catalog.recipe("gimlet")!!
        assertEquals(DailyReminder.Note(today, gimlet.name, gimlet.tagline), line(AppState(), reminder, kept = kept))
        val poured = AppState().pour("negroni")
        assertTrue(glass(poured, kept = kept).isFull); assertEquals("negroni", glass(poured, kept = kept).drink?.id)
        assertNull(line(poured, reminder, kept = kept))
        assertNotNull("The next day has a line of its own", line(poured, reminder, today.adding(1), kept))
        assertNull(line(AppState(), reminder.copy(hour = null), kept = kept))
    }

    @Test fun aDrinkInTheReadersOwnWordsIsNotGivenAnothersName() {
        val state = AppState(journal = listOf(JournalEntry(title = "自己瞎调的", date = at(20).toString())))
        assertFalse(glass(state).isFull); assertEquals(glass(state).pick?.recipe, glass(state).drink?.id)
        assertNull("Nor asked about in the evening", line(state, DailyReminder(19, at(12))))
    }

    @Test fun theWordsStandWhereTheShapeHasRoomForThem() {
        assertEquals(GlassPlace.Small, GlassPlace.of(110f, 110f)); assertEquals(GlassPlace.Small, GlassPlace.of(160f, 180f))
        assertEquals(GlassPlace.Wide, GlassPlace.of(320f, 110f)); assertEquals(GlassPlace.Wide, GlassPlace.of(330f, 190f))
        assertEquals("As it was first placed", GlassPlace.Tall, GlassPlace.of(260f, 280f))
    }

    @Test fun theLaunchersShortcutsLeadToDrinksThatExist() {
        val shown = WidgetRepository.recommendations(AppState(), catalog, today.date)
        assertEquals(3, shown.size); assertTrue(shown.all { catalog.recipe(it.id) != null })
        for (tab in listOf("cabinet", "search", "menu")) assertEquals(tab, (AppRoute.parse("xiaojiudan://tab/$tab") as AppRoute.Tab).id)
    }
}
