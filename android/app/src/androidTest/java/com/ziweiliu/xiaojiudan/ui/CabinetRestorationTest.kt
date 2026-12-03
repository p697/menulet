package com.ziweiliu.xiaojiudan.ui

import android.app.Application
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.ViewModelStore
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Draft-only tests: the real ViewModel observes its repository but no test writes user inventory. */
@RunWith(AndroidJUnit4::class)
class CabinetRestorationTest {
    @get:Rule val compose = createComposeRule()
    private val store = ViewModelStore()
    private lateinit var model: MenuletViewModel
    private val gin = Ingredient("gin", "金酒", "Gin", IngredientKind.spirit)
    private val dry = gin.copy(id = "london_dry", name = "伦敦干金酒", parent = "gin")
    private val catalog = Catalog(listOf(gin, dry), emptyList(), emptyList())

    @Before fun createModel() {
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            model = ViewModelProvider(store, ViewModelProvider.AndroidViewModelFactory.getInstance(ApplicationProvider.getApplicationContext<Application>()))[MenuletViewModel::class.java]
        }
    }
    @After fun clearModel() { InstrumentationRegistry.getInstrumentation().runOnMainSync { store.clear() } }

    @Test fun brandStockAndUnaddedBrandNameSurviveSavedStateRestoration() {
        val tester = StateRestorationTester(compose)
        tester.setContent { CompositionLocalProvider(LocalWords provides L10n("zh-Hans")) { MenuletTheme("light") {
            CabinetBrandEditor(gin, catalog, AppState(cabinet = listOf(CabinetItem("gin", brand = "First"))), model, onDismiss = {})
        } } }
        compose.onNodeWithTag("cabinet.brand.first.LOW").performClick().assertIsSelected()
        compose.onNodeWithTag("cabinet.brand.name").performScrollTo().performTextInput("Second bottle")
        tester.emulateSavedInstanceStateRestore()
        compose.onNodeWithTag("cabinet.brand.name").performScrollTo().assertTextContains("Second bottle")
        compose.onNodeWithTag("cabinet.brand.first.LOW").performScrollTo().assertIsSelected()
        compose.onNodeWithTag("cabinet.brand.save").assertIsNotEnabled()
    }

    @Test fun customNameParentAndLocalizedAlcoholSurviveSavedStateRestoration() {
        val tester = StateRestorationTester(compose)
        tester.setContent { CompositionLocalProvider(LocalWords provides L10n("zh-Hans")) { MenuletTheme("light") {
            CabinetCustomIngredientEditor(catalog, AppState(), model, onDismiss = {})
        } } }
        compose.onNodeWithTag("cabinet.custom.name").performTextInput("桂花酒")
        compose.onNodeWithTag("cabinet.custom.parent").performScrollTo().performClick()
        compose.onNodeWithTag("cabinet.custom.parent.gin").performScrollTo().performClick()
        compose.onNodeWithTag("cabinet.custom.abv").performScrollTo().performTextInput("４０,５")
        tester.emulateSavedInstanceStateRestore()
        compose.onNodeWithTag("cabinet.custom.abv").performScrollTo().assertTextContains("４０,５")
        compose.onNodeWithTag("cabinet.custom.parent").performScrollTo().assertTextContains("金酒")
        compose.onNodeWithTag("cabinet.custom.name").performScrollTo().assertTextContains("桂花酒")
        compose.onNodeWithTag("cabinet.custom.save").assertIsEnabled()
    }

    @Test fun aSearchedVarietyStaysCircledAfterRestoration() {
        val tester = StateRestorationTester(compose)
        tester.setContent { CompositionLocalProvider(LocalWords provides L10n("zh-Hans")) { MenuletTheme("light") {
            IngredientPicker(catalog, AppState(), model, onBack = {})
        } } }
        // Varieties are not on the shelves: they are found by searching, as on iOS.
        compose.onNodeWithText("伦敦干金酒").assertDoesNotExist()
        compose.onNodeWithTag("cabinet.picker.search").performTextInput("伦敦干")
        compose.onNodeWithText("伦敦干金酒").performClick()
        tester.emulateSavedInstanceStateRestore()
        compose.onNodeWithText("伦敦干金酒").assertIsSelected()
        compose.onNodeWithTag("cabinet.picker.save").assertIsEnabled()
    }
}
