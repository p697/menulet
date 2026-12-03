package com.ziweiliu.xiaojiudan.ui.art

import android.animation.ValueAnimator
import android.content.Context
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.MenuletTheme
import com.ziweiliu.xiaojiudan.ui.MixingDemoScreen
import com.ziweiliu.xiaojiudan.ui.StepFilm
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingPlan
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingSoundPlayer
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class MixingDemoPlaybackTest {
    @get:Rule val compose = createComposeRule()
    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val preferences by lazy { context.getSharedPreferences("mixing_playback", 0) }
    private var wasSoundEnabled = true
    private var hadSoundPreference = false
    private val catalog by lazy { Catalog.load(asset("ingredients.json"), asset("products.json"),
        context.assets.list("").orEmpty().filter { it.startsWith("recipes-") && it.endsWith(".json") }.sorted().map(::asset), asset("famous.json")) }
    private val scores by lazy { PreparationProgram.load(asset("mixing-programs.json")) }
    private val words = L10n("zh-Hans")

    @Before fun muteOnlyForTheTest() {
        hadSoundPreference = preferences.contains("sound_enabled"); wasSoundEnabled = preferences.getBoolean("sound_enabled", true)
        preferences.edit().putBoolean("sound_enabled", false).commit()
    }
    @After fun restoreSoundPreference() {
        preferences.edit().apply { if (hadSoundPreference) putBoolean("sound_enabled", wasSoundEnabled) else remove("sound_enabled") }.commit()
    }

    private fun film(recipe: Recipe): StepFilm? = resolveMixingPlan(recipe, catalog, scores)
        ?.let { MixingPlan.make(it, catalog, words) }?.let { plan -> StepFilm(plan) { catalog[it] } }

    @Test fun playPauseChapterAndReplayUseOneFiniteFilm() {
        val recipe = requireNotNull(catalog.recipe("negroni"))
        var followed = false
        compose.mainClock.autoAdvance = false
        compose.setContent { CompositionLocalProvider(LocalWords provides words) { MenuletTheme("light") {
            MixingDemoScreen(film(recipe), recipe, watercolor = false, onBack = {}, onFollow = { followed = true })
        } } }
        compose.mainClock.advanceTimeBy(64); compose.waitForIdle()
        compose.onNodeWithTag("mixing.scene").assertExists()
        compose.onNodeWithTag("mixing.stage.3").performClick()
        compose.mainClock.advanceTimeBy(64); compose.waitForIdle()
        compose.onNodeWithTag("mixing.stage.3").assertIsSelected()
        if (ValueAnimator.areAnimatorsEnabled()) {
            compose.onNodeWithTag("mixing.stage.0").performClick()
            compose.mainClock.advanceTimeBy(64); compose.waitForIdle()
            assertTrue(timeText().startsWith("0 /"))
        }
        compose.onNodeWithTag("mixing.follow").performClick()
        assertTrue(followed)
    }

    @Test fun staleRecipeShowsAnHonestFallbackWithoutPlaybackControls() {
        val recipe = requireNotNull(catalog.recipe("negroni")).let { it.copy(steps = it.steps + "Changed instruction") }
        assertNull(film(recipe))
        compose.setContent { CompositionLocalProvider(LocalWords provides words) { MenuletTheme("light") {
            MixingDemoScreen(null, recipe, watercolor = false, onBack = {})
        } } }
        compose.onNodeWithText("这份配方暂时没有对应的制作演示。").assertExists()
        compose.onNodeWithTag("mixing.play").assertDoesNotExist()
        compose.onNodeWithTag("mixing.progress").assertDoesNotExist()
    }

    @Test fun bundledFoleyCanPrepareAndReleaseOnAndroidWithoutStartingPlayback() = runBlocking {
        val board = requireNotNull(film(requireNotNull(catalog.recipe("negroni")))).plan.storyboard
        val audio = MixingSoundPlayer.prepare(context, board)
        try { audio.update(1.0, false); audio.stop() } finally { audio.release() }
    }

    private fun timeText(): String = compose.onNodeWithTag("mixing.time").fetchSemanticsNode().config[SemanticsProperties.Text].joinToString { it.text }
    private fun asset(name: String): String = context.assets.open(name).bufferedReader().use { it.readText() }
}
