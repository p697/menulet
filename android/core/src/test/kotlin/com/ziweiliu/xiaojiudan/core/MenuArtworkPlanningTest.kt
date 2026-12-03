package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class MenuArtworkPlanningTest {
    private val catalog get() = Fixture.catalog
    private fun menu(count: Int): DrinkMenu = catalog.drinks.take(count).fold(DrinkMenu.create()) { menu, recipe -> menu.adding(recipe, catalog) }

    @Test fun allSmallPartitionsPreserveOrderAndTieBreakTowardEarlierPages() {
        for (count in 1..20) for (pages in 1..count) {
            val cuts = MenuPagination.boundaries((0 until count).map { (5 + it * 7 % 17).toDouble() }, pages)
            assertEquals(pages + 1, cuts.size)
            assertEquals((0 until count).toList(), cuts.zipWithNext().flatMap { (a, b) -> (a until b).toList() })
            assertTrue(cuts.zipWithNext().all { (a, b) -> a < b })
        }
        assertEquals(listOf(0, 3, 5), MenuPagination.boundaries(List(5) { 10.0 }, 2))
        assertEquals(listOf(0, 1, 5), MenuPagination.boundaries(listOf(40.0, 10.0, 10.0, 10.0, 10.0), 2))
        assertEquals(listOf(0), MenuPagination.boundaries(emptyList(), 3))
        assertEquals(listOf(0, 1, 2), MenuPagination.boundaries(listOf(Double.NaN, Double.POSITIVE_INFINITY), 100))
    }

    @Test fun sixTemplatesHonorCapacitiesExplicitPageCountAndLongImage() {
        val base = menu(13)
        for (style in MenuPosterStyle.entries) {
            val menu = base.withPosterStyle(style)
            val default = MenuArtworkPlanning.pages(menu, catalog)
            assertEquals((13 + style.pageCapacity - 1) / style.pageCapacity, default.size)
            for (pages in 1..13) {
                val result = MenuArtworkPlanning.pages(menu.copy(design = MenuDesign(pageCount = pages)), catalog)
                assertEquals(pages, result.size); assertEquals(menu.drinks, result.flatten())
            }
            assertEquals(listOf(menu.drinks), MenuArtworkPlanning.pages(menu.copy(design = MenuDesign(longImage = true)), catalog))
        }
        assertEquals(listOf(2, 1, 2), MenuComposition.signatureRows(5))
        for (count in 0..100) assertEquals(count, MenuComposition.signatureRows(count).sum())
    }

    @Test fun verboseTextChangesPartitionWithoutDroppingOrSplittingAnEntry() {
        val base = menu(5).copy(showsDescriptions = false, design = MenuDesign(pageCount = 2))
        val firstID = base.drinks.first().id
        val verbose = base.copy(showsDescriptions = true, design = base.designOptions.copy(text = base.drinks.associate { it.id to MenuDesign.Copy(note = if (it.id == firstID) "很长的酒款描述".repeat(70) else "") }))
        assertEquals(1, MenuArtworkPlanning.pages(verbose, catalog).first().size)
        assertEquals(base.drinks, MenuArtworkPlanning.pages(verbose, catalog).flatten())
    }

    @Test fun decorationsAreExplicitClampPagesAndUseOnlyActualSnapshotIngredients() {
        val custom = Ingredient("custom_lime", "青柠浸泡液", "Lime cordial", IngredientKind.syrup)
        val recipe = catalog.recipe("gin_tonic")!!.copy(id = "personal_test", name = "橙子盐樱桃", garnish = emptyList(), items = listOf(RecipeItem(custom.id, Amount(30.0, AmountUnit.ml))))
        val drink = MenuDrink(snapshot = RecipeSnapshot(recipe, ingredients = listOf(custom)))
        assertEquals(listOf(MenuStickerAsset.lime), MenuStickerMatcher.ranked(listOf(drink), catalog))
        val menu = DrinkMenu.create().copy(drinks = listOf(drink))
        assertTrue(MenuArtworkPlanning.stickers(menu, catalog).isEmpty())
        val explicit = MenuArtworkPlanning.arrangeStickers(menu, catalog)
        assertEquals(1, explicit.size); assertEquals(.88, explicit.single().x)
        val manual = menu.copy(design = MenuDesign(stickers = explicit.map { it.copy(page = 99) } + MenuDesign.Sticker(asset = "future", page = 0, x = .5, y = .5)))
        assertEquals(listOf(0), MenuArtworkPlanning.stickers(manual, catalog).map { it.page })
        assertTrue(menu.copy(design = MenuDesign(stickers = explicit)).isValid)
    }
}
