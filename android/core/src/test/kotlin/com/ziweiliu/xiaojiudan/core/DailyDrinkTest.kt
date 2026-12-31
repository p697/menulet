package com.ziweiliu.xiaojiudan.core

import java.time.ZoneOffset
import kotlin.test.*

class DailyDrinkTest {
    private val catalog = Fixture.catalog
    private fun drinks(owned: Set<String>, zero: Boolean = true) = MenuBuilder(catalog).menu(Pantry(owned), includesNonAlcoholic = zero).all
    private fun daily(owned: Set<String> = emptySet(), climate: DailyDrink.Climate = DailyDrink.Climate.north, recent: Set<String> = emptySet(),
        liked: List<String> = emptyList(), last: DailyDrink.Last? = null) =
        DailyDrink(catalog, drinks(owned), climate, recent, liked.mapNotNull(catalog::recipe), last)
    private val shelf = setOf("gin", "campari", "sweet_vermouth", "tonic_water", "lime_juice", "white_rum", "simple_syrup")
    private fun say(pick: DailyPick) = "${pick.day.key} ${pick.recipe} " + when (val reason = pick.reason) {
        is DailyReason.OneShort -> "oneShort:${reason.ingredient}"
        is DailyReason.Like -> "like:${reason.recipe}"
        else -> reason.toString().replaceFirstChar(Char::lowercase)
    }

    /**
     * Printed by iOS `DailyDrink` from the same bundled catalog. A phone of either kind shows the same drink on the same day;
     * after a change to the catalog or the rules, ask the Swift again rather than copying what Kotlin says.
     */
    @Test fun aDayHasTheSameDrinkAsOnIOS() {
        assertEquals(listOf("2026-12-24 mulled_wine christmas", "2026-12-25 hot_buttered_rum christmas", "2026-12-26 yuzu_toddy winterHot",
            "2026-12-27 brandy_milk_punch winter", "2026-12-28 raki_water oneShort:anise_spirit", "2026-12-29 tom_collins known",
            "2026-12-30 hot_spiked_cider winterHot", "2026-12-31 mojito yearEnd", "2027-01-01 blue_lagoon newYear"),
            daily().plan(Day(2026, 12, 24), 9).map(::say))
        assertEquals(listOf("2026-12-01 godfather winter", "2026-12-02 milano_torino atHome", "2026-12-03 cuba_libre oneShort:cola",
            "2026-12-04 alaska like:negroni", "2026-12-05 gimlet known", "2026-12-06 tom_collins weekend"),
            daily(shelf, recent = setOf("mojito", "daiquiri"), liked = listOf("negroni", "gimlet")).plan(Day(2026, 12, 1), 6).map(::say))
        val south = Day(2026, 11, 11)
        assertEquals(listOf("2026-11-11 cuba_libre lighter", "2026-11-12 gin_tonic atHome", "2026-11-13 calvados_tonic oneShort:apple_brandy",
            "2026-11-14 south_side like:margarita", "2026-11-15 paloma known", "2026-11-16 irish_coffee monday"),
            daily(setOf("gin", "tonic_water"), DailyDrink.Climate.south, liked = listOf("margarita"), last = DailyDrink.Last(south.adding(-1), .3)).plan(south, 6).map(::say))
    }

    @Test fun daysReadBackAndKnowTheirMonth() {
        val day = assertNotNull(Day.parse("2026-12-30"))
        assertEquals("2026-12-30", day.key); assertEquals("2027-01-01", day.adding(2).key)
        assertEquals(31, day.wholeMonth.size); assertEquals(29, Day(2028, 2, 1).wholeMonth.size)
        for (wrong in listOf("2026-13-01", "today", "", "2026-12", "2147483647-1-1")) assertNull(Day.parse(wrong), wrong)
        assertEquals(4, day.weekday)
        assertEquals(listOf(739980, 740406, 730120), listOf(day, Day(2028, 2, 29), Day(2000, 1, 1)).map { it.number })
        assertEquals("\"2026-12-30\"", Catalog.json.encodeToString(Day.serializer(), day))
        assertEquals(day, Catalog.json.decodeFromString(Day.serializer(), "\"2026-12-30\""))
        assertEquals(day, Day.of(day.noon(ZoneOffset.UTC), ZoneOffset.UTC))
        // A day the month does not have still counts and never stops the app.
        assertEquals("2026-03-03", assertNotNull(Day.parse("2026-02-31")).adding(0).key)
    }

    @Test fun aPlanIsSettledVariedAndExplained() {
        val start = Day(2026, 12, 1)
        val plan = daily(shelf).plan(start, 31)
        assertEquals(plan, daily(shelf).plan(start, 31))
        assertEquals(31, plan.map { it.recipe }.distinct().size, "No drink twice in a month")
        assertTrue(plan.map { it.reason::class }.distinct().size >= 5)
        assertEquals(DailyReason.YearEnd, plan.last().reason); assertEquals(DailyReason.Christmas, plan[23].reason)
        for (pick in plan) assertEquals(pick, Catalog.json.decodeFromString(DailyPick.serializer(), Catalog.json.encodeToString(DailyPick.serializer(), pick)))
    }

    @Test fun reasonsAreTrue() {
        val owned = setOf("gin", "tonic_water", "campari", "soda_water", "lime_juice")
        val byID = drinks(owned).associateBy { it.id }
        for (month in 1..12) for (pick in daily(owned, liked = listOf("negroni")).plan(Day(2027, month, 1), 28)) {
            val drink = byID.getValue(pick.recipe)
            when (val reason = pick.reason) {
                DailyReason.AtHome -> assertTrue(drink.canMake)
                is DailyReason.OneShort -> assertTrue(drink.missing.map { it.id } == listOf(reason.ingredient) && drink.needsConfirmation.isEmpty())
                DailyReason.WinterHot -> assertTrue(drink.recipe.ice == Ice.hot && (month == 12 || month < 3))
                DailyReason.Summer -> assertTrue(month in 6..8)
                is DailyReason.Like -> assertEquals("negroni", reason.recipe)
                else -> Unit
            }
            assertEquals(pick.reason == DailyReason.Known, pick.reason.text(catalog, L10n()) == null)
        }
        assertEquals("再添一样可乐，就能调了", DailyReason.OneShort("cola").text(catalog, L10n()))
        assertNull(DailyReason.Like("gone").text(catalog, L10n()))
    }

    @Test fun seasonsTurnOverSouthOfTheLine() {
        val january = Day(2027, 1, 5)
        for (climate in listOf(DailyDrink.Climate.south, DailyDrink.Climate.tropics))
            assertTrue(daily(climate = climate).plan(january, 20).none { it.reason == DailyReason.WinterHot || it.reason == DailyReason.Winter })
        assertEquals(listOf(DailyDrink.Climate.south, DailyDrink.Climate.tropics, DailyDrink.Climate.north), listOf("AU", "SG", "CN").map(DailyDrink::climate))
    }

    @Test fun todayStaysWhateverChanges() {
        val today = Day(2026, 11, 11)
        val kept = DailyPick(today, "mojito", DailyReason.Friday)
        val plan = daily(setOf("gin")).plan(today, 3, kept)
        assertEquals(kept, plan.first()); assertTrue(plan.drop(1).none { it.recipe == "mojito" })
        assertNotEquals(kept, daily().plan(today.adding(1), 1, kept).first())
        // A drink that is no longer in the catalog can't be kept.
        assertNotEquals("gone", daily().plan(today, 1, DailyPick(today, "gone", DailyReason.Known)).first().recipe)
        assertTrue(DailyDrink(catalog, emptyList()).plan(today, 3).isEmpty())
    }

    @Test fun aLightOneFollowsAStrongNight() {
        val today = Day(2026, 11, 11)
        assertEquals(DailyReason.Lighter, daily(last = DailyDrink.Last(today.adding(-1), .3)).plan(today, 1).first().reason)
        assertNotEquals(DailyReason.Lighter, daily(last = DailyDrink.Last(today.adding(-3), .3)).plan(today, 1).first().reason)
    }
}
