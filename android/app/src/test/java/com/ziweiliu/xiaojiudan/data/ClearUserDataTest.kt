package com.ziweiliu.xiaojiudan.data

import org.junit.Assert.*
import org.junit.Test

class ClearUserDataTest {
    @Test fun resetsBusinessDataWhileKeepingExactPreferencesAndAllDefaultDeletionReceipts() {
        val settings = AppSettings(language = "ja", theme = "dark", volumeUnit = "oz",
            showNonAlcoholic = true, onboardingCompleted = true, defaultMenusSeeded = false)
        val original = AppState(settings = settings, cabinet = listOf(CabinetItem("gin")),
            shoppingList = listOf(ShoppingItemRecord("rum")), favorites = listOf(FavoriteRecord("negroni")),
            journal = listOf(JournalEntry(title = "Drink")),
            pours = listOf(PourRecord("2026-12-30", "negroni", "Negroni", listOf("#B0201A"))), deletedDefaultMenuIDs = listOf(BackupValidation.defaultMenuIDs.first()))
        val cleared = clearedUserData(original)
        assertEquals(settings, cleared.settings)
        assertEquals(BackupValidation.defaultMenuIDs, cleared.deletedDefaultMenuIDs.toSet())
        assertEquals(AppState(settings = settings, deletedDefaultMenuIDs = BackupValidation.defaultMenuIDs.sorted()), cleared)
        assertEquals(cleared, clearedUserData(cleared))
        BackupValidation.validate(BackupArchive.from(cleared))
    }
}
