package com.ziweiliu.xiaojiudan.data

import com.ziweiliu.xiaojiudan.core.*
import org.junit.Assert.*
import org.junit.Test

class LocalNotesTest {
    private class Store : NoteStore {
        val values = mutableMapOf<String, String>()
        override fun read(key: String) = values[key]
        override fun write(key: String, value: String?) { if (value == null) values -= key else values[key] = value }
    }
    private val store = Store()
    private val month = MonthPage(2026, 12)

    @Test fun everythingIsThereWhenTheAppComesBack() {
        val notes = LocalNotes(store)
        val night = PartyNight(DrinkMenu.create("今晚")).order("DRINK", "Lin", L10n())
        val pick = DailyPick(Day(2026, 12, 30), "negroni", DailyReason.OneShort("gin"))
        notes.setNight(night); notes.setPick(pick); notes.repaint(month, MenuPosterStyle.lily)
        assertEquals(setOf("party.night.v1", "today.pick.v1", "month.styles.v1"), store.values.keys)
        val back = LocalNotes(store)
        assertEquals(night, back.night.value); assertEquals(pick, back.pick.value); assertEquals(mapOf("24324" to "lily"), back.monthStyles.value)
        back.setNight(null); back.repaint(month, MenuPosterStyle.window)
        assertNull(LocalNotes(store).night.value); assertTrue(LocalNotes(store).monthStyles.value.isEmpty())
        assertEquals(pick, LocalNotes(store).pick.value)
    }

    @Test fun whoeverSaysTheDaysDrinkFirstSettlesIt() {
        val notes = LocalNotes(store); val today = Day(2026, 12, 30)
        fun pick(id: String, day: Day = today) = DailyPick(day, id, DailyReason.Known)
        // The widget and the page worked it out at the same moment, from the same yesterday.
        notes.say(pick("mojito", today.adding(-1)), null)
        val yesterday = notes.pick.value
        notes.say(pick("negroni"), yesterday); notes.say(pick("gimlet"), yesterday)
        assertEquals(pick("negroni"), LocalNotes(store).pick.value)
        // A drink that is gone gives way to one worked out without it.
        notes.say(pick("daiquiri"), pick("negroni"))
        assertEquals(pick("daiquiri"), LocalNotes(store).pick.value)
    }

    @Test fun theFirstColourIsToldOnce() {
        assertTrue(LocalNotes(store).isFirstColour())
        assertFalse(LocalNotes(store).isFirstColour())
    }

    @Test fun aNoteThatCannotBeReadIsNoneAndIsNotThrownAway() {
        store.values += mapOf("party.night.v1" to "{", "month.styles.v1" to "[]", "today.pick.v1" to """{"day":"someday","recipe":"negroni","reason":{"type":"known"}}""")
        val before = store.values.toMap()
        val notes = LocalNotes(store)
        assertTrue(notes.night.value == null && notes.pick.value == null && notes.monthStyles.value.isEmpty())
        assertEquals(before, store.values)
    }

    @Test fun clearingEverythingIsSeenByTheOpenPage() {
        val notes = LocalNotes(store)
        notes.setNight(PartyNight(DrinkMenu.create("今晚"))); notes.repaint(month, MenuPosterStyle.dots)
        store.values.clear(); notes.reload()
        assertNull(notes.night.value); assertTrue(notes.monthStyles.value.isEmpty())
    }
}
