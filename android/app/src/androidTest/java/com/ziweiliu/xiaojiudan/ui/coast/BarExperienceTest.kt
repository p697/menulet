package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.dp
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.billing.*
import com.ziweiliu.xiaojiudan.ui.PlusPaywallSheet
import com.ziweiliu.xiaojiudan.ui.PlusReason
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.MenuletTheme
import kotlinx.coroutines.runBlocking
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith

/** Real catalog, real clock-driven Compose playback. Never touches the user's draft or recipe store. */
@RunWith(AndroidJUnit4::class)
class BarExperienceTest {
    @get:Rule val compose = createComposeRule()
    private val app: MenuletApplication get() = ApplicationProvider.getApplicationContext()
    private val prefs by lazy { app.getSharedPreferences("test_coast_draft", Context.MODE_PRIVATE) }
    private val bundle by lazy { runBlocking { app.catalog.await() } }
    private val words by lazy { L10n("zh-Hans", bundle.translations) }
    private lateinit var session: BarSession
    private var shared: RecipeSnapshot? = null

    private fun restore() = BarLog.load(prefs, bundle.catalog, bundle.orders, bundle.letters)
    @Before fun open() {
        prefs.edit().clear().commit()
        session = BarSession(bundle.catalog, bundle.orders, bundle.letters, prefs, restore(), bundle.barCollection)
        // Tavern tests start with the florist. The app itself now starts with the empty work glass.
        session.receive(bundle.orders.first { it.id == "violet" }, blind = false)
    }

    @Test fun aFreshCounterOpensOnTheWatercolourBoxAndReopensTheSameCup() {
        prefs.edit().clear().commit()
        session = BarSession(bundle.catalog, bundle.orders, bundle.letters, prefs, restore(), bundle.barCollection)
        assertTrue(session.free)
        assertEquals(BarGlass.rocks, session.cup.glass)
        assertFalse(session.cup.hasLiquid)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    BarPlayback(session)
                    PaperCounter(session, AppState(), null, {}, {}, {})
                }
            }
        }
        compose.onNodeWithTag("bar.add.gin").performClick()
        compose.mainClock.advanceTimeBy(2100)
        compose.runOnIdle {
            assertTrue(session.cup.amount("gin") > 0)
            assertEquals(session.cup, restore().round.cup)
        }
        compose.onNodeWithTag("bar.undo").performClick()
        compose.runOnIdle { assertFalse(session.cup.hasLiquid) }
    }

    @After fun clear() { prefs.edit().clear().commit() }

    private fun play() {
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    Box(Modifier.fillMaxSize()) {
                        Column(Modifier.fillMaxSize()) {
                            BarPlayback(session)
                            if (!session.log.served) session.letter?.let { LetterMeter(session, it, small = true) }
                            CupAndTools(session, session.guide?.check(session.cup), true,
                                Modifier.fillMaxWidth().weight(1f))
                            StationFooter(session, AppState(), true, {}, { shared = it },
                                Modifier.fillMaxWidth().height(186.dp))
                        }
                        RimOverlay(session, Modifier.matchParentSize())
                    }
                }
            }
        }
    }

    @Test fun writingUsesItsOwnCupAndLeavesFreeMixingAlone() {
        session.swap()
        session.replace(BarCup(doses = listOf(Dose("gin", 30.0))))
        val saved = restore().round.cup
        var written: BarCup? = null
        val writing = BarSession(bundle.catalog, bundle.orders, bundle.letters, prefs,
            BarLog(BarDraft(BarRound())), bundle.barCollection, record = { written = it })
        assertFalse(writing.cup.hasLiquid)
        val cup = BarCup(doses = listOf(Dose("lemon_juice", 15.0)))
        writing.replace(cup)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") { PaperCounter(writing, AppState(), null, {}, {}, {}) }
            }
        }
        compose.onNodeWithTag("bar.lessons").assertDoesNotExist()
        compose.onNodeWithTag("recipe.record").performClick()
        compose.runOnIdle {
            assertEquals(cup, written)
            assertEquals(saved, restore().round.cup)
        }
    }

    @Test fun aDiscoveryCanBeTastedOpenedUndoneAndRestoredWithoutChangingProgress() {
        session.swap()
        val partial = BarCup(doses = listOf(Dose("campari", 15.0), Dose("gin", 15.0)))
        session.replace(partial)
        val offer = requireNotNull(session.discovery)
        assertEquals("再添一味", offer.label)
        var opened: String? = null
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    BarPlayback(session)
                    GuestLetter(session, null, { opened = it }, small = true, cramped = true)
                }
            }
        }
        val card = compose.onNodeWithTag("bar.discovery")
        card.performClick()
        compose.mainClock.advanceTimeBy(2300)
        compose.runOnIdle {
            session.accept(offer)
            assertNull(session.action)
            assertEquals(partial.pour("sweet_vermouth", 15.0), session.cup)
            assertEquals("同款配比", session.discovery?.label)
            assertTrue(session.tried.isEmpty() && session.log.seals.isEmpty())
        }
        card.performClick()
        compose.runOnIdle {
            assertEquals("negroni", opened)
            assertEquals(session.log, restore())
            session.undo()
            assertEquals(partial, session.cup)
            assertEquals(offer, session.discovery)
            val restored = BarSession(session.catalog, session.orders, session.letters, prefs, restore(), bundle.barCollection)
            assertEquals(offer, restored.discovery)
            restored.swap()
            assertNull(restored.discovery)
            restored.swap()
            assertEquals(offer, restored.discovery)
            assertEquals(partial, restored.cup)
        }
        // The state is reversible only if the real missing-ingredient card is back and actionable.
        card.assertIsDisplayed().assertIsEnabled().assertHasClickAction()
        compose.onNodeWithText("再添一味").assertIsDisplayed()
        compose.onNodeWithTag("bar.finish").assertDoesNotExist()
        compose.waitForIdle()
    }

    @Test fun finishAMatchWithoutChangingTheDosesOrEarningATrialStamp() {
        session.swap()
        val own = BarCup(doses = listOf(Dose("campari", 30.0), Dose("gin", 30.0), Dose("sweet_vermouth", 30.0)))
        session.replace(own)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    BarPlayback(session)
                    GuestLetter(session, null, { fail("Action should not open the recipe") }, small = true, cramped = true)
                }
            }
        }
        for (key in listOf("glass", "ice", "stir", "orangeSlice")) {
            compose.runOnIdle { assertEquals(key, session.discovery?.finish?.key) }
            compose.onNodeWithTag("bar.finish").performClick()
            compose.mainClock.advanceTimeBy(1900)
            compose.runOnIdle { assertEquals(own.doses, session.cup.doses) }
        }
        compose.onNodeWithTag("bar.finish").assertDoesNotExist()
        compose.runOnIdle {
            assertEquals(listOf(Garnish.orangeSlice), session.cup.garnish)
            assertEquals(BarGlass.rocks, session.cup.glass)
            assertTrue(session.tried.isEmpty() && session.log.seals.isEmpty())
            assertEquals(session.log, restore())
            repeat(4) { session.undo() }
            assertEquals(own, session.cup)
        }
    }

    @Test fun aSignedFilmDecorationIsRequiredByTheTrialAndSurvivesRestoringTheTable() {
        val recipe = requireNotNull(session.catalog.recipe("black_manhattan"))
        assertTrue(recipe.garnish.isEmpty())
        session.tryRecipe(recipe)
        val guide = requireNotNull(session.guide)
        assertEquals("cherry", guide.steps.last().key)
        for (step in guide.steps.dropLast(1)) {
            session.tap(step.key)
            session.complete(requireNotNull(session.action))
        }
        val restored = BarSession(session.catalog, session.orders, session.letters, prefs, restore(), bundle.barCollection)
        assertEquals("cherry", restored.guide?.check(restored.cup)?.recommended?.key)
        restored.place(Garnish.cherry, -1)
        restored.complete(requireNotNull(restored.action))
        assertTrue(requireNotNull(restored.trial).earned(restored.log.round))
        assertEquals(mapOf("cherry" to -1), restored.cup.garnishSides)
    }

    @Test fun aFirstPourIsOneTapAndIcedSugarNoLongerAsksForPressing() {
        val opening = session.orders.first { it.start?.key == "pea_tea" && it.steps.first().key == "lemon_juice" }
        session.receive(opening, blind = false)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") { Measure(session, session.guide?.check(session.cup), true) }
            }
        }
        compose.onNodeWithText("轻点倒一份，按住慢慢变紫").assertIsDisplayed()
        val wet = BarCup(BarGlass.rocks, doses = listOf(Dose("water", 12.0)), sugar = BarSugar.Cube)
        compose.runOnIdle {
            session.swap()
            session.replace(wet)
        }
        val press = compose.onNodeWithText("沿杯身下滑，轻压杯底")
        press.assertIsDisplayed()
        compose.runOnIdle { session.replace(requireNotNull(wet.ice(Ice.bigCube))) }
        press.assertDoesNotExist()
        compose.runOnIdle { session.undo() }
        press.assertIsDisplayed()
    }

    @Test fun finalShelfReusesNearbyBottlesRatherThanStretchingOneAcrossTheScreen() {
        session.swap()
        session.select(3)
        session.shelfPage = 2
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words, androidx.compose.ui.platform.LocalDensity provides
                androidx.compose.ui.unit.Density(1f, 1f)) {
                MenuletTheme("light") {
                    StationFooter(session, AppState(), true, {}, {}, Modifier.size(400.dp, 175.dp))
                }
            }
        }
        fun bottle(id: String) = compose.onNodeWithText(words.barName(id, session.catalog), useUnmergedTree = true)
        for (id in listOf("triple_sec", "orange_bitters", "blue_curacao", "cream", "milk")) {
            bottle(id).assertIsDisplayed()
        }
        compose.onNodeWithContentDescription("上一页").performClick()
        bottle("milk").assertDoesNotExist()
        bottle("cream").assertIsDisplayed()
        bottle("honey_syrup").assertIsDisplayed()
        compose.onNodeWithContentDescription("下一页").performClick()
        bottle("milk").assertIsDisplayed()
    }

    @Test fun aFullGlassNeverInvitesAnotherPourOrRemovingIceThatIsNotThere() {
        session.swap()
        val tall = BarCup(BarGlass.highball, doses = listOf(Dose("soda_water", 360.0)))
        session.replace(tall)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") { Measure(session, null, true) }
            }
        }
        val message = compose.onNodeWithTag("bar.full")
        message.assertTextContains("换杯", substring = true)
        compose.onNodeWithText("去冰", substring = true).assertDoesNotExist()
        compose.onNodeWithText("轻点倒一份，按住慢慢倒", substring = true).assertDoesNotExist()
        compose.runOnIdle {
            session.tap("soda_water", BarTouch())
            assertEquals("这只杯子装不下了", session.note)
            assertEquals(tall, session.cup)
            assertNull(session.action)
        }
        message.performClick()
        compose.runOnIdle {
            assertEquals(BarSheet.Glass, session.sheet)
            session.close()
            session.replace(BarCup(BarGlass.highball, Ice.cubes, listOf(Dose("soda_water", 245.0))))
        }
        message.assertTextContains("去冰", substring = true).performClick()
        compose.runOnIdle {
            assertFalse(session.cup.iced)
            assertEquals(245.0, session.cup.ml, .001)
            session.replace(BarCup(BarGlass.collins, doses = listOf(Dose("soda_water", 430.0))))
        }
        message.assertTextContains("修改配方", substring = true).performClick()
        compose.runOnIdle { assertEquals(BarSheet.Recipe, session.sheet) }
    }

    @Test fun earlyGrenadineHasAnUndoableCorrectionInsteadOfAnInvitationToStir() {
        session.tryRecipe(requireNotNull(session.catalog.recipe("tequila_sunrise")))
        val guide = requireNotNull(session.guide)
        fun add(key: String) {
            session.tap(key)
            session.complete(requireNotNull(session.action))
        }
        listOf("ice", "tequila", "orange_juice", "grenadine").forEach(::add)
        val early = session.cup
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") { Measure(session, guide.check(session.cup), small = false) }
            }
        }
        val takeOut = compose.onNodeWithTag("bar.setAside")
        takeOut.assertIsDisplayed().performClick()
        compose.runOnIdle {
            assertEquals(early.doses.dropLast(1), session.cup.doses)
            assertEquals("stir", guide.check(session.cup).recommended?.key)
            session.undo()
            assertEquals(early, session.cup)
            add("stir")
            add("orangeSlice")
            assertTrue(guide.check(session.cup).completed < guide.steps.size)
        }
        takeOut.performClick()
        compose.runOnIdle {
            assertEquals("grenadine", guide.check(session.cup).recommended?.key)
            add("grenadine")
            assertTrue(guide.check(session.cup).ready)
            assertEquals(session.log, restore())
        }
    }

    @Test fun oldFashionedSugarAndBittersHaveDiscreteVolumesAndUndoSeparately() {
        session.tryRecipe(requireNotNull(session.catalog.recipe("old_fashioned")))
        play()
        compose.onNodeWithTag("bar.add.sugarCube").performClick()
        compose.mainClock.advanceTimeBy(950)
        compose.runOnIdle {
            assertEquals(BarSugar.Cube, session.cup.sugar)
            assertFalse(session.cup.hasLiquid)
            assertEquals("angostura_bitters", session.guide?.check(session.cup)?.next?.key)
        }
        compose.onNodeWithTag("bar.add.angostura_bitters").performTouchInput {
            down(center)
            advanceEventTime(1_200)
            up()
        }
        compose.mainClock.advanceTimeBy(2300)
        compose.runOnIdle {
            assertEquals(1.6, session.cup.ml, .001)
            assertEquals("muddle", session.guide?.check(session.cup)?.next?.key)
            session.tap("muddle")
        }
        compose.mainClock.advanceTimeBy(1950)
        compose.runOnIdle {
            assertTrue(session.cup.pressed)
            assertEquals(session.log, restore())
            session.undo()
            assertFalse(session.cup.pressed)
            assertEquals(1.6, session.cup.ml, .001)
            session.undo()
            assertEquals(0.0, session.cup.ml, .001)
            session.undo()
            assertNull(session.cup.sugar)
            session.swap()
            session.tap("sugarSpoon")
            session.tap("angostura_bitters")
        }
        compose.mainClock.advanceTimeBy(3300)
        compose.runOnIdle {
            assertEquals(BarSugar.Spoon, session.cup.sugar)
            assertEquals(.8, session.cup.ml, .001)
            session.undo()
            val press = BarTouch(0L).apply { finish(5500L) }
            session.tap("angostura_bitters", press)
        }
        compose.mainClock.advanceTimeBy(4100)
        compose.runOnIdle { assertEquals(4.8, session.cup.ml, .001) }
    }

    @Test fun manualShakingTracksDirectionAndItsContentsSettleAtRest() {
        val motion = TinMotion()
        val right = motion.sample(Offset(1f, -.5f), .084f)
        assertTrue(right.position.x > .6f && right.position.y < 0f)
        assertTrue(right.inertia.x < 0f)
        val left = motion.sample(Offset(-1f, .75f), .13f)
        assertTrue(left.position.x < -.6f && left.position.y > 0f)
        assertTrue(left.inertia.x > 0f)
        repeat(45) { motion.sample(Offset(-1f, .75f), .02f) }
        val rest = motion.sample(Offset(-1f, .75f), .02f)
        assertTrue(rest.inertia.getDistance() < .005f)
    }

    @Test fun rimHitTestingSharesTheGlassProjectionForEveryShape() {
        for (glass in BarGlass.entries) {
            val p = GlassProfile(glass)
            val zoom = p.zoom(androidx.compose.ui.geometry.Size(730f, 1100f))
            val target = RimTarget(Offset(365f, 1100f + (p.rim - 481) * zoom), p.radius * zoom, p.depth * zoom)
            assertEquals(-1, target.pick(target.center - Offset(target.radius, 0f), 2f, null))
            assertEquals(1, target.pick(target.center + Offset(target.radius, 0f), 2f, null))
            assertNull(target.pick(target.center + Offset(0f, 340f), 2f, null))
            assertTrue(p.impactX(p.floor, BarFrame(aim = 1f)) <= 240f + p.width(p.floor))
            assertTrue(p.impactX(p.floor, BarFrame(aim = -1f)) >= 240f - p.width(p.floor))
        }
    }

    @Test fun dragDropCancelAccessibilityAndShareRetainTheChosenSide() {
        play()
        val mint = compose.onNodeWithTag("bar.add.mint")
        fun dragTo(point: Offset) {
            val origin = mint.fetchSemanticsNode().boundsInRoot.topLeft
            mint.performTouchInput { swipe(center, point - origin, durationMillis = 410) }
            compose.mainClock.advanceTimeBy(720)
        }
        val rim = compose.runOnIdle { requireNotNull(session.rim.target) }
        dragTo(rim.center + Offset(0f, 460f))
        compose.runOnIdle {
            assertNull(session.rim.item)
            assertTrue(session.cup.garnish.isEmpty())
            assertTrue(session.log.undo.isEmpty())
        }
        val origin = mint.fetchSemanticsNode().boundsInRoot.topLeft
        mint.performTouchInput {
            down(center)
            moveTo(rim.center + Offset(rim.radius * .7f, 0f) - origin, delayMillis = 410)
        }
        compose.runOnIdle {
            assertEquals(mapOf("mint" to 1), session.rim.preview(session.cup)?.garnishSides)
            assertTrue(session.cup.garnish.isEmpty())
        }
        mint.performTouchInput { up() }
        compose.mainClock.advanceTimeBy(720)
        compose.runOnIdle {
            assertEquals(mapOf("mint" to 1), session.cup.garnishSides)
            assertEquals(session.log, restore())
        }
        mint.performTouchInput {
            down(center)
            moveTo(rim.center + Offset(0f, 460f) - origin, delayMillis = 180)
        }
        compose.runOnIdle {
            // Lifting an existing piece shouldn't draw a second one on the glass.
            assertTrue(requireNotNull(session.rim.preview(session.cup)).garnish.isEmpty())
            assertEquals(mapOf("mint" to 1), session.cup.garnishSides)
        }
        mint.performTouchInput { cancel() }
        compose.runOnIdle {
            assertNull(session.rim.item)
            assertEquals(mapOf("mint" to 1), session.cup.garnishSides)
        }
        val actions = mint.fetchSemanticsNode().config[SemanticsActions.CustomActions]
        compose.runOnIdle { actions.first { it.label == words.tr("放在杯口左侧") }.action() }
        compose.mainClock.advanceTimeBy(720)
        compose.runOnIdle {
            assertEquals(mapOf("mint" to -1), session.cup.garnishSides)
            assertEquals(listOf(Garnish.mint), session.cup.garnish)
            session.undo()
            assertEquals(mapOf("mint" to 1), session.cup.garnishSides)
            assertEquals(session.log, restore())
        }
        compose.onNodeWithTag("bar.serve").performClick()
        compose.mainClock.advanceTimeBy(2_200)
        compose.onNodeWithTag("bar.share").performScrollTo().performClick()
        val recipe = compose.runOnIdle { requireNotNull(shared).recipe }
        assertEquals(mapOf("mint" to 1), recipe.look.garnishSides)
        val opposite = recipe.copy(look = recipe.look.copy(garnishSides = mapOf("mint" to -1)))
        val right = requireNotNull(CoastPrint.load(app, recipe)).asAndroidBitmap()
        val left = requireNotNull(CoastPrint.load(app, opposite)).asAndroidBitmap()
        assertFalse(right.sameAs(left))
        for (x in 0 until right.width) assertEquals("no clipped halo at $x", 0, right.getPixel(x, 0) ushr 24)
    }

    @Test fun makeVioletUsingTouchAndAccessibilityThenShareAndUndo() {
        play()
        val lemon = compose.onNodeWithTag("bar.add.lemon_juice")
        lemon.performTouchInput {
            down(center)
            moveTo(center + Offset(104f, 5f), delayMillis = 420)
            cancel()
        }
        compose.runOnIdle {
            assertEquals(0.0, session.cup.amount("lemon_juice"), .001)
            assertTrue(session.log.undo.isEmpty())
        }
        lemon.performTouchInput {
            down(center)
            moveTo(center + Offset(134f, 8f), delayMillis = 560)
            moveTo(center - Offset(64f, 2f), delayMillis = 750)
            up()
        }
        compose.mainClock.advanceTimeBy(2_000)
        compose.runOnIdle {
            assertTrue(session.cup.purple)
            assertTrue(session.log.round.byHand)
            assertEquals(15.0, session.cup.amount("lemon_juice"), .01)
        }
        compose.onNodeWithTag("bar.add.soda_water").performClick()
        compose.onNodeWithTag("bar.add.mint").performClick()
        compose.onNodeWithTag("bar.serve").performClick()
        compose.mainClock.advanceTimeBy(5_000)
        compose.onNodeWithTag("bar.share").performScrollTo().performClick()
        compose.runOnIdle {
            assertTrue(session.log.served)
            assertEquals(3, session.log.seals["violet"])
            assertEquals(session.log, restore())
            assertEquals(listOf(Garnish.mint), shared?.recipe?.garnish)
            assertEquals(3, shared?.recipe?.items?.size)
            session.swap()
            assertFalse(session.cup.hasLiquid)
            session.swap()
            assertTrue(session.log.served)
        }
        compose.onNodeWithTag("bar.resume").performScrollTo().performClick()
        compose.runOnIdle {
            session.undo()
            assertTrue(session.cup.garnish.isEmpty())
            assertEquals(3, session.log.seals["violet"])
            assertEquals(session.log, restore())
        }
    }

    @Test fun tappingTheSavedMintDefaultsToItsOriginalEdgeButExplicitPlacementStillWins() {
        val leaf = requireNotNull(BarCup().pour("soda_water", 85.0)?.decorate(Garnish.mint, -1))
        val recipe = requireNotNull(leaf.recipe("personal_mint", "Mint", session.catalog, words))
        val expanded = session.catalog.withUserContent(emptyList(), listOf(recipe))
        session = BarSession(expanded, session.orders, session.letters, prefs, restore(), bundle.barCollection)
        session.tryRecipe(recipe)
        play()
        compose.onNodeWithTag("bar.add.soda_water").performClick()
        compose.mainClock.advanceTimeBy(1700)
        compose.onNodeWithTag("bar.add.mint").performTouchInput { click(center) }
        compose.mainClock.advanceTimeBy(1600)
        compose.runOnIdle {
            assertEquals(leaf.garnishSides, session.cup.garnishSides)
            assertTrue(session.trial!!.unchanged(session.cup))
            session.place(Garnish.mint, 1)
        }
        compose.mainClock.advanceTimeBy(1300)
        compose.runOnIdle {
            assertEquals(mapOf("mint" to 1), session.cup.garnishSides)
            assertFalse(session.trial!!.unchanged(session.cup))
            session.undo()
            assertEquals(leaf.garnishSides, session.cup.garnishSides)
        }
    }

    @Test fun aGuestSuggestsATitleOnlyAfterAcceptanceAndTypingReplacesTheWholeSuggestion() {
        session.swap()
        val tea = BarCup(doses = listOf(Dose("jasmine_tea", 60.0), Dose("soda_water", 55.0)))
        session.replace(tea)
        session.serve()
        session.complete(requireNotNull(session.action))
        val guest = requireNotNull(session.invitation)
        assertEquals("petals", guest.id)
        assertEquals("我的特调", words.title(session))
        session.treat(guest)
        session.close()
        assertEquals("花市微雨", words.title(session))
        session = BarSession(session.catalog, session.orders, session.letters, prefs, restore(), bundle.barCollection)
        assertEquals("花市微雨", words.title(session))
        var accepted = ""
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") { NameCup(session, false) { accepted = it } }
            }
        }
        val save = compose.onNodeWithTag("bar.save.confirm")
        val field = compose.onNodeWithTag("bar.name")
        save.performClick()
        compose.runOnIdle { assertEquals("花市微雨", accepted) }
        field.performTextInput("Violet Tide")
        save.performScrollTo().performClick()
        compose.runOnIdle {
            assertEquals("Violet Tide", accepted)
            session.rename(accepted)
            assertEquals(accepted, words.title(session))
        }
        field.performTextClearance()
        save.performClick()
        compose.runOnIdle { assertEquals("Violet Tide", accepted) }
    }

    @Test fun classicRatioAndExplicitNamesPrecedeGuestsAndStaleRepliesCannotRenameACup() {
        session.swap()
        val own = BarCup(ice = Ice.cubes, doses = listOf(Dose("gin", 45.0), Dose("tonic_water", 120.0)),
            garnish = listOf(Garnish.limeWheel))
        session.replace(own)
        session.serve()
        session.complete(requireNotNull(session.action))
        session.treat(requireNotNull(session.invitation))
        session.close()
        assertTrue(requireNotNull(session.discovery).exact)
        assertEquals("金汤力", words.title(session))
        session.resume()
        session.replace(requireNotNull(own.pour("gin", 17.0)))
        session.serve()
        session.complete(requireNotNull(session.action))
        assertNull(session.namedBy)
        assertEquals("我的特调", words.title(session))
    }

    @Test fun offlineLimitShowsTheWholeHandwrittenNameAndDismissesBackToTheUnchangedDraft() {
        session.swap()
        val cup = BarCup(doses = listOf(Dose("pea_tea", 60.0), Dose("lemon_juice", 15.0)), garnish = listOf(Garnish.mint))
        session.replace(cup)
        session.serve()
        session.complete(requireNotNull(session.action))
        val title = "紫藤来信与海风的记忆".repeat(6)
        assertEquals(60, title.length)
        session.rename(title)
        val initial = session.log
        val present = mutableStateOf(true)
        val billing = object : PlayBilling {
            override val updates = kotlinx.coroutines.flow.emptyFlow<PurchaseUpdate>()
            override suspend fun product() = BillingCode.NETWORK to null
            override suspend fun purchases(): Pair<BillingCode, List<PlayPurchase>> = error("No restoration")
            override suspend fun acknowledge(token: String): BillingCode = error("No acknowledgement")
            override suspend fun launchPurchase(): BillingCode = error("No purchase")
        }
        compose.setContent {
            val scope = rememberCoroutineScope()
            val store = remember { PlusStore(billing, scope) }
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    if (present.value) PlusPaywallSheet(PlusReason.Recipes, store, session.catalog,
                        creation = { CupBookplate(session.cup, session.catalog, words.title(session)) }) {
                        present.value = false
                    } else NameCup(session, false) {}
                }
            }
        }
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("plus.cup").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("plus.cup.title").assertTextEquals(title).assertIsDisplayed()
        compose.onNodeWithText("前两款个人配方免费，买断后继续收藏自己的创作。").assertExists()
        compose.onNodeWithTag("plus.retry").assertIsDisplayed()
        compose.onNodeWithTag("plus.purchase").assertDoesNotExist()
        compose.onNodeWithTag("plus.return").performClick()
        compose.onNodeWithTag("bar.name").assertExists()
        compose.runOnIdle {
            assertEquals(initial, restore())
            assertNull(session.catalog.recipe(initial.saveID))
            session.resume()
            session.replace(requireNotNull(cup.pour("soda_water", 45.0)))
            assertEquals(title, restore().name)
            session.undo()
            assertEquals(cup, session.cup)
            assertEquals(title, restore().name)
            session.changeOrder(BarRound())
            assertEquals("", session.log.name)
        }
    }

    @Test fun savePreviewUsesTheCurrentCupAndMenuOpensCreationsWithoutAddingAnything() {
        session.swap()
        val cup = BarCup(ice = Ice.cubes, doses = listOf(Dose("orange_juice", 120.0), Dose("grenadine", 15.0)))
        session.replace(cup)
        val before = session.log
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    Column(Modifier.fillMaxSize()) {
                        CupPreview(session.cup, session.catalog)
                        GuestBook(session, showCreations = true)
                    }
                }
            }
        }
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("bar.save.preview").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("135 ml", substring = true).assertExists()
        compose.onNodeWithText("橙汁、红石榴糖浆").assertExists()
        compose.onNodeWithTag("bar.creations").performScrollTo().performClick()
        compose.runOnIdle {
            assertEquals(BarSheet.Creations, session.sheet)
            assertEquals(before, session.log)
        }
    }

    @Test fun threeTapGarnishesStayOnTheRimAndReplayInOrderWithoutAnOfficialStamp() {
        val fruit = listOf(Garnish.limeWheel, Garnish.mint, Garnish.orangeSlice)
        val cup = BarCup(doses = listOf(Dose("soda_water", 55.0)), garnish = fruit)
        for (glass in BarGlass.entries) {
            val p = GlassProfile(glass)
            for (mask in -1..7) {
                val sides = if (mask < 0) null else fruit.mapIndexed { i, item ->
                    item.name to if (mask and (1 shl i) == 0) -1 else 1
                }.toMap()
                val seats = RimPlan(p, fruit, sides).seats
                assertEquals(3, seats.map { it.contact }.distinct().size)
                assertEquals(seats, seats.sortedBy { it.contact.y })
                for (seat in seats) {
                    val x = (seat.contact.x - 240f) / p.radius
                    val y = (seat.contact.y - p.rim) / p.depth
                    assertEquals(1f, x * x + y * y, .001f)
                    assertTrue(x * seat.side > .5f)
                    if (sides != null) assertEquals(sides[seat.item.name], seat.side)
                }
            }
            val sample = requireNotNull(cup.copy(glass = glass).recipe("personal_rim", "Citrus", session.catalog, words))
            val print = requireNotNull(CoastPrint.load(app, sample)).asAndroidBitmap()
            for (x in 0 until print.width) assertEquals("clipped on $glass", 0, print.getPixel(x, 0) ushr 24)
        }
        val recipe = requireNotNull(cup.recipe("personal_rim", "Citrus", session.catalog, words))
        val expanded = session.catalog.withUserContent(emptyList(), listOf(recipe))
        session = BarSession(expanded, session.orders, session.letters, prefs, restore(), bundle.barCollection)
        session.tryRecipe(recipe)
        val guide = requireNotNull(session.guide)
        play()
        compose.runOnIdle {
            guide.steps.forEach { session.tap(it.key) }
            session.serve()
        }
        compose.mainClock.advanceTimeBy(8_000)
        compose.runOnIdle {
            assertTrue(session.log.served)
            assertEquals(fruit, session.cup.garnish)
            assertTrue(requireNotNull(session.trial).unchanged(session.cup))
            assertTrue(session.tried.isEmpty())
        }
        compose.onNodeWithTag("bar.trials").assertDoesNotExist()
        compose.onNodeWithTag("bar.creations").performScrollTo().performClick()
        compose.runOnIdle { assertEquals(BarSheet.Creations, session.sheet) }
    }

    @Test fun flatMilkReplaysFlatAndAQueuedServeCannotAccidentallyCollectAnotherDose() {
        val cup = requireNotNull(BarCup().pour("coffee", 60.0)?.pour("milk", 30.0)?.pour("coffee", 60.0))
        val recipe = requireNotNull(cup.recipe("personal_flat", "Coffee", session.catalog, words))
        assertFalse(recipe.look.layered)
        val expanded = session.catalog.withUserContent(emptyList(), listOf(recipe))
        session = BarSession(expanded, session.orders, session.letters, prefs, restore(), bundle.barCollection)
        session.tryRecipe(recipe)
        val taps = session.guide!!.steps
        taps.forEach { session.tap(it.key) }
        session.serve()
        session.tap("gin")
        session.open(BarSheet.Recipe)
        repeat(taps.size + 1) { session.complete(requireNotNull(session.action)) }
        assertTrue(session.log.served)
        assertNull(session.sheet)
        assertEquals(cup.doses, session.cup.doses)
        assertFalse(session.cup.layered)
        assertTrue(session.trial!!.unchanged(session.cup))
        session.swap()
        repeat(9) { session.tap("angostura_bitters") }
        session.serve()
        session.tap("gin")
        repeat(10) { session.complete(requireNotNull(session.action)) }
        assertTrue(session.log.served)
        assertEquals(7.2, session.cup.ml, .001)
        assertFalse(session.cup.has("gin"))
    }

    @Test fun quickTapsAndRepeatedIdenticalStrokesDoNotStrandTheQueue() {
        play()
        compose.runOnIdle {
            val cancelled = BarTouch()
            session.tap("gin", cancelled)
            session.cancel(cancelled)
            session.tap("lemon_juice")
            repeat(3) { session.tap("stir") }
            session.tap("soda_water")
            session.tap("mint")
            session.serve()
        }
        compose.mainClock.advanceTimeBy(9_500)
        compose.runOnIdle {
            assertTrue(session.log.served)
            assertEquals(0, session.nextCount)
            assertNull(session.action)
            assertFalse(session.cup.has("gin"))
            assertTrue(session.order!!.check(session.cup).ready)
        }
    }

    @Test fun guestsLettersAndFreeMixingKeepThreeIndependentGlasses() {
        val guest = session.orders.first()
        val letter = session.letters.first { it.id == "petals" }
        session.swap()
        session.replace(requireNotNull(session.cup.pour("gin", 27.0)))
        session.read(letter)
        play()
        compose.onNodeWithTag("bar.need.tea").performClick()
        compose.runOnIdle { assertNotNull(session.note) }
        compose.onNodeWithTag("bar.add.jasmine_tea").performClick()
        compose.mainClock.advanceTimeBy(1_800)
        compose.onNodeWithTag("bar.need.tea").assertIsSelected()
        compose.onNodeWithTag("bar.need.zero").assertIsSelected()
        compose.onNodeWithTag("bar.need.bubbles").assertIsNotSelected()
        compose.runOnIdle {
            session.swap()
            assertEquals(27.0, session.cup.amount("gin"), .01)
            session.receive(guest, blind = false)
            assertEquals(guest.opening(), session.cup)
            session.read(letter)
            assertTrue(session.cup.has("jasmine_tea"))
            assertEquals(session.log, restore())
        }
        compose.onNodeWithTag("bar.add.soda_water").performClick()
        compose.onNodeWithTag("bar.serve").performClick()
        compose.mainClock.advanceTimeBy(4_000)
        compose.runOnIdle {
            assertEquals(setOf("petals"), session.log.answered)
            assertTrue(session.log.seals.isEmpty())
            assertEquals(session.log, restore())
        }
    }

    @Test fun unfinishedOrdersAndLettersSurviveReopeningWithoutBorrowingUndoHistory() {
        val orders = session.orders
        val letters = session.letters
        orders.forEachIndexed { i, guest ->
            session.receive(guest, blind = i % 2 == 0)
            session.replace(requireNotNull(session.cup.pour("pea_tea", i + 1.0)))
        }
        letters.forEachIndexed { i, letter ->
            session.read(letter)
            session.replace(requireNotNull(session.cup.pour("coffee", 42.0 + i)))
        }
        session.swap()
        session = BarSession(session.catalog, orders, letters, prefs, restore(), bundle.barCollection)
        assertEquals(orders.size + letters.size - 2, session.log.unfinished.size)
        for ((i, guest) in orders.withIndex()) {
            session.receive(guest, blind = false)
            assertEquals((guest.start?.takeIf { it.key == "pea_tea" }?.ml ?: 0.0) + i + 1, session.cup.amount("pea_tea"), .001)
            assertEquals(i % 2 == 0, session.blind)
            if (session.blind) assertNull(session.hints)
            assertFalse(session.canUndo)
        }
        for ((i, letter) in letters.withIndex()) {
            session.read(letter)
            assertEquals(42.0 + i, session.cup.amount("coffee"), .001)
            assertFalse(session.canUndo)
        }
        assertEquals(session.log, restore())
    }

    @Test fun returningToTheCounterKeepsResultsButRerequestingAnOrderStartsFresh() {
        val guest = session.orders.first { it.id == "violet" }
        val made = requireNotNull(guest.opening().pour("lemon_juice", 15.0)?.pour("soda_water", 60.0)?.decorate(Garnish.mint))
        session.replace(made)
        session.serve()
        session.swap()
        session.swap()
        assertTrue(session.log.served)
        assertEquals(made, session.cup)
        session.receive(guest, blind = false)
        assertEquals(guest.opening(), session.cup)
        assertFalse(session.log.served)
        assertFalse(session.canUndo)
        assertEquals(1, session.log.seals["violet"])
    }

    @Test fun servedLettersLeaveNoGhostDraftAndExplicitReplayReplacesOnlyOneTable() {
        val petals = session.letters.first { it.id == "petals" }
        val second = session.letters.first { it != petals }
        session.read(petals)
        var mix = requireNotNull(session.cup.pour("jasmine_tea", 65.0))
        mix = requireNotNull(mix.pour("soda_water", 60.0))
        session.replace(mix)
        session.serve()
        assertTrue(petals.id in session.log.answered)
        session.read(second)
        session.replace(requireNotNull(session.cup.pour("orange_juice", 50.0)))
        session.read(petals)
        assertEquals(0.0, session.cup.ml, 0.0)
        session.changeOrder(petals.start())
        session.read(second)
        assertEquals(50.0, session.cup.ml, .001)
    }

    @Test fun restoringPresetIceAndClearingAfterRelaunchAreIndividuallyUndoable() {
        val guest = session.orders.first { it.id == "violet" }
        session.receive(guest, blind = false)
        val wrong = requireNotNull(session.cup.changeGlass(BarGlass.martini, session.hints))
        session.replace(wrong)
        session.replace(requireNotNull(wrong.changeGlass(guest.glass, session.hints)))
        assertEquals(guest.opening(), session.cup)
        session.undo()
        assertEquals(wrong, session.cup)
        session = BarSession(session.catalog, session.orders, session.letters, prefs, restore(), bundle.barCollection)
        session.replace(BarCup(wrong.glass))
        session.undo()
        assertEquals(wrong, session.cup)
    }

    @Test fun arabicReadingsKeepPlusAndCurrentAmountBeforeTargetWithoutReversingTheName() {
        val arabic = L10n("ar", bundle.translations)
        val ounces = L10n("ar", bundle.translations, ounces = true)
        session.swap()
        session.replace(requireNotNull(session.cup.pour("gin", 30.0)))
        compose.setContent {
            val guest = session.letter
            CompositionLocalProvider(LocalWords provides (if (guest != null) ounces else arabic),
                LocalLayoutDirection provides LayoutDirection.Rtl) {
                MenuletTheme("light") {
                    if (guest == null) Measure(session, session.guide?.check(session.cup), true)
                    else LetterMeter(session, guest, small = true)
                }
            }
        }
        fun checkReading(expression: String, label: Boolean = true) {
            val lines = mutableListOf<TextLayoutResult>()
            compose.onNodeWithText("\u2066$expression\u2069", substring = true, useUnmergedTree = true)
                .performSemanticsAction(SemanticsActions.GetTextLayoutResult) { it(lines) }
            val layout = lines.single()
            val text = layout.layoutInput.text.text
            val start = text.indexOf(expression)
            val slash = text.indexOf('/', start)
            fun x(i: Int) = layout.getBoundingBox(i).center.x
            val current = if (expression.startsWith('+')) start + 1 else start
            if (current != start) assertTrue(x(start) < x(current))
            assertTrue(x(current) < x(slash) && x(slash) < x(slash + 2))
            if (label) assertTrue(x(0) > x(slash + 2))
        }
        checkReading("30 ml  /  ${session.cup.capacity} ml", label = false)
        compose.runOnIdle {
            session.tap("gin")
            session.animate(BarFrame(Motion.Pour), ml = 12.0)
        }
        checkReading("+12 ml / 30 ml")
        compose.runOnIdle {
            session.receive(session.orders.first { it.id == "violet" }, blind = false)
            session.replace(requireNotNull(session.cup.pour("lemon_juice", 30.0)))
        }
        checkReading("30 ml / 15 ml")
        compose.runOnIdle {
            session.read(session.letters.first { it.id == "petals" })
            session.tap("soda_water")
            session.animate(BarFrame(Motion.Pour), ml = 15.0)
        }
        checkReading("+½ oz / 2 oz")
        assertEquals("+12 ml / 30 ml", words.volumePair(12.0, 30.0, adding = true))
    }

    @Test fun arabicDoseEntryAcceptsLocalDigitsAndDecimalSeparatorInOunces() {
        session.swap()
        session.replace(requireNotNull(session.cup.pour("gin", 30.0)))
        session.adjust("gin")
        val arabic = L10n("ar", bundle.translations, ounces = true)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides arabic, LocalLayoutDirection provides LayoutDirection.Rtl) {
                MenuletTheme("light") { AmountEditor(session) }
            }
        }
        compose.onNodeWithTag("bar.amount").performTextReplacement("٠٫٥")
        compose.onNodeWithTag("bar.amount.confirm").performClick()
        compose.runOnIdle {
            assertEquals(Serving.millilitresPerOunce * .5, session.cup.amount("gin"), .051)
            assertEquals(BarSheet.Recipe, session.sheet)
        }
    }

    @Test fun mojitoStartsWithDryMintAndAcceptsADownwardStroke() {
        session.tryRecipe(requireNotNull(bundle.catalog.recipe("mojito")))
        play()
        compose.onNodeWithTag("bar.add.mintLeaves").performClick()
        compose.waitUntil(6_000) { session.cup.mint }
        compose.onNodeWithContentDescription(words.tr("沿杯身下滑，轻压薄荷")).performTouchInput {
            swipe(center, center.copy(y = height * .86f), durationMillis = 520L)
        }
        compose.waitUntil(6_000) { session.cup.pressed }
        compose.runOnIdle {
            assertEquals(0.0, session.cup.ml, 0.0)
            assertEquals("ice", session.guide?.check(session.cup)?.next?.key)
            assertTrue(session.cup.garnish.isEmpty())
            assertEquals(6, restore().round.cup.mintLeaves)
            session.undo()
            assertFalse(session.cup.pressed)
        }
    }

    @Test fun guidedTrialAddsASinglePersistentStampAndPreFilledTrialAddsNone() {
        val negroni = requireNotNull(bundle.catalog.recipe("negroni"))
        session.tryRecipe(negroni)
        val source = requireNotNull(session.trial)
        session.switchTrial()
        session.serve()
        assertTrue(session.tried.isEmpty())
        session.tryRecipe(negroni)
        play()
        compose.runOnIdle {
            requireNotNull(source.guide).steps.forEach { step -> session.tap(step.key) }
            session.serve()
        }
        compose.mainClock.advanceTimeBy(11_500)
        compose.runOnIdle {
            assertTrue(session.log.served)
            assertNull(session.action)
        }
        compose.onNodeWithTag("bar.trials").assertExists().performClick()
        compose.runOnIdle {
            assertEquals(BarSheet.Trials, session.sheet)
            assertEquals(setOf(negroni.cocktailID), session.tried)
            assertTrue(session.log.seals.isEmpty())
            assertTrue(session.log.answered.isEmpty())
            val restored = BarSession(session.catalog, session.orders, session.letters, prefs, restore(), bundle.barCollection)
            assertEquals(session.tried, restored.tried)
            restored.resume()
            restored.serve()
            assertEquals(session.tried, restored.tried)
            assertEquals(1, restored.tried.size)
        }
    }

    @Test fun freeCupAndTrialHaveIndependentTablesAndCanEachBeReopened() {
        val guest = session.cup
        val letter = session.letters.first()
        session.read(letter)
        val draft = requireNotNull(session.cup.pour("pea_tea", 60.0))
        session.replace(draft)
        session.swap()
        val own = BarCup(doses = listOf(Dose("gin", 30.0), Dose("campari", 30.0)))
        session.replace(own)
        session.rename("海边")
        val original = session.log.current
        session.tryRecipe(requireNotNull(session.catalog.recipe("negroni")))
        session.tap("gin")
        session.complete(requireNotNull(session.action))
        val trial = session.log.current
        session.swap()
        assertTrue(session.free)
        assertEquals(original, session.log.current)
        assertEquals("再添一味", session.discovery?.label)
        session = BarSession(session.catalog, session.orders, session.letters, prefs, restore(), bundle.barCollection)
        assertEquals(original, session.log.current)
        assertEquals(trial, session.pausedTrial)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") { Column(Modifier.fillMaxSize()) { GuestBook(session) } }
            }
        }
        compose.onNodeWithTag("bar.trial.resume").performScrollTo().performClick()
        compose.runOnIdle {
            assertEquals(trial, session.log.current)
            assertNull(session.discovery)
            session.tryRecipe(requireNotNull(session.catalog.recipe("daiquiri")))
        }
        compose.onNodeWithTag("bar.free").performClick()
        compose.runOnIdle {
            assertEquals(original, session.log.current)
            assertEquals("daiquiri", session.pausedTrial?.round?.trialID)
            session.swap()
            assertEquals(guest, session.cup)
            session.read(letter)
            assertEquals(draft, session.cup)
            assertEquals(session.log, restore())
        }
    }

    @Test fun legacyTrialAndFreeUndoAreSeparatedOnceWithoutLosingTheCurrentCup() {
        val own = BarRound(cup = BarCup(doses = listOf(Dose("gin", 30.0))))
        val empty = BarRound(trialID = "mojito", guided = true)
        val partial = empty.copy(cup = BarCup(mintLeaves = 6))
        val older = BarLog(BarDraft(partial, listOf(BarRound(), own, empty), name = "海边"))
        older.persist(prefs)
        val migrated = restore()
        assertEquals(partial, migrated.round)
        assertEquals(listOf(empty), migrated.undo)
        assertEquals(older.name, migrated.name)
        assertEquals(older.saveID, migrated.saveID)
        assertEquals(own, migrated.draft(BarMode.Free)?.round)
        assertEquals(listOf(BarRound()), migrated.draft(BarMode.Free)?.undo)
        assertEquals(migrated, restore())
    }

    @Test fun guidedRemixAndOneTapFullGlassPreserveTheFreeDraft() {
        session.swap()
        session.replace(requireNotNull(session.cup.pour("rum", 22.0)))
        val trial = bundle.catalog.recipes.first { bundle.barCollection.trial(it, session.catalog)?.guide != null }
        session.tryRecipe(trial)
        assertNotNull(session.guide)
        assertFalse(session.cup.hasLiquid)
        session.switchTrial()
        assertNull(session.guide)
        assertTrue(session.cup.hasLiquid)
        assertEquals(session.log, restore())
        session.undo()
        assertNotNull(session.guide)
        session.undo()
        assertEquals(22.0, session.cup.amount("rum"), .01)
        assertNull(session.trial)
    }

    @Test fun aPersonalEditRepaintsTheGlassWithoutBorrowingTheOfficialPlate() {
        val source = requireNotNull(bundle.catalog.recipe("negroni"))
        val draft = RecipeEditorDraft.from(source, bundle.catalog, words)
        val initial = draft.preview(bundle.catalog, words)
        assertTrue(initial.isPersonal)
        assertNull(CoastArt.original(initial))
        assertTrue(CoastPrint.supports(initial))
        fun paint(opacity: Double) = requireNotNull(CoastPrint.load(app,
            initial.copy(look = initial.look.copy(opacity = opacity)))).asAndroidBitmap()
        assertFalse(paint(.4).sameAs(paint(.95)))
        val original = requireNotNull(CoastPrint.load(app, source)).asAndroidBitmap()
        assertEquals(0, original.getPixel(0, original.height / 2) ushr 24)
        assertFalse(original.sameAs(paint(initial.look.opacity)))
    }

    @Test fun aVisitorStartsWithAnIndependentCopyAndWaitsForTheLastGestureAndService() {
        val pending = session.letters.first { it.id == "horizon" }
        session.read(pending)
        session.replace(requireNotNull(session.cup.pour("orange_juice", 67.0)))
        val previous = session.log.round
        session.swap()
        val purple = BarCup(doses = listOf(Dose("pea_tea", 60.0), Dose("lemon_juice", 15.0)),
            garnish = listOf(Garnish.cherry), garnishSides = mapOf("cherry" to -1))
        session.replace(purple)
        session.rename("Violet Tide")
        session.serve()
        session.complete(requireNotNull(session.action))
        val original = session.log.current
        val visitor = requireNotNull(session.visitor)
        assertEquals("indigo", visitor.id)
        assertNull(session.invitation)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    Column(Modifier.fillMaxSize()) {
                        GuestLetter(session, null, {}, small = true, cramped = true)
                        if (session.log.served) Served(session, AppState(), {}, {}, Modifier.fillMaxWidth().weight(1f))
                        else session.letter?.let { LetterMeter(session, it, small = true) }
                    }
                }
            }
        }
        compose.onNodeWithTag("bar.copy").assertIsDisplayed().assertHasClickAction()
        compose.onNodeWithTag("bar.save").assertIsDisplayed()
        compose.onNodeWithTag("bar.visitor").assertTextContains("Violet Tide")
            .assertTextContains(words.tr(requireNotNull(visitor.twist).line)).performClick()
        compose.onNodeWithText("原杯留在随心调").assertIsDisplayed()
        compose.onNodeWithTag("bar.need.mint").assertIsNotSelected()
        compose.runOnIdle {
            assertEquals(original, session.log.draft(BarMode.Free))
            assertEquals(previous, session.log.letter(pending.id))
            assertEquals(visitor, session.letter)
            assertEquals(purple, session.cup)
            assertFalse(session.log.served)
            assertTrue(session.log.name.isEmpty() && session.log.undo.isEmpty())
            assertNotEquals(original.saveID, session.log.saveID)
            assertTrue(session.log.replies.isEmpty())
            session.copyFor(visitor) // stale double tap
            session.tap("mint")
            session.complete(requireNotNull(session.action))
            assertTrue(session.log.replies.isEmpty())
        }
        compose.onNodeWithTag("bar.need.mint").assertIsSelected()
        compose.onNodeWithTag("bar.letter.hint").assertTextContains("可以出杯了", substring = true).performClick()
        compose.runOnIdle {
            session.complete(requireNotNull(session.action))
            assertEquals(requireNotNull(purple.decorate(Garnish.mint)), session.log.replies[visitor.id])
            assertTrue(session.log.seals.isEmpty() && session.tried.isEmpty())
            session.swap()
            assertEquals(original, session.log.current)
            assertEquals(previous, session.log.letter(pending.id))
            assertEquals(session.log, restore())
            assertNotEquals(visitor, session.visitor)
        }
        compose.onNodeWithText("Violet Tide", substring = true).assertIsDisplayed()
    }

    @Test fun aClassicStaysAccessibleAndCopyingUsesTheVisitorsOwnSlot() {
        session.swap()
        // The mint is the maker's own, so serving leaves this glass as it stands.
        val cup = BarCup(ice = Ice.cubes, garnish = listOf(Garnish.mint), doses = listOf(Dose("gin", 45.0), Dose("tonic_water", 120.0)))
        session.replace(cup)
        session.serve()
        session.complete(requireNotNull(session.action))
        val guest = requireNotNull(session.visitor)
        assertEquals("waltz", guest.id)
        var opened = ""
        var proposed = ""
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    Column(Modifier.fillMaxSize()) {
                        GuestLetter(session, null, { opened = it }, small = true, cramped = true)
                        if (session.log.served) {
                            Served(session, AppState(), {}, {}, Modifier.fillMaxWidth().height(204.dp))
                            NameCup(session, false) { proposed = it }
                        }
                    }
                }
            }
        }
        compose.onNodeWithTag("bar.discovery").performClick()
        compose.runOnIdle { assertEquals("gin_tonic", opened) }
        compose.onNodeWithTag("bar.save.confirm").assertTextContains("存为我的版本").performScrollTo().performClick()
        compose.runOnIdle { assertEquals("金汤力 · 我的版本", proposed); assertEquals("金汤力", words.title(session)) }
        compose.onNodeWithTag("bar.copy").performClick()
        compose.runOnIdle {
            assertEquals(cup, session.cup)
            assertEquals(guest, session.letter)
            assertTrue(session.log.replies.isEmpty())
            session.swap()
            assertNull(session.visitor) // never overwrite the copy that is waiting for a lime
            assertEquals(cup, session.log.letter(guest.id)?.cup)
        }
        compose.onNodeWithTag("bar.copy").assertDoesNotExist()
        compose.onNodeWithTag("bar.discovery").assertIsDisplayed()
    }

    @Test fun aWaitingLetterAndANearlyFullGlassKeepTheirOwnDataAndNeverCreateAnOffer() {
        val petals = session.letters.first { it.id == "petals" }
        session.read(petals)
        session.replace(requireNotNull(session.cup.pour("soda_water", 40.0)))
        val waiting = session.log.current
        session.swap()
        session.replace(BarCup(doses = listOf(Dose("pea_tea", 60.0))))
        session.serve()
        session.complete(requireNotNull(session.action))
        assertNull(session.visitor)
        session.copyFor(petals)
        assertTrue(session.free)
        assertEquals(waiting, session.log.draft(BarMode.Letter))
        session.resume()
        session.replace(BarCup(BarGlass.rocks, Ice.bigCube, listOf(Dose("orange_juice", 150.0))))
        session.serve()
        session.complete(requireNotNull(session.action))
        assertNull(session.visitor)
        assertTrue(session.log.replies.isEmpty())
    }

    @Test fun aFullLetterOnlyPromisesAGlassChangeWhenItActuallyNeedsOne() {
        val guest = session.letters.first { it.id == "petals" }
        session.read(guest)
        session.replace(BarCup(BarGlass.flute, doses = listOf(Dose("pea_tea", 180.0))))
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") { LetterMeter(session, guest, small = true) }
            }
        }
        val line = compose.onNodeWithTag("bar.letter.hint")
        line.assertTextContains("换杯", substring = true).performClick()
        compose.runOnIdle {
            assertEquals(BarSheet.Glass, session.sheet)
            assertFalse(session.log.served)
            session.close()
            session.replace(guest.start().cup)
            for (item in listOf("pea_tea", "soda_water", "grapefruit_juice")) {
                session.tap(item)
                session.complete(requireNotNull(session.action))
            }
            assertTrue(session.cup.full)
        }
        line.assertTextContains("可以出杯了", substring = true).performClick()
        compose.runOnIdle {
            assertTrue(session.log.served)
            assertEquals(session.cup, session.log.replies[guest.id])
        }
    }

    @Test fun aFreeRoundCanHostAGuestAndStillOpenItsClassicWithoutMutatingTheOtherTable() {
        val guest = session.letters.first { it.id == "waltz" }
        session.read(guest)
        val savedLetter = requireNotNull(session.cup.pour("soda_water", 53.0))
        session.replace(savedLetter)
        session.swap()
        val own = BarCup(ice = Ice.cubes, doses = listOf(Dose("gin", 45.0), Dose("tonic_water", 120.0)),
            garnish = listOf(Garnish.limeWheel), garnishSides = mapOf("limeWheel" to -1))
        session.replace(own)
        session.rename("Rain at the pier")
        val id = session.log.saveID
        session.serve()
        session.complete(requireNotNull(session.action))
        assertTrue(session.free)
        assertEquals(guest, session.invitation)
        assertTrue(session.log.answered.isEmpty())
        assertTrue(session.log.replies.isEmpty())
        session = BarSession(session.catalog, session.orders, session.letters, prefs, restore(), bundle.barCollection)
        assertEquals(guest, session.invitation)
        assertEquals("gin_tonic", session.discovery?.recipe?.id)
        var opened = ""
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    Column(Modifier.fillMaxSize()) {
                        GuestLetter(session, null, { opened = it }, small = true, cramped = true)
                        Served(session, AppState(), { opened = it }, { shared = it }, Modifier.fillMaxWidth().weight(1f))
                    }
                }
            }
        }
        compose.runOnIdle {
            assertEquals("", opened)
            session.treat(session.letters.first())
            assertNull(session.sheet)
        }
        compose.onNodeWithTag("bar.treat").performClick()
        compose.runOnIdle {
            assertEquals(BarSheet.Reply, session.sheet)
            assertEquals(guest, session.reading)
            assertEquals(own, session.cup)
            assertEquals(mapOf(guest.id to own), session.log.replies)
            assertTrue(session.free && session.log.served)
            assertEquals(id, session.log.saveID)
            assertEquals("Rain at the pier", session.log.name)
            assertEquals(savedLetter, session.log.letter(guest.id)?.cup)
            assertTrue(session.log.seals.isEmpty() && session.tried.isEmpty())
            assertEquals(session.log, restore())
            session.close()
            session.treat(guest)
            assertNull(session.sheet)
        }
        compose.onNodeWithTag("bar.treated").assertTextContains(words.tr(guest.reply)).performClick()
        compose.runOnIdle { assertEquals(BarSheet.Reply, session.sheet); session.close() }
        compose.onNodeWithTag("bar.share").performClick()
        compose.runOnIdle {
            assertEquals("Rain at the pier", shared?.recipe?.name)
            assertEquals(own.garnishSides, shared?.recipe?.look?.garnishSides)
            session.resume()
            session.replace(requireNotNull(own.pour("tonic_water", 17.0)))
            session.serve()
            session.complete(requireNotNull(session.action))
            assertNull(session.invitation)
            assertEquals(own, session.log.replies[guest.id])
        }
        // Without a guest or a reply a free glass ends in its own three words.
        compose.onNodeWithTag("bar.inbox").assertDoesNotExist()
        compose.onNodeWithTag("bar.treat").assertDoesNotExist()
        compose.onNodeWithTag("bar.next").assertIsDisplayed()
    }

    @Test fun servingAClassicFinishesTheGlassAndOneTapLeavesItAsPoured() {
        session.swap()
        val poured = BarCup(glass = BarGlass.rocks, doses = listOf(Dose("gin", 30.0), Dose("campari", 30.0), Dose("sweet_vermouth", 30.0)))
        session.replace(poured)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") { PaperCounter(session, AppState(), null, {}, {}, {}) }
            }
        }
        compose.onNodeWithTag("bar.wanting", useUnmergedTree = true).assertExists()
        compose.onNodeWithTag("bar.serve").performClick()
        compose.runOnIdle { session.action?.let(session::complete) }
        compose.runOnIdle {
            assertTrue(session.log.served)
            assertEquals(Ice.bigCube, session.cup.ice)
            assertEquals(listOf(Garnish.orangeSlice), session.cup.garnish)
            assertEquals(poured.doses, session.cup.doses)
            assertEquals("negroni", session.finished?.id)
            assertEquals(session.cup, restore().round.cup)
        }
        compose.onNodeWithTag("bar.leaveAsPoured").performClick()
        compose.runOnIdle { session.action?.let(session::complete) }
        compose.runOnIdle {
            assertTrue(session.log.served)
            assertEquals(poured, session.cup)
            assertNull(session.finished)
            assertEquals(poured, restore().round.cup)
        }
        compose.onNodeWithTag("bar.leaveAsPoured").assertDoesNotExist()
    }

    /** Taking the ice and garnish back asks the guests again, keeps the name, and is over once a guest has had the drink. */
    @Test fun aGuestIsOnlyTreatedToTheGlassThatStandsThere() {
        fun willing(cup: BarCup) = BarLetter.willingGuest(session.letters, cup, session.catalog, emptyMap())?.id
        val (poured, whole) = session.catalog.drinks.firstNotNullOf { recipe ->
            val made = bundle.barCollection.trial(recipe)?.prepared ?: return@firstNotNullOf null
            val bare = made.copy(ice = Ice.none, garnish = emptyList())
            val done = bundle.barCollection.original(BarRound(cup = bare))?.complete?.takeIf { it != bare } ?: return@firstNotNullOf null
            if (willing(done) != null && willing(done) != willing(bare)) bare to done else null
        }
        session.swap()
        session.replace(poured)
        session.serve()
        session.complete(requireNotNull(session.action))
        assertEquals(whole, session.cup)
        assertEquals(willing(whole), session.invitation?.id)
        assertTrue(session.canLeaveAsPoured)
        session.rename("晚风")
        assertTrue(session.canLeaveAsPoured)
        session.leaveAsPoured()
        session.complete(requireNotNull(session.action))
        assertEquals(poured, session.cup)
        assertEquals("晚风", session.log.name)
        assertEquals(willing(poured), session.invitation?.id)
        assertEquals(willing(poured), restore().current.invitation)
        assertFalse(session.canLeaveAsPoured)

        session.resume()
        session.serve()
        session.complete(requireNotNull(session.action))
        assertTrue(session.canLeaveAsPoured)
        session.treat(requireNotNull(session.invitation))
        session.close()
        assertFalse(session.canLeaveAsPoured)
        session.leaveAsPoured()
        assertEquals(whole, session.cup)
        assertEquals(whole, restore().replies[willing(whole)])
    }

    @Test fun aGlassTheMakerChangedIsServedExactlyAsItStands() {
        session.swap()
        val own = BarCup(glass = BarGlass.rocks, ice = Ice.bigCube, garnish = listOf(Garnish.lemonWheel),
            doses = listOf(Dose("gin", 30.0), Dose("campari", 30.0), Dose("sweet_vermouth", 30.0)))
        session.replace(own)
        session.serve()
        session.complete(requireNotNull(session.action))
        assertEquals(own, session.cup)
        assertNull(session.finished)
        assertNull(session.completed)
    }

    @Test fun aLegacyStampIsEligibleButATrialCannotGenerateFreeOffers() {
        val tea = BarCup(doses = listOf(Dose("jasmine_tea", 60.0), Dose("soda_water", 55.0)))
        val old = session.log.copy(answered = setOf("petals"))
        session = BarSession(session.catalog, session.orders, session.letters, prefs, old, bundle.barCollection)
        session.tryRecipe(requireNotNull(session.catalog.recipe("negroni")))
        session.replace(tea)
        session.serve()
        session.complete(requireNotNull(session.action))
        assertNull(session.invitation)
        session.swap()
        session.replace(tea)
        session.serve()
        session.complete(requireNotNull(session.action))
        val invited = requireNotNull(session.invitation)
        assertEquals("petals", invited.id)
        session.treat(invited)
        assertEquals(tea, session.log.replies["petals"])
        assertEquals(setOf("petals"), session.log.answered)
        assertTrue(session.log.seals.isEmpty())
    }

    @Test fun allSixRepliesUnlockTheGroupPortraitWithoutChangingOrderSeals() {
        val serves = mapOf(
            "petals" to listOf("jasmine_tea", "soda_water"),
            "horizon" to listOf("ice", "orange_juice", "grenadine"),
            "encore" to listOf("espresso", "coffee_liqueur", "shake", "coffeeBeans"),
            "indigo" to listOf("pea_tea", "lemon_juice", "mint"),
            "waltz" to listOf("tonic_water", "limeWheel", "ice"),
            "postmark" to listOf("coffee", "milk", "stir"),
        )
        for (letter in session.letters) {
            session.read(letter)
            serves.getValue(letter.id).forEach {
                session.tap(it)
                session.complete(requireNotNull(session.action))
            }
            session.serve()
            session.complete(requireNotNull(session.action))
            assertTrue(letter.id, letter.id in session.log.answered)
        }
        assertTrue(restore().seals.isEmpty())
        assertEquals(6, restore().answered.size)
        assertEquals(restore().answered, BarLog.answered(prefs))
        val replies = restore().replies
        assertEquals(6, replies.size)
        for (letter in session.letters) {
            val cup = requireNotNull(replies[letter.id])
            assertTrue(letter.ready(cup, session.catalog))
            val packet = runBlocking { ReplyPress.render(app, letter, cup, session.catalog, words) }
            assertTrue(packet.front.description.contains(words.tr(letter.note)))
            assertEquals(1080, packet.front.art.width)
            val back = requireNotNull(packet.back)
            assertTrue(back.description.contains(words.volume(cup.ml)))
            assertTrue(back.description.contains(cup.strengthText(session.catalog, words)))
            BarCup.layerInstruction(cup.layer, words)?.let { assertTrue(back.description.contains(it)) }
            for (dose in cup.doses) {
                assertTrue(back.description.contains(words.barName(dose.id, session.catalog)))
                assertTrue(back.description.contains(words.volume(dose.ml)))
            }
            packet.front.art.recycle()
            back.art.recycle()
        }
        play()
        compose.onNodeWithTag("bar.letter.keepsake").assertIsDisplayed()
    }

    @Test fun aFailedReplayLeavesTheReceiptAndLegacyRepliesNeverInventQuantities() {
        val letter = session.letters.first { it.id == "petals" }
        fun deliver(cup: BarCup) {
            session.read(letter)
            session.replace(cup)
            session.serve()
            session.complete(requireNotNull(session.action))
        }
        val tea = requireNotNull(letter.start().cup.pour("jasmine_tea", 60.0))
        val gift = requireNotNull(tea.pour("soda_water", 55.0))
        deliver(gift)
        assertEquals(words.tr(letter.title), words.title(session))
        assertEquals(gift, restore().replies[letter.id])
        deliver(tea)
        assertNull(session.namedBy)
        assertEquals(words.tr("我的特调"), words.title(session))
        assertEquals(gift, restore().replies[letter.id])
        session.sheet = BarSheet.Letters
        session.openReply(letter)
        assertEquals(BarSheet.Reply, session.sheet)
        session.close()
        assertEquals(BarSheet.Letters, session.sheet)
        session.close()
        val changed = requireNotNull(gift.pour("soda_water", 12.5))
        deliver(changed)
        assertEquals(mapOf(letter.id to changed), restore().replies)
        session.log.copy(replies = emptyMap()).persist(prefs)
        assertEquals(changed, restore().replies[letter.id])
        session.read(letter)
        session.log.copy(replies = emptyMap()).persist(prefs)
        assertEquals(setOf(letter.id), restore().answered)
        assertTrue(restore().replies.isEmpty())
        val old = runBlocking { ReplyPress.render(app, letter, null, session.catalog, words) }
        assertNull(old.back)
    }

    @Test fun theOpenedPostcardTurnsOverAndUsesTheSamePixelsForExport() {
        val letter = session.letters.first { it.id == "indigo" }
        val cup = requireNotNull(letter.start().cup.pour("pea_tea", 60.0)?.pour("lemon_juice", 15.0)?.decorate(Garnish.mint, -1))
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") { ReplyCard(letter, cup, session.catalog) }
            }
        }
        compose.waitUntil(6_000) { compose.onAllNodesWithTag("bar.reply.front").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("bar.reply.front").performClick()
        compose.mainClock.advanceTimeBy(800)
        compose.onNodeWithTag("bar.reply.back").assertIsDisplayed()
        compose.onNodeWithTag("bar.reply.flip").performClick()
        compose.mainClock.advanceTimeBy(800)
        compose.onNodeWithTag("bar.reply.front").assertIsDisplayed()
        val picture = runBlocking { ReplyPress.render(app, letter, cup, session.catalog, words) }.front
        val file = runBlocking { ReplyPress.export(app, picture) }
        try {
            val bitmap = android.graphics.BitmapFactory.decodeFile(file.path)
            assertTrue(picture.art.sameAs(bitmap))
        } finally { file.delete() }
    }

    @Test fun allServedRecipesCanBeRepaintedForTheRecipeAndMenu() {
        for (order in bundle.orders) {
            session.changeOrder(BarRound.start(order))
            for (step in order.steps) {
                session.tap(step.key)
                session.complete(requireNotNull(session.action))
            }
            session.serve()
            session.complete(requireNotNull(session.action))
            assertEquals(order.id, 1, session.log.seals[order.id])
            val recipe = requireNotNull(session.cup.recipe(session.log.saveID, order.name, session.catalog, words))
            for (small in listOf(false, true)) {
                val image = requireNotNull(CoastPrint.load(app, recipe, small)).asAndroidBitmap()
                val palette = mutableSetOf<Int>()
                for (x in 0 until image.width step 7) for (y in 0 until image.height step 7) {
                    val color = image.getPixel(x, y)
                    if (color ushr 24 > 90) palette.add(color)
                }
                assertTrue(order.id, palette.size > 60)
            }
        }
        assertEquals(bundle.orders.size, restore().seals.size)
    }
}
