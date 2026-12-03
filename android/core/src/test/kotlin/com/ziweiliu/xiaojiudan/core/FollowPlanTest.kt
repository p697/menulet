package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class FollowPlanTest {
    private val catalog get() = Fixture.catalog
    private fun plan(id: String, servings: Int = 1, language: String = "zh-Hans"): FollowPlan = FollowPlan(FollowSnapshots.capture(catalog.recipe(id)!!, catalog, servings), catalog, words = Fixture.l10n(language))
    @Test fun allCatalogMeasuresReachStepsAndLocalizationDoesNotChangePhysicalPlan() {
        val translations = listOf("en", "zh-Hant", "ar").associateWith(Fixture::l10n)
        for (recipe in catalog.recipes) {
            val original = FollowPlan(FollowSnapshots.capture(recipe, catalog, 2), catalog)
            assertEquals(recipe.items.indices.toSet(), original.steps.flatMap { it.measures.map { it.id } }.toSet(), recipe.id)
            for ((language, words) in translations) {
                val localized = FollowPlan(original.snapshot, catalog, words = words)
                assertEquals(original.steps.map { it.measures.map { it.id } }, localized.steps.map { it.measures.map { it.id } }, "${recipe.id}/$language")
                assertEquals(original.steps.map { it.tool to it.seconds }, localized.steps.map { it.tool to it.seconds })
                assertEquals(original.perGlass, localized.perGlass)
            }
        }
    }
    @Test fun authoredRecipeExamplesKeepServingAndTastePlacement() {
        val mojito = plan("mojito", 2)
        assertTrue(mojito.perGlass); assertEquals("2 杯并排一起做，用量都按一杯写。", mojito.steps.first().note)
        assertEquals(TasteFix.Vessel.glass, mojito.taste?.vessel)
        val daiquiri = plan("daiquiri", 2)
        assertFalse(daiquiri.perGlass); assertEquals(listOf(null, null, "分倒进 2 个杯子。"), daiquiri.steps.map { it.note })
        assertEquals(listOf(FollowPage.Kind.prep, FollowPage.Kind.step, FollowPage.Kind.step, FollowPage.Kind.taste, FollowPage.Kind.step, FollowPage.Kind.done), daiquiri.pages.map { it.kind })
        assertEquals(TasteFix.Vessel.shaker, daiquiri.taste?.vessel)
        assertEquals(listOf("青柠"), plan("gin_tonic").steps[3].measures.map { it.name })
        assertNull(plan("whiskey_sour").taste); assertNull(plan("pina_colada").taste)
        assertEquals(listOf(null, "分倒进 3 个杯子。", null), plan("pina_colada", 3).steps.map { it.note })
    }
    @Test fun timersNegationAndPersonalEnglishInstructionsRemainMeaningful() {
        assertEquals(12, FollowPlan.seconds("用力摇 10 到 12 秒")); assertEquals(20, FollowPlan.seconds("Stir for 15 to 20 seconds."))
        assertNull(FollowPlan.seconds("Wait 900 seconds"))
        val recipe = catalog.recipe("gin_tonic")!!
        assertNull(FollowPlan.tool(FollowPlan.affirmative("让它沉到杯底，不要搅拌"), false, recipe))
        assertNull(FollowPlan.tool(FollowPlan.affirmative("Pour the grenadine, do not stir."), false, recipe))
        assertFalse(FollowPlan.mentionsIce("冰过的杯子"))
        val words = Fixture.l10n("en")
        val made = RecipeEditorDraft.create(words).copy(name = "My drink", items = listOf(EditableRecipeMeasure.create("gin", false))).recipe(catalog, words)!!
        assertEquals(FollowTool.shaker, FollowPlan(FollowSnapshots.capture(made, catalog), catalog, words = words).steps.first().tool)
    }
    @Test fun adjustmentsPreserveHistoryClearReplacedBrandsAndKeepEveryIngredientAncestor() {
        val original = FollowSnapshots.capture(catalog.recipe("negroni")!!, catalog, brands = mapOf("gin" to "Old bottle"))
        val draft = FollowMeasureDraft.from(original, L10n())
        val gin = draft.lines.first { it.measure.ingredient == "gin" }
        val changed = draft.replace(gin.measure.id, "london_dry_gin").copy(servings = 3).snapshot(catalog)!!
        assertEquals(original.baseline, changed.baseline); assertEquals(3, changed.servings)
        assertNull(changed.brands["gin"]); assertNull(changed.brands["london_dry_gin"])
        assertTrue(catalog.lineage("london_dry_gin").all { ancestor -> changed.ingredients.any { it.id == ancestor } })
        assertFalse(SpecDiff.diff(changed.baseline!!, changed).isEmpty)
        val tasted = FollowSnapshots.tasted(changed, listOf(TasteFix.Remedy.Add("simple_syrup", 5.0)), catalog)
        assertEquals(changed.baseline, tasted.baseline); assertEquals(changed.brands, tasted.brands)
        assertEquals(5.0, tasted.recipe.items.last().amount.value)
        assertEquals(original.recipe, original.baseline!!.recipe)
    }
    @Test fun suggestionsNeverSilentlyReplaceTheRecipeAndLegacyBaselineUsesHistoricalRecipe() {
        val recipe = catalog.recipe("daiquiri")!!
        val snap = RecipeSnapshot(recipe.copy(items = recipe.items.map { if (it.ingredient == "white_rum") it.copy(amount = Amount(42.0, AmountUnit.ml)) else it }), brands = mapOf("white_rum" to "Historical"))
        val baseline = FollowSnapshots.withBaseline(snap).baseline!!
        assertEquals(snap.recipe, baseline.recipe); assertEquals(snap.brands, baseline.brands)
        val plan = FollowPlan(snap, catalog, Pantry(setOf("lemon_juice")))
        assertEquals(snap.recipe.items.map { it.ingredient }, plan.measures.map { it.item.ingredient })
    }
    @Test fun monotonicTimerDoesNotResetWhenTheCurrentPageChanges() {
        val clock = FollowClock.start(2, 20, 1000)
        assertEquals(20, clock.remainingSeconds(1000)); assertEquals(1, clock.remainingSeconds(20999))
        assertEquals(0, clock.remainingSeconds(21000)); assertEquals(1f, clock.progress(30000))
        assertEquals(0, clock.remainingSeconds(100)); assertEquals(1f, clock.progress(100))
        assertEquals(clock, Catalog.json.decodeFromString<FollowClock>(Catalog.json.encodeToString(clock)))
    }
}
