package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.json.*
import java.time.Instant
import kotlin.test.*

class DrinkMenuTest {
    private fun menu(): DrinkMenu = DrinkMenu.create("今晚").adding(Fixture.catalog.recipe("negroni")!!, Fixture.catalog)

    @Test fun legacyTemplateAndPaperDefaultsResolveWithoutDestroyingRawIDs() {
        assertEquals(MenuPosterStyle.list, DrinkMenu().selectedPosterStyle)
        assertEquals(MenuPosterStyle.signature, DrinkMenu.create().selectedPosterStyle)
        assertEquals(MenuPosterStyle.signature, DrinkMenu(posterStyle = "notebook").selectedPosterStyle)
        assertEquals(MenuPosterStyle.gilded, DrinkMenu(posterStyle = "gallery").selectedPosterStyle)
        assertEquals(MenuPosterStyle.list, DrinkMenu(posterStyle = "future").selectedPosterStyle)
        assertEquals(MenuPaper.kraft, DrinkMenu(posterStyle = "handwritten").selectedPaper)
        assertEquals(MenuPaper.chalkboard, DrinkMenu(posterStyle = "handwritten", style = "chalkboard").selectedPaper)
        assertEquals("chalkboard", menu().withPaper(MenuPaper.chalkboard).style)
    }

    @Test fun unknownFieldsSurviveEditingAndReorderingAtEveryDocumentLevel() {
        val source = MenuDocument.create(menu().adding(Fixture.catalog.recipe("gin_tonic")!!, Fixture.catalog)).encode()
        val first = source.getValue("drinks").jsonArray.first().jsonObject
        val snapshot = first.getValue("snapshot").jsonObject
        val recipe = snapshot.getValue("recipe").jsonObject
        val enriched = JsonObject(source + mapOf(
            "futureRoot" to JsonPrimitive(17), "posterStyle" to JsonPrimitive("future-template"),
            "design" to buildJsonObject { put("futureDesign", 8); put("layout", "future-layout") },
            "drinks" to JsonArray(listOf(JsonObject(first + mapOf("futureDrink" to JsonPrimitive(9),
                "snapshot" to JsonObject(snapshot + mapOf("futureSnapshot" to JsonPrimitive(true), "recipe" to JsonObject(recipe + ("futureRecipe" to JsonPrimitive("keep")))))))) + source.getValue("drinks").jsonArray.drop(1))
        ))
        val doc = MenuDocument.decode(enriched)
        assertEquals(enriched, doc.encode())
        val edited = doc.withMenu(doc.menu.copy(title = "新标题", drinks = doc.menu.drinks.reversed(), design = doc.menu.designOptions.copy(caption = "落款"))).encode()
        assertEquals(JsonPrimitive(17), edited["futureRoot"])
        assertEquals(JsonPrimitive("future-template"), edited["posterStyle"])
        assertEquals(JsonPrimitive(8), edited.getValue("design").jsonObject["futureDesign"])
        val saved = edited.getValue("drinks").jsonArray.last().jsonObject
        assertEquals(JsonPrimitive(9), saved["futureDrink"])
        assertEquals(JsonPrimitive("keep"), saved.getValue("snapshot").jsonObject.getValue("recipe").jsonObject["futureRecipe"])
    }

    @Test fun duplicateRemapsCopyKeysAndPreservesSnapshots() {
        val menu = menu(); val design = MenuDesign(text = mapOf(menu.drinks.single().id to MenuDesign.Copy(name = "客人的酒")))
        var sequence = 0
        val copied = MenuDocument.create(menu.copy(design = design, isPinned = true, isArchived = true)).duplicate(newID = { "new-${sequence++}" }).menu
        assertNotEquals(menu.id, copied.id)
        assertNotEquals(menu.drinks.single().id, copied.drinks.single().id)
        assertEquals("客人的酒", copied.designOptions.copyFor(copied.drinks.single().id)?.name)
        assertEquals(menu.drinks.single().snapshot, copied.drinks.single().snapshot)
        assertFalse(copied.isPinned); assertFalse(copied.isArchived)
    }

    @Test fun dateRepresentationsAndSnapshotIngredientPriorityAreCompatible() {
        assertEquals(Instant.parse("2001-01-01T00:00:00Z"), DrinkMenu.instant(JsonPrimitive(0)))
        assertEquals(Instant.parse("2026-10-23T00:00:00Z"), DrinkMenu.instant(JsonPrimitive("2026-10-23T00:00:00Z")))
        val saved = menu().drinks.single()
        assertTrue(saved.snapshot.ingredients.any { it.id == "gin" })
        assertTrue(saved.composition(Fixture.catalog, measures = true).contains("ml"))
        val unknown = Ingredient("custom_unknown", "未知烈酒", kind = IngredientKind.spirit)
        val recipe = saved.snapshot.recipe.copy(items = listOf(RecipeItem(unknown.id, Amount(30.0, AmountUnit.ml))))
        assertNull(MenuDrink(snapshot = RecipeSnapshot(recipe, ingredients = listOf(unknown))).strength(Fixture.catalog))
    }

    @Test fun validationRejectsUnboundedAndDuplicateContentButAcceptsOriginalMenu() {
        val menu = menu(); assertTrue(menu.isValid)
        assertFalse(menu.copy(drinks = menu.drinks + menu.drinks).isValid)
        assertFalse(menu.copy(design = MenuDesign(textScale = Double.NaN)).isValid)
        assertFalse(MenuDesign(stickers = listOf(MenuDesign.Sticker(asset = "lime", page = 0, x = 2.0, y = .5))).isValid)
        assertFalse(menu.pantry.includesStaples)
    }

    @Test fun optionalNullDesignFieldsUseSwiftDefaultsWithoutChangingStoredNulls() {
        val source = MenuDocument.create(menu()).encode()
        val value = JsonObject(source + ("design" to buildJsonObject { put("showsTitle", JsonNull); put("layout", JsonNull); put("textScale", JsonNull) }))
        val doc = MenuDocument.decode(value)
        assertTrue(doc.menu.designOptions.showsTitle)
        assertEquals(MenuDesign.Layout.alternating, doc.menu.designOptions.selectedLayout)
        assertEquals(1.0, doc.menu.designOptions.textScale)
        assertEquals(value, doc.encode())
    }
}
