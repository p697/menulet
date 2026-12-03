package com.ziweiliu.xiaojiudan.core

import java.text.Normalizer
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class RecipeTextTest {
    private val catalog get() = Fixture.catalog
    private fun parse(text: String) = RecipeText.parse(text, catalog, Fixture.l10n("en"))

    @Test fun fractionsMetricMeasuresAndIngredientMatches() {
        val reading = parse("My Sour\n1½ oz Bourbon\n¾ oz lemon juice\n22.5 ml simple syrup\n3 cl gin\n1 1/2 tsp honey\n2 dashes Angostura bitters\n1 barspoon sugar")
        assertEquals("My Sour", reading.name)
        assertEquals(listOf(Amount(1.5 * Serving.millilitresPerOunce, AmountUnit.ml), Amount(0.75 * Serving.millilitresPerOunce, AmountUnit.ml),
            Amount(22.5, AmountUnit.ml), Amount(30.0, AmountUnit.ml), Amount(1.5, AmountUnit.tsp), Amount(2.0, AmountUnit.dash), Amount(1.0, AmountUnit.barspoon)), reading.lines.map { it.amount })
        assertTrue(reading.lines.all { it.ingredient != null })
    }

    @Test fun chineseServingNormalizationStyleAndSource() {
        val reading = parse("我的金酸\n2 杯\n金酒 90毫升\n柠檬汁 3厘升\n糖浆 半茶匙\n做法：\n加冰摇匀，滤入碟形杯。\n装饰：柠檬皮\n来源：https://example.com/recipe")
        assertEquals(2.0, reading.servings)
        assertEquals(listOf("gin", "lemon_juice", "simple_syrup"), reading.lines.map { it.ingredient })
        assertEquals(listOf(Amount(45.0, AmountUnit.ml), Amount(15.0, AmountUnit.ml), Amount(0.25, AmountUnit.tsp)), reading.lines.map { it.amount })
        assertEquals(Method.shake, reading.method); assertEquals(Glassware.coupe, reading.glass)
        assertEquals(listOf(Garnish.lemonTwist), reading.garnish)
        assertEquals(listOf("加冰摇匀,滤入碟形杯。"), reading.steps)
        assertEquals("https://example.com/recipe", reading.sourceURL)
    }

    @Test fun unknownAmountsRatiosAndDuplicateLinesStayExplicit() {
        val reading = parse("My Drink\ngin\n1 oz Bittermens Xocolatl\ntop with soda water\n1-2 oz rum\n-1 oz vodka\n0 ml lemon juice")
        assertEquals(6, reading.lines.size)
        assertEquals("gin", reading.lines[0].ingredient); assertNull(reading.lines[0].amount)
        assertNull(reading.lines[1].ingredient); assertEquals(Amount(Serving.millilitresPerOunce, AmountUnit.ml), reading.lines[1].amount)
        assertEquals(AmountUnit.topUp, reading.lines[2].unit); assertNull(reading.lines[2].amount)
        assertTrue(reading.lines.takeLast(3).all { it.amount == null })
        val parts = parse("Ratio drink\n2 parts gin\n1 part lemon juice")
        assertEquals(2.0, parts.lines[0].parts); assertNull(parts.lines[0].resolvedAmount())
        assertEquals(Amount(40.0, AmountUnit.ml), parts.lines[0].resolvedAmount(20.0))
        assertNull(parts.lines[0].resolvedAmount(-1.0)); assertNull(parts.lines[0].resolvedAmount(Double.POSITIVE_INFINITY))
        assertNull(parts.lines[0].resolvedAmount(10000.0))
        assertEquals(listOf(Amount(30.0, AmountUnit.ml), Amount(15.0, AmountUnit.ml)), parse("Split base\n30 ml gin\n15 ml gin").lines.map { it.amount })
    }

    @Test fun sectionHeadingsKeepTopUpsOutOfIngredientRowsAndIceMetadataWins() {
        val parsed = parse("My Highball\nIngredients:\n45 ml gin\ntop with soda water\nInstructions:\nTop with soda water and stir gently.\n补满苏打水，轻轻搅一下。")
        assertEquals(2, parsed.lines.size); assertEquals("soda_water", parsed.lines[1].ingredient)
        assertEquals(AmountUnit.topUp, parsed.lines[1].unit)
        assertEquals(listOf("Top with soda water and stir gently.", "补满苏打水,轻轻搅一下。"), parsed.steps)
        assertEquals(Ice.none, parse("Martini\n60 ml gin\nIce: none\nShake with ice cubes and strain into a martini glass.").ice)
        for (name in listOf("大球冰", "Large ice sphere", "Ice ball")) assertEquals(Ice.sphere, parse("Godfather\n45 ml scotch\nIce: $name").ice)
    }

    @Test fun englishAndChineseExportRoundTripMaterialAmountsAndServingSize() {
        for (language in listOf("en", "zh-Hans")) for (id in listOf("cuba_libre", "tom_collins", "negroni", "caipirinha", "gin_tonic")) for (servings in 1..2) {
            val recipe = catalog.recipe(id)!!; val l10n = Fixture.l10n(language)
            val text = RecipeText.format(recipe, catalog, servings, l10n = l10n)
            val parsed = RecipeText.parse(text, catalog, l10n)
            assertEquals(l10n.recipeName(recipe), parsed.name, "$language/$id")
            assertEquals(servings.toDouble(), parsed.servings, "$language/$id")
            assertEquals(recipe.items.map { it.ingredient }, parsed.lines.map { it.ingredient }, "$language/$id")
            assertEquals(recipe.items.map { it.amount }, parsed.lines.map { it.amount }, "$language/$id")
            assertEquals(recipe.items.map { it.optional }, parsed.lines.map { it.optional }, "$language/$id")
            assertEquals(recipe.method, parsed.method, "$language/$id")
            assertEquals(recipe.glass, parsed.glass, "$language/$id")
            assertEquals(recipe.ice, parsed.ice, "$language/$id")
            assertEquals(recipe.steps.map { Normalizer.normalize(l10n.recipeContent(recipe, it), Normalizer.Form.NFKC) }, parsed.steps, "$language/$id")
        }
    }

    @Test fun allGarnishesRoundTripAndNamesDoNotMatchInsideOtherNames() {
        for (language in listOf("en", "zh-Hans")) for (garnish in Garnish.entries) {
            val recipe = catalog.recipe("negroni")!!.copy(garnish = listOf(garnish), steps = emptyList())
            val l10n = Fixture.l10n(language)
            val parsed = RecipeText.parse(RecipeText.format(recipe, catalog, l10n = l10n), catalog, l10n)
            val expected = if (language == "en" && garnish == Garnish.orangeWheel) Garnish.orangeSlice else garnish
            assertEquals(listOf(expected), parsed.garnish, "$language/$garnish")
        }
        assertEquals(listOf(Garnish.pineapple), parse("My drink\n30 ml gin\nGarnish: pineapple slice").garnish)
        assertEquals(listOf(Garnish.strawberry), parse("My drink\n30 ml gin\nGarnish: strawberry").garnish)
        assertEquals(listOf(Garnish.jasmine), parse("My drink\n30 ml gin\nGarnish: jasmine flower").garnish)
    }

    @Test fun oversizedOrUnsafeAmountsNeverBecomePartialAcceptedRecipe() {
        val lines = parse("30 ml gin\n".repeat(251)); assertTrue(lines.tooLong); assertTrue(lines.lines.isEmpty())
        val bytes = parse("酒".repeat(17000)); assertTrue(bytes.tooLong); assertTrue(bytes.lines.isEmpty())
        val values = parse("Example\n10001 ml gin\n1/0 oz lemon juice\n1 to 2 oz rum\n-1 oz vodka\n1 oz and 2 oz gin")
        assertTrue(values.lines.all { it.amount == null })
        val normal = parse("French 75\n30 ml gin\n2 dashes bitters (optional)")
        assertEquals("French 75", normal.name); assertTrue(normal.lines[1].optional); assertFalse(normal.tooLong)
    }
}
