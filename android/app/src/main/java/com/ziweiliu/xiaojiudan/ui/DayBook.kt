package com.ziweiliu.xiaojiudan.ui

import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.platform.LanguageController
import com.ziweiliu.xiaojiudan.ui.paint.PaintShelf
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.jsonObject
import java.time.Instant
import java.time.ZoneId
import java.util.Locale

/**
 * What each day left behind, as the pours and the journal tell it (iOS `AppModel.markDays`). Today's page, the wall and
 * the months all read this one book.
 */
internal data class DayBook(
    val days: Map<Day, DayMark>,
    /** Newest first; only months with something in them. */
    val months: List<MonthPage>,
    /** The recipes in each day's journal. */
    private val drunk: Map<Day, Set<String>>,
) {
    fun drunk(day: Day): Set<String> = drunk[day].orEmpty()
    fun month(year: Int, month: Int): MonthPage = months.firstOrNull { it.year == year && it.month == month } ?: MonthPage(year, month)

    companion object {
        /** A drink nobody has a colour for is a plain amber. */
        private val amber = listOf("#C98B45")

        fun of(state: AppState, catalog: Catalog, styles: Map<String, String> = emptyMap(), zone: ZoneId = ZoneId.systemDefault()): DayBook {
            val days = mutableMapOf<Day, DayMark>()
            val all = mutableListOf<DayMark>()
            for (pour in state.pours) {
                val day = Day.parse(pour.day) ?: continue
                val mark = DayMark(day, pour.title, catalog.recipe(pour.recipe), pour.colors, isDrunk = false)
                days[day] = mark; all += mark
            }
            val drunk = mutableMapOf<Day, MutableSet<String>>()
            val settled = mutableSetOf<Day>()
            // Newest first: the last drink of a day is the one left standing.
            for ((date, entry) in state.journal.map { Instant.parse(it.date) to it }.sortedByDescending { it.first }) {
                val day = Day.of(date, zone)
                val recipe = entry.recordedRecipe(catalog)
                all += DayMark(day, entry.title, recipe, recipe?.look?.colors.orEmpty(), isDrunk = true)
                recipe?.let { drunk.getOrPut(day, ::mutableSetOf) += it.id }
                if (settled.add(day)) days[day] = DayMark(day, entry.title, recipe, recipe?.look?.colors ?: days[day]?.colors ?: amber, isDrunk = true)
            }
            val months = MonthPage.pages(all).map { page ->
                MenuPosterStyle.entries.firstOrNull { it.name == styles[page.id.toString()] }?.let { page.copy(style = it) } ?: page
            }
            return DayBook(days, months, drunk)
        }
    }
}

/** The recipe as it was made, or the one in the catalog for entries kept before that was written down. */
internal fun JournalEntry.recordedRecipe(catalog: Catalog): Recipe? = recipeSnapshot?.let {
    runCatching { StorageJson.format.decodeFromJsonElement(RecipeSnapshot.serializer(), it).recipe }.getOrNull()
} ?: recipe?.let(catalog::recipe)

/** A glass was filled by hand: it is the day's, until another one is. */
internal fun AppState.pouring(recipe: Recipe, title: String, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): AppState {
    val day = Day.of(now, zone).key
    if (pours.firstOrNull { it.day == day }?.recipe == recipe.id) return this
    return copy(pours = pours.filterNot { it.day == day } + PourRecord(day, recipe.id, title, recipe.look.colors, now.seconds()))
}

/** "真喝了一杯": one entry a day for a drink, to which a photo or a line can be added later. */
internal fun AppState.drinking(recipe: Recipe, title: String, catalog: Catalog, servings: Int = 1, note: String = "",
    now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): AppState {
    val today = Day.of(now, zone)
    if (journal.any { Day.of(Instant.parse(it.date), zone) == today && it.recordedRecipe(catalog)?.id == recipe.id }) return this
    val snapshot = StorageJson.format.encodeToJsonElement(RecipeSnapshot.serializer(), captureFollowSnapshot(recipe, catalog, this, servings)).jsonObject
    return copy(journal = journal + JournalEntry(recipe = recipe.id, title = title, date = now.seconds(), note = note, recipeSnapshot = snapshot))
}

/** Takes back what a tap has just written. An entry that has been changed since, by a word or a photo, stays. */
internal fun AppState.takingBack(entry: JournalEntry): AppState = if (entry in journal) copy(journal = journal - entry) else this

/** Today's entry for a drink the reader said they had. */
internal fun AppState.entryToday(recipe: Recipe, catalog: Catalog, zone: ZoneId = ZoneId.systemDefault()): JournalEntry? {
    val today = Day.today(zone)
    return journal.firstOrNull { Day.of(Instant.parse(it.date), zone) == today && it.recordedRecipe(catalog)?.id == recipe.id }
}

/** Swift reads an archive's dates to the second. */
internal fun Instant.seconds(): String = truncatedTo(java.time.temporal.ChronoUnit.SECONDS).toString()

/** Today stays for the day whatever else changes; the days after it follow what is known now. `printed` drinks can stand on the first page. */
internal fun dailyPicks(state: AppState, catalog: Catalog, book: DayBook, today: Day, kept: DailyPick?, climate: DailyDrink.Climate,
    printed: (Recipe) -> Boolean = PaintShelf::has): List<DailyPick> {
    val since = today.adding(-28)
    val recent = book.days.values.filter { it.day >= since && it.day < today }.mapNotNullTo(mutableSetOf()) { it.recipe?.cocktailID }
    val last = book.days.values.filter { it.isDrunk && it.day < today }.maxByOrNull { it.day }
        ?.let { mark -> mark.recipe?.let { DailyDrink.Last(mark.day, StrengthEstimator(catalog).estimate(it).abv) } }
    val menu = MenuBuilder(catalog).menu(Pantry(state.cabinetIngredientIDs), preferred = state.preferredVersions.associate { it.cocktail to it.recipe },
        includesNonAlcoholic = state.settings.showNonAlcoholic)
    return DailyDrink(catalog, menu.all.filter { printed(it.recipe) }, climate, recent, state.favoriteRecipeIDs.sorted().mapNotNull(catalog::recipe), last)
        .plan(today, 7, kept)
}

/** The reader's own day. It turns when the app comes back to the front, never under their hand. */
@Composable internal fun rememberToday(): Day {
    var today by remember { mutableStateOf(Day.today()) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { today = Day.today() }
    return today
}

/** What was last worked out and what from, so a page that comes back is there at once. Main thread. */
private class Kept<T : Any> {
    private var from: List<Any?>? = null
    /** The last one, whatever it was worked out from. */
    var value: T? = null; private set
    fun get(keys: List<Any?>): T? = value?.takeIf { from?.size == keys.size && from!!.indices.all { from!![it] === keys[it] || from!![it] == keys[it] } }
    fun set(keys: List<Any?>, next: T) { from = keys; value = next }
}
private val keptBook = Kept<DayBook>()
private val keptPicks = Kept<List<DailyPick>>()

/** Null until the journal has been read, which happens off the page. */
@Composable internal fun rememberDayBook(state: AppState, catalog: Catalog, model: MenuletViewModel): DayBook? {
    val styles by model.notes.monthStyles.collectAsStateWithLifecycle()
    val from = listOf(state.pours, state.journal, catalog, styles, ZoneId.systemDefault())
    // A change that has not been worked in yet follows in a moment; an empty page until then would be worse.
    return produceState(remember { keptBook.value }, from) {
        value = keptBook.get(from) ?: withContext(Dispatchers.Default) { DayBook.of(state, catalog, styles) }.also { keptBook.set(from, it) }
    }.value
}

/** Today's drink and the six after it, null until they are known. What is said for today is kept from the first time it is shown. */
@Composable internal fun rememberDailyPicks(state: AppState, catalog: Catalog, book: DayBook?, today: Day, model: MenuletViewModel): List<DailyPick>? {
    val context = LocalContext.current
    val kept by model.notes.pick.collectAsStateWithLifecycle()
    // Where the phone is from decides the season, not the language the app is read in.
    val climate = remember(LocalConfiguration.current) {
        DailyDrink.climate(Locale.forLanguageTag(LanguageController.systemLanguageTags(context).firstOrNull().orEmpty()).country)
    }
    val from = listOf(state, catalog, book, today, kept, climate)
    return produceState(remember { keptPicks.value?.takeIf { it.firstOrNull()?.day == today } }, from) {
        if (book != null) value = keptPicks.get(from) ?: withContext(Dispatchers.Default) { dailyPicks(state, catalog, book, today, kept, climate) }.also { picks ->
            keptPicks.set(from, picks)
            picks.firstOrNull()?.takeIf { it != kept }?.let(model::keepPick)
        }
    }.value
}
