package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.json.JsonPrimitive
import java.time.Instant
import java.time.ZoneOffset
import kotlin.test.*

class KeptEveningsTest {
    private val catalog = Fixture.catalog
    private val day = Day(2026, 12, 30)
    private fun evening(vararg ids: String, date: String? = "2026-12-30T22:15:30Z", guests: List<String>? = listOf("Lin", "Mia")) =
        ids.fold(DrinkMenu.create("今晚").copy(date = date?.let(::JsonPrimitive), guests = guests)) { menu, id -> menu.adding(catalog.recipe(id)!!, catalog) }
    private fun line(id: String, at: String, note: String = "") = JournalLine("$id $at", id, Instant.parse(at), note)
    private fun lines(menu: DrinkMenu, vararg journal: JournalLine) = KeptEvenings(listOf(menu), ZoneOffset.UTC).lines(journal.toList())
    private fun mark(id: String, drunk: Boolean = false, served: Boolean = false, on: Day = day) =
        catalog.recipe(id)!!.let { DayMark(on, it.name, it, it.look.colors, drunk, served) }

    @Test fun anEveningIsKnownByItsMenuAndTheHourItWasPutAway() {
        val negroni = line("negroni", "2026-12-30T22:15:30Z"); val tonic = line("gin_tonic", "2026-12-30T22:15:30.7Z")
        val own = line("old_fashioned", "2026-12-30T22:15:30Z")
        assertEquals(setOf(negroni.id, tonic.id), lines(evening("negroni", "gin_tonic"), negroni, tonic, own), "Not on the menu, not of the evening")
        assertTrue(lines(evening("negroni", guests = null), negroni).isEmpty(), "A menu nobody was asked to is no evening")
        assertTrue(lines(evening("negroni", date = null), negroni).isEmpty())
        assertEquals(setOf(negroni.id), lines(evening("negroni", guests = emptyList()), negroni))
        assertTrue(lines(evening("negroni"), line("negroni", "2026-12-29T22:15:30Z")).isEmpty())
    }

    @Test fun theSameDrinkInBothStaysTheReaders() {
        val own = line("negroni", "2026-12-30T18:00:00Z"); val served = line("mojito", "2026-12-30T22:15:30Z")
        assertEquals(setOf(served.id), lines(evening("negroni", "mojito"), own, served))
        val later = line("mojito", "2026-12-30T23:40:00Z")
        assertEquals(setOf(served.id), lines(evening("negroni", "mojito"), own, served, later))
    }

    @Test fun aMenuDatedByHandIsKnownByWhoCame() {
        val menu = evening("negroni", "mojito", date = "2026-12-30T00:00:00Z")
        val own = line("negroni", "2026-12-30T18:00:00Z", "和Lin"); val served = line("mojito", "2026-12-30T22:15:30Z", "和Lin、Mia")
        assertEquals(setOf(served.id), lines(menu, own, served))
        assertTrue(lines(menu.copy(guests = emptyList()), served).isEmpty(), "Nothing says so, so it is the reader's")
    }

    @Test fun anEveningFillsAnEmptyDayAndReplacesNothing() {
        val drunk = mark("mojito", drunk = true); val poured = mark("gimlet"); val served = mark("negroni", served = true)
        assertEquals(drunk, DayMark.standing(listOf(served, drunk)).getValue(day))
        assertEquals(poured, DayMark.standing(listOf(served, poured)).getValue(day))
        assertEquals(poured, DayMark.standing(listOf(poured, served)).getValue(day))
        assertEquals(drunk, DayMark.standing(listOf(served, poured, drunk)).getValue(day))
        assertEquals(served, DayMark.standing(listOf(served, mark("daiquiri", served = true))).getValue(day))
        assertEquals(mapOf(day to served, day.adding(1) to poured.copy(day = day.adding(1))),
            DayMark.standing(listOf(mark("gimlet", on = day.adding(1)), served)))
    }

    @Test fun aMonthPaintsWhatWasServedOnlyWhereThereIsRoom() {
        val poured = listOf("mojito", "gimlet", "daiquiri", "margarita", "manhattan").mapIndexed { i, id -> mark(id, on = Day(2026, 12, i + 1)) }
        val page = MonthPage.pages(poured + mark("negroni", served = true) + mark("gin_tonic", served = true) + mark("mojito", served = true)).single()
        assertEquals(MonthPage.PANES, page.painted.size)
        assertTrue(poured.all { it in page.painted }, "Neither crowded out nor moved to the evening")
        assertEquals(0, page.drunk)
        val both = MonthPage.pages(listOf(mark("negroni", served = true, on = Day(2026, 12, 2)), mark("negroni", drunk = true))).single()
        assertEquals(day, both.glasses.single().day); assertEquals(1, both.drunk)
    }
}
