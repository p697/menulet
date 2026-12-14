package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import kotlinx.serialization.json.jsonObject
import java.util.concurrent.ConcurrentLinkedQueue
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.MenuletTheme
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class AlbumBookTest {
    @get:Rule val compose = createComposeRule()
    private val app: MenuletApplication get() = ApplicationProvider.getApplicationContext()
    private val bundle by lazy { runBlocking { app.catalog.await() } }

    @Test fun theHomeInvitationOpensOnlyTheSelectedLetterUntilTheBookIsComplete() {
        val words = L10n("zh-Hans", bundle.translations)
        var next by mutableStateOf<BarLetter?>(bundle.letters.first())
        var opened: String? = null
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    Invitation(next, { opened = "volume" }) { opened = it.id }
                }
            }
        }
        val row = compose.onNodeWithTag("home.invitation")
        row.assertTextContains(words.tr(bundle.letters.first().wish)).performClick()
        compose.runOnIdle { assertEquals("petals", opened); next = bundle.letters[1] }
        row.performClick()
        compose.runOnIdle { assertEquals("horizon", opened); next = null }
        row.assertTextContains("我的酒谱").performClick()
        compose.runOnIdle { assertEquals("volume", opened) }
    }

    @Test fun privatePagesUseRealRecordsAndDoNotReadJournalPhotosBeforeOpeningTheirPage() {
        val words = L10n("zh-Hans", bundle.translations)
        val a = requireNotNull(bundle.catalog.recipe("tequila_sunrise")).copy(id = "personal_earlier", name = "Old journal")
        val b = requireNotNull(bundle.catalog.recipe("negroni")).copy(id = "personal_latest", name = "New journal")
        val catalog = bundle.catalog.withUserContent(emptyList(), listOf(a, b))
        val dated = listOf("2025-02-09T11:02:00Z", "2026-07-17T17:20:00Z")
        val records = listOf(a, b).mapIndexed { i, r ->
            PersonalRecipeRecord(r.id, dated[i], RecipeEditorDraft.encodedRecipe(r))
        }
        val notes = listOf(b, a).mapIndexed { i, r ->
            JournalEntry(id = "entry-$i", title = "Tasting $i", date = dated[i], note = "Private note $i",
                recipe = r.id, rating = 4, photo = "temporary-test-photo", recipeSnapshot =
                    StorageJson.format.encodeToJsonElement(RecipeSnapshot.serializer(), FollowSnapshots.capture(r, catalog)).jsonObject)
        }
        val state = AppState(personalRecipes = records, journal = notes)
        val published = CocktailAtlas(catalog, true, true, emptySet(), emptySet())
        assertFalse(published.plates(AtlasTopic.all).any { it.recipe.isPersonal })
        val reads = ConcurrentLinkedQueue<String>()
        var clicked = ""
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    PersonalBook(catalog, bundle, state, { reads.add(it.id); null },
                        onBack = {}, onRecipe = { clicked = it }, onJournal = { clicked = it.id },
                        onMix = {}, onTry = {}, onWrite = {}, onLetter = {})
                }
            }
        }
        fun item(tag: String) = compose.onNodeWithTag("volume.$tag")
        fun visible(tag: String) {
            compose.waitUntil(5_000) {
                compose.onAllNodesWithTag("volume.$tag").fetchSemanticsNodes().isNotEmpty()
            }
            item(tag).assertIsDisplayed()
        }
        visible("recipe." + b.id)
        item("recipe." + b.id).performClick()
        compose.runOnIdle { assertEquals(b.id, clicked) }
        item("next").performClick()
        visible("recipe." + a.id)
        compose.runOnIdle { assertTrue(reads.isEmpty()) }
        item("Notes").performClick()
        visible("entry.entry-1")
        compose.waitUntil(5_000) { "entry-1" in reads }
        item("entry.entry-1").assertTextContains("Private note 1").performClick()
        compose.runOnIdle {
            assertEquals("entry-1", clicked)
            assertFalse("entry-0" in reads)
        }
        item("next").performClick()
        compose.waitUntil(5_000) { "entry-0" in reads }
        item("Creations").performClick()
        visible("recipe." + a.id)
    }

    @Test fun barOpensTheExactCreationThenTurnsToTheNewerNeighbour() {
        val words = L10n("zh-Hans", bundle.translations)
        val first = requireNotNull(bundle.catalog.recipe("negroni")).copy(id = "personal_1", name = "Earlier")
        val second = requireNotNull(bundle.catalog.recipe("mojito")).copy(id = "personal_2", name = "Later")
        val collection = listOf(first, second)
        val catalog = bundle.catalog.withUserContent(emptyList(), collection)
        val state = AppState(personalRecipes = collection.mapIndexed { i, r ->
            PersonalRecipeRecord(r.id, "2026-11-0${i+1}T11:02:00Z", RecipeEditorDraft.encodedRecipe(r))
        })
        var clicked = ""
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    CreationPages(catalog, state, short = false, startID = first.id, onRecipe = { clicked = it }) {
                        error("Saved creations should be visible")
                    }
                }
            }
        }
        fun visit(id: String) {
            val tag = "volume.recipe.$id"
            compose.waitUntil(5_000) { compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithTag(tag).assertIsDisplayed().performClick()
            compose.runOnIdle { assertEquals(id, clicked) }
        }
        visit(first.id)
        compose.onNodeWithTag("volume.previous").performClick()
        compose.waitForIdle()
        visit(second.id)
    }

    @Test fun privateEmptyBookmarksOpenTheActionsThatActuallyPopulateThem() {
        val words = L10n("zh-Hans", bundle.translations)
        var clicked = ""
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    PersonalBook(bundle.catalog, bundle, AppState(), { null },
                        onBack = {}, onRecipe = {}, onJournal = {},
                        onMix = { clicked = "mix" }, onTry = {}, onWrite = { clicked = "journal" }, onLetter = {})
                }
            }
        }
        fun enter() {
            compose.waitUntil(5_000) { compose.onAllNodesWithTag("volume.empty").fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithTag("volume.empty").performClick()
        }
        enter()
        compose.runOnIdle { assertEquals("mix", clicked) }
        compose.onNodeWithTag("volume.Notes").performClick()
        enter()
        compose.runOnIdle { assertEquals("journal", clicked) }
    }

    @Test fun swipeJumpBrowseAndRestoreFromAnEdition() {
        val catalog = bundle.catalog
        val book = CocktailAtlas(catalog, false, false, setOf("mojito"), emptySet())
        val words = L10n("zh-Hans", bundle.translations)
        var reading by mutableStateOf<String?>(null)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                MenuletTheme("light") {
                    val save = rememberSaveableStateHolder()
                    if (reading == null) save.SaveableStateProvider("album") {
                        AlbumBook(book, catalog, {}, { reading = it }, {})
                    }
                }
            }
        }
        fun node(name: String) = compose.onNodeWithTag("album." + name)
        fun number() = node("number").fetchSemanticsNode().config[androidx.compose.ui.semantics.SemanticsProperties.Text].single().text
        node("plate.tequila_sunrise").assertIsDisplayed()
        node("previous").assertIsNotEnabled()
        val first = number()
        node("pager").performTouchInput { swipeLeft() }
        compose.waitForIdle()
        assertNotEquals(first, number())
        node("previous").performClick()
        compose.waitForIdle()
        assertEquals(first, number())
        repeat(4) {
            val before = number()
            node("shuffle").performClick()
            compose.waitUntil(timeoutMillis = 5_000) { number() != before }
            compose.waitForIdle()
        }
        node("topic.variants").performClick()
        node("plate.mojito_sugar").assertIsDisplayed().performClick()
        compose.runOnIdle {
            assertEquals("mojito_sugar", reading)
            reading = null
        }
        node("topic.variants").assertIsSelected()
        node("plate.mojito_sugar").assertIsDisplayed()
        node("index").performClick()
        node("grid").assertIsDisplayed()
        node("index").performClick()
        node("plate.mojito_sugar").assertIsDisplayed()
    }
}
