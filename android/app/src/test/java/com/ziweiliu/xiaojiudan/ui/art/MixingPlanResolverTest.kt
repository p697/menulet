package com.ziweiliu.xiaojiudan.ui.art

import com.ziweiliu.xiaojiudan.core.*
import java.io.File
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingPlan
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard
import org.junit.Assert.*
import org.junit.Test

class MixingPlanResolverTest {
    @Test fun everyBundledScoreRetainsItsExactChoreography() {
        scores.forEach { (id, score) ->
            val recipe = requireNotNull(catalog.recipe(id))
            val plan = requireNotNull(resolveMixingPlan(recipe, catalog, scores, translations))
            assertSame(score, plan.program)
            assertSame(recipe, plan.recipe)
            assertEquals(id, plan.referenceID)
        }
    }

    @Test fun personalRatiosReuseEverySourceWithoutChangingItsOperations() {
        scores.forEach { (id, score) ->
            val original = requireNotNull(catalog.recipe(id))
            val personal = original.copy(id = "personal_$id", sourceRecipeID = id,
                items = original.items.map { it.copy(amount = it.amount.copy(value = it.amount.value * .75)) })
            val plan = requireNotNull(resolveMixingPlan(personal, catalog, scores, translations))
            assertEquals(personal, plan.recipe)
            assertEquals(score.operations, plan.program.operations)
            assertTrue(plan.program.matchesArtwork(personal))
            val words = L10n()
            // The same authored actions; only a dash count may change how long its drops take.
            assertEquals(MixingPlan.make(requireNotNull(resolveMixingPlan(original, catalog, scores, translations)), catalog, words)!!.storyboard.beats.map { it.action::class },
                MixingPlan.make(plan, catalog, words)!!.storyboard.beats.map { it.action::class })
        }
    }

    @Test fun frozenPersonalStepsRemainPlayableInAllNineteenLanguagesAndBothUnits() {
        listOf("daiquiri", "negroni", "mojito").forEach { id ->
            val original = requireNotNull(catalog.recipe(id))
            L10n.languages.keys.forEach { language -> listOf(false, true).forEach { ounces ->
                val words = L10n(language, translations, ounces)
                val personal = original.copy(id = "personal_$id", sourceRecipeID = id,
                    steps = original.steps.map { words.recipeContent(original, it) },
                    items = original.items.map { it.copy(amount = it.amount.copy(value = it.amount.value * 1.25)) })
                val plan = assertNotNullPlan(personal, "$id/$language/$ounces")
                assertEquals(personal.steps, plan.recipe.steps)
                assertEquals(scores.getValue(id).operations, plan.program.operations)
                assertTrue(plan.program.matchesArtwork(personal))
                assertEquals(PreparationProgram.signature(personal), plan.program.signature)
            } }
        }
    }

    @Test fun structuralEditsAndDifferentInstructionsNeverBorrowASourceFilm() {
        val original = requireNotNull(catalog.recipe("daiquiri"))
        val personal = original.copy(id = "personal_test", sourceRecipeID = original.id)
        val edits = listOf(
            personal.copy(method = Method.build), personal.copy(glass = Glassware.rocks), personal.copy(ice = Ice.cubes),
            personal.copy(garnish = listOf(Garnish.mint)), personal.copy(steps = listOf("Blend with crushed ice.")),
            personal.copy(items = personal.items.reversed()), personal.copy(items = personal.items.dropLast(1)),
            personal.copy(items = personal.items + RecipeItem("mint", Amount(1.0, AmountUnit.sprig))),
            personal.copy(items = personal.items.mapIndexed { index, item -> if (index == 0) item.copy(ingredient = "gin") else item }),
            personal.copy(items = personal.items.mapIndexed { index, item -> if (index == 0) item.copy(amount = Amount(2.0, AmountUnit.dash)) else item }),
            personal.copy(items = personal.items.mapIndexed { index, item -> if (index == 0) item.copy(amount = Amount(60.0, AmountUnit.topUp)) else item }),
        )
        edits.forEach { assertNull(resolveMixingPlan(it, catalog, scores, translations)) }
        val english = L10n("en", translations)
        assertNull(resolveMixingPlan(original.copy(steps = original.steps.map { english.recipeContent(original, it) }), catalog, scores, translations))
        assertNull(resolveMixingPlan(personal.copy(sourceRecipeID = null), catalog, scores, translations))
        assertNull(resolveMixingPlan(personal.copy(sourceRecipeID = "unknown"), catalog, scores, translations))
    }

    @Test fun invalidAmountsStaleLineMatchesAndStaleSourceSignaturesRemainUnavailable() {
        val recipe = requireNotNull(catalog.recipe("negroni"))
        listOf(0.0, -1.0, Double.NaN, Double.POSITIVE_INFINITY, Double.MAX_VALUE).forEach { amount ->
            assertNull(resolveMixingPlan(recipe.copy(items = recipe.items.mapIndexed { index, item -> if (index == 0) item.copy(amount = item.amount.copy(value = amount)) else item }), catalog, scores))
        }
        val stale = Matcher(catalog).match(recipe, Pantry()).lines
        val ratio = recipe.copy(items = recipe.items.mapIndexed { index, item -> if (index == 0) item.copy(amount = item.amount.copy(value = 45.0)) else item })
        assertNull(resolveMixingPlan(ratio, catalog, scores, lines = stale))
        assertNotNull(resolveMixingPlan(ratio, catalog, scores, lines = Matcher(catalog).match(ratio, Pantry()).lines))
        assertNull(resolveMixingPlan(recipe, catalog, scores + (recipe.id to scores.getValue(recipe.id).copy(signature = "stale"))))
        assertNull(resolveMixingPlan(recipe, catalog, scores + (recipe.id to scores.getValue(recipe.id).copy(servingStep = 10000))))
    }

    @Test fun reusedRatiosSeekWithCurrentVolumesRatherThanTheOriginalAmount() {
        val original = requireNotNull(catalog.recipe("daiquiri"))
        val english = L10n("en", translations, ounces = true)
        val personal = original.copy(id = "personal_changed", sourceRecipeID = original.id, steps = original.steps.map { english.recipeContent(original, it) },
            items = original.items.mapIndexed { index, item -> if (index == 0) item.copy(amount = item.amount.copy(value = 42.5)) else item })
        val plan = assertNotNullPlan(personal, "changed")
        val board = requireNotNull(MixingPlan.make(plan, catalog, english)).storyboard
        val pour = board.beats.indexOfFirst { it.action.ingredient == 0 && it.action is MixingStoryboard.Action.Pour }
        val after = board.frame(board.start(pour) + board.beats[pour].duration)
        assertEquals(42.5, after.liquids[0].mixing, .0001)
        board.beats.indices.forEach { index ->
            val middle = board.start(index) + board.beats[index].duration / 2
            val a = board.frame(middle)
            board.frame(board.duration); board.frame(0.0)
            assertEquals(a, board.frame(middle))
        }
        val finished = board.frame(board.duration)
        assertEquals(42.5, finished.liquids[0].serving, .0001)
        assertTrue(finished.additions.all { it in 0.0..1.0 })
    }

    private fun assertNotNullPlan(recipe: Recipe, message: String): ResolvedMixingPlan {
        val result = resolveMixingPlan(recipe, catalog, scores, translations)
        assertNotNull(message, result)
        return requireNotNull(result)
    }

    companion object {
        private val resources by lazy { generateSequence(File(System.getProperty("user.dir"))) { it.parentFile }.map { File(it, "Kit/Sources/Catalog/Resources") }.first { it.isDirectory } }
        private val catalog by lazy { Catalog.load(File(resources, "ingredients.json").readText(), File(resources, "products.json").readText(), resources.listFiles()!!.filter { it.name.startsWith("recipes-") && it.extension == "json" }.sortedBy { it.name }.map { it.readText() }) }
        private val scores by lazy { PreparationProgram.load(File(resources, "mixing-programs.json").readText()) }
        private val translations by lazy { resources.listFiles()!!.filter { it.name.startsWith("locale-") && it.extension == "json" }.associate { it.name.removePrefix("locale-").removeSuffix(".json") to Catalog.json.decodeFromString<Map<String, String>>(it.readText()) } }
    }
}
