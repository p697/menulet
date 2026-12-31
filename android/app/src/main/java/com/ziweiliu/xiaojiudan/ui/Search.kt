@file:OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.shelf.ColourLight
import com.ziweiliu.xiaojiudan.ui.shelf.ColourLights
import kotlinx.serialization.json.*

/** A visual filter on the search page, as iOS `SearchFilter`: a base spirit, a colour or a strength. */
private sealed interface SearchFilter {
    val key: String
    data class Family(val family: DrinkFamily) : SearchFilter { override val key get() = "family:${family.name}" }
    data class Color(val color: SearchColor) : SearchFilter { override val key get() = "color:${color.name}" }
    data class Band(val level: Strength.Level) : SearchFilter { override val key get() = "strength:${level.name}" }

    fun includes(drink: DrinkSummary, catalog: Catalog): Boolean = when (this) {
        is Family -> DrinkFamily.of(drink.recipe, catalog) == family
        is Color -> drink.recipe.look.colors.any { SearchColor.of(it) == color }
        is Band -> drink.strength.isKnown && drink.strength.level == level
    }

    fun name(words: L10n): String = when (this) {
        is Family -> words.tr(family.sourceName)
        is Color -> words.tr(color.sourceName)
        is Band -> words.tr(strengthNames.getValue(level))
    }

    companion object {
        val strengthNames = mapOf(Strength.Level.gentle to "低度", Strength.Level.medium to "中度", Strength.Level.strong to "烈一点")
        val strengthFill = mapOf(Strength.Level.gentle to .3, Strength.Level.medium to .55, Strength.Level.strong to .8)
        fun decode(key: String): SearchFilter? = runCatching {
            val (kind, value) = key.split(':', limit = 2)
            when (kind) {
                "family" -> Family(DrinkFamily.valueOf(value)); "color" -> Color(SearchColor.valueOf(value)); "strength" -> Band(Strength.Level.valueOf(value))
                else -> null
            }
        }.getOrNull()
    }
}

/**
 * "找一杯" (iOS `SearchScreen`): the search field, what the cabinet allows, then, with nothing asked yet, the card's rarer
 * lights (what was had, liked, made up, and what has no alcohol) and ways to browse: recent searches, the base spirits on a shelf, taste words, colour dabs, occasions and strengths, each with how many
 * drinks it finds. A taste or an occasion is searched as a word; a spirit, colour or strength narrows the results.
 */
@Composable internal fun SearchScreen(catalog: Catalog, state: AppState, personal: List<Recipe>, onRecipe: (String) -> Unit, onBack: (() -> Unit)? = null,
    lights: ColourLights, onLight: (ColourLight) -> Unit, onAlbum: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val focus = LocalFocusManager.current
    val preferences = LocalContext.current.getSharedPreferences("recipe-search-history", Context.MODE_PRIVATE)
    var query by rememberSaveable { mutableStateOf("") }
    var availability by rememberSaveable { mutableStateOf(SearchAvailability.all.name) }
    var filterKey by rememberSaveable { mutableStateOf("") }
    var adjusting by rememberSaveable { mutableStateOf(false) }
    var recent by remember { mutableStateOf(runCatching { Catalog.json.parseToJsonElement(preferences.getString("queries", "[]")!!).jsonArray.map { it.jsonPrimitive.content }.take(6) }.getOrDefault(emptyList())) }
    fun record(value: String) {
        val trimmed = value.trim()
        if (trimmed.isEmpty() || trimmed.length > 120) return
        recent = (listOf(trimmed) + recent.filterNot { L10n.searchKey(it) == L10n.searchKey(trimmed) }).take(6)
        preferences.edit().putString("queries", JsonArray(recent.map(::JsonPrimitive)).toString()).apply()
    }
    val latestQuery by rememberUpdatedState(query)
    DisposableEffect(Unit) { onDispose { record(latestQuery) } }
    val search = remember(catalog, words) { RecipeSearch(catalog, words) }
    val menus = remember(catalog, state.cabinet, state.preferredVersions) {
        MenuBuilder(catalog).menu(Pantry(state.cabinetIngredientIDs), preferred = state.preferredVersions.associate { it.cocktail to it.recipe }, includesNonAlcoholic = true)
    }
    val all = remember(menus) { MenuBuilder(catalog).naturalOrder(menus.all) }
    val availablePool = remember(menus) { (menus.ready + menus.almost + all).distinctBy { it.recipe.cocktailID } }
    val filter = remember(filterKey) { if (filterKey.isEmpty()) null else SearchFilter.decode(filterKey) }
    val chosen = SearchAvailability.valueOf(availability)
    val trimmed = query.trim()
    val active = trimmed.isNotEmpty() || filter != null || chosen != SearchAvailability.all
    // What the words and the cabinet allow; filters and their counts are worked out over this.
    val base = remember(trimmed, chosen, search, all, availablePool) {
        search.browse(trimmed, if (chosen == SearchAvailability.all) all else availablePool).filter(chosen::contains)
    }
    val found = remember(base, filter) { filter?.let { f -> base.filter { f.includes(it, catalog) } } ?: base }
    // Every choice's count in one pass over the results, worked out once per result set rather than as rows scroll in.
    val showFilters = !active || adjusting
    val counts = remember(base, catalog, showFilters) {
        if (!showFilters) return@remember emptyMap<String, Int>()
        buildMap<String, Int> {
            base.forEach { drink ->
                val keys = listOfNotNull(SearchFilter.Family(DrinkFamily.of(drink.recipe, catalog)).key,
                    SearchFilter.Band(drink.strength.level).key.takeIf { drink.strength.isKnown }) +
                    drink.recipe.look.colors.map { SearchFilter.Color(SearchColor.of(it)).key }.distinct()
                keys.forEach { put(it, (get(it) ?: 0) + 1) }
            }
        }
    }
    fun count(choice: SearchFilter) = counts[choice.key] ?: 0
    val wordCounts = remember(search, all, availablePool, chosen, filter, words) {
        val pool = (if (chosen == SearchAvailability.all) all else availablePool).filter(chosen::contains)
        val moods = Mood.entries.filter { it != Mood.gentle && it != Mood.strong }.map { words.tr(it.sourceName) }
        (moods + Occasion.entries.map(words::label)).associateWith { word ->
            search.browse(word, pool).count { filter?.includes(it, catalog) ?: true }
        }
    }
    fun pick(choice: SearchFilter?) { filterKey = choice?.key.orEmpty(); adjusting = false; focus.clearFocus() }
    fun searchWord(word: String) { query = word; adjusting = false; record(word); focus.clearFocus() }
    val list = rememberLazyListState()
    LaunchedEffect(filterKey, availability) { if (list.firstVisibleItemIndex > 2) list.scrollToItem(0) }
    LazyColumn(Modifier.fillMaxSize(), list, contentPadding = PaddingValues(start = 22.dp, end = 22.dp, bottom = 40.dp)) {
        item("header") {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (onBack != null) IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回")) }
                PageHeader(words.tr("找一杯"), "Find a drink", null, Modifier.padding(top = 14.dp))
            }
        }
        item("field") {
            SearchField(query, { query = it.take(500) }, Modifier.padding(top = 18.dp), onSearch = { record(query); adjusting = false; focus.clearFocus() }) { record(query); query = "" }
        }
        item("availability") {
            Row(Modifier.padding(top = 10.dp).offset(x = (-12).dp).horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp)) {
                SearchAvailability.entries.forEach { choice ->
                    CircleChoice(words.tr(choice.sourceName), chosen == choice, { availability = choice.name; adjusting = false; focus.clearFocus() })
                }
            }
        }
        if (active) item("summary") {
            FlowRow(Modifier.padding(top = 4.dp).offset(x = (-12).dp)) {
                filter?.let { InkButton(it.name(words), { pick(null) }, kind = InkButtonKind.Quiet, icon = Icons.Outlined.Close) }
                InkButton(words.tr(if (adjusting) "收起筛选" else "调整筛选"), { adjusting = !adjusting; focus.clearFocus() }, kind = InkButtonKind.Quiet)
            }
        }
        if (!active) item("lights") {
            Column(Modifier.padding(top = 10.dp)) {
                for (light in listOf(ColourLight.Mine, ColourLight.Liked, ColourLight.Creations, ColourLight.Zero)) {
                    val count = lights.count(light)
                    if (count > 0 || light == ColourLight.Mine || light == ColourLight.Liked) SearchWay(words.tr(light.title), count.toString(), "light." + light.name, 71L + light.name.length) { focus.clearFocus(); onLight(light) }
                }
            }
        }
        if (showFilters) {
            if (recent.isNotEmpty()) item("recent") {
                BrowseGroup(words.tr("最近搜索"), "Recent searches") {
                    FlowRow(Modifier.offset(x = (-10).dp)) { recent.forEach { word -> SearchWord(word, null) { searchWord(word) } } }
                    InkButton(words.tr("清除搜索记录"), { recent = emptyList(); preferences.edit().remove("queries").apply() }, Modifier.offset(x = (-12).dp), InkButtonKind.Quiet)
                }
            }
            item("families") {
                BrowseGroup(words.tr("按基酒"), "By spirit") {
                    Box(Modifier.horizontalScroll(rememberScrollState())) {
                        ShelfPlank(Modifier.matchParentSize().padding(top = (66 - PLANK_SURFACE).dp).wrapContentHeight(Alignment.Top), seed = 34)
                        Row(Modifier.padding(horizontal = 6.dp), horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                            DrinkFamily.entries.forEach { family ->
                                val (_, vessel, color) = familyLooks.getValue(family)
                                val choice = SearchFilter.Family(family)
                                BrowseChoice(choice.name(words), count(choice), filter == choice, { pick(if (filter == choice) null else choice) }) {
                                    Doodle(vessel, color, Modifier.size(36.dp, 66.dp))
                                }
                            }
                        }
                    }
                }
            }
            item("tastes") { WordGroup(words.tr("按口味"), "By taste", Mood.entries.filter { it != Mood.gentle && it != Mood.strong }.map { words.tr(it.sourceName) }, wordCounts, ::searchWord) }
            item("colors") {
                BrowseGroup(words.tr("按颜色"), "By color") {
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        SearchColor.entries.forEach { color ->
                            val choice = SearchFilter.Color(color)
                            ColorChoice(color, count(choice), filter == choice) { pick(if (filter == choice) null else choice) }
                        }
                    }
                }
            }
            item("occasions") { WordGroup(words.tr("按场合"), "By occasion", Occasion.entries.map(words::label), wordCounts, ::searchWord) }
            item("strengths") {
                val sample = remember(catalog) { catalog.drinks.firstOrNull() }
                BrowseGroup(words.tr("按烈度"), "By strength") {
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(22.dp)) {
                        Strength.Level.entries.forEach { level ->
                            val choice = SearchFilter.Band(level)
                            BrowseChoice(choice.name(words), count(choice), filter == choice, { pick(if (filter == choice) null else choice) }) {
                                sample?.let { com.ziweiliu.xiaojiudan.ui.coast.FolioDrink(strengthGlass(it, SearchFilter.strengthFill.getValue(level)), Modifier.size(54.dp, 64.dp)) }
                            }
                        }
                    }
                }
            }
        }
        if (!active) item("album") { SearchWay(words.tr("鸡尾酒画册"), null, "search.album", 83L, Modifier.padding(top = 30.dp), onAlbum) }
        if (active) {
            if (found.isEmpty()) item("empty") {
                val filtered = filter != null || chosen != SearchAvailability.all
                SearchEmptyNote(if (trimmed.isEmpty()) filter?.name(words) ?: words.tr(chosen.sourceName) else trimmed, if (filtered) emptyList() else
                    listOf(words.tr("金酒"), words.tr("青柠"), words.tr("清爽")), ::searchWord) {
                    if (!filtered) query = ""
                    filterKey = ""; availability = SearchAvailability.all.name; adjusting = false; focus.clearFocus()
                }
            } else {
                item("results-heading") {
                    MenuSectionHeader(if (trimmed.isEmpty()) filter?.name(words) ?: words.tr(chosen.sourceName) else words.tr("搜索结果"),
                        if (trimmed.isEmpty()) "" else "Results", Modifier.padding(top = 24.dp, bottom = 8.dp), count = found.size)
                }
                items(found, key = { "result-${it.id}" }) { drink -> MenuLine(drink, catalog) { record(query); onRecipe(drink.id) } }
            }
        }
    }
}

/** A line that leads somewhere else, with how much is there. */
@Composable private fun SearchWay(title: String, note: String?, tag: String, seed: Long, modifier: Modifier = Modifier, go: () -> Unit) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(modifier) {
        Row(Modifier.fillMaxWidth().testTag(tag).clickable(role = Role.Button, onClick = go).heightIn(min = 50.dp).padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(title, Modifier.weight(1f).alignByBaseline(), style = type.item(19f), color = ink.ink)
            if (note != null) Text(note, Modifier.alignByBaseline(), style = type.body(16f), color = ink.inkSoft)
        }
        HandRule(seed = seed, color = ink.inkFaint)
    }
}

/** A rocks glass filled to show a strength band, as on iOS. */
private fun strengthGlass(sample: Recipe, fill: Double) = sample.copy(glass = Glassware.rocks, ice = Ice.none, garnish = emptyList(),
    look = sample.look.copy(colors = listOf("#C99A58"), fill = fill, foam = false, bubbles = false, layered = false))

/** The search field: a soft paper pill with a magnifier, cleared with ×. */
@Composable private fun SearchField(query: String, onChange: (String) -> Unit, modifier: Modifier, onSearch: () -> Unit, clear: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val shape = RoundedCornerShape(50)
    Row(modifier.fillMaxWidth().shadow(6.dp, shape, ambientColor = ink.ink.copy(alpha = .12f), spotColor = ink.ink.copy(alpha = .12f))
        .background(if (ink.night) ink.paperShade else ink.shine, shape).heightIn(min = 60.dp).padding(start = 18.dp, end = 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(Icons.Outlined.Search, null, Modifier.size(24.dp), tint = ink.ink)
        Box(Modifier.weight(1f)) {
            if (query.isEmpty()) Text(words.tr("酒名、材料或口味"), style = type.body(19f), color = ink.inkFaint, maxLines = 1)
            BasicTextField(query, onChange, Modifier.fillMaxWidth().semantics { contentDescription = words.tr("酒名、材料或口味") }, textStyle = type.body(19f).copy(color = ink.ink),
                singleLine = true, cursorBrush = SolidColor(ink.accent), keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = { onSearch() }))
        }
        if (query.isNotEmpty()) IconButton(onClick = clear) { Icon(Icons.Outlined.Close, words.tr("清除"), tint = ink.inkSoft) }
    }
}

@Composable private fun BrowseGroup(title: String, english: String, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.padding(top = 24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        MenuSectionHeader(title, english)
        content()
    }
}

/** Taste or occasion words with how many drinks each finds; a tap searches the word. */
@Composable private fun WordGroup(title: String, english: String, list: List<String>, counts: Map<String, Int>, search: (String) -> Unit) {
    BrowseGroup(title, english) {
        FlowRow(Modifier.offset(x = (-10).dp)) { list.forEach { word -> SearchWord(word, counts[word]) { search(word) } } }
    }
}

/** A dark, readable word, with its count when it has one, at least a finger tall. */
@Composable private fun SearchWord(word: String, count: Int?, onClick: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val empty = count == 0
    Row(Modifier.alpha(if (empty) .45f else 1f).clickable(enabled = !empty, role = Role.Button, onClick = onClick).heightIn(min = 44.dp).padding(horizontal = 10.dp)
        .semantics(mergeDescendants = true) { contentDescription = count?.let { words.count("{1}，{0} 杯", it, word) } ?: word },
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(word, Modifier.alignByBaseline(), style = type.item(18f), color = ink.ink)
        count?.let { Text("$it", Modifier.alignByBaseline(), style = type.caption(14f), color = ink.inkSoft) }
    }
}

/** A drawing, its name (circled when chosen) and how many drinks it finds. */
@Composable private fun BrowseChoice(name: String, count: Int, selected: Boolean, onClick: () -> Unit, art: @Composable () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val circle by androidx.compose.animation.core.animateFloatAsState(if (selected) 1f else 0f, label = "choice")
    Column(Modifier.alpha(if (count == 0) .45f else 1f).clickable(enabled = count > 0, role = Role.Button, onClick = onClick)
        .semantics(mergeDescendants = true) { contentDescription = words.count("{1}，{0} 杯", count, name); this.selected = selected },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(Modifier.clearAndSetSemantics { }) { art() }
        Box(Modifier.clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
            HandCircle(Modifier.matchParentSize(), circle, ink.accent, InkRandom.hash(name))
            Text(name, Modifier.padding(horizontal = 8.dp, vertical = 7.dp), style = type.item(17f), color = ink.ink, maxLines = 1)
        }
        Text(words.count("{0} 杯", count), Modifier.clearAndSetSemantics { }, style = type.caption(13f), color = ink.inkSoft)
    }
}

/** A dab of the colour, circled when chosen, and its count. */
@Composable private fun ColorChoice(color: SearchColor, count: Int, selected: Boolean, onClick: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val circle by androidx.compose.animation.core.animateFloatAsState(if (selected) 1f else 0f, label = "color")
    val paint = remember(color) { androidx.compose.ui.graphics.Color(android.graphics.Color.parseColor(color.paint)) }
    Column(Modifier.alpha(if (count == 0) .45f else 1f).clickable(enabled = count > 0, role = Role.Button, onClick = onClick)
        .semantics(mergeDescendants = true) { contentDescription = words.count("{1}，{0} 杯", count, words.tr(color.sourceName)); this.selected = selected },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Box(Modifier.size(44.dp).clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
            HandCircle(Modifier.matchParentSize(), circle, ink.accent, InkRandom.hash(color.name))
            Canvas(Modifier.size(28.dp)) { drawCircle(paint) }
        }
        Text("$count", Modifier.clearAndSetSemantics { }, style = LocalInkType.current.caption(13f), color = ink.inkSoft)
    }
}

/** Nothing matched: an empty glass, the query, a few words to try instead, and a way back. */
@Composable private fun SearchEmptyNote(query: String, suggestions: List<String>, search: (String) -> Unit, clear: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(Modifier.fillMaxWidth().padding(top = 30.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(words.tr("没找到“{0}”", query), style = type.headline(20f), color = ink.ink, textAlign = TextAlign.Center)
        if (suggestions.isNotEmpty()) {
            Text(words.tr("换个词试试"), style = type.body(15f), color = ink.inkSoft)
            Row { suggestions.forEach { word -> CircleChoice(word, false, { search(word) }) } }
        }
        InkButton(words.tr(if (suggestions.isEmpty()) "清除筛选" else "清空重来"), clear, Modifier.padding(top = 8.dp), InkButtonKind.Secondary)
    }
}
