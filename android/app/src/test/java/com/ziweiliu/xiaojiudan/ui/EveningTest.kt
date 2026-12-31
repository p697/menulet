package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.ZoneOffset

class EveningTest {
    private val catalog = CatalogFixture.catalog
    private val words = L10n()
    private val now = Instant.parse("2026-12-30T22:15:30.5Z")
    private val shelf = AppState(cabinet = listOf("gin", "campari", "sweet_vermouth", "tonic_water", "lime_juice", "white_rum", "simple_syrup", "soda_water").map { CabinetItem(it) })
    private fun menu(vararg ids: String) = ids.fold(DrinkMenu.create("相聚")) { menu, id -> menu.adding(catalog.recipe(id)!!, catalog) }
    private fun AppState.close(night: PartyNight, emptied: Set<String> = emptySet()) = puttingAway(night, emptied, catalog, words, now, ZoneOffset.UTC)

    @Test fun anEveningIsPickedFromTheShelfOrNotAtAll() {
        val all = Evening.menu(shelf, catalog)
        val night = Evening.picked(all, catalog, words, seed = 7)!!
        assertEquals("今晚" to "Tonight", night.menu.title to night.menu.subtitle)
        assertEquals(MenuPosterStyle.window, night.menu.selectedPosterStyle); assertEquals(PartyNight.Stage.menu, night.stage)
        assertTrue(night.menu.drinks.size >= PartyPick.FEWEST)
        assertEquals(night.menu.drinks.map { it.snapshot.recipe.id }, Evening.picked(all, catalog, words, seed = 7)!!.menu.drinks.map { it.snapshot.recipe.id })
        assertEquals(night.menu.id, Evening.shuffled(night, all, catalog, seed = 8).menu.id)
        val bare = Evening.menu(AppState(), catalog)
        assertNull(Evening.picked(bare, catalog, words, seed = 7)); assertSame(night, Evening.shuffled(night, bare, catalog, seed = 8))
    }

    @Test fun aMenuThatHadItsEveningIsCopiedForTheNext() {
        val fresh = MenuDocument.create(menu("negroni").copy(date = JsonPrimitive("2026-01-01T00:00:00Z"))).encode()
        val night = Evening.from(fresh, words)
        assertEquals(menuId(fresh), night.menu.id); assertNull(night.menu.date); assertEquals(PartyNight.Stage.ordering, night.stage)
        val had = MenuDocument.create(menu("negroni").copy(guests = emptyList())).encode()
        val again = Evening.from(had, words)
        assertNotEquals(menuId(had), again.menu.id); assertEquals("相聚", again.menu.title); assertNull(again.menu.guests)
        val sample = defaultMenus(catalog).first()
        assertNotEquals(menuId(sample), Evening.from(sample, words).menu.id)
    }

    @Test fun puttingAwayKeepsTheMenuTheDrinksAndTheShelf() {
        val raw = JsonObject(MenuDocument.create(menu("negroni", "gin_tonic", "mojito")).encode() + ("fromTheFuture" to JsonPrimitive("kept")))
        val state = shelf.copy(drinkMenus = listOf(raw), favorites = listOf(FavoriteRecord("negroni")))
            .drinking(catalog.recipe("mojito")!!, "Mojito", catalog, now = now.minusSeconds(3600), zone = ZoneOffset.UTC)
        var night = Evening.from(raw, words)
        val (negroni, tonic, mojito) = night.menu.drinks
        for ((guest, drink) in listOf("Lin" to negroni, "Mia" to negroni, "Lin" to mojito, "Ada" to tonic)) night = night.order(drink.id, guest, words)
        night = night.toggleMade(negroni.id).toggleMade(mojito.id)

        val closed = state.close(night, emptied = setOf("campari"))
        val saved = closed.drinkMenus.single()
        assertEquals(JsonPrimitive("kept"), saved["fromTheFuture"])
        val kept = MenuDocument.decode(saved).menu
        assertEquals(listOf("Lin", "Mia", "Ada"), kept.guests); assertEquals(JsonPrimitive("2026-12-30T22:15:30Z"), kept.date)
        // The gin and tonic was never handed over, and the mojito was already in today's journal.
        assertEquals(listOf("mojito", "negroni"), closed.journal.map { it.recipe })
        val entry = closed.journal.last()
        assertEquals("和Lin、Mia、Ada", entry.note)
        assertEquals(2, StorageJson.format.decodeFromJsonElement(RecipeSnapshot.serializer(), entry.recipeSnapshot!!).servings)
        assertEquals(shelf.cabinet.filter { it.ingredient != "campari" }, closed.cabinet)
        assertEquals(state.favorites, closed.favorites)
        BackupValidation.validate(BackupArchive.from(closed))
        assertEquals("An interrupted one can be done again", closed, closed.close(night, emptied = setOf("campari")))
    }

    @Test fun aNewMenuJoinsTheOthersEvenWithNothingOrdered() {
        val other = MenuDocument.create(menu("gimlet")).encode()
        val night = PartyNight(menu("negroni"))
        val closed = shelf.copy(drinkMenus = listOf(other)).close(night)
        assertEquals(listOf(menuId(other), night.menu.id), closed.drinkMenus.map(::menuId))
        assertTrue(closed.journal.isEmpty()); assertEquals(shelf.cabinet, closed.cabinet)
    }

    @Test fun aMenuThatCannotBeKeptChangesNothing() {
        val night = PartyNight(menu("negroni").copy(title = "x".repeat(121)))
        assertThrows(BackupException::class.java) { shelf.close(night, emptied = setOf("gin")) }
    }

    @Test fun onlyTheBottleThatWasTappedLeavesTheShelf() {
        val state = AppState(cabinet = listOf(CabinetItem("gin", brand = "Plymouth"), CabinetItem("gin", brand = "Roku"), CabinetItem("campari"), CabinetItem("sweet_vermouth"),
            CabinetItem("tonic_water"), CabinetItem("white_rum")))
        var night = PartyNight(menu("negroni", "gin_tonic"))
        for (drink in night.menu.drinks) night = night.order(drink.id, "Lin", words).toggleMade(drink.id)
        val bottles = state.bottlesOpened(night, catalog, words)
        assertEquals("What was poured from, not the tonic, nor the rum nobody asked for", setOf("gin/Plymouth", "gin/Roku", "campari", "sweet_vermouth"), bottles.map { it.id }.toSet())
        assertEquals(listOf("Plymouth", "Roku"), bottles.filter { it.ingredient.id == "gin" }.map { it.label })
        assertEquals(state.cabinet - state.cabinet[1], state.close(night, emptied = setOf("gin/Roku")).cabinet)
        assertTrue(state.bottlesOpened(PartyNight(menu("negroni")), catalog, words).isEmpty())
    }

    private class Store(val log: MutableList<String>) : NoteStore {
        val values = mutableMapOf<String, String>()
        override fun read(key: String) = values[key]
        override fun write(key: String, value: String?) { log += if (value == null) "let go" else "noted"; if (value == null) values -= key else values[key] = value }
    }

    @Test fun anEveningIsLetGoOnlyOnceEverythingIsWritten() {
        val log = mutableListOf<String>(); val store = Store(log); val notes = LocalNotes(store)
        val night = PartyNight(menu("negroni")).let { it.order(it.menu.drinks[0].id, "Lin", words).toggleMade(it.menu.drinks[0].id) }
        notes.setNight(night); log.clear()
        var state = shelf
        runBlocking { notes.putAway(night, setOf("gin"), catalog, words) { change ->
            assertEquals("Still under way while it is written", night, LocalNotes(store).night.value)
            state = change(state); log += "written"
        } }
        assertEquals("The menu, the drinks and the shelf at once, then the evening", listOf("written", "let go"), log)
        assertNull(LocalNotes(store).night.value)
        assertEquals(1, state.drinkMenus.size); assertEquals(1, state.journal.size); assertFalse(state.cabinet.any { it.ingredient == "gin" })
    }

    @Test fun anEveningThatCouldNotBeWrittenIsStillUnderWay() {
        val log = mutableListOf<String>(); val store = Store(log); val notes = LocalNotes(store)
        val night = PartyNight(menu("negroni")); notes.setNight(night); log.clear()
        assertThrows(IllegalStateException::class.java) { runBlocking { notes.putAway(night, setOf("gin"), catalog, words) { error("The disk is full") } } }
        assertTrue(log.isEmpty()); assertEquals(night, LocalNotes(store).night.value)
        // Another evening begun meanwhile is not the one that was put away.
        val other = PartyNight(menu("mojito"))
        runBlocking { notes.putAway(night, emptySet(), catalog, words) { notes.setNight(other) } }
        assertEquals(other, notes.night.value)
    }

    @Test fun anEveningStoppedHalfwayIsKnownToBeKept() {
        val night = PartyNight(menu("negroni"))
        assertFalse(shelf.hasPutAway(night))
        assertFalse("A menu written before its evening", shelf.copy(drinkMenus = listOf(MenuDocument.create(night.menu).encode())).hasPutAway(night))
        assertTrue(shelf.close(night).hasPutAway(night))
    }
}
