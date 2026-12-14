package com.ziweiliu.xiaojiudan.ui

import androidx.compose.runtime.*
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.graphics.asAndroidBitmap
import org.junit.Assert.*
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.core.*
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class PreparationNoteTest {
    @get:Rule val compose = createComposeRule()

    @Test fun arabicStepsKeepTwoBeforeTheSlashAtTheRightEdgeOfThePage() {
        val bundle = runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() }
        val arabic = L10n("ar", bundle.translations, ounces = true)
        val recipe = requireNotNull(bundle.catalog.recipe("mizuwari"))
        val plan = FollowPlan(FollowSnapshots.capture(recipe, bundle.catalog), bundle.catalog, words = arabic)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides arabic, LocalLayoutDirection provides LayoutDirection.Rtl) {
                MenuletTheme("light") { FollowStepPage(plan, 1, null, 0L, false, null, true, {}, {}) }
            }
        }
        val current = compose.onNodeWithText("2", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val total = compose.onNodeWithText("/3", useUnmergedTree = true)
        assertTrue(current.left > compose.onRoot().fetchSemanticsNode().boundsInRoot.center.x)
        assertTrue(current.right <= total.fetchSemanticsNode().boundsInRoot.left)
        val lines = mutableListOf<TextLayoutResult>()
        total.performSemanticsAction(SemanticsActions.GetTextLayoutResult) { it(lines) }
        val text = lines.single()
        assertTrue("Slash should precede 3: ${text.getBoundingBox(0)}, ${text.getBoundingBox(1)}",
            text.getBoundingBox(0).left < text.getBoundingBox(1).left)
        lines.clear()
        compose.onNodeWithText("\u20661½ oz\u2069", useUnmergedTree = true)
            .performSemanticsAction(SemanticsActions.GetTextLayoutResult) { it(lines) }
        val ounce = lines.single()
        val positions = listOf(1, 2, 4).map { ounce.getBoundingBox(it).center.x }
        assertTrue("1½ oz should read left to right: $positions", positions.zipWithNext().all { it.first < it.second })
    }

    @Test fun replacedSpiritAppearsOnlyOnItsOwnStepAndWaterFollows() {
        val bundle = runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() }
        val words = L10n("zh-Hans", bundle.translations)
        val source = requireNotNull(bundle.catalog.recipe("mizuwari"))
        val draft = FollowMeasureDraft.from(FollowSnapshots.capture(source, bundle.catalog, 2), words)
        val actual = requireNotNull(draft.replace(draft.lines.first().measure.id, "gin").snapshot(bundle.catalog))
        val plan = FollowPlan(actual, bundle.catalog, Pantry(setOf("gin")), words, bundle.programs[source.id])
        var step by mutableIntStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    FollowStepPage(plan, step, null, 0L, false, null, true, {}, {})
                }
            }
        }
        compose.onNodeWithText("杯子装满冰块。").assertExists()
        compose.onNodeWithText("金酒").assertDoesNotExist()
        compose.onNodeWithText("水").assertDoesNotExist()
        compose.runOnIdle { step = 1 }
        compose.onNodeWithText("倒入金酒，搅拌让酒冷下来。").assertExists()
        compose.onNodeWithText("每杯 45 ml，共 2 杯").assertExists()
        compose.onNodeWithText("威士忌", substring = true).assertDoesNotExist()
        compose.runOnIdle { step = 2 }
        compose.onNodeWithText("每杯 100 ml，共 2 杯").assertExists()
        compose.onNodeWithText("金酒", substring = true).assertDoesNotExist()
    }

    @Test fun aTasteTiltsThePansAndTheExtraMixingTimerIsOptional() {
        val bundle = runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() }
        val words = L10n("zh-Hans", bundle.translations)
        val recipe = requireNotNull(bundle.catalog.recipe("daiquiri"))
        val plan = FollowPlan(FollowSnapshots.capture(recipe, bundle.catalog), bundle.catalog, words = words)
        val taste = requireNotNull(plan.taste)
        var verdict by mutableStateOf<String?>(null)
        var applied by mutableStateOf<TasteFix.Remedy?>(null)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    FollowTastePage(taste, plan, emptyList(), verdict, { verdict = it?.name }, { applied = it }, undo = {},
                        timing = applied is TasteFix.Remedy.MixLonger)
                }
            }
        }
        fun tap(text: String) {
            compose.onNodeWithText(text).performClick()
            compose.mainClock.advanceTimeBy(1_000)
            compose.waitForIdle()
        }
        fun picture() = compose.onNodeWithTag("taste.balance.citrus").assertIsDisplayed().captureToImage().asAndroidBitmap()
        tap("太酸")
        val sour = picture()
        compose.onNodeWithTag("follow.taste.room").assertDoesNotExist()
        tap("太甜")
        assertFalse(sour.sameAs(picture()))
        tap("太冲")
        compose.onNodeWithTag("taste.balance.strength").assertIsDisplayed()
        compose.onNodeWithTag("follow.taste.again").performClick()
        compose.runOnIdle { assertNull(verdict); assertNull(applied) }
        tap("太冲")
        compose.onNodeWithTag("follow.taste.timer").performClick().assertIsNotEnabled()
        compose.runOnIdle { assertEquals(TasteFix.Remedy.MixLonger(5), applied) }
        compose.onNodeWithTag("follow.taste.again").assertIsEnabled()
    }

    @Test fun aConfirmedCorrectionIsExplicitAndCanBeUndoneOneDoseAtATime() {
        val bundle = runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() }
        val words = L10n("zh-Hans", bundle.translations)
        val source = FollowSnapshots.capture(requireNotNull(bundle.catalog.recipe("daiquiri")), bundle.catalog, 2)
        val plan = FollowPlan(source, bundle.catalog, words = words)
        val taste = requireNotNull(plan.taste)
        var verdict by mutableStateOf<String?>(null)
        var additions by mutableStateOf(emptyList<FollowTasteAddition>())
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    FollowTastePage(taste, plan, additions, verdict, { verdict = it?.name }, {
                        additions = taste.confirm(additions, verdict, it as TasteFix.Remedy.Add)
                        verdict = null
                    }, undo = { additions = taste.undo(additions, it) })
                }
            }
        }
        compose.onNodeWithText("撤销").assertDoesNotExist()
        for (choice in listOf("太酸", "太甜", "太酸")) {
            compose.onNodeWithText(choice).performClick()
            compose.onNodeWithText("再尝一口").assertDoesNotExist()
            compose.onNodeWithText("我加好了").performClick()
        }
        val sugar = compose.onNodeWithTag("follow.taste.undo.simple_syrup")
        val citrus = compose.onNodeWithTag("follow.taste.undo.lime_juice")
        compose.onNodeWithText("20 ml", substring = true).assertIsDisplayed()
        sugar.performClick()
        compose.onNodeWithText("20 ml", substring = true).assertDoesNotExist()
        compose.runOnIdle { assertEquals(listOf("simple_syrup", "lime_juice"), additions.map { it.ingredient }) }
        sugar.performClick()
        sugar.assertDoesNotExist()
        citrus.performClick()
        compose.onNodeWithText("撤销").assertDoesNotExist()
        compose.runOnIdle { assertTrue(additions.isEmpty()) }
    }

    @Test fun aShortLandscapeMixingGlassShowsTheBottleAndIceFromTheStart() {
        val bundle = runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() }
        val words = L10n("zh-Hans", bundle.translations)
        val recipe = requireNotNull(bundle.catalog.recipe("manhattan"))
        val plan = FollowPlan(FollowSnapshots.capture(recipe, bundle.catalog), bundle.catalog, words = words)
        val taste = requireNotNull(plan.taste)
        var verdict by mutableStateOf<String?>(null)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words, LocalDensity provides Density(1f, 1.18f)) {
                MenuletTheme("dark") {
                    Box(Modifier.size(663.dp, 245.dp)) {
                        FollowTastePage(taste, plan, List(200) { FollowTasteAddition("simple_syrup", 5.0) },
                            verdict, { verdict = it?.name }, {}, undo = {})
                    }
                }
            }
        }
        compose.onNodeWithTag("taste.balance.strength").assertIsDisplayed()
        compose.onNodeWithText("太冲").performClick()
        compose.onNodeWithTag("follow.taste.timer").performScrollTo().assertIsEnabled()
        compose.onNodeWithTag("taste.balance.strength").assertIsDisplayed()
        compose.onNodeWithTag("follow.taste.room").assertDoesNotExist()
    }

    @Test fun donePageRevealsTheExistingWashOnceAfterThePagerSettles() {
        val bundle = runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() }
        val snapshot = FollowSnapshots.capture(requireNotNull(bundle.catalog.recipe("negroni")), bundle.catalog)
        val words = L10n("zh-Hans", bundle.translations)
        var active by mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    FollowDonePage(snapshot, bundle.catalog, watercolor = false, active = active, additions = emptyList())
                }
            }
        }
        val plate = "follow.done.print"
        compose.waitUntil(timeoutMillis = 5_000) { compose.onAllNodesWithTag(plate).fetchSemanticsNodes().isNotEmpty() }
        fun picture() = compose.onNodeWithTag(plate).captureToImage().asAndroidBitmap()
        val start = picture()
        val title = compose.onNodeWithText("调成").fetchSemanticsNode().boundsInRoot
        compose.mainClock.autoAdvance = false
        try {
            compose.runOnIdle { active = true }
            compose.mainClock.advanceTimeBy(600)
            val spreading = picture()
            compose.mainClock.advanceTimeBy(1_500)
            val done = picture()
            assertEquals(title, compose.onNodeWithText("调成").fetchSemanticsNode().boundsInRoot)
            if (android.animation.ValueAnimator.areAnimatorsEnabled()) {
                assertFalse(start.sameAs(spreading))
                assertFalse(spreading.sameAs(done))
                val centre = done.width / 2
                val y = done.height / 2
                for (x in centre - 10..centre + 10) {
                    val p = start.getPixel(x, y)
                    val q = spreading.getPixel(x, y)
                    assertEquals(p, q)
                }
            } else assertTrue(start.sameAs(done))
            compose.runOnIdle { active = false }
            compose.mainClock.advanceTimeBy(80)
            compose.runOnIdle { active = true }
            compose.mainClock.advanceTimeBy(100)
            assertTrue(done.sameAs(picture()))
        } finally {
            compose.mainClock.autoAdvance = true
        }
    }

    @Test fun multiServingReadinessClarifiesOneDrinkNotesOnlyOnce() {
        val app = ApplicationProvider.getApplicationContext<MenuletApplication>()
        val bundle = runBlocking { app.catalog.await() }
        val catalog = bundle.catalog
        val words = L10n("zh-Hans", bundle.translations)
        val hint = words.tr("表中是总量，备注按一杯计算。")
        fun plan(id: String, count: Int) = FollowPlan(
            FollowSnapshots.capture(checkNotNull(catalog.recipe(id)), catalog, count), catalog, words = words,
        )
        var reading by mutableStateOf(plan("mojito", 2))
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") { FollowReadinessPage(reading, null, false) }
            }
        }
        compose.onAllNodesWithText(hint).assertCountEquals(1)
        compose.onNodeWithText("IBA 原配方为 2 茶匙白砂糖").assertExists()
        compose.runOnIdle { reading = plan("mojito", 1) }
        compose.onNodeWithText(hint).assertDoesNotExist()
        compose.runOnIdle { reading = plan("negroni", 4) }
        compose.onNodeWithText(hint).assertDoesNotExist()
    }
}
