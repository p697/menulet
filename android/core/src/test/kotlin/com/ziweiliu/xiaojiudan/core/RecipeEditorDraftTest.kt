package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.json.*
import kotlin.test.*

class RecipeEditorDraftTest {
    private val catalog get() = Fixture.catalog
    private val words = L10n("en", ounces = true)
    @Test fun openingAndFormattingOuncesNeverRoundsOriginalMillilitres() {
        for (value in listOf(45.0, 5.0, 22.0, 12.3456789, 100.0)) {
            val item = RecipeItem("gin", Amount(value, AmountUnit.ml), note = "keep")
            val measure = EditableRecipeMeasure.from(item, words)
            assertEquals(item, measure.item())
            val formatted = measure.copy(amount = measure.amount + if (measure.amount.contains('.')) "0" else ".0")
            assertEquals(item, formatted.item())
            assertEquals(value, measure.copy(amount = measure.amount.replace('.', ','), unit = AmountUnit.topUp).item()!!.amount.value)
            val restored = Catalog.json.decodeFromString<EditableRecipeMeasure>(Catalog.json.encodeToString(measure))
            assertEquals(item, restored.item())
        }
        assertEquals(59.1, EditableRecipeMeasure.from(RecipeItem("gin", Amount(45.0, AmountUnit.ml)), words).copy(amount = "٢٫٠").item()!!.amount.value)
        assertNull(EditableRecipeMeasure.create("gin", false).copy(amount = "NaN").item())
        assertNull(EditableRecipeMeasure.create("gin", false).copy(amount = "0").item())
    }
    @Test fun ratioAndUnknownMiddleIngredientKeepTheirOriginalOrderAndRawText() {
        val raw = "My drink\n1 part gin\n2 parts moon syrup\n3 parts orange juice\nStir gently"
        val reading = RecipeText.parse(raw, catalog, words)
        var draft = RecipeEditorDraft.pasting(reading, raw, words)
        assertEquals(3, draft.pending.size)
        draft = draft.resolveParts(15.0, words)
        assertEquals(listOf("gin", "orange_juice"), draft.items.map { it.ingredient })
        val unknown = draft.pending.single()
        draft = draft.resolveLine(unknown.id, "simple_syrup", words)
        assertEquals(listOf("gin", "simple_syrup", "orange_juice"), draft.items.map { it.ingredient })
        assertEquals(listOf(15.0, 30.0, 45.0), draft.items.map { it.item()!!.amount.value })
        assertTrue(draft.pending.isEmpty()); assertTrue(draft.recipe(catalog, words)!!.sourceNote!!.contains(raw))
        assertEquals(draft, Catalog.json.decodeFromString<RecipeEditorDraft>(Catalog.json.encodeToString(draft)))
    }
    @Test fun aPartIsAskedForInTheUnitTheRecipeIsReadIn() {
        val raw = "My drink\n2 parts gin\n1 part lemon juice"
        fun parts(words: L10n, typed: String) = RecipeEditorDraft.pasting(RecipeText.parse(raw, catalog, words), raw, words).let { it.resolveParts(it.partSize(typed)!!, words) }
        val ounces = parts(words, "0.75")
        assertTrue(ounces.pending.isEmpty())
        assertEquals(listOf("1.5", "0.75"), ounces.items.map { it.amount })
        assertEquals(listOf("1½ oz", "¾ oz"), ounces.items.map { Serving.text(it.item()!!.amount, ounces = true, l10n = words) })
        val metric = L10n("en")
        assertEquals(listOf(40.0, 20.0), parts(metric, "20").items.map { it.item()!!.amount.value })
        assertNull(RecipeEditorDraft(ounces = true).partSize("a jigger"))
    }
    @Test fun missingAmountsRemainEmptyAndDuplicateLinesRemainSeparate() {
        val reading = RecipeText.Reading(name = "Layered", lines = listOf(RecipeText.Line(0, "gin", "gin", "gin"), RecipeText.Line(1, "gin again", "gin", "gin", Amount(10.0, AmountUnit.ml))))
        val draft = RecipeEditorDraft.pasting(reading, "gin\ngin again", L10n())
        assertEquals(2, draft.items.size); assertEquals("", draft.items.first().amount); assertFalse(draft.isValid)
        assertEquals("gin again", draft.pastedText.lines().last())
    }
    @Test fun basicStepsSourceValidationAndPersonalIdentityMatchSwiftRules() {
        val source = catalog.recipe("negroni")!!
        val draft = RecipeEditorDraft.from(source, catalog, L10n()).copy(steps = "")
        val saved = draft.recipe(catalog, L10n())!!
        assertTrue(saved.id.startsWith("personal_")); assertNotEquals(source.id, saved.id)
        assertEquals(source.cocktailID, saved.cocktailID); assertEquals(source.id, saved.sourceRecipeID)
        assertEquals(RecipeSource.original, saved.source); assertTrue(saved.steps.isNotEmpty())
        assertEquals(source.look, draft.displayLook(catalog))
        assertFalse(draft.copy(sourceURL = "javascript:alert(1)").isValid)
        assertFalse(draft.copy(sourceURL = "https://").isValid)
        assertTrue(draft.copy(sourceURL = "https://example.com/recipe?a=1").isValid)
        assertEquals(saved.id, RecipeEditorDraft.from(saved, catalog, L10n()).id)
    }
    @Test fun appearanceFollowsIngredientsAndPreservesOverridesIndependently() {
        val gin = RecipeItem("gin", Amount(30.0, AmountUnit.ml)); val soda = RecipeItem("soda_water", Amount(90.0, AmountUnit.ml))
        val look = RecipeEditorLook.suggested(listOf(gin, soda), Method.build, catalog)!!
        assertTrue(look.bubbles)
        assertTrue(RecipeLookChoice(foam = true).applied(look).bubbles)
        val layered = RecipeEditorLook.suggested(listOf(gin, soda), Method.layer, catalog)!!
        assertTrue(layered.layered); assertEquals(listOf(.25, .75), layered.layerWeights)
        assertNull(RecipeEditorLook.suggested(emptyList(), Method.build, catalog))
    }
    @Test fun clearsSourceUrlAndRetainsFutureRootAndLookFields() {
        val source = catalog.recipe("negroni")!!
        val old = RecipeEditorDraft.encodedRecipe(source).toMutableMap().apply { put("future", JsonPrimitive(true)); put("sourceURL", JsonPrimitive("https://example.com")); put("look", JsonObject(getValue("look").jsonObject + ("futureLook" to JsonPrimitive(7)))) }
        val result = RecipeEditorDraft.encodedRecipe(source.copy(sourceURL = null), JsonObject(old))
        assertEquals(JsonNull, result["sourceURL"]); assertEquals(JsonPrimitive(true), result["future"])
        assertEquals(JsonPrimitive(7), result.getValue("look").jsonObject["futureLook"])
    }
    @Test fun automaticallyWrittenStepsFollowAChangedMethodAfterReopening() {
        val words = Fixture.l10n("en")
        val draft = RecipeEditorDraft.create(words).copy(name = "Mine", items = listOf(EditableRecipeMeasure.create("gin", false)))
        val saved = draft.recipe(catalog, words)!!
        val reopened = RecipeEditorDraft.from(saved, catalog, words)
        assertEquals("", reopened.steps)
        val stirred = reopened.copy(method = Method.stir).recipe(catalog, words)!!
        assertTrue(stirred.steps.first().contains("20"))
        assertFalse(stirred.steps.first().contains("12"))
        assertEquals("myVersion", reopened.copy(versionName = "", versionLabelKey = null).recipe(catalog, words)!!.versionLabelKey)
        val virgin = catalog.recipes.first { it.isNonAlcoholic }
        assertFalse(RecipeEditorDraft.from(virgin, catalog, words).copy(items = listOf(EditableRecipeMeasure.create("gin", false))).recipe(catalog, words)!!.isNonAlcoholic)
    }
}
