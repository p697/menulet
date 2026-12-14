package com.ziweiliu.xiaojiudan.core

import kotlin.math.ceil
import kotlin.test.*
import org.junit.Test

class ShareCardTest {
    private val catalog by lazy { Fixture.catalog }
    private val measure = ShareTextMeasure { request ->
        val ends = mutableListOf<Int>(); var used = 0.0; var offset = 0
        request.text.codePoints().forEach { code ->
            val advance = request.size * if (Character.isIdeographic(code) || code in 0x3040..0x30ff) 1.0 else .57
            if (used > 0 && used + advance > request.width) { ends += offset; used = 0.0 }
            offset += Character.charCount(code)
            if (code == 10) { ends += offset; used = 0.0 } else used += advance
        }
        // Android shapes a terminal newline as a final empty line as well.
        if (ends.lastOrNull() != offset || request.text.endsWith("\n")) ends += offset
        val bottoms = ends.indices.map { ceil((it + 1) * (request.size * 1.25 + request.lineSpacing)) }
        ShareTextMetrics(bottoms.lastOrNull() ?: 0.0, ends, bottoms)
    }
    @Test fun balancedNamesPreserveWholeWordsAndUnicodeScalars() {
        assertEquals("Long Island\nIced Tea", ShareNames.balanced("Long Island Iced Tea"))
        assertEquals("长岛冰茶\n加强版", ShareNames.balanced("长岛冰茶加强版"))
        assertEquals("Margarita", ShareNames.balanced("Margarita"))
        assertEquals("龍𠮷\n一杯", ShareNames.balanced("龍𠮷一杯"))
    }
    @Test fun onlyAnUnmodifiedBundledRecipeHasAPublicLink() {
        val recipe = catalog.recipe("negroni")!!; val snapshot = FollowSnapshots.capture(recipe, catalog)
        assertEquals("https://menulet.app/r/negroni", ShareLinks.publicRecipe(snapshot, catalog, false))
        assertNull(ShareLinks.publicRecipe(snapshot, catalog, true))
        assertNull(ShareLinks.publicRecipe(snapshot.copy(recipe = recipe.copy(id = "personal_secret")), catalog, false))
        assertNull(ShareLinks.publicRecipe(snapshot.copy(recipe = recipe.copy(tagline = "My private note")), catalog, false))
        assertNull(ShareLinks.publicRecipe(snapshot.copy(recipe = recipe.copy(versionWasAdjusted = true)), catalog, false))
    }
    @Test fun layeredBarCardsKeepTheLastPourAndEstimatedStrengthWithoutDuplicatingTheStep() {
        val words = L10n()
        for ((base, top) in listOf("orange_juice" to "grenadine", "coffee" to "cream", "coffee" to "milk")) {
            val cup = requireNotNull(BarCup().pour(base, 100.0)?.pour(top, 20.0))
            val instruction = requireNotNull(BarCup.layerInstruction(top, words))
            for (version in listOf(cup, cup.stir())) {
                val recipe = requireNotNull(version.recipe("personal_test", "A little cloud", catalog, words))
                val content = ShareCardContent(FollowSnapshots.capture(recipe, catalog), recipe.name, "", "", "")
                for (style in ShareCardStyle.entries) {
                    val pages = ShareCardPlanner(measure).plan(content, style, SharePaper.paper, catalog, words)
                    val runs = pages.flatMap { it.texts }.map { it.request.text }
                    assertEquals(if (version.layered) 1 else 0, runs.count { instruction in it }, "$base $top $style $runs")
                    assertTrue(runs.any { "${version.estimatedPercent(catalog)}%" in it })
                    assertBounds(pages)
                }
            }
        }
    }
    @Test fun everyCatalogRecipePrintsEveryIngredientAndEveryStep() {
        val planner = ShareCardPlanner(measure)
        for (recipe in catalog.recipes) {
            val content = ShareCardContent(FollowSnapshots.capture(recipe, catalog), recipe.name, "2026/10/23", "Friday", "21:40")
            val pages = planner.plan(content, ShareCardStyle.recipe, SharePaper.paper, catalog, L10n())
            assertTrue(pages.isNotEmpty(), recipe.id)
            val texts = pages.flatMap { it.texts }
            recipe.steps.forEachIndexed { index, step -> assertEquals("${index + 1}.  $step", texts.filter { it.role == "step-$index" }.joinToString("") { it.request.text }, recipe.id) }
            recipe.items.indices.forEach { index -> assertTrue(texts.any { it.role == "board-name-$index" || it.role == "ingredient-$index" }, "${recipe.id}/$index") }
            assertBounds(pages)
        }
    }
    @Test fun longJournalNotesTagsAndTitlesAreContinuedWithoutEllipsesOrDroppedCharacters() {
        val note = ("一杯安静的晚风。 An evening at home. مساء الخير.\n".repeat(2000)).trim()
        val title = "Long private title · ".repeat(100)
        val tag = "标签 with a very long name ".repeat(120)
        val content = ShareCardContent(title = title, date = "2026/10/23", weekday = "Friday", time = "21:40", note = note, tags = listOf(tag), journal = true, rating = 4, hasPhoto = true)
        val pages = ShareCardPlanner(measure).plan(content, ShareCardStyle.recipe, SharePaper.chalkboard, catalog, L10n())
        val texts = pages.flatMap { it.texts }
        assertTrue(pages.size > 2); assertTrue(pages.all { it.style == ShareCardStyle.classic })
        assertEquals(note, texts.filter { it.role == "note" }.joinToString("") { it.request.text })
        assertEquals(title, texts.filter { it.role == "title" }.joinToString("") { it.request.text })
        assertEquals("# $tag", texts.filter { it.role == "tag-0" }.joinToString("") { it.request.text })
        assertEquals(1, pages.sumOf { it.illustrations.count { art -> art.kind == ShareIllustrationKind.photo } })
        assertEquals(listOf(4), pages.flatMap { it.ratings }.map { it.rating })
        assertBounds(pages)
    }
    @Test fun paragraphBoundariesAndFinalSpacingNeverExceedTheCardHeight() {
        // Vary the final paragraph length across a whole page boundary, including terminal blank lines.
        for (count in 35..105) {
            val note = ("Une ligne. 一行。\n".repeat(count) + "Last line.").trim()
            val tag = "Long tag ".repeat(count)
            val content = ShareCardContent(title = "Private entry", date = "2026/10/23", weekday = "Friday", time = "21:40", note = note, tags = listOf(tag), journal = true)
            val pages = ShareCardPlanner(measure).plan(content, ShareCardStyle.classic, SharePaper.paper, catalog, L10n())
            assertEquals(note, pages.flatMap { it.texts }.filter { it.role == "note" }.joinToString("") { it.request.text })
            assertEquals("# $tag", pages.flatMap { it.texts }.filter { it.role == "tag-0" }.joinToString("") { it.request.text })
            assertBounds(pages)
        }
    }
    @Test fun iceIllustrationCarriesTheSameIceTypeAsItsLabel() {
        for (type in Ice.entries) {
            val recipe = catalog.recipe("negroni")!!.copy(ice = type)
            val pages = ShareCardPlanner(measure).plan(ShareCardContent(FollowSnapshots.capture(recipe, catalog), recipe.name, "2026/10/23", "Friday", "21:40"), ShareCardStyle.recipe, SharePaper.paper, catalog, L10n())
            val ice = pages.flatMap { it.illustrations }.filter { it.kind == ShareIllustrationKind.ice }
            if (recipe.workingIce == null) assertTrue(ice.isEmpty())
            else {
                assertEquals(recipe.workingIce, ice.single().ice)
                assertEquals(L10n().label(recipe.workingIce!!), pages.flatMap { it.texts }.single { it.role == "board-name--1" }.request.text)
            }
        }
    }
    @Test fun optionalIngredientsAndHistoricalBrandsStayOnBothCardStyles() {
        val recipe = catalog.recipe("gin_tonic")!!
        val snapshot = FollowSnapshots.capture(recipe, catalog, brands = mapOf("gin" to "My old bottle"))
        ShareCardStyle.entries.forEach { style ->
            val pages = ShareCardPlanner(measure).plan(ShareCardContent(snapshot, recipe.name, "2026/10/23", "Friday", "21:40"), style, SharePaper.paper, catalog, L10n())
            assertTrue(pages.flatMap { it.texts }.any { it.request.text.contains("My old bottle") })
            if (recipe.items.any { it.optional }) assertTrue(pages.flatMap { it.texts }.any { it.request.text.contains("可省略") })
        }
    }
    private fun assertBounds(pages: List<ShareCardPage>) {
        pages.forEach { page ->
            assertTrue(page.height in ShareCardPlanner.minimumHeight..ShareCardPlanner.maximumHeight, "page height ${page.height}")
            (page.texts.map { it.bounds } + page.illustrations.map { it.bounds } + page.ratings.map { it.bounds }).forEach { box ->
                assertTrue(box.x >= 0 && box.y >= 0 && box.right <= page.width + .01 && box.bottom <= page.height + .01, "$box / ${page.width}x${page.height}")
            }
        }
    }
}
