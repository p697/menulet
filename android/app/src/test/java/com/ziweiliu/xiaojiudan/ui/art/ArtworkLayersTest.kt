package com.ziweiliu.xiaojiudan.ui.art

import com.ziweiliu.xiaojiudan.core.Amount
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.PreparationProgram
import java.io.File
import org.junit.Assert.*
import org.junit.Test

class ArtworkLayersTest {
    @Test fun floatsUseRealVolumesWithoutRecipeNameOrIngredientHeuristics() {
        val expectations = mapOf(
            "irish_coffee" to listOf(175.0 / 225, 50.0 / 225),
            "b52" to listOf(1.0 / 3, 1.0 / 3, 1.0 / 3),
            "white_russian" to listOf(.7, .3),
            "new_york_sour" to listOf(117.5 / 132.5, 15.0 / 132.5),
            "dark_n_stormy" to listOf(.625, .375),
            "espresso_tonic" to listOf(127.5 / 157.5, 30.0 / 157.5),
            "mini_stout_shot" to listOf(2.0 / 3, 1.0 / 3),
        )
        expectations.forEach { (id, expected) ->
            val original = requireNotNull(catalog.recipe(id))
            val score = scores.getValue(id)
            val resolved = original.withArtworkLayers(score)
            weights(expected, normalizedLayerWeights(expected.size, resolved.look.layerWeights))
            val renamed = original.copy(id = "my_drink", name = "My personal drink", nameEn = "", items = original.items.mapIndexed { i, item -> item.copy(ingredient = "my_ingredient_$i") })
            val renamedScore = score.copy(signature = PreparationProgram.signature(renamed))
            weights(expected, normalizedLayerWeights(expected.size, renamed.withArtworkLayers(renamedScore).look.layerWeights))
        }
    }

    @Test fun explicitProportionsWinAndCatalogResolutionIsIdempotent() {
        val recipe = requireNotNull(catalog.recipe("irish_coffee"))
        val explicit = recipe.copy(look = recipe.look.copy(layerWeights = listOf(9.0, 1.0)))
        assertSame(explicit, explicit.withArtworkLayers(scores[recipe.id]))
        val resolved = catalog.withArtworkLayers(scores)
        assertSame(resolved, resolved.withArtworkLayers(scores))
        assertNull(recipe.look.layerWeights)
        assertEquals(catalog.famous, resolved.famous)
        assertEquals(catalog.ingredients, resolved.ingredients)
        assertEquals(catalog.products, resolved.products)
        assertEquals(7, resolved.recipes.count { it.look.layerWeights != null })
    }

    @Test fun unknownVolumesAmbiguousBatchesAndStaleProgramsKeepOriginalDirection() {
        listOf("tequila_sunrise", "lava_flow", "dalgona_coffee", "miami_vice").forEach { id ->
            val recipe = requireNotNull(catalog.recipe(id))
            assertSame(recipe, recipe.withArtworkLayers(scores[id]))
        }
        val recipe = requireNotNull(catalog.recipe("irish_coffee"))
        assertSame(recipe, recipe.withArtworkLayers(null))
        assertSame(recipe, recipe.withArtworkLayers(scores.getValue(recipe.id).copy(signature = "stale")))
        val stirred = scores.getValue(recipe.id).let { it.copy(operations = it.operations + PreparationProgram.Operation(PreparationProgram.Kind.stir, 3, target = PreparationProgram.Destination.serving)) }
        assertSame(recipe, recipe.withArtworkLayers(stirred))
    }

    @Test fun changingAmountsUpdatesLayersButChangingInstructionsRequiresNewScore() {
        val recipe = requireNotNull(catalog.recipe("irish_coffee"))
        val lessCream = recipe.copy(items = recipe.items.mapIndexed { i, item -> if (i == 3) item.copy(amount = Amount(25.0, item.amount.unit)) else item })
        weights(listOf(.875, .125), normalizedLayerWeights(2, lessCream.withArtworkLayers(scores[recipe.id]).look.layerWeights))
        val changed = recipe.copy(steps = recipe.steps + "Stir everything together")
        assertSame(changed, changed.withArtworkLayers(scores[recipe.id]))
    }

    @Test fun finishedFloatsGiveTheirOwnVolumeAsLayers() {
        val irish = requireNotNull(catalog.recipe("irish_coffee"))
        weights(listOf(175.0 / 225, 50.0 / 225), normalizedLayerWeights(2, requireNotNull(floatingLayerPlan(irish, scores[irish.id])).weights(scores.getValue(irish.id))))
        val b52 = requireNotNull(catalog.recipe("b52"))
        weights(List(3) { 1.0 / 3 }, normalizedLayerWeights(3, requireNotNull(floatingLayerPlan(b52, scores[b52.id])).weights(scores.getValue(b52.id))))
    }

    @Test fun invalidWeightsRemainFiniteAndZeroLayersDoNotPaint() {
        listOf(null, emptyList(), listOf(-1.0, 2.0), listOf(Double.NaN, 1.0), listOf(Double.POSITIVE_INFINITY, 1.0), listOf(0.0, 0.0), listOf(1.0)).forEach {
            weights(listOf(.5, .5), normalizedLayerWeights(2, it))
        }
        weights(listOf(.5, .5), normalizedLayerWeights(2, listOf(Double.MAX_VALUE, Double.MAX_VALUE)))
        val bands = liquidBands(3, listOf(3.0, 0.0, 1.0), 20f, 100f)
        assertEquals(listOf(LiquidBand(0, 40f, 100f), LiquidBand(2, 20f, 40f)), bands)
        assertTrue(liquidBands(3, null, 100f, 20f).isEmpty())
        assertTrue(liquidBands(3, null, Float.NaN, 100f).isEmpty())
    }

    private fun weights(expected: List<Double>, actual: List<Double>) {
        assertEquals(expected.size, actual.size)
        expected.zip(actual).forEach { (a, b) -> assertEquals(a, b, .000001) }
    }

    companion object {
        private val resources by lazy { generateSequence(File(System.getProperty("user.dir"))) { it.parentFile }.map { File(it, "Kit/Sources/Catalog/Resources") }.first { it.isDirectory } }
        private val catalog by lazy { Catalog.load(File(resources, "ingredients.json").readText(), File(resources, "products.json").readText(), resources.listFiles()!!.filter { it.name.startsWith("recipes-") && it.extension == "json" }.sortedBy { it.name }.map { it.readText() }, File(resources, "famous.json").readText()) }
        private val scores by lazy { PreparationProgram.load(File(resources, "mixing-programs.json").readText()) }
    }
}
