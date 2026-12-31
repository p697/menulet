package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.*
import kotlin.math.abs
import kotlin.math.sin
import kotlin.math.cos

class MenuLayoutTest {
    private val catalog get() = Fixture.catalog
    private val ids = listOf("gin_tonic", "margarita", "negroni", "daiquiri", "screwdriver", "mojito", "old_fashioned", "whiskey_sour", "cuba_libre", "paloma", "french_75", "clover_club", "espresso_martini")
    private fun menu(count: Int = 5): DrinkMenu = ids.take(count).fold(DrinkMenu.create("今晚喝什么").copy(posterStyle = "signature", showsDescriptions = true)) { menu, id -> menu.adding(catalog.recipe(id)!!, catalog) }

    @Test fun allTemplatesAndPapersPreserveMeasuredTextWithoutOverlappingRows() {
        for (count in listOf(1, 2, 4, 5, 9, 13)) for (style in MenuPosterStyle.entries) for (paper in MenuPaper.entries) {
            val source = menu(count).withPosterStyle(style).withPaper(paper)
            val value = source.copy(subtitle = "慢慢喝，认真相聚。", showsMeasures = true, design = MenuDesign(pageCount = 1, showsStrength = true, textScale = 1.2, spacing = 1.3, caption = "谢谢你来。",
                text = source.drinks.associate { it.id to MenuDesign.Copy(note = "这是一段更长的描述，为了确认完整的配方内容在排版时不会裁切或覆盖下一杯。".repeat(5)) }))
            val page = MenuLayoutPlanner().plan(value, catalog).single()
            assertEquals(value.drinks.map { it.id }, page.entries.map { it.entry.id }, "$style/$paper/$count order")
            assertTrue(page.height >= page.minimumHeight)
            assertTrue(page.rows.zipWithNext().all { (a, b) -> a.bounds.bottom <= b.bounds.y + .001 }, "$style rows overlap")
            page.texts.forEach { block ->
                if (block.rotation == 0.0) assertTrue(block.bounds.x >= 0 && block.bounds.right <= page.width + .001, "$style ${block.role} x ${block.bounds}")
                assertTrue(block.bounds.y >= 0 && block.bounds.bottom <= page.height + .001, "$style ${block.role} y ${block.bounds}")
                val measured = MenuTextMeasure.approximate.height(block.request)
                if (block.rotation == 0.0) assertEquals(measured, block.bounds.height) else {
                    // The transformed hit box must enclose every corner of the same measured type.
                    val angle = Math.toRadians(block.rotation)
                    assertEquals(abs(cos(angle)) * measured + abs(sin(angle)) * block.request.width, block.bounds.height, .0001)
                    assertEquals(abs(sin(angle)) * measured + abs(cos(angle)) * block.request.width, block.bounds.width, .0001)
                }
            }
            page.entries.forEach { cell -> assertTrue(cell.texts.all { it.bounds.bottom <= cell.bounds.bottom + .001 }) }
            assertEquals(MenuPalette.of(page.template, paper), page.palette)
        }
    }

    @Test fun templatesHaveDistinctAuthoredStructuresAndHonorOpticalGlassFraming() {
        val menu = menu()
        val signature = MenuLayoutPlanner(glassHeadroom = { 10.0 }).plan(menu, catalog).single()
        assertEquals(listOf(2, 1, 2), signature.rows.map { it.entries.size })
        assertEquals(120.0, signature.entries.first().illustration.width)
        assertEquals(158.0, MenuLayoutPlanner().plan(menu(4), catalog).single().entries.first().illustration.width)
        assertTrue(signature.entries.first().illustration.y < signature.rows.first().bounds.y)
        val handwritten = MenuLayoutPlanner().plan(menu.withPosterStyle(MenuPosterStyle.handwritten), catalog).single()
        assertEquals(listOf(2, 1, 2), handwritten.rows.map { it.entries.size })
        assertEquals(64.0, handwritten.entries.first().illustration.width)
        val gilded = MenuLayoutPlanner().plan(menu.withPosterStyle(MenuPosterStyle.gilded), catalog).single()
        assertEquals(listOf(3, 2), gilded.rows.map { it.entries.size }); assertEquals(2, gilded.frames.size)
        val cellar = MenuLayoutPlanner().plan(menu.withPosterStyle(MenuPosterStyle.cellar), catalog).single()
        assertEquals(listOf(3, 2), cellar.rows.map { it.entries.size })
        assertTrue(cellar.allDecorations.any { it.kind == MenuDecorationKind.bottle })
        assertTrue(cellar.allDecorations.any { it.asset == "menu-flower" })
        val list = MenuLayoutPlanner().plan(menu.withPosterStyle(MenuPosterStyle.list), catalog).single()
        assertEquals(5, list.rows.size); assertEquals(60.0, list.entries.first().illustration.width)
    }

    @Test fun horizonTracksStockAndYieldsToManualArt() {
        for ((paper, asset) in listOf(MenuPaper.kraft to "menu-dusk", MenuPaper.chalkboard to "menu-moon")) {
            val source = menu().withPaper(paper)
            val page = MenuLayoutPlanner().plan(source, catalog).single()
            val coast = page.decorations.single { it.asset == asset }
            val tide = page.decorations.single { it.asset == asset.replace("menu-", "menu-tide-") }
            assertTrue(coast.bounds.bottom <= page.header.first().bounds.y)
            assertEquals(page.height, tide.bounds.bottom, .01)
            assertTrue(tide.bounds.y > page.footer.last().bounds.bottom)
            val manual = source.copy(design = MenuDesign(stickers = emptyList()))
            assertTrue(MenuLayoutPlanner().plan(manual, catalog).single().decorations.isEmpty())
        }
        val short = MenuComposition.Caption("酒", "青柠", 1.0, listOf("#73A489"))
        val long = MenuComposition.Caption("酒", "橙".repeat(300), 1.2, listOf("#9A3022"))
        assertEquals(listOf(2, 1, 2), MenuComposition.rows(listOf(short, short, long, short, short), 3))
        assertEquals(listOf(2, 2, 3), MenuComposition.rows(List(7) { short }, 3).sorted())
        for (count in 1..100) {
            val rows = MenuComposition.rows(List(count) { if (it % 7 == 3) long else short }, 3)
            assertEquals(count, rows.sum())
            assertTrue(rows.all { it in 1..3 })
        }
    }

    @Test fun measuredPagesProtectCopyFromViewerControls() {
        // The painted sheets have their own approved margins (PrintLayoutTest).
        for (style in PaintedStyles.choices - PaintedStyles.ready) for (count in listOf(1, 3, 5, 9)) for (title in listOf(true, false)) {
            val source = menu(count).withPosterStyle(style).copy(subtitle = "今晚五杯",
                design = MenuDesign(showsTitle = title, caption = "留给朋友的落款"))
            for (page in MenuLayoutPlanner().plan(source, catalog)) {
                val copy = page.texts.filterNot { it.role == "brand" || it.role == "pageNumber" }
                assertTrue(copy.any { it.role == "caption" })
                val boxes = copy.map { it.bounds } + page.entries.map { it.illustration }
                val top = boxes.minOf { it.y }
                val bottom = page.height - boxes.maxOf { it.bottom }
                // Very long images scroll, so cap the allowance at a single viewport.
                assertTrue(top + 1 >= minOf(182.0, page.height * .14), "$style top $top")
                assertTrue(bottom + 1 >= minOf(221.0, page.height * .17), "$style bottom $bottom")
            }
        }
        val center = MenuLayoutPlanner().plan(menu(), catalog).single().entries[2]
        assertTrue(center.texts.all { it.bounds.x >= 68 && it.bounds.right <= 372 })
    }

    @Test fun injectedNativeMeasurementGrowsPagesAndIsUsedForEveryTextBlock() {
        var calls = 0
        val measure = MenuTextMeasure { request -> calls++; 60.0 + request.text.length * 1.3 }
        val original = menu(1)
        val expanded = original.copy(design = MenuDesign(text = mapOf(original.drinks.single().id to MenuDesign.Copy(note = "长".repeat(500)))))
        val normal = MenuLayoutPlanner(measure).plan(original, catalog).single()
        val large = MenuLayoutPlanner(measure).plan(expanded, catalog).single()
        assertTrue(large.height > normal.height)
        assertEquals(normal.texts.size + large.texts.size, calls)
        assertEquals(710.0, large.entries.single().texts.first { it.role == "note" }.bounds.height)
        assertFailsWith<IllegalArgumentException> { MenuLayoutPlanner(MenuTextMeasure { Double.NaN }).plan(original, catalog) }
    }

    @Test fun listSidesUsePageParityAndPerDrinkOverrides() {
        val original = menu().withPosterStyle(MenuPosterStyle.signatureList).copy(design = MenuDesign(pageCount = 2))
        val pages = MenuLayoutPlanner().plan(original, catalog)
        assertTrue(pages[0].entries.first().illustrationOnRight)
        assertFalse(pages[1].entries.first().illustrationOnRight)
        val left = original.copy(design = original.designOptions.copy(layout = "left", text = mapOf(original.drinks.first().id to MenuDesign.Copy(illustrationOnRight = true))))
        val entries = MenuLayoutPlanner().plan(left, catalog).flatMap { it.entries }
        assertTrue(entries.first().illustrationOnRight)
        assertTrue(entries.drop(1).none { it.illustrationOnRight })
    }

    @Test fun captionsDateAndManualStickersFollowTheFinalMeasuredPageSize() {
        val original = menu(1).copy(date = JsonPrimitive("2026-10-23T00:00:00Z"), design = MenuDesign(showsTitle = false, caption = "晚安", stickers = listOf(MenuDesign.Sticker(asset = "lime", page = 0, x = .2, y = .75, size = .14, rotation = 12.0))))
        val page = MenuLayoutPlanner().plan(original, catalog).single()
        assertTrue(page.header.isEmpty())
        assertTrue(page.footer.any { it.role == "caption" }); assertTrue(page.footer.any { it.role == "date" })
        val sticker = page.decorations.single { it.kind == MenuDecorationKind.sticker }
        assertEquals(page.width * .2, sticker.bounds.x + sticker.bounds.width / 2, .001)
        assertEquals(page.height * .75, sticker.bounds.y + sticker.bounds.height / 2, .001)
        assertEquals(12.0, sticker.rotation)
    }

    @Test fun multilingualEntriesUseTranslatedContentAndSuppressRedundantEnglishEcho() {
        for (language in L10n.languages.keys) {
            val words = Fixture.l10n(language)
            val value = menu(1)
            val page = MenuLayoutPlanner().plan(value, catalog, words).single()
            assertEquals(words.recipeName(value.drinks.single().snapshot.recipe), page.entries.single().entry.name)
            assertTrue(page.height.isFinite())
        }
        assertNull(MenuLayoutPlanner().plan(menu(1), catalog, Fixture.l10n("en")).single().entries.single().entry.english)
    }
}
