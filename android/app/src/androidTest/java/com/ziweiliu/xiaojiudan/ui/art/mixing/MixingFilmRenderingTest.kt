package com.ziweiliu.xiaojiudan.ui.art.mixing

import android.content.Context
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.text.font.createFontFamilyResolver
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.core.Amount
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.core.PreparationProgram
import com.ziweiliu.xiaojiudan.ui.art.resolveMixingPlan
import org.junit.Assert.assertTrue
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

/** The ported iOS film on a real Android canvas: finite choreography for every score, and repeatable frames. */
@RunWith(AndroidJUnit4::class)
class MixingFilmRenderingTest {
    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private fun asset(name: String) = context.assets.open(name).bufferedReader().use { it.readText() }
    private val catalog by lazy {
        Catalog.load(asset("ingredients.json"), asset("products.json"),
            context.assets.list("").orEmpty().filter { it.startsWith("recipes-") && it.endsWith(".json") }.sorted().map(::asset), asset("famous.json"))
    }
    private val scores by lazy { PreparationProgram.load(asset("mixing-programs.json")) }

    private fun board(id: String, words: L10n = L10n()): MixingStoryboard {
        val recipe = requireNotNull(catalog.recipe(id)) { id }
        return requireNotNull(MixingPlan.make(requireNotNull(resolveMixingPlan(recipe, catalog, scores)) { id }, catalog, words)) { id }.storyboard
    }

    @Test fun everyScoreCanSeekAndReplay() {
        for (recipe in catalog.recipes) {
            val board = board(recipe.id)
            val end = board.frame(board.duration)
            for (sample in 0..60) {
                val frame = board.frame(board.duration * sample / 60)
                assertTrue(frame.progress in 0.0..1.0)
                assertTrue(frame.amounts.all { it.isFinite() })
            }
            assertEquals(end, board.frame(board.duration))
        }
    }

    @Test fun personalRatioPlaysTheSameActionsWithItsOwnAmounts() {
        val original = requireNotNull(catalog.recipe("daiquiri"))
        val ratio = original.copy(id = "personal_ratio", sourceRecipeID = original.id,
            items = original.items.mapIndexed { i, item -> if (i == 0) item.copy(amount = Amount(42.5, item.amount.unit)) else item })
        val board = requireNotNull(MixingPlan.make(requireNotNull(resolveMixingPlan(ratio, catalog, scores)), catalog, L10n())).storyboard
        assertTrue(board.beats.map { it.action::class } == board(original.id).beats.map { it.action::class })
        assertTrue(kotlin.math.abs(board.frame(board.duration).liquids[0].serving - 42.5) < 1e-6)
    }
}
