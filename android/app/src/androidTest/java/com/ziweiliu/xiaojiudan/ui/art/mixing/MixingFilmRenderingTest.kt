package com.ziweiliu.xiaojiudan.ui.art.mixing

import android.content.Context
import android.graphics.Bitmap
import android.util.Log
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.createFontFamilyResolver
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.core.Amount
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.core.PreparationProgram
import com.ziweiliu.xiaojiudan.ui.art.resolveMixingPlan
import com.ziweiliu.xiaojiudan.ui.ink.InkColors
import java.io.File
import org.junit.Assert.assertTrue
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

    @Test fun everyScoreSamplesFiniteGeometryAndDownhillStreams() {
        for (recipe in catalog.recipes) {
            val board = board(recipe.id)
            var t = 0.0
            while (t <= board.duration) {
                val motion = MixingMotion.sample(board, t)
                assertTrue("${recipe.id} $t", motion.poses.values.all { listOf(it.x, it.y, it.rotation, it.scale, it.opacity).all(Double::isFinite) })
                assertTrue("A stream flows uphill: ${recipe.id} $t", motion.streams.all { it.from.y <= it.to.y })
                t += 0.31
            }
        }
    }

    @Test fun framesRenderTheSamePixelsOnReplayAndKeepUpWithTheScreen() {
        val evidence = File(context.getExternalFilesDir(null), "mixing-film").apply { mkdirs() }
        val density = Density(2.75f)
        val symbols = { board: MixingStoryboard ->
            SceneSymbols(board, InkColors.day, { catalog[it] }, TextMeasurer(createFontFamilyResolver(context), density, LayoutDirection.Ltr), density, TextStyle())
        }
        val theme = MixTheme(InkColors.day, watercolor = false)
        for (id in listOf("whiskey_sour", "negroni", "mojito", "pina_colada", "irish_coffee", "b52", "mint_julep", "moscow_mule")) {
            val board = catalog.recipe(id)?.let { board(id) } ?: continue
            val stamp = symbols(board)
            val cache = InkCache(density.density)
            fun draw(image: Bitmap, time: Double) = CanvasDrawScope().draw(density, LayoutDirection.Ltr, Canvas(image.asImageBitmap()), Size(1080f, 1080f)) {
                val context = Gfx(this, cache)
                val scale = 1080.0 / MixingStage.bounds.width
                context.translateBy(-MixingStage.bounds.minX * scale, 0.0)
                context.scaleBy(scale, scale)
                stamp.resolution = scale.toFloat()
                MixingRenderer(board, time, theme, stamp).draw(context)
            }
            fun render(time: Double): Bitmap = Bitmap.createBitmap(1080, 1080, Bitmap.Config.ARGB_8888).also { draw(it, time) }
            for (fraction in listOf(.2, .45, .7, 1.0)) {
                val time = board.duration * fraction
                val first = render(time)
                render(board.duration)
                val replay = render(time)
                try {
                    assertTrue("$id $fraction replay differs", first.sameAs(replay))
                    val pixels = IntArray(first.width * first.height).also { first.getPixels(it, 0, first.width, 0, 0, first.width, first.height) }
                    assertTrue("$id $fraction blank", pixels.toSet().size > 200)
                    File(evidence, "$id-${(fraction * 100).toInt()}.png").outputStream().use { first.compress(Bitmap.CompressFormat.PNG, 100, it) }
                } finally { first.recycle(); replay.recycle() }
            }
            // One second of playback at 60 fps, after the first frame has warmed the caches.
            val image = Bitmap.createBitmap(1080, 1080, Bitmap.Config.ARGB_8888)
            val start = System.nanoTime()
            repeat(60) { frame -> draw(image, board.duration * .3 + frame / 60.0) }
            val raster = (System.nanoTime() - start) / 60 / 1e6
            // Recording without rasterising: the renderer's own CPU cost, as on a hardware canvas.
            val picture = android.graphics.Picture()
            val recordStart = System.nanoTime()
            repeat(60) { frame ->
                val canvas = picture.beginRecording(1080, 1080)
                CanvasDrawScope().draw(density, LayoutDirection.Ltr, Canvas(canvas), Size(1080f, 1080f)) {
                    val context = Gfx(this, cache)
                    context.scaleBy(1080.0 / 400, 1080.0 / 400)
                    MixingRenderer(board, board.duration * .3 + frame / 60.0, theme, stamp).draw(context)
                }
                picture.endRecording()
            }
            val sampleStart = System.nanoTime()
            repeat(60) { frame -> MixingMotion.sample(board, board.duration * .3 + frame / 60.0) }
            Log.i("MixingFilmRenderingTest", "$id: raster %.2f ms, record %.2f ms, motion %.2f ms per frame".format(raster,
                (sampleStart - recordStart) / 60 / 1e6, (System.nanoTime() - sampleStart) / 60 / 1e6))
            image.recycle()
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
