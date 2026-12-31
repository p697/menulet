package com.ziweiliu.xiaojiudan.widget

import android.content.Context
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.DayBook
import com.ziweiliu.xiaojiudan.ui.dailyClimate
import com.ziweiliu.xiaojiudan.ui.dailyPicks
import com.ziweiliu.xiaojiudan.ui.paint.PaintShelf
import java.time.ZoneId
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * The day's glass for whatever shows it outside the app: the widget and the evening's one line. It asks the same book and
 * the same picks as the first page, and what it says for a day is kept there, so all three name one drink.
 */
internal class DayGlass(val day: Day, val pick: DailyPick?, val poured: Set<Day>, private val mark: DayMark?, val catalog: Catalog, val state: AppState) {
    /** There is a drink in it: poured, drunk or served. One written down only in the reader's own words has no glass to show. */
    val isFull: Boolean get() = mark?.recipe != null
    val drink: Recipe? get() = mark?.recipe ?: pick?.let { catalog.recipe(it.recipe) }

    companion object {
        /** `saying` when somebody is about to read it. */
        suspend fun load(context: Context, saying: Boolean, zone: ZoneId = ZoneId.systemDefault()): DayGlass = withContext(Dispatchers.IO) {
            val app = context.applicationContext as MenuletApplication
            app.prints
            val state = app.repository.load()
            val notes = app.repository.notes
            val kept = notes.pick.value
            val glass = of(state, app.recipes.catalog, Day.today(zone), kept, dailyClimate(app), zone)
            if (saying) glass.pick?.let { notes.say(it, kept) }
            glass
        }

        fun of(state: AppState, bundled: Catalog, today: Day, kept: DailyPick?, climate: DailyDrink.Climate, zone: ZoneId, printed: (Recipe) -> Boolean = PaintShelf::has): DayGlass {
            val personal = state.personalRecipes.mapNotNull { runCatching { StorageJson.format.decodeFromJsonElement(Recipe.serializer(), it.recipe) }.getOrNull() }
            val catalog = bundled.withUserContent(projectCustomIngredients(state.customIngredients, bundled), personal)
            val book = DayBook.of(state, catalog, zone = zone)
            return DayGlass(today, dailyPicks(state, catalog, book, today, kept, climate, printed).firstOrNull(), book.days.keys, book.days[today], catalog, state)
        }
    }
}
