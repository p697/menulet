package com.ziweiliu.xiaojiudan.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class LabelMatcherTest {
    private val catalog get() = Fixture.catalog
    private val matcher by lazy { LabelMatcher(catalog, Fixture.l10n("en")) }

    @Test fun foldingPreservesWordBoundariesAndPunctuationDoesNotChangeBrands() {
        val folded = FoldedText("Ｂombay·Sapphire孟买蓝宝石 47%")
        assertEquals(listOf("bombay", "sapphire", "孟买蓝宝石", "47"), folded.words)
        assertEquals(listOf(0, 6, 14, 19), folded.offsets)
        assertEquals(8, folded.units(TextSpan(0, folded.length)))
        assertEquals(setOf(0, 4, 10), FoldedText("V.S.O.P Cognac").boundaries)
        for (raw in listOf("BOMBAY SAPPHIRE", "Bombay·Sapphire", "bombay-sapphire", "BOMBAYSAPPHIRE", "Ｂｏｍｂａｙ　Ｓａｐｐｈｉｒｅ"))
            assertEquals("bombay_sapphire", matcher.match(listOf(raw)).single().product?.id, raw)
        for (raw in listOf("JACK DANIEL'S OLD No.7", "Jack Daniel’s Old No. 7", "JACKDANIELS OLD NO 7"))
            assertEquals("jack_daniels_old_no7", matcher.match(listOf(raw)).first().product?.id, raw)
    }

    @Test fun shortBrandsRequireSupportAndPositionlessLinesNeverBorrowIt() {
        assertTrue(matcher.match(listOf("绝对")).isEmpty())
        assertTrue(matcher.match(listOf("绝对新鲜，绝对好喝")).isEmpty())
        assertEquals("absolut", matcher.match(listOf("绝对 VODKA")).first().product?.id)
        assertTrue(matcher.match(listOf("绝对", "VODKA")).all { it.product == null })
        val adjacent = listOf(LabelLine.box("绝对", 0.0, 0.0, 300.0, 40.0), LabelLine.box("VODKA", 0.0, -52.0, 300.0, 40.0))
        assertEquals("absolut", matcher.matchLabels(adjacent).first().product?.id)
        val separate = listOf(adjacent[0], LabelLine.box("VODKA", 400.0, 0.0, 300.0, 40.0))
        assertTrue(matcher.matchLabels(separate).all { it.product == null })
    }

    @Test fun traditionalConversionIsAnExplicitPlatformAdapter() {
        val normalized = LabelMatcher(catalog, simplifyHan = { it.replace("龍舌蘭", "龙舌兰").replace("絕對", "绝对") })
        assertEquals("tequila", normalized.match(listOf("龍舌蘭")).single().ingredient)
        assertEquals("absolut", normalized.match(listOf("絕對 VODKA")).single().product?.id)
    }

    @Test fun allergensCaskDescriptionsAndNutritionDoNotBecomeOwnedIngredients() {
        for (raw in listOf("配料：水、果葡糖浆、白砂糖、食品添加剂", "Contains milk", "May contain milk", "Contains egg white", "蛋白质 0g", "Grande Champagne", "Matured in Irish whiskey casks", "PORT of Shanghai"))
            assertTrue(matcher.match(listOf(raw)).isEmpty(), raw)
        assertTrue(matcher.match(listOf("配料：水、果葡糖浆、", "浓缩柠檬汁、柠檬酸、食用香料")).isEmpty())
        assertEquals(listOf("vodka"), matcher.match(listOf("原料：水、谷物", "伏特加")).map { it.ingredient })
        assertFalse(matcher.match(listOf("FINE CHAMPAGNE COGNAC")).any { it.ingredient == "champagne" })
    }

    @Test fun longBrandMisreadsAreConservativeAndEvidenceIsKept() {
        assertEquals("campari", matcher.match(listOf("CAMPAR", "MILANO")).first().ingredient)
        assertTrue(matcher.match(listOf("Bourbon Vanilla")).none { it.product?.id == "absolut_vanilia" })
        assertTrue(LabelMatcher.oneEditApart("campar", "campari")); assertFalse(LabelMatcher.oneEditApart("campari", "campari"))
        assertFalse(LabelMatcher.oneEditApart("camp", "campari"))
        assertEquals("Jack Daniel's Old No.7", matcher.match(listOf("  Jack Daniel's Old No.7 \n")).first().evidence)
    }

    @Test fun listsAcceptFreshItemsAndRequireReviewForUnknownBrandQualifiers() {
        assertEquals(listOf("lime", "mint", "egg", "cocktail_cherry", "sugar"), matcher.matchList(listOf("Limes", "Fresh Mint", "Eggs", "Cocktail Cherries", "Sugar", "Mint leaves")).matches.map { it.ingredient })
        val reading = matcher.matchList(listOf("Hometown Craft Vodka", "London Dry Gin", "Jameson"))
        assertEquals(listOf("vodka", "london_dry_gin", "irish_whiskey"), reading.matches.map { it.ingredient })
        assertEquals(listOf(false, true, true), reading.matches.map { it.isConfident })
        assertEquals(listOf("lime", "campari", "simple_syrup", "orgeat"), matcher.matchList(listOf("• Limes ×3", "2. Campari", "☑ Simple Syrup", "- Orgeat (2)")).matches.map { it.ingredient })
    }

    @Test fun listNoiseCaptionsAndOverlappingScreenshotsDoNotDuplicateBottles() {
        for (raw in listOf("9:41", "5G", "100%", "My Bar", "Edit", "43 Ingredients", "You can make 87 cocktails", "Home Cocktails My Bar Shopping", "Spirits", "Wine & Vermouth", "Margarita", "Gin Basil Smash", "我的酒柜", "共 41 样"))
            assertEquals(ListReading(), matcher.matchList(listOf(raw)), raw)
        assertEquals(listOf("Bittermens Xocolatl Mole"), matcher.matchList(listOf("Bittermens Xocolatl Mole", "Bittermens Xocolatl Mole")).unread)
        assertEquals(listOf("gin", "vodka", "campari"), matcher.matchList(listOf("Hendrick's", "Gin", "Grey Goose", "Vodka", "Campari")).matches.map { it.ingredient })
        val reading = matcher.matchList(listOf("My Bar", "Tanqueray London Dry Gin", "Hendrick's Gin", "Vodka", "Campari", "My Bar", "Vodka", "Campari", "Aperol", "Absolut"))
        assertEquals(listOf("london_dry_gin", "gin", "campari", "aperol", "vodka"), reading.matches.map { it.ingredient })
        assertEquals("absolut", reading.matches.last().product?.id)
    }

    @Test fun recipeMatchingRetainsRepeatsAndInputLimitsRejectTheWholeBatch() {
        assertEquals(2, matcher.matchRecipeIngredients(listOf("gin", "gin")).size)
        assertEquals(listOf("gin", "vodka", "campari", "lime", "mint", "soda"), PastedList.lines("gin, vodka\ncampari、lime; mint\n\n | soda"))
        assertFailsWith<IllegalArgumentException> { matcher.matchList(List(5001) { "Gin" }) }
        assertFailsWith<IllegalArgumentException> { matcher.match(listOf("x".repeat(1_000_001))) }
    }

    @Test fun originalHomeBarAndCaptionedGridKeepRecallWithoutWrongIngredients() {
        for (sample in listOf(CabinetListFixtures.homeBar, CabinetListFixtures.bottleGrid)) {
            val expected = sample.mapNotNull { it.second }.distinct()
            val reading = matcher.matchList(sample.map { it.first })
            val found = reading.matches.map { it.ingredient }.toSet()
            val missed = expected.filter { it.intersect(found).isEmpty() }
            val wrong = found.filter { id -> expected.none { id in it } }
            assertTrue(1.0 - missed.size.toDouble() / expected.size >= 0.95, "Missed: $missed")
            assertTrue(wrong.isEmpty(), "Wrong: $wrong")
            assertTrue(reading.unread.size <= 1, "Unread: ${reading.unread}")
        }
    }
}
