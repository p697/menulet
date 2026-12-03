package com.ziweiliu.xiaojiudan.widget

import android.content.Context
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.data.LocalRepository
import com.ziweiliu.xiaojiudan.data.StorageJson
import com.ziweiliu.xiaojiudan.data.projectCustomIngredients
import com.ziweiliu.xiaojiudan.ui.art.withArtworkLayers
import java.time.LocalDate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** One local snapshot feeds the widget and shortcuts; no activity, account or network is involved. */
data class WidgetSnapshot(
    val recommendations: List<Recipe>,
    val readyCount: Int,
    val almostCount: Int,
    val hasCabinet: Boolean,
    val featuredIsReady: Boolean,
    val featuredIsAlmost: Boolean,
    val words: L10n,
    val theme: String,
    val watercolor: Boolean,
) {
    val featured: Recipe? get() = recommendations.firstOrNull()
    val heading: String get() = words.tr(when {
        featuredIsReady -> "今晚这一杯"
        featuredIsAlmost -> "只差一样"
        else -> "今天推荐"
    })
}

class WidgetRepository(context: Context, private val repository: LocalRepository = (context.applicationContext as MenuletApplication).repository) {
    private val context = context.applicationContext

    suspend fun load(date: LocalDate = LocalDate.now()): WidgetSnapshot = withContext(Dispatchers.IO) {
        val state = repository.load()
        val assets = bundled(context)
        val languageChoice = com.ziweiliu.xiaojiudan.platform.LanguageController.current(context)
        val preferred = if (languageChoice == "system") com.ziweiliu.xiaojiudan.platform.LanguageController.systemLanguageTags(context) else listOf(languageChoice)
        val language = L10n.resolve(preferred)
        buildSnapshot(state, assets.catalog, L10n(language, translationTables(context, assets.names, language)), date)
    }

    companion object {
        private data class Bundled(val catalog: Catalog, val names: List<String>)
        private val loadMutex = Mutex()
        private val translations = mutableMapOf<String, Map<String, String>>()
        @Volatile private var cache: Bundled? = null

        private suspend fun bundled(context: Context): Bundled = cache ?: loadMutex.withLock {
            cache ?: run {
                fun read(name: String) = context.assets.open(name).bufferedReader().use { it.readText() }
                val names = context.assets.list("").orEmpty()
                val catalog = Catalog.load(read("ingredients.json"), read("products.json"),
                    names.filter { it.startsWith("recipes-") && it.endsWith(".json") }.sorted().map(::read), read("famous.json")).withArtworkLayers(PreparationProgram.load(read("mixing-programs.json")))
                Bundled(catalog, names.toList()).also { cache = it }
            }
        }

        private suspend fun translationTables(context: Context, names: List<String>, language: String): Map<String, Map<String, String>> = loadMutex.withLock {
            // A cold widget only needs its selected language and English fallback, not all 19 tables.
            listOf(language, "en").distinct().associateWith { key ->
                translations.getOrPut(key) {
                    listOf("locale-$key.json", "android-locale-$key.json").filter { it in names }.fold(emptyMap<String, String>()) { result, name ->
                        result + context.assets.open(name).bufferedReader().use { Catalog.json.decodeFromString<Map<String, String>>(it.readText()) }
                    }
                }
            }
        }

        internal fun buildSnapshot(state: AppState, bundled: Catalog, words: L10n, date: LocalDate): WidgetSnapshot {
            val personal = state.personalRecipes.map { StorageJson.format.decodeFromJsonElement(Recipe.serializer(), it.recipe) }
            val custom = projectCustomIngredients(state.customIngredients, bundled)
            val catalog = bundled.withUserContent(custom, personal)
            val menu = MenuBuilder(catalog).menu(Pantry(state.cabinetIngredientIDs), date,
                preferred = state.preferredVersions.associate { it.cocktail to it.recipe }, includesNonAlcoholic = state.settings.showNonAlcoholic)
            val hasCabinet = state.cabinet.isNotEmpty()
            val daily = MenuBuilder.featuring(catalog.famous.mapNotNull(catalog::recipe)
                .filter { state.settings.showNonAlcoholic || !it.isNonAlcoholic }.ifEmpty { catalog.drinks }, date)
            val ready = hasCabinet && menu.ready.isNotEmpty()
            val almost = hasCabinet && !ready && menu.almost.isNotEmpty()
            val recommendations = when {
                ready -> menu.ready.map { it.recipe }
                almost -> MenuBuilder.featuring(menu.almost, date).map { it.recipe }
                else -> daily
            }.distinctBy { it.cocktailID }.take(3)
            return WidgetSnapshot(recommendations, menu.ready.size, menu.almost.size, hasCabinet, ready, almost,
                words, state.settings.theme, state.settings.artStyle == "watercolor")
        }
    }
}
