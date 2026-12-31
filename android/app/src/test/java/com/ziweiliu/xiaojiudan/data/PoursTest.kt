package com.ziweiliu.xiaojiudan.data

import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

class PoursTest {
    /** As iOS `DataExport` writes it: sorted keys, dates to the second. */
    private fun ios(pours: String?) = """
        {"app" : "Menulet 1.0", "cabinet" : [], "customIngredients" : [], "deletedDefaultMenuIDs" : [], "drinkMenus" : [], "exportedAt" : "2026-12-30T12:00:00Z",
         "favorites" : [], "journal" : [], "personalRecipes" : [], ${pours?.let { "\"pours\" : $it," }.orEmpty()} "preferredVersions" : [], "schemaVersion" : 1, "shoppingList" : []}
    """.toByteArray()
    private val row = """{"colors" : ["#D9481C", "#7A1A10"], "day" : "2026-12-30", "pouredAt" : "2026-12-30T11:02:03Z", "recipe" : "negroni", "title" : "尼格罗尼"}"""
    private val negroni = PourRecord("2026-12-30", "negroni", "尼格罗尼", listOf("#D9481C", "#7A1A10"), "2026-12-30T11:02:03Z")
    private fun pour(day: String, recipe: String = "mojito") = negroni.copy(day = day, recipe = recipe)
    private fun refused(pours: List<PourRecord>) = try { BackupValidation.validate(BackupArchive.from(AppState(pours = pours))); false } catch (_: BackupException) { true }

    @Test fun anIOSBackupKeepsItsPoursThereAndBack() {
        val archive = BackupValidation.decode(ios("[$row]"))
        assertEquals(1, ImportCounts.of(archive.toState()).pours)
        val merged = StateMerger.merge(AppState(), archive.toState())
        assertEquals(listOf(negroni), merged.state.pours); assertEquals(1, merged.counts.pours); assertEquals(1, merged.counts.total)
        val exported = StorageJson.format.encodeToString(BackupArchive.from(merged.state))
        assertEquals(Json.parseToJsonElement("[$row]"), Json.parseToJsonElement(exported).jsonObject["pours"])
        assertEquals(merged.state, BackupValidation.decode(exported.toByteArray()).toState())
        assertEquals(0, StateMerger.merge(merged.state, archive.toState()).counts.total)
    }

    @Test fun whatWasSavedBeforePoursStillOpens() {
        assertTrue(BackupValidation.decode(ios(null)).toState().pours.isEmpty())
        val saved = Json.parseToJsonElement(StorageJson.format.encodeToString(AppState(favorites = listOf(FavoriteRecord("negroni"))))).jsonObject
        val before = StorageJson.format.decodeFromJsonElement<AppState>(JsonObject(saved - "pours"))
        assertEquals("negroni", before.favorites.single().recipe); assertTrue(before.pours.isEmpty())
    }

    @Test fun aNewInstallShowsAlcoholFreeDrinksAndAnOldOneKeepsItsChoice() {
        assertTrue(AppState().settings.showNonAlcoholic)
        // The choice is always spelled out, so what a new install starts with never reaches one that is there already.
        for (chosen in listOf(true, false)) {
            val saved = StorageJson.format.encodeToString(AppState(settings = AppSettings(showNonAlcoholic = chosen)))
            assertEquals(JsonPrimitive(chosen), Json.parseToJsonElement(saved).jsonObject.getValue("settings").jsonObject["showNonAlcoholic"])
            assertEquals(chosen, StorageJson.format.decodeFromString<AppState>(saved).settings.showNonAlcoholic)
        }
    }

    @Test fun aDayAlreadyPouredHereStays() {
        val local = AppState(pours = listOf(negroni))
        val merged = StateMerger.merge(local, AppState(pours = listOf(pour("2026-12-30"), pour("2026-12-29"), pour("2026-12-29", "gimlet"), pour("someday"))))
        assertEquals(listOf(negroni, pour("2026-12-29")), merged.state.pours)
        assertEquals(1, merged.counts.pours)
        // Updating newer recipes and menus never touches a day either.
        assertEquals(merged, StateMerger.merge(local, AppState(pours = listOf(pour("2026-12-30"), pour("2026-12-29"))), updateNewer = true))
    }

    @Test fun poursAreBoundedLikeOnIOS() {
        assertFalse(refused(listOf(negroni, pour("not a day"))))
        assertTrue(refused(listOf(pour("2026-12-30-and-later"))))
        assertTrue(refused(listOf(negroni.copy(recipe = ""))))
        assertTrue(refused(listOf(negroni.copy(title = "x".repeat(2_001)))))
        assertTrue(refused(listOf(negroni.copy(colors = List(9) { "#FFFFFF" }))))
        assertTrue(refused(listOf(negroni.copy(pouredAt = "yesterday"))))
        assertTrue(refused(List(20_001) { negroni }))
    }

    @Test fun aRepairMayDropAPourButNotAddOne() {
        assertTrue(StateRecoveryPolicy.permits(AppState(pours = listOf(negroni)), AppState()))
        assertFalse(StateRecoveryPolicy.permits(AppState(), AppState(pours = listOf(negroni))))
    }
}
