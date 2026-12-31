package com.ziweiliu.xiaojiudan.widget

import android.content.Context
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.platform.LanguageController
import java.time.LocalDate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** One local snapshot feeds the widget and shortcuts; no activity, account or network is involved. */
internal class WidgetSnapshot(val glass: DayGlass, val recommendations: List<Recipe>, val words: L10n, val theme: String)

internal class WidgetRepository(context: Context) {
    private val app = context.applicationContext as MenuletApplication

    /** `placed` when there is a widget to show the day's drink on. */
    suspend fun load(placed: Boolean = true, date: LocalDate = LocalDate.now()): WidgetSnapshot = withContext(Dispatchers.IO) {
        val glass = DayGlass.load(app, saying = placed)
        WidgetSnapshot(glass, recommendations(glass.state, glass.catalog, date), words(app), glass.state.settings.theme)
    }

    companion object {
        private val loadMutex = Mutex()
        private val translations = mutableMapOf<String, Map<String, String>>()

        /** The language the app is read in, without waking the app for it. */
        suspend fun words(context: Context): L10n = withContext(Dispatchers.IO) {
            val choice = LanguageController.current(context)
            val language = L10n.resolve(if (choice == "system") LanguageController.systemLanguageTags(context) else listOf(choice))
            L10n(language, translationTables(context, (context.applicationContext as MenuletApplication).recipes.names, language))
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

        /** What the launcher's shortcuts lead to: what can be made tonight, else what is one bottle away, else the drinks everybody knows. */
        internal fun recommendations(state: AppState, catalog: Catalog, date: LocalDate): List<Recipe> {
            val menu = MenuBuilder(catalog).menu(Pantry(state.cabinetIngredientIDs), date,
                preferred = state.preferredVersions.associate { it.cocktail to it.recipe }, includesNonAlcoholic = state.settings.showNonAlcoholic)
            return when {
                state.cabinet.isNotEmpty() && menu.ready.isNotEmpty() -> menu.ready.map { it.recipe }
                state.cabinet.isNotEmpty() && menu.almost.isNotEmpty() -> MenuBuilder.featuring(menu.almost, date).map { it.recipe }
                else -> MenuBuilder.featuring(catalog.famous.mapNotNull(catalog::recipe)
                    .filter { state.settings.showNonAlcoholic || !it.isNonAlcoholic }.ifEmpty { catalog.drinks }, date)
            }.distinctBy { it.cocktailID }.take(3)
        }
    }
}
