package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.core.graphics.createBitmap
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingPlan
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import com.ziweiliu.xiaojiudan.ui.art.resolveMixingPlan
import kotlinx.coroutines.runBlocking
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class BarFilmProjectionTest {
    @Test fun localDyeTracksTheJetAndDisappearsWhenThePourSettles() {
        val profile = GlassProfile(BarGlass.highball)
        val bitmap = createBitmap(480, 480).asImageBitmap()
        val scope = CanvasDrawScope()
        val canvas = Canvas(bitmap)
        fun center(aim: Float, exit: Float): Float {
            bitmap.asAndroidBitmap().eraseColor(android.graphics.Color.TRANSPARENT)
            val frame = BarFrame(Motion.Pour, time = .92f, aim = aim, middle = aim * .8f, wake = aim * .54f, exit = exit)
            scope.draw(Density(1f), LayoutDirection.Ltr, canvas, Size(480f, 480f)) {
                teaPlume(profile, frame, 191f, 202f, Color(0xFF7E37A9), 1f, Bloom.shared.texture)
            }
            var weight = 0f
            var xSum = 0f
            for (x in 120..360 step 2) for (y in 102..410 step 2) {
                val alpha = bitmap.asAndroidBitmap().getPixel(x, y) ushr 24
                if (alpha > 0) assertTrue("ink at ($x, $y)", x in 165..315 && y >= 186)
                weight += alpha
                xSum += x * alpha
            }
            return if (weight == 0f) 0f else xSum / weight
        }
        val left = center(-.84f, 0f)
        val right = center(.84f, 0f)
        assertTrue(left in 166f..224f)
        assertTrue(right in 255f..314f)
        assertEquals(0f, center(-.84f, 1f), .001f)
    }

    @Test fun eachPublishedRecipeHasItsOwnDecodableOfflinePlate() {
        val app: MenuletApplication = ApplicationProvider.getApplicationContext()
        val catalog = runBlocking { app.catalog.await() }.catalog
        val seen = mutableSetOf<String>()
        for (recipe in catalog.recipes) {
            val path = requireNotNull(CoastArt.original(recipe)) { recipe.id }
            assertEquals(recipe.id, path.substringAfterLast('/').substringBeforeLast('.'))
            assertTrue(path, seen.add(path))
            assertNotNull(path, CoastPrint.load(app, recipe, small = true))
            assertNull(CoastArt.original(recipe.copy(look = recipe.look.copy(foam = !recipe.look.foam))))
        }
        assertEquals(442, seen.size)
    }

    @Test fun fullCatalogSelectionAndRepresentativeFramesAreSeekable() {
        val app: MenuletApplication = ApplicationProvider.getApplicationContext()
        val bundle = runBlocking { app.catalog.await() }
        val words = L10n("zh-Hans", bundle.translations)
        val hero = setOf("negroni", "daiquiri", "mojito", "spritz", "ramos_gin_fizz", "whiskey_sour",
            "espresso_martini", "margarita", "tequila_sunrise", "boulevardier", "gin_tonic", "cuba_libre")
        val rendered = mutableSetOf<String>()
        var coverage = 0
        val bitmap = createBitmap(426, 420).asImageBitmap()
        val canvas = Canvas(bitmap)
        val draw = CanvasDrawScope()
        for (recipe in bundle.catalog.recipes) {
            val plan = resolveMixingPlan(recipe, bundle.catalog, bundle.programs, bundle.translations) ?: continue
            val score = MixingPlan.make(plan, bundle.catalog, words)?.storyboard ?: continue
            if (!FilmProjection.supports(score)) continue
            coverage++
            if (recipe.id !in hero) continue
            rendered.add(recipe.id)
            if (recipe.id == "mojito") {
                val step = score.beats.indexOfFirst { it.action == Action.Muddle }
                assertTrue(score.frame(score.start(step)).liquids.all { it.serving == 0.0 })
            }
            val film = requireNotNull(FilmProjection.load(app, score))
            val times = score.beats.mapIndexed { i, beat -> score.start(i) + beat.duration * .58 }
            for (time in listOf(score.duration) + times.asReversed() + 0.0) {
                bitmap.asAndroidBitmap().eraseColor(android.graphics.Color.TRANSPARENT)
                draw.draw(Density(1f), LayoutDirection.Ltr, canvas, Size(426f, 420f)) {
                    translate(45f, 90f) { scale(.69f, pivot = androidx.compose.ui.geometry.Offset.Zero) { film.draw(this, time) } }
                }
                assertTrue("${recipe.id} ${score.frame(time).beat}", (0..410 step 13).any { y ->
                    (6..420 step 13).any { x -> bitmap.asAndroidBitmap().getPixel(x, y) ushr 24 > 0 }
                })
            }
        }
        android.util.Log.i("CoastFilm", "Projection count: $coverage. Curated: ${rendered.size}")
        assertEquals(hero, rendered)
        assertTrue(coverage > 120)
    }
}
