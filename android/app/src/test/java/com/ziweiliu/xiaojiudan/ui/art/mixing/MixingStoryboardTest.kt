package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.core.Amount
import com.ziweiliu.xiaojiudan.core.AmountUnit
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.Glassware
import com.ziweiliu.xiaojiudan.core.Ice
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.core.Matcher
import com.ziweiliu.xiaojiudan.core.Pantry
import com.ziweiliu.xiaojiudan.core.PreparationProgram
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.core.RecipeItem
import com.ziweiliu.xiaojiudan.core.Serving
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import com.ziweiliu.xiaojiudan.ui.art.resolveMixingPlan
import java.io.File
import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Ported from the iOS MixingPlanTests, MixingStoryboardTests and MixingCatalogTests, on the shipping catalogue. */
class MixingStoryboardTest {
    private val recipes = listOf("daiquiri", "negroni", "mojito")

    private fun plan(recipe: Recipe, pantry: Pantry = Pantry(), words: L10n = L10n()): MixingPlan? {
        val resolved = resolveMixingPlan(recipe, catalog, scores, translations) ?: return null
        return MixingPlan.make(resolved, catalog, words, Matcher(catalog).match(recipe, pantry).lines)
    }

    private fun board(id: String) = requireNotNull(plan(requireNotNull(catalog.recipe(id)))) { id }.storyboard

    @Test fun daiquiriMeasuresThenIcesSealsShakesAndStrainsWithoutServingOldIce() {
        val board = board("daiquiri")
        val actions = board.beats.map { it.action }
        val pours = actions.indices.filter { (actions[it] as? Action.Pour)?.measured == true }
        val ice = actions.indexOf(Action.Ice)
        val seal = actions.indexOf(Action.Seal)
        val shake = actions.indexOf(Action.Shake)
        val strain = actions.indexOf(Action.Strain)
        assertTrue(pours.size == 3 && pours.all { it < ice })
        assertTrue(ice in 0 until seal && seal < shake && shake < strain)
        assertFalse(Action.Stir in actions || Action.Muddle in actions)
        assertTrue(board.shaken && board.drink.ice == Ice.none)
        assertTrue(board.beats[shake].duration in 4.0..5.5)
        assertTrue(board.beats[shake].detail.contains("10") && board.beats[shake].detail.contains("12"))
    }

    @Test fun negroniIsBuiltAndStirredInItsServingGlass() {
        val board = board("negroni")
        val actions = board.beats.map { it.action }
        val ice = actions.indexOf(Action.Ice)
        val stir = actions.indexOf(Action.Stir)
        val garnish = actions.indexOf(Action.Garnish)
        val pours = actions.indices.filter { actions[it] is Action.Pour }
        assertTrue(pours.size == 3 && pours.all { ice < it && it < stir })
        assertTrue(stir < garnish)
        assertTrue(!board.shaken && board.drink.glass == Glassware.rocks && board.drink.ice == Ice.bigCube)
        assertFalse(Action.Shake in actions || Action.Strain in actions || Action.Seal in actions)
    }

    @Test fun mojitoMuddlesBeforeIceAndSplitsSodaWithoutShakingCarbonation() {
        val recipe = requireNotNull(catalog.recipe("mojito"))
        val soda = recipe.items.indexOfFirst { it.ingredient == "soda_water" }
        val rum = recipe.items.indexOfFirst { it.ingredient == "white_rum" }
        val board = requireNotNull(plan(recipe)).storyboard
        val actions = board.beats.map { it.action }
        val muddle = actions.indexOf(Action.Muddle)
        val ice = actions.indexOf(Action.Ice)
        val stir = actions.indexOf(Action.Stir)
        val sodaPours = actions.withIndex().filter { (it.value as? Action.Pour)?.index == soda }
        val rumPour = actions.indexOfFirst { it.ingredient == rum }
        assertEquals(2, sodaPours.size)
        val words = L10n()
        val subtitles = MixingCaptions(board, words).cues.map { it.text }
        assertTrue(subtitles.any { it.contains("约 7 毫升") })
        assertTrue(subtitles.any { it.contains("加满（约 53 毫升）") })
        assertTrue(muddle < sodaPours[0].index && sodaPours[0].index < ice)
        assertTrue(ice < rumPour && rumPour < sodaPours[1].index && sodaPours[1].index < stir)
        assertTrue(sodaPours.all { !(it.value as Action.Pour).measured })
        assertEquals(1.0, sodaPours.sumOf { (it.value as Action.Pour).portion }, 1e-6)
        assertTrue(!board.shaken && board.drink.ice == Ice.crushed)
        val first = sodaPours[0].index
        val afterFirst = board.frame(board.start(first) + board.beats[first].duration - 0.000001)
        assertEquals((sodaPours[0].value as Action.Pour).portion, afterFirst.amounts[soda], 1e-6)
        assertEquals(1.0, board.frame(board.duration).amounts[soda], 1e-6)
    }

    @Test fun filmsAreFiniteAndFinishWithEveryIngredientAddedExactlyOnce() = recipes.forEach { id ->
        val board = board(id)
        assertTrue(id, board.duration > 5 && board.duration < 40)
        assertTrue(board.beats.first().action == Action.Prepare && board.beats.last().action == Action.Serve)
        val frame = board.frame(board.duration)
        assertTrue(frame.beat == board.beats.lastIndex && abs(frame.presented - 1) < 1e-6)
        board.ingredients.forEachIndexed { i, ingredient -> if (ingredient.millilitres > 0) assertEquals("$id $i", 1.0, frame.amounts[i], 1e-6) }
        if (id == "daiquiri") assertTrue(frame.strained == 1.0 && frame.sealed == 0.0)
        else assertTrue(frame.garnished == 1.0 && frame.strained == 0.0)
    }

    @Test fun seekingBackwardAndForwardReconstructsTheSameAmounts() = recipes.forEach { id ->
        val board = board(id)
        val times = listOf(0.0, board.duration * .23, board.duration * .61, board.duration * .86, board.duration)
        val forward = times.map(board::frame)
        for (index in times.indices.reversed()) {
            board.frame(board.duration); board.frame(0.0)
            assertEquals(forward[index], board.frame(times[index]))
            assertTrue(forward[index].amounts.all { it in 0.0..1.0 })
        }
        assertEquals(board.frame(0.0), board.frame(-5.0))
        assertEquals(board.frame(board.duration), board.frame(board.duration + 5))
        assertEquals(board.frame(0.0), board.frame(Double.NaN))
    }

    @Test fun stepExcerptsStartAndEndOnThatStepsOwnActions() = recipes.forEach { id ->
        val recipe = requireNotNull(catalog.recipe(id))
        val board = requireNotNull(plan(recipe)).storyboard
        for (step in recipe.steps.indices) {
            val interval = requireNotNull(board.interval(step)) { "$id $step" }
            assertTrue(interval.start < interval.endInclusive && interval.endInclusive < board.duration)
            assertEquals(step, board.beats[board.frame(interval.start).beat].step)
            assertEquals(step, board.beats[board.frame(interval.endInclusive).beat].step)
        }
        assertNull(board.interval(-1)); assertNull(board.interval(recipe.steps.size))
    }

    @Test fun exactActionBoundariesBelongToTheNewActionWithoutMovingEarlierFrames() = recipes.forEach { id ->
        val board = board(id)
        for (index in board.beats.indices) {
            val opening = board.frame(board.start(index))
            assertEquals("$id $index", index, opening.beat)
            assertEquals(0.0, opening.progress, 1e-8)
            if (index > 0) assertEquals(index - 1, board.frame(board.start(index) - 0.0000001).beat)
        }
    }

    @Test fun fillingAJiggerDoesNotYetAddThatLiquidToTheShaker() {
        val board = board("daiquiri")
        val pour = board.beats.indexOfFirst { it.action is Action.Pour }
        val ingredient = requireNotNull(board.beats[pour].action.ingredient)
        val start = board.start(pour)
        val duration = board.beats[pour].duration
        assertEquals(0.0, board.frame(start + duration * .45).amounts[ingredient], 0.0)
        assertTrue(board.frame(start + duration * .75).amounts[ingredient] in 0.0001..0.9999)
        assertEquals(1.0, board.frame(start + duration * .95).amounts[ingredient], 0.0)
    }

    @Test fun adjustedAmountsUseTheActualRecipeRatherThanTheReference() = recipes.forEach { id ->
        val original = requireNotNull(catalog.recipe(id))
        val index = original.items.indexOfFirst { it.amount.unit == AmountUnit.ml }
        val recipe = original.copy(id = "personal_$id", sourceRecipeID = id,
            items = original.items.toMutableList().also { it[index] = RecipeItem(it[index].ingredient, Amount(42.5, AmountUnit.ml)) })
        val board = requireNotNull(plan(recipe)).storyboard
        assertEquals(42.5, board.ingredients[index].millilitres, 0.0)
        assertEquals(Serving.text(Amount(42.5, AmountUnit.ml)), board.ingredients[index].measure)
        assertTrue(board.beats.any { it.action.ingredient == index && it.detail == board.ingredients[index].measure })
    }

    @Test fun preparedJuiceIsNotDrawnAsWholeFruitBeingPoured() {
        val recipe = requireNotNull(catalog.recipe("daiquiri"))
        val lime = recipe.items.indexOfFirst { it.ingredient == "lime_juice" }
        val board = requireNotNull(plan(recipe, Pantry(setOf("white_rum", "lime", "simple_syrup")))).storyboard
        assertEquals(20.0, board.ingredients[lime].millilitres, 0.0)
        assertTrue(board.ingredients[lime].vessel != com.ziweiliu.xiaojiudan.core.VesselShape.fruit)
    }

    @Test fun fourStagesPartitionTheWholeFilm() = recipes.forEach { id ->
        val board = board(id)
        assertEquals(id, 4, board.stages.size)
        assertEquals(0.0, board.stages.first().start, 0.0)
        assertEquals(board.duration, board.stages.last().end, 0.0)
        board.stages.forEach { assertEquals(it.id, board.stage(it.start)) }
    }

    @Test fun captionsNameTheIngredientAndAmountInChinese() {
        val captions = MixingCaptions(board("whiskey_sour"), L10n())
        assertTrue(captions.cues.map { it.text }.toString(), captions.cues.any { it.text == "柠檬汁 25 毫升" })
        assertTrue(captions.cues.any { it.text.startsWith("摇和") })
        assertEquals("完成", captions.cues.last().text)
    }

    @Test fun everyBundledRecipeHasACompleteIngredientLedger() {
        assertEquals(catalog.recipes.size, scores.size)
        for (recipe in catalog.recipes) {
            val board = requireNotNull(plan(recipe)) { recipe.id }.storyboard
            assertTrue("${recipe.id}: ${board.duration}", board.duration.isFinite() && board.duration > 2 && board.duration < 90)
            val finish = board.frame(board.duration)
            board.ingredients.forEachIndexed { i, ingredient ->
                val l = finish.liquids[i]
                assertEquals("${recipe.id} $i", ingredient.millilitres, l.source + l.measure + l.mixing + l.serving + l.sidecar + l.discarded, 1e-6)
                assertTrue("Ingredient not served: ${recipe.id} $i", l.source < 1e-6 && l.measure < 1e-6 && l.mixing < 1e-6)
                assertTrue("Omitted: ${recipe.id} $i", finish.additions[i] > .999)
            }
        }
    }

    @Test fun changedTechniqueFallsBackInsteadOfGuessing() {
        val original = requireNotNull(catalog.recipe("daiquiri"))
        listOf(original.copy(method = com.ziweiliu.xiaojiudan.core.Method.stir), original.copy(glass = Glassware.highball),
            original.copy(steps = listOf("Blend with crushed ice."))).forEach { assertNull(plan(it)) }
        assertNotNull(plan(original))
    }

    companion object {
        private val resources by lazy {
            generateSequence(File(System.getProperty("user.dir"))) { it.parentFile }.map { File(it, "Kit/Sources/Catalog/Resources") }.first { it.isDirectory }
        }
        private val catalog by lazy {
            Catalog.load(File(resources, "ingredients.json").readText(), File(resources, "products.json").readText(),
                resources.listFiles()!!.filter { it.name.startsWith("recipes") && it.extension == "json" }.sortedBy { it.name }.map { it.readText() },
                File(resources, "famous.json").readText())
        }
        private val scores: Map<String, PreparationProgram> by lazy { PreparationProgram.load(File(resources, "mixing-programs.json").readText()) }
        private val translations by lazy {
            resources.listFiles()!!.filter { it.name.startsWith("locale-") && it.extension == "json" }
                .associate { it.name.removePrefix("locale-").removeSuffix(".json") to Catalog.json.decodeFromString<Map<String, String>>(it.readText()) }
        }
    }
}
