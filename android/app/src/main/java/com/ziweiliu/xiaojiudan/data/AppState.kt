package com.ziweiliu.xiaojiudan.data

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.UUID

/** Durable records use the same IDs, ISO-8601 dates and field names as iOS schema 1. */
@Serializable
data class AppState(
    val cabinet: List<CabinetItem> = emptyList(),
    val customIngredients: List<CustomIngredientRecord> = emptyList(),
    val shoppingList: List<ShoppingItemRecord> = emptyList(),
    val favorites: List<FavoriteRecord> = emptyList(),
    val personalRecipes: List<PersonalRecipeRecord> = emptyList(),
    val preferredVersions: List<RecipePreferenceRecord> = emptyList(),
    val journal: List<JournalEntry> = emptyList(),
    val drinkMenus: List<JsonObject> = emptyList(),
    val deletedDefaultMenuIDs: List<String> = emptyList(),
    val settings: AppSettings = AppSettings(),
    val pours: List<PourRecord> = emptyList(),
) {
    val favoriteRecipeIDs: Set<String> get() = favorites.mapTo(mutableSetOf()) { it.recipe }
    val cabinetIngredientIDs: Set<String> get() = cabinet.mapTo(mutableSetOf()) { it.ingredient }
}

@Serializable
data class AppSettings(
    val language: String = "system",
    val theme: String = "system",
    val volumeUnit: String = "auto",
    /**
     * On for a new install, as on iOS, so both name the same drink for a day. Every state ever stored spells this out, so
     * whoever already has the app keeps what it says there.
     */
    val showNonAlcoholic: Boolean = true,
    val onboardingCompleted: Boolean = false,
    val defaultMenusSeeded: Boolean = false,
)

@Serializable
data class CabinetItem(val ingredient: String, val name: String? = null, val brand: String? = null,
    val isRunningLow: Boolean = false, val addedAt: String = nowISO())

@Serializable
data class CustomIngredientRecord(val id: String, val name: String, val kind: String,
    val parent: String? = null, val createdAt: String = nowISO(), val abv: Double? = null)

@Serializable
data class ShoppingItemRecord(val ingredient: String, val name: String? = null, val reason: String? = null,
    val addedAt: String = nowISO(), val storedReason: String? = null)

@Serializable
data class FavoriteRecord(val recipe: String, val addedAt: String = nowISO())

@Serializable
data class PersonalRecipeRecord(val id: String, val modifiedAt: String = nowISO(), val recipe: JsonObject)

@Serializable
data class RecipePreferenceRecord(val cocktail: String, val recipe: String, val modifiedAt: String = nowISO())

@Serializable
data class JournalEntry(val id: String = UUID.randomUUID().toString().uppercase(), val recipe: String? = null,
    val title: String, val date: String = nowISO(), val rating: Int = 0, val note: String = "",
    val tags: List<String> = emptyList(), val photo: String? = null, val recipeSnapshot: JsonObject? = null,
    val storedTags: List<String>? = null,
    /** Optional Android file revision; schema-1's logical photo path and journal identity stay stable. */
    val photoRevision: String? = null)

/** The glass filled by hand on one day, named by `Day.key`. The next one poured that day takes its place. */
@Serializable
data class PourRecord(val day: String, val recipe: String, val title: String, val colors: List<String>, val pouredAt: String = nowISO())

/** Android settings are an optional extension; iOS ignores this key when importing. */
@Serializable
data class BackupArchive(
    val schemaVersion: Int = 1, val exportedAt: String = nowISO(), val app: String = "Menulet Android",
    val cabinet: List<CabinetItem>, val customIngredients: List<CustomIngredientRecord>,
    val shoppingList: List<ShoppingItemRecord>, val favorites: List<FavoriteRecord>,
    val personalRecipes: List<PersonalRecipeRecord>, val preferredVersions: List<RecipePreferenceRecord>,
    val journal: List<JournalEntry>, val drinkMenus: List<JsonObject> = emptyList(),
    val deletedDefaultMenuIDs: List<String> = emptyList(), val androidSettings: AppSettings? = null,
    /** Absent from backups made before it was kept. */
    val pours: List<PourRecord> = emptyList(),
) {
    fun toState() = AppState(cabinet, customIngredients, shoppingList, favorites, personalRecipes,
        preferredVersions, journal, drinkMenus, deletedDefaultMenuIDs, androidSettings ?: AppSettings(), pours)

    companion object {
        fun from(state: AppState) = BackupArchive(cabinet = state.cabinet, customIngredients = state.customIngredients,
            shoppingList = state.shoppingList, favorites = state.favorites, personalRecipes = state.personalRecipes,
            preferredVersions = state.preferredVersions, journal = state.journal, drinkMenus = state.drinkMenus,
            deletedDefaultMenuIDs = state.deletedDefaultMenuIDs, androidSettings = state.settings, pours = state.pours)
    }
}

object StorageJson {
    val format = Json { ignoreUnknownKeys = true; encodeDefaults = true; explicitNulls = false }
}

// Swift JSONDecoder.dateDecodingStrategy = .iso8601 accepts the seconds-only archive format.
fun nowISO(): String = Instant.now().truncatedTo(ChronoUnit.SECONDS).toString()
