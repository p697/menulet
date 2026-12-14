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
    @Test fun aBottleNameOutranksAPrefixOrSubstringInBothPickers() {
        val words = L10n()
        fun rank(id: String, key: String) = IngredientTerm(requireNotNull(catalog[id]), words).rank(L10n.searchKey(key))
        assertEquals(0, rank("gin", " Gin "))
        assertEquals(0, rank("gin", "金酒"))
        assertEquals(1, rank("ginger_beer", "Gin"))
        assertEquals(2, rank("london_dry_gin", "Gin"))
    }

    @Test fun aTemporarySwapUsesTheOriginalSignedSlotInEveryLanguage() {
        val source = catalog.recipe("mizuwari")!!
        val program = PreparationProgram.load(Fixture.resource("mixing-programs.json")).getValue(source.id)
        val draft = FollowMeasureDraft.from(FollowSnapshots.capture(source, catalog, 2), L10n())
        val swap = draft.replace(draft.lines.first().measure.id, "gin")
        val made = requireNotNull(swap.snapshot(catalog))
        assertEquals(source, made.baseline?.recipe)
        assertNull(made.followSlots)
        assertNotEquals(source.look.colors, made.recipe.look.colors)
        assertEquals(source.look.fill, made.recipe.look.fill)
        for (locale in L10n.languages.keys) {
            val words = Fixture.l10n(locale)
            val plan = FollowPlan(made, catalog, words = words, program = program)
            assertTrue(plan.perGlass)
            assertEquals(listOf(0, 1, 1), plan.steps.map { it.measures.size }, locale)
            assertEquals(listOf("gin", "water"), plan.steps.flatMap { it.measures.map { line -> line.item.ingredient } }, locale)
            assertEquals(listOf(90.0, 200.0), plan.measures.map { it.item.amount.value * plan.snapshot.servings })
            val instruction = plan.steps[1].text
            assertContains(instruction, words.ingredientName(catalog["gin"]!!), ignoreCase = true)
            assertFalse(instruction.contains("whisky", true) || instruction.contains("威士忌"), locale)
            if (locale == "zh-Hans") assertEquals("倒入金酒，搅拌让酒冷下来。", instruction)
            if (locale == "en") assertTrue(instruction.contains("stir", true))
            assertEquals(instruction, swap.copy(savesVersion = true).version(catalog, words, program)?.steps?.get(1))
        }
    }

    @Test fun everySignedPortionUsesItsStepAndAllQuantitiesAddUpIncludingSplitPours() {
        val programs = PreparationProgram.load(Fixture.resource("mixing-programs.json"))
        for (recipe in catalog.recipes) {
            val program = programs.getValue(recipe.id)
            val plan = FollowPlan(FollowSnapshots.capture(recipe, catalog), catalog, program = program)
            for (line in plan.measures) {
                val pours = plan.steps.flatMapIndexed { index, step -> step.measures.filter { it.id == line.id }.map { index to it } }
                assertEquals(program.operations.filter { it.ingredient == line.id }.map { it.step }.sorted(), pours.map { it.first }, recipe.id)
                assertEquals(line.item.amount.value, pours.sumOf { it.second.item.amount.value }, .0001, recipe.id)
                assertTrue(pours.all { it.second.item.amount.value > 0 }, recipe.id)
                assertEquals(if (line.item.amount.unit == AmountUnit.topUp) 1 else 0,
                    pours.count { it.second.item.amount.unit == AmountUnit.topUp }, recipe.id)
                if (recipe.id == "mojito" && line.item.ingredient == "soda_water") {
                    assertEquals(listOf(7.0, 53.0), pours.map { it.second.item.amount.value })
                    assertTrue(pours.first().second.approximate)
                }
            }
        }
    }

    @Test fun skippingFruitRemovesItsGarnishFromTheInstructionAndFinalPlateWithoutChangingTheOriginal() {
        val scores = PreparationProgram.load(Fixture.resource("mixing-programs.json"))
        fun skip(id: String, item: String): FollowPlan {
            val source = catalog.recipe(id)!!
            val draft = FollowMeasureDraft.from(FollowSnapshots.capture(source, catalog), L10n())
            val omitted = draft.lines.first { it.measure.ingredient == item && it.measure.optional }
            val made = requireNotNull(draft.copy(skipped = setOf(omitted.measure.id)).snapshot(catalog))
            return FollowPlan(made, catalog, program = scores[id])
        }
        val tonic = skip("gin_tonic", "lime")
        assertTrue(tonic.steps.last().glass!!.garnish.isEmpty())
        assertFalse(tonic.steps.any { it.text.contains("青柠") })
        assertFalse(tonic.steps.last().measures.any { it.item.ingredient == "lime" })
        assertEquals(listOf(Garnish.limeWedge), tonic.snapshot.baseline!!.recipe.garnish)
        assertEquals(listOf(Garnish.strawberry, Garnish.cucumber), skip("lillet_tonic", "mint").snapshot.recipe.garnish)
        assertTrue(skip("margarita", "salt").snapshot.recipe.garnish.isEmpty())
        assertEquals(listOf(Garnish.limeWheel), skip("caipirinha_caipirosca", "lime_juice").snapshot.recipe.garnish)
    }

    @Test fun omittingAnEarlyGarnishKeepsSubsequentSlotsThroughSerializationAndSecondAdjustment() {
        val recipe = catalog.recipe("brandy_crusta")!!
        val program = PreparationProgram.load(Fixture.resource("mixing-programs.json")).getValue(recipe.id)
        val draft = FollowMeasureDraft.from(FollowSnapshots.capture(recipe, catalog), L10n())
        val first = requireNotNull(draft.copy(skipped = setOf(draft.lines.first().measure.id)).snapshot(catalog))
        val saved = Catalog.json.decodeFromString<RecipeSnapshot>(Catalog.json.encodeToString(first))
        val second = FollowMeasureDraft.from(saved, L10n())
        val made = requireNotNull(second.copy(skipped = setOf(second.lines.first().measure.id)).snapshot(catalog))
        assertEquals(recipe.items.indices.drop(2), made.followSlots)
        val plan = FollowPlan(made, catalog, program = program)
        assertEquals(recipe.items.drop(2), plan.measures.map { it.item })
        plan.steps.forEachIndexed { index, step ->
            assertEquals(program.operations.filter { it.step == index }.mapNotNull { it.ingredient }.filter { it >= 2 }.sorted(),
                step.measures.map { it.id + 2 }.sorted())
        }
    }

    @Test fun capacityAdviceUsesPersonalGlassAndTotalAdditionsPerServing() {
        val room = FollowTaste(TasteFix.Vessel.glass, emptyList(), 5.0)
        val sweeten = TasteFix.Remedy.Add("simple_syrup", 5.0)
        assertFalse(room.needsRoom(sweeten, emptyList()))
        val earlier = listOf(FollowTasteAddition("lime_juice", 5.0))
        assertTrue(room.needsRoom(sweeten, earlier))
        assertFalse(room.needsRoom(TasteFix.Remedy.MixLonger(10), earlier))
        assertFalse(plan("daiquiri", 3).taste!!.needsRoom(sweeten, earlier))
        fun guide(soda: Double, servings: Int): FollowTaste {
            val cup = BarCup(BarGlass.martini, doses = listOf(Dose("pea_tea", 60.0), Dose("lemon_juice", 15.0),
                Dose("gin", 30.0), Dose("soda_water", soda)))
            val recipe = requireNotNull(cup.recipe("personal_sky", "Sky", catalog, L10n()))
            return requireNotNull(FollowPlan(FollowSnapshots.capture(recipe, catalog, servings), catalog).taste)
        }
        val full = guide(75.0, 1)
        assertEquals(0.0, full.room)
        assertTrue(full.fixes.filter { it.remedy is TasteFix.Remedy.Add }.all { full.needsRoom(it.remedy, emptyList()) })
        val batch = guide(70.0, 4)
        assertEquals(5.0, batch.room)
        assertFalse(batch.needsRoom(sweeten, emptyList()))
        assertTrue(batch.needsRoom(sweeten, earlier))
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
    @Test fun tasteAdditionsRejectStaleSuggestionsAndUndoByIngredientAtTheLimit() {
        val taste = plan("daiquiri").taste!!
        val sweet = taste.fixes.single { it.verdict == TasteFix.Verdict.tooSour }.remedy as TasteFix.Remedy.Add
        val lime = taste.fixes.single { it.verdict == TasteFix.Verdict.tooSweet }.remedy as TasteFix.Remedy.Add
        val initial = taste.confirm(emptyList(), "tooSour", sweet)
        assertSame(initial, taste.confirm(initial, null, sweet))
        assertSame(initial, taste.confirm(initial, "tooSweet", sweet))
        assertSame(initial, taste.confirm(initial, "tooSour", sweet.copy(perGlass = 100.0)))
        var added = initial
        repeat(FollowTaste.MAX_ADDITIONS - 1) { added = taste.confirm(added, "tooSweet", lime) }
        assertEquals(FollowTaste.MAX_ADDITIONS, added.size)
        assertSame(added, taste.confirm(added, "tooSour", sweet))
        added = taste.undo(added, sweet.ingredient)
        assertTrue(added.all { it.ingredient == lime.ingredient })
        assertSame(added, taste.undo(added, sweet.ingredient))
        repeat(FollowTaste.MAX_ADDITIONS) { added = taste.undo(added, lime.ingredient) }
        assertTrue(added.isEmpty())
    }

    @Test fun finishedGlassShowsOnlyPerGlassAdditionsWithoutRewritingTheLog() {
        val original = FollowSnapshots.capture(catalog.recipe("daiquiri")!!, catalog, servings = 4)
        val added = listOf(FollowTasteAddition("simple_syrup", 5.0))
        val poured = FollowSnapshots.tasted(original, added.map { it.remedy() }, catalog)
        val plate = poured.recipe.tastedArtwork(added)
        assertEquals(original.recipe.look, poured.recipe.look)
        assertEquals(poured.recipe.items, plate.items)
        assertEquals(minOf(.95, original.recipe.look.fill + 4.5 / 180), plate.look.fill, .00001)
        assertSame(original.recipe, original.recipe.tastedArtwork(emptyList()))
        assertEquals(.95, poured.recipe.tastedArtwork(List(200) { added.single() }).look.fill)
        val full = plate.copy(look = plate.look.copy(fill = .98))
        assertSame(full, full.tastedArtwork(added))
        val duplicate = FollowSnapshots.capture(catalog.recipe("agua_de_jamaica")!!, catalog)
        assertTrue(SpecDiff.diff(duplicate.baseline!!, FollowSnapshots.tasted(duplicate, emptyList(), catalog)).isEmpty)
    }
    @Test fun monotonicTimerDoesNotResetWhenTheCurrentPageChanges() {
        val clock = FollowClock.start(2, 20, 1000)
        assertEquals(20, clock.remainingSeconds(1000)); assertEquals(1, clock.remainingSeconds(20999))
        assertEquals(0, clock.remainingSeconds(21000)); assertEquals(1f, clock.progress(30000))
        assertEquals(0, clock.remainingSeconds(100)); assertEquals(1f, clock.progress(100))
        assertEquals(clock, Catalog.json.decodeFromString<FollowClock>(Catalog.json.encodeToString(clock)))
    }
}
