package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class BarLetterTest {
    private val catalog = Fixture.catalog
    private val letters = Catalog.json.decodeFromString<List<BarLetter>>(Fixture.resource("coast-letters.json"))

    private fun BarCup.add(id: String, ml: Int = 30) = assertNotNull(pour(id, ml.toDouble()))
    private fun begin(id: String) = letters.first { it.id == id }.start().cup

    @Test fun eachGuestAsksInTheirOwnWordsAndLegacyLettersStillHaveAWish() {
        val translations = Catalog.json.decodeFromString<Map<String, Map<String, String>>>(Fixture.resource("coast.json"))
        assertEquals(6, letters.map { it.request }.distinct().size)
        assertEquals(6, letters.map { it.title }.distinct().size)
        for (guest in letters) {
            assertTrue(guest.title.isNotBlank())
            val twist = assertNotNull(guest.twist)
            assertTrue(twist.key == "stir" || twist.key in guest.tray)
            assertTrue(guest.request.isNotBlank())
            assertEquals(guest.request, guest.invitation)
            assertEquals(guest.wish, guest.copy(request = "").invitation)
            translations.forEach { (locale, strings) ->
                for (key in listOf(twist.line, "照这杯调", "原杯留在随心调"))
                    assertTrue(!strings[key].isNullOrBlank(), "$locale $key")
                assertTrue(!strings[guest.request].isNullOrBlank(), locale)
                assertTrue(!strings[guest.title].isNullOrBlank(), locale)
            }
        }
    }

    @Test fun guestsVolunteerInOrderOnlyForCompleteGlassesWithoutARealReply() {
        val tea = BarCup(ice = Ice.cubes).add("jasmine_tea", 35).add("soda_water", 9)
        val scented = assertNotNull(tea.decorate(Garnish.limeWheel))
        assertNull(BarLetter.willingGuest(letters, scented, catalog, emptyMap()))
        val complete = scented.add("soda_water", 1)
        assertEquals("petals", BarLetter.willingGuest(letters, complete, catalog, emptyMap())?.id)
        val saved = mapOf("petals" to tea)
        assertEquals("waltz", BarLetter.willingGuest(letters, complete, catalog, saved)?.id)
        assertNull(BarLetter.willingGuest(letters, complete, catalog, saved + ("waltz" to complete)))
        val dark = Ingredient("home-dark", "Dark bottle", kind = IngredientKind.spirit)
        val custom = catalog.withUserContent(listOf(dark), emptyList())
        assertNull(BarLetter.willingGuest(letters, tea.add(dark.id, 20), custom, emptyMap()))
        assertNull(BarLetter.willingGuest(letters, tea.add("gin", 20), catalog, emptyMap()))
    }

    @Test fun sixInvitationsEachLeaveExactlyOneRealActionForThePlayer() {
        val tea = BarCup().add("pea_tea", 60)
        val samples = mapOf(
            "indigo" to tea.add("lemon_juice", 15),
            "encore" to assertNotNull(BarCup().add("espresso", 60).shake(catalog)),
            "waltz" to BarCup(ice = Ice.cubes).add("tonic_water", 60),
            "postmark" to BarCup().add("coffee", 60).add("milk", 30),
            "horizon" to BarCup(ice = Ice.cubes).add("orange_juice", 60),
            "petals" to tea,
        )
        assertEquals(6, letters.mapNotNull { it.twist?.key }.distinct().size)
        for ((id, original) in samples) {
            val visitor = assertNotNull(BarLetter.oneStepAway(letters, original, catalog) { true })
            assertEquals(id, visitor.id)
            assertFalse(visitor.ready(original, catalog))
            val variant = assertNotNull(visitor.twist?.preview(original, catalog))
            assertTrue(visitor.ready(variant, catalog), id)
            assertTrue(variant.fits())
            assertTrue(variant.doses.containsAll(original.doses) && variant.garnish.containsAll(original.garnish))
            if (id == "indigo") {
                val next = BarLetter.oneStepAway(letters, original, catalog) { it.id != id }
                assertEquals("petals", next?.id)
            }
        }
    }

    @Test fun oneStepDoesNotRequireReplacingAPieceTruncatingADoseOrRepeatingAnIngredient() {
        fun visitor(cup: BarCup) = BarLetter.oneStepAway(letters, cup, catalog) { true }
        val full = BarCup(BarGlass.flute).add("pea_tea", 180)
        assertNull(visitor(full))
        assertNull(visitor(BarCup(BarGlass.flute).add("pea_tea", 121)))
        val justFits = BarCup(BarGlass.flute).add("pea_tea", 120)
        assertEquals(180.0, visitor(justFits)?.twist?.preview(justFits, catalog)?.ml)
        assertNull(visitor(BarCup().add("pea_tea", 44)))
        assertNull(visitor(BarCup().add("pea_tea", 60).add("gin", 1)))
        val iced = BarCup(ice = Ice.cubes)
        assertNull(visitor(iced.add("orange_juice", 60).add("grenadine", 15).stir()))
        val decorated = iced.add("tonic_water", 60).copy(garnish = listOf(Garnish.cherry, Garnish.olive, Garnish.mint))
        assertNull(visitor(decorated))
        assertNull(BarLetter.oneStepAway(letters, justFits, catalog) { false })
        assertNull(BarLetter.oneStepAway(letters.map { it.copy(twist = null) }, justFits, catalog) { true })
    }

    @Test fun waltzAcceptsEachCitrusCutAndTwist() {
        val tonic = begin("waltz").add("tonic_water", 85)
        val base = assertNotNull(tonic.ice(Ice.cubes))
        val waltz = letters.first { it.id == "waltz" }
        assertFalse(waltz.ready(base, catalog))
        for (fruit in listOf(Garnish.lemonWheel, Garnish.lemonWedge, Garnish.lemonTwist, Garnish.limeWedge,
            Garnish.limeWheel, Garnish.limeTwist, Garnish.orangeSlice, Garnish.orangeWheel, Garnish.orangeTwist,
            Garnish.grapefruitSlice, Garnish.grapefruitTwist)) {
            assertTrue(waltz.ready(assertNotNull(base.decorate(fruit)), catalog), fruit.name)
        }
    }

    @Test fun anyValidCombinationCanAnswerALetter() {
        assertEquals(6, letters.distinctBy { it.id }.size)
        val samples = mapOf(
            "petals" to begin("petals").add("green_tea", 40).add("tonic_water", 75),
            "horizon" to begin("horizon").add("pineapple_juice", 80).add("grenadine", 11).ice(Ice.cubes),
            "encore" to begin("encore").add("coffee", 80).add("milk", 10).shake(catalog)?.decorate(Garnish.coffeeBeans),
            "indigo" to begin("indigo").add("pea_tea", 60).add("lemon_juice", 15).decorate(Garnish.mint),
            "waltz" to begin("waltz").add("soda_water", 90).decorate(Garnish.orangeSlice)?.ice(Ice.cubes),
            "postmark" to begin("postmark").add("espresso", 60).add("coconut_cream", 22).stir(),
        )
        for (letter in letters) {
            assertEquals(3, letter.needs.distinct().size)
            assertEquals(5, letter.tray.distinct().size)
            assertFalse(letter.ready(letter.start().cup, catalog))
            for (item in letter.tray) assertTrue(catalog[item]?.let(BarCup::accepts) == true ||
                Garnish.entries.any { it.name == item }, item)
            val cup = assertNotNull(samples[letter.id])
            assertTrue(letter.ready(cup, catalog), letter.id)
            assertNotNull(cup.recipe("personal_test", letter.id, catalog, L10n()))
            assertEquals(0, letter.start().copy(cup = cup).awards(null))
        }
    }

    @Test fun emptyThinOrSpikedCupsAreNotZeroProofTeaAnswers() {
        val letter = letters.first { it.id == "petals" }
        assertFalse(BarNeed.zero.met(letter.start().cup, catalog))
        val short = begin("petals").add("pea_tea", 35).add("soda_water", 9)
        assertFalse(letter.ready(short, catalog))
        assertTrue(letter.ready(short.add("soda_water", 1), catalog))
        assertFalse(letter.ready(short.add("gin", 1), catalog))
        assertFalse(BarNeed.zero.met(short.add("unknown", 10), catalog))
    }

    @Test fun milkFloatsOnCoffeeAndMixesToAWarmLatte() {
        val layered = begin("postmark").add("espresso", 60).add("milk", 30)
        val separate = BarPigment.of(layered, catalog)
        assertTrue(layered.layered)
        assertTrue(separate.top > separate.base)
        val blended = BarPigment.of(layered.stir(), catalog)
        assertEquals(blended.base, blended.top)
        assertTrue((blended.top shr 16) > (blended.top shr 8 and 255))
        assertTrue((blended.top shr 8 and 255) > (blended.top and 255))
    }

    @Test fun laterChangesCanUndoAnEarnedWish() {
        val coffee = begin("postmark").add("espresso", 60).stir()
        assertFalse(BarNeed.stir.met(coffee.add("milk", 15), catalog))
        val mixed = coffee.add("milk", 15).stir()
        assertTrue(BarNeed.stir.met(mixed, catalog))
        assertFalse(BarNeed.stir.met(mixed.add("milk", 10), catalog))
        val shaken = assertNotNull(mixed.shake(catalog))
        assertTrue(BarNeed.shake.met(shaken.add("coffee", 10), catalog))
        assertFalse(BarNeed.shake.met(shaken.add("espresso", 10), catalog))
        val dawn = begin("horizon").add("grapefruit_juice", 60).add("grenadine", 10)
        assertTrue(BarNeed.layers.met(dawn, catalog))
        assertFalse(BarNeed.layers.met(dawn.stir(), catalog))
        val tea = begin("indigo").add("pea_tea", 60)
        assertFalse(BarNeed.purple.met(tea.add("lime_juice", 1), catalog))
        assertFalse(BarNeed.purple.met(begin("indigo").add("pea_tea", 20).add("lime_juice", 8), catalog))
        assertTrue(BarNeed.purple.met(tea.add("lime_juice", 15), catalog))
    }
}
