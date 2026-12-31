package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.ZoneOffset

class DayBookTest {
    private val catalog = CatalogFixture.catalog
    private val zone = ZoneOffset.UTC
    private val today = Day(2026, 12, 30)
    private fun at(hour: Int, day: Day = today): Instant = day.date.atTime(hour, 0).toInstant(zone)
    private fun recipe(id: String) = catalog.recipe(id)!!
    private fun AppState.pour(id: String, hour: Int, day: Day = today) = pouring(recipe(id), recipe(id).name, at(hour, day), zone)
    private fun AppState.drink(id: String, hour: Int, day: Day = today) = drinking(recipe(id), recipe(id).name, catalog, now = at(hour, day), zone = zone)
    private fun book(state: AppState, styles: Map<String, String> = emptyMap()) = DayBook.of(state, catalog, styles, zone)

    @Test fun aDayKeepsTheLastGlassPoured() {
        val once = AppState().pour("negroni", 9)
        assertEquals(PourRecord("2026-12-30", "negroni", recipe("negroni").name, recipe("negroni").look.colors, "2026-12-30T09:00:00Z"), once.pours.single())
        assertSame(once, once.pour("negroni", 10))
        val other = once.pour("negroni", 9, today.adding(-1)).pour("mojito", 11)
        assertEquals(listOf("2026-12-29" to "negroni", "2026-12-30" to "mojito"), other.pours.map { it.day to it.recipe })
        BackupValidation.validate(BackupArchive.from(other))
    }

    @Test fun aDrinkIsWrittenDownOnceADay() {
        val state = AppState(cabinet = listOf(CabinetItem("gin", brand = "London"))).drink("negroni", 9)
        val entry = state.journal.single()
        assertEquals("negroni", entry.recipe); assertEquals(0, entry.rating); assertEquals("2026-12-30T09:00:00Z", entry.date)
        assertEquals(recipe("negroni"), entry.recordedRecipe(catalog))
        assertSame(state, state.drink("negroni", 20))
        assertEquals(3, state.drink("mojito", 20).drink("negroni", 9, today.adding(1)).journal.size)
        BackupValidation.validate(BackupArchive.from(state))
    }

    @Test fun onlyWhatTheTapWroteIsTakenBack() {
        val before = AppState().pour("negroni", 8).drink("mojito", 9)
        val after = before.drink("negroni", 10); val made = after.journal.last()
        assertEquals(before, after.takingBack(made))
        assertFalse(book(after.takingBack(made)).drunk(today).contains("negroni"))
        // Something was written to it since.
        val told = after.copy(journal = after.journal.dropLast(1) + made.copy(note = "很好"))
        assertSame(told, told.takingBack(made))
        assertSame(before, before.takingBack(made))
    }

    @Test fun whatWasDrunkStandsBeforeWhatWasPoured() {
        val yesterday = today.adding(-1)
        val state = AppState().pour("gimlet", 8).drink("mojito", 22).drink("negroni", 20).pour("gimlet", 8, yesterday)
            .let { it.copy(journal = it.journal + JournalEntry(title = "我的水", date = at(21, yesterday).toString()), pours = it.pours + PourRecord("someday", "gimlet", "?", emptyList())) }
        val book = book(state)
        assertEquals("mojito", book.days.getValue(today).recipe?.id); assertTrue(book.days.getValue(today).isDrunk)
        assertEquals(setOf("mojito", "negroni"), book.drunk(today)); assertTrue(book.drunk(yesterday).isEmpty())
        // The reader's own words borrow the colours of the glass poured that day.
        assertEquals("我的水" to recipe("gimlet").look.colors, book.days.getValue(yesterday).let { it.title to it.colors })
        assertEquals(setOf(today, yesterday), book.days.keys)
        assertEquals(setOf("gimlet", "mojito", "negroni"), book.month(2026, 12).glasses.mapNotNull { it.recipe?.id }.toSet())
        assertEquals(listOf("#C98B45"), book(AppState(journal = listOf(JournalEntry(title = "?", date = at(9).toString())))).days.getValue(today).colors)
    }

    private fun AppState.evening(vararg ids: String, day: Day = today): AppState {
        var night = PartyNight(ids.fold(DrinkMenu.create("今晚")) { menu, id -> menu.adding(recipe(id), catalog) })
        for (drink in night.menu.drinks) night = night.order(drink.id, "Lin", L10n()).toggleMade(drink.id)
        return puttingAway(night, emptySet(), catalog, L10n(), at(23, day), zone)
    }

    @Test fun anEveningNeverReplacesWhatTheReaderDidThemselves() {
        val drunk = book(AppState().drink("mojito", 18).evening("negroni", "gin_tonic"))
        assertEquals("mojito", drunk.days.getValue(today).recipe?.id); assertTrue(drunk.days.getValue(today).isDrunk)
        assertEquals("Served is not drunk", setOf("mojito"), drunk.drunk(today))
        assertEquals(1, drunk.month(2026, 12).drunk); assertEquals(3, drunk.month(2026, 12).glasses.size)

        val poured = book(AppState().pour("gimlet", 9).evening("negroni"))
        assertEquals("gimlet", poured.days.getValue(today).recipe?.id); assertFalse(poured.days.getValue(today).isServed)

        val only = book(AppState().evening("negroni"))
        assertEquals("negroni", only.days.getValue(today).recipe?.id); assertTrue(only.days.getValue(today).isServed)
        assertTrue(only.drunk(today).isEmpty()); assertEquals(0, only.month(2026, 12).drunk)
    }

    @Test fun theSameDrinkForTheReaderAndForFriends() {
        val before = AppState().drink("negroni", 18)
        val after = before.evening("negroni")
        assertEquals("One line a day for a drink", before.journal, after.journal)
        assertTrue(book(after).days.getValue(today).isDrunk); assertEquals(setOf("negroni"), book(after).drunk(today))
        // Served first, and had afterwards: the reader's own is written down beside it, once.
        val night = AppState().evening("negroni", day = today.adding(-1))
        val own = night.drinking(recipe("negroni"), "Negroni", catalog, at(23, today.adding(-1)).plusSeconds(1200), zone)
        assertEquals(2, own.journal.size); assertEquals(night.journal, own.journal.take(1))
        assertSame(own, own.drinking(recipe("negroni"), "Negroni", catalog, at(23, today.adding(-1)).plusSeconds(1300), zone))
        assertTrue(book(own).days.getValue(today.adding(-1)).isDrunk)
    }

    @Test fun monthsAreInTheirChosenStyle() {
        val state = AppState().pour("negroni", 9).pour("mojito", 9, Day(2026, 11, 3))
        val months = book(state, mapOf("24324" to "lily", "24323" to "from the future")).months
        assertEquals(listOf(12 to MenuPosterStyle.lily, 11 to MenuPosterStyle.window), months.map { it.month to it.style })
        assertTrue(book(state).month(2020, 1).glasses.isEmpty())
    }

    @Test fun todaysDrinkIsKeptAndRecentOnesWait() {
        fun picks(state: AppState, kept: DailyPick? = null) = dailyPicks(state, catalog, book(state), today, kept, DailyDrink.Climate.north) { true }
        val first = picks(AppState())
        assertEquals(7, first.size); assertEquals(today, first.first().day)
        val had = AppState().drink(first[1].recipe, 9, today.adding(-3)).drink("old_fashioned", 22, today.adding(-1))
        val next = picks(had, first.first())
        assertEquals("Said once, it stands", first.first(), next.first())
        assertTrue(next.drop(1).none { it.recipe == first[1].recipe || it.recipe == "old_fashioned" })
        // Pouring today's own glass does not move it either.
        assertEquals(first.first(), picks(AppState().pour(first.first().recipe, 9)).first())
        assertEquals(DailyReason.Lighter, dailyPicks(AppState().drink("old_fashioned", 22, Day(2026, 11, 10)), catalog, book(AppState().drink("old_fashioned", 22, Day(2026, 11, 10))),
            Day(2026, 11, 11), null, DailyDrink.Climate.north) { true }.first().reason)
    }

    @Test fun stockingOnlyAdds() {
        val state = AppState(cabinet = listOf(CabinetItem("gin", brand = "London")))
        val stocked = state.stocking(listOf("gin", "lime_juice", "lime_juice", "water"))
        assertEquals(listOf("gin" to "London", "lime_juice" to null), stocked.cabinet.map { it.ingredient to it.brand })
        assertSame(stocked, stocked.stocking(listOf("lime_juice")))
    }
}
