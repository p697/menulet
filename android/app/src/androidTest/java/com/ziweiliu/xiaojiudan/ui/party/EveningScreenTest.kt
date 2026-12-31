package com.ziweiliu.xiaojiudan.ui.party

import androidx.activity.OnBackPressedDispatcher
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.compose.runtime.*
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.ui.*
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** One phone going round the table, as fingers would take it. */
@RunWith(AndroidJUnit4::class)
class EveningScreenTest {
    @get:Rule val compose = createComposeRule()
    private val bundle = runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() }
    private val catalog = bundle.catalog
    private val words = L10n("zh-Hans", bundle.translations)
    private var night by mutableStateOf(PartyNight(listOf("negroni", "gin_tonic").fold(DrinkMenu.create("今晚").withPosterStyle(MenuPosterStyle.dusk)) { menu, id -> menu.adding(catalog.recipe(id)!!, catalog) }))
    private var kept: Set<String>? = null

    private val pages = StateRestorationTester(compose)
    private var dispatcher: OnBackPressedDispatcher? = null
    /** Straight to the page: a keyboard still on its way out would take a key press for itself. */
    private fun back() { compose.runOnIdle { dispatcher!!.onBackPressed() }; compose.waitForIdle() }
    private fun open(shelf: EveningShelf = EveningShelf()) = pages.setContent {
        dispatcher = LocalOnBackPressedDispatcherOwner.current?.onBackPressedDispatcher
        CompositionLocalProvider(LocalWords provides words) { MenuletTheme("light") {
            EveningScreen(night, { night = it(night) }, emptyList(), emptyList(), night.menu.catalog(catalog), false,
                EveningActions(invite = { night = night.invite() }, keep = { kept = it }), onBack = { fail("The evening was left") }, shelf = shelf)
        } }
    }
    private fun tap(id: String) = compose.onNodeWithTag(id).performClick()
    private fun order(id: String, name: String) {
        tap("party.want.$id"); if (name.isNotEmpty()) compose.onNodeWithTag("party.name").performTextInput(name)
        tap("party.confirm")
    }

    @Test fun thePhoneGoesRoundAndNothingOnItChangesTheMenu() {
        open()
        tap("party.order")
        compose.onNodeWithTag("party.hand").assertExists(); compose.onNodeWithTag("party.edit").assertDoesNotExist()
        compose.onNodeWithTag("party.confirm").assertIsNotEnabled()
        // Touched again, a drink is let go.
        tap("party.want.negroni"); compose.onNodeWithTag("party.confirm").assertIsEnabled(); tap("party.want.negroni")
        compose.onNodeWithTag("party.confirm").assertIsNotEnabled()
        order("negroni", "Lin")
        compose.onNodeWithTag("party.edit").assertDoesNotExist()
        tap("party.next"); compose.onNodeWithTag("party.hand").assertDoesNotExist()
        order("negroni", "Mia"); tap("party.next"); order("gin_tonic", ""); tap("party.all")
        assertEquals(listOf("Lin", "Mia"), night.orders.take(2).map { it.guest }); assertEquals(PartyNight.Stage.bar, night.stage)
        tap("party.made.negroni"); assertEquals(setOf(night.menu.drinks[0].id), night.made)
    }

    @Test fun anOrderIsTakenBackWithItsNameEvenAfterTheAppWasStopped() {
        open()
        tap("party.order"); order("negroni", "Lin")
        pages.emulateSavedInstanceStateRestore()
        tap("party.change")
        assertTrue(night.orders.isEmpty())
        compose.onNodeWithTag("party.name").assertTextContains("Lin"); compose.onNodeWithTag("party.want.negroni").assertIsSelected()
        tap("party.confirm")
        back()
        assertTrue("Back takes the order back too", night.orders.isEmpty())
        back()
        assertEquals(PartyNight.Stage.menu, night.stage)
    }

    @Test fun onlyTheBottlesTappedAreHandedOn() {
        night = night.order(night.menu.drinks[0].id, "Lin", words).toggleMade(night.menu.drinks[0].id).copy(stage = PartyNight.Stage.closing)
        open(EveningShelf(bottles = listOf("Plymouth", "Roku").map { EveningBottle("gin/$it", catalog["gin"]!!, it) }))
        tap("party.bottle.gin/Plymouth"); tap("party.bottle.gin/Roku"); tap("party.bottle.gin/Plymouth"); tap("party.keep")
        assertEquals(setOf("gin/Roku"), kept)
    }
}
