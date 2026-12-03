package com.ziweiliu.xiaojiudan.scan

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.CabinetItem
import org.junit.Assert.*
import org.junit.Test

class ScanReviewTest {
    private val gin = Ingredient("gin", "金酒", "Gin", IngredientKind.spirit)
    private val rum = Ingredient("rum", "朗姆酒", "Rum", IngredientKind.spirit)
    private val catalog = Catalog(listOf(gin, rum), emptyList(), emptyList())
    private val product = Product("gordons", "gin", "哥顿", "Gordon's")
    private fun found(score: Double = .9) = LabelMatch("gin", product, "GORDONS DRY GIN", score)

    @Test fun uncertainReadingsRequireAnExplicitRealCategoryEvenWhenSelected() {
        val review = ScanReview().append(listOf(found(.5)), emptyList(), listOf("GORDONS"))
        assertFalse(review.entries.single().selected)
        assertTrue(review.additions(catalog, emptyList()).isEmpty())
        val toggled = review.edit(review.entries.single().id) { it.copy(selected = true) }
        assertTrue(toggled.additions(catalog, emptyList()).isEmpty())
        val chosen = toggled.edit(toggled.entries.single().id) { it.choosing(gin) }
        assertEquals("gin", chosen.additions(catalog, emptyList()).single().ingredient)
    }
    @Test fun categoryAndBrandCorrectionsChangeTheActualSavedIdentity() {
        var review = ScanReview().append(listOf(found()), emptyList(), listOf("GORDONS"))
        review = review.edit(review.entries.single().id) { it.choosing(rum).editingBrand("  My rum  ") }
        val saved = review.additions(catalog, listOf(CabinetItem("gin", brand = "哥顿"))).single()
        assertEquals("rum", saved.ingredient); assertEquals("My rum", saved.brand); assertNull(saved.name)
        assertTrue(review.additions(catalog, listOf(saved)).isEmpty())
    }
    @Test fun unreadLinesCanBecomePersistedCustomIngredientsWithoutInventedIDs() {
        val custom = Ingredient("custom_syrup", "自己的糖浆", kind = IngredientKind.syrup)
        val review = ScanReview().append(emptyList(), listOf("Grandma's syrup"), listOf("Grandma's syrup"))
        assertTrue(review.additions(catalog, emptyList()).isEmpty())
        val classified = review.edit(review.entries.single().id) { it.choosing(custom) }
        assertTrue(classified.additions(catalog, emptyList()).isEmpty())
        assertEquals(custom.id, classified.additions(catalog.withUserContent(listOf(custom), emptyList()), emptyList()).single().ingredient)
    }
    @Test fun newPhotosAndUndoPreserveEditedBrandsConfirmedCategoriesAndExclusions() {
        var review = ScanReview().append(listOf(found()), emptyList(), listOf("GORDONS"))
        val id = review.entries.single().id
        review = review.edit(id) { it.choosing(rum).editingBrand("Changed") }.remove(id)
        review = review.append(listOf(found()), listOf("Mystery"), listOf("GORDONS", "Mystery"))
        assertTrue(review.additions(catalog, emptyList()).isEmpty())
        val restored = review.undoRemoval().additions(catalog, emptyList()).single()
        assertEquals("rum", restored.ingredient); assertEquals("Changed", restored.brand)
        assertEquals(2, review.entries.size)
    }
    @Test fun multiPhotoMergeKeepsDifferentBrandsOfTheSameIngredient() {
        val other = LabelMatch("gin", Product("beefeater", "gin", "Beefeater"), "BEEFEATER", .85)
        val merged = ScanReview.mergePhotoMatches(listOf(found(.7), other, found(.9)))
        assertEquals(2, merged.size); assertEquals(.9, merged.first().score, 0.0)
        assertEquals(setOf("gordons", "beefeater"), merged.map { it.product?.id }.toSet())
    }
    @Test fun savedReviewRoundTripPreservesRawTextAndAllEditsWithoutLargeBundleState() {
        val source = "未识别的材料\n".repeat(300)
        var review = ScanReview().append(listOf(found(.4)), listOf(source), listOf(source))
        review = review.edit(review.entries.first().id) { it.choosing(rum).editingBrand("Edited") }.remove(review.entries.last().id)
        val draft = ScanDraft(review, ScanMode.CABINET_LIST, listOf("content://photo/1"), "pending", "Gin, rum", showPaste = true)
        val restored = Catalog.json.decodeFromString(ScanDraft.serializer(), Catalog.json.encodeToString(ScanDraft.serializer(), draft))
        assertEquals(draft, restored)
        assertEquals("Edited", restored.review.additions(catalog, emptyList()).single().brand)
    }
    @Test fun knownOwnedBottlesAreSkippedWithoutDiscardingAnotherBrandOrUnbrandedCategory() {
        val other = LabelMatch("gin", Product("other", "gin", "Other"), "Other", .8)
        val review = ScanReview().append(listOf(found(), other, LabelMatch("gin", null, "Gin", .8)), emptyList(), emptyList())
        val additions = review.additions(catalog, listOf(CabinetItem("gin", brand = "  哥顿  ")))
        assertEquals(2, additions.size); assertEquals(setOf("Other", null), additions.map { it.brand }.toSet())
    }
}
