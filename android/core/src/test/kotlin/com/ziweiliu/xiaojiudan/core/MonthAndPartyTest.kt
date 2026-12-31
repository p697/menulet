package com.ziweiliu.xiaojiudan.core

import java.time.ZoneOffset
import kotlin.test.*

class MonthAndPartyTest {
    private val catalog = Fixture.catalog
    private fun mark(day: Int, id: String, drunk: Boolean = false, month: Int = 12): DayMark {
        val recipe = catalog.recipe(id)
        return DayMark(Day(2026, month, day), recipe?.name ?: id, recipe, recipe?.look?.colors.orEmpty(), drunk)
    }

    @Test fun aMonthHoldsEachDrinkOnce() {
        val pages = MonthPage.pages(listOf(mark(3, "mojito"), mark(9, "mojito", true), mark(12, "mojito", true), mark(5, "negroni"), mark(2, "gimlet", month = 11)))
        assertEquals(listOf(12, 11), pages.map { it.month })
        assertEquals(listOf("negroni", "mojito"), pages.first().glasses.map { it.recipe?.id })
        assertEquals(9, pages.first().glasses.last().day.day); assertEquals(1, pages.first().drunk)
    }

    @Test fun thePictureKeepsWhatWasDrunk() {
        val poured = listOf("mojito", "negroni", "gimlet", "daiquiri", "margarita", "manhattan", "paloma").mapIndexed { i, id -> mark(i + 10, id) }
        val page = MonthPage.pages(poured + mark(1, "old_fashioned", true)).single()
        assertEquals(MonthPage.PANES, page.painted.size)
        assertEquals("old_fashioned", page.painted.first().recipe?.id, "A drink that was had is never crowded out by pours")
        val painting = page.painting(catalog, L10n())
        assertEquals(painting, page.painting(catalog, L10n())); assertTrue(painting.isValid)
        assertEquals(6, painting.drinks.size); assertEquals(MenuPosterStyle.window, painting.selectedPosterStyle)
        val repainted = page.copy(style = MenuPosterStyle.lily).painting(catalog, L10n())
        assertEquals(MenuPosterStyle.lily, repainted.selectedPosterStyle); assertEquals(painting.drinks, repainted.drinks)
    }

    @Test fun aMonthSaysNoMoreThanIsKnown() {
        val served = mark(20, "gimlet").copy(isServed = true)
        fun counted(vararg marks: DayMark, words: L10n = L10n()) = MonthPage.pages(marks.toList()).single().counted(words)
        assertEquals("倒过 2 种", counted(mark(3, "mojito"), mark(5, "negroni")))
        assertEquals("喝过 1 种", counted(mark(3, "mojito"), mark(5, "negroni", true)))
        assertEquals("调过 2 种", counted(mark(3, "mojito"), mark(5, "negroni", true), served), "Friends had one of them")
        assertEquals("喝过 1 种", counted(mark(21, "gimlet", true), served), "One the reader had too is one the reader had")
    }

    /** Identities printed by iOS `MonthPage`: the same month is the same document on both. */
    @Test fun aMonthIsTheSameDocumentAsOnIOS() {
        val page = MonthPage.pages(listOf(mark(3, "mojito"), mark(9, "mojito", true), mark(5, "negroni"), mark(6, "我的水"))).single()
        val menu = page.painting(catalog, L10n(), ZoneOffset.UTC)
        assertEquals(24324, page.id)
        assertEquals("B1FB20FC-5230-C2A6-C117-51B5BB5DCA1D", menu.id)
        assertEquals(listOf("8ED6BC26-C453-9C30-BEEA-3BC2FF61888B" to "negroni", "42B7B73E-BD17-0EEC-52A8-DD33114379AE" to "mojito"), menu.drinks.map { it.id to it.snapshot.recipe.id })
        assertEquals("十二月" to "December", menu.title to menu.subtitle)
        assertEquals("2026-12-01T12:00:00Z", DrinkMenu.instant(menu.createdAt).toString())
        val english = page.painting(catalog, Fixture.l10n("en"), ZoneOffset.UTC)
        assertEquals("December" to "", english.title to english.subtitle)
    }

    private fun ready(owned: Set<String>) = MenuBuilder(catalog).menu(Pantry(owned), includesNonAlcoholic = true).all
    private fun evening(all: List<DrinkSummary>, seed: Long, count: Int = 5) = PartyPick.drinks(catalog, all, count, seed)

    @Test fun anEveningIsVariedLightToStrongAndHasOneWithoutAlcohol() {
        val all = ready(catalog.ingredients.keys)
        val evenings = (1L..30L).map { evening(all, it) }
        for ((index, drinks) in evenings.withIndex()) {
            assertEquals(5, drinks.map { it.cocktailID }.distinct().size); assertEquals(5, drinks.size)
            assertEquals(drinks.last(), drinks.single { it.isNonAlcoholic })
            assertTrue(drinks.dropLast(1).map { it.base }.distinct().size >= 3)
            assertEquals(drinks, evening(all, index + 1L))
        }
        assertTrue(evenings.map { drinks -> drinks.map { it.id } }.distinct().size > 15)
    }

    /** Printed by iOS `PartyPick`. The last seed is UInt64.max. */
    @Test fun aSeedGivesTheSameEveningAsOnIOS() {
        val all = ready(catalog.ingredients.keys)
        assertEquals("cosmopolitan dark_n_stormy trader_vics_sour boulevardier thai_iced_tea", evening(all, 1).joinToString(" ") { it.id })
        assertEquals("spritz irish_coffee pineapple_daiquiri sazerac shirley_temple", evening(all, 4).joinToString(" ") { it.id })
        assertEquals("mimosa gin_tonic three_dots_and_a_dash white_russian half_and_half", evening(all, -1).joinToString(" ") { it.id })
    }

    @Test fun onlyWhatIsAtHomeIsOffered() {
        val summaries = ready(setOf("gin", "campari", "sweet_vermouth", "tonic_water"))
        val makeable = summaries.filter { it.canMake }.map { it.id }.toSet()
        assertTrue(evening(summaries, 4).all { it.id in makeable })
        assertTrue(evening(ready(emptySet()), 4).size < PartyPick.FEWEST)
        val candidates = PartyPick.candidates(summaries)
        assertEquals(makeable, candidates.filter { it.missing == null }.map { it.recipe.id }.toSet())
        assertEquals(12, candidates.count { it.missing != null })
        assertEquals(candidates.size, candidates.map { it.recipe.cocktailID }.distinct().size)
    }
}
