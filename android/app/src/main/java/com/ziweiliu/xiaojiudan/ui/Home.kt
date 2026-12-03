@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Autorenew
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.billing.PlusStore
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.data.StorageJson
import com.ziweiliu.xiaojiudan.platform.LanguageController
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork
import com.ziweiliu.xiaojiudan.ui.art.DrinkArtwork
import com.ziweiliu.xiaojiudan.ui.art.DrinkStack
import com.ziweiliu.xiaojiudan.ui.ink.*
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** iOS `MenuScreen.fewReady`: below this many drinks the menu and the cabinet suggest the next bottle. */
internal const val FEW_READY = 5
private const val OWN_WASH = "#D2452F"
private const val FAVORITES = "favorites"

/** What the home covers add to the core collections: the English echo and the wash, as iOS `MenuCollection`. */
private val collectionLooks = mapOf(
    MenuCollection.starter to ("First pours" to "#7CC242"), MenuCollection.cornerStore to ("Corner store" to "#3FA7C9"),
    MenuCollection.party to ("For a crowd" to "#C8364A"), MenuCollection.house to ("House specials" to "#E07A8F"),
    MenuCollection.classics to ("The classics" to "#D9962B"), MenuCollection.gentle to ("Low & light" to "#EBCB3A"),
    MenuCollection.afterDinner to ("After dinner" to "#4F5BA6"), MenuCollection.winter to ("Winter nights" to "#C9732E"),
    MenuCollection.alcoholFree to ("Zero-proof" to "#4DB88A"),
)

private fun collectionOrder(eastAsia: Boolean): List<MenuCollection> =
    if (eastAsia) listOf(MenuCollection.starter, MenuCollection.cornerStore, MenuCollection.party, MenuCollection.house, MenuCollection.classics, MenuCollection.gentle, MenuCollection.afterDinner, MenuCollection.winter, MenuCollection.alcoholFree)
    else listOf(MenuCollection.starter, MenuCollection.classics, MenuCollection.party, MenuCollection.gentle, MenuCollection.afterDinner, MenuCollection.house, MenuCollection.winter, MenuCollection.cornerStore, MenuCollection.alcoholFree)

internal val familyLooks = mapOf(
    DrinkFamily.gin to Triple("Gin", VesselShape.tallBottle, "#6FA08E"), DrinkFamily.vodka to Triple("Vodka", VesselShape.slimBottle, "#E4ECEF"),
    DrinkFamily.rum to Triple("Rum", VesselShape.roundBottle, "#D8B47A"), DrinkFamily.whiskey to Triple("Whisky", VesselShape.squareBottle, "#C7843A"),
    DrinkFamily.agave to Triple("Agave", VesselShape.squatBottle, "#E2C66A"), DrinkFamily.brandy to Triple("Brandy", VesselShape.roundBottle, "#A8602E"),
    DrinkFamily.aperitif to Triple("Spritz & Aperitivo", VesselShape.wineBottle, "#C8102E"), DrinkFamily.liqueur to Triple("Liqueurs", VesselShape.syrupBottle, "#7A1538"),
    DrinkFamily.other to Triple("More", VesselShape.smallBottle, "#CFE8C9"),
)

/** A collection on the home row, ready to draw and to open. */
private class Shelf(val id: String, val title: String, val english: String, val note: String, val wash: String,
    val drinks: List<DrinkSummary>, val cover: List<DrinkSummary>, val own: Boolean = false, val count: Int = drinks.size) {
    fun locked(hasPlus: Boolean) = MenuCollection.entries.firstOrNull { it.name == id }?.let { PlusAccess.locks(it, hasPlus) } == true
}

/** The menu as iOS orders it: makeable first, then one short, then the rest; the drinks people know by name first. */
private fun menuOrder(catalog: Catalog) = compareBy<DrinkSummary> { minOf(it.neededCount, 2) }
    .thenBy { catalog.famousRank(it.recipe.cocktailID) }.thenBy { it.recipe.difficulty }.thenBy { it.id }

/** Three drinks for a cover, front first: the most colourful in front, then different glasses, never the same pose twice. */
private fun cover(drinks: List<DrinkSummary>, poses: Map<String, Int>): List<DrinkSummary> {
    fun chroma(drink: DrinkSummary) = drink.recipe.look.colors.maxOfOrNull { hex ->
        val v = hex.removePrefix("#").toLongOrNull(16) ?: 0
        val r = (v shr 16 and 255) / 255.0; val g = (v shr 8 and 255) / 255.0; val b = (v and 255) / 255.0
        maxOf(r, g, b) - minOf(r, g, b)
    } ?: 0.0
    val fresh = drinks.filter { it.id !in poses }
    val pool = fresh + drinks.filter { it.id in poses }
    val front = (fresh.ifEmpty { drinks }).maxByOrNull(::chroma) ?: return emptyList()
    val picks = mutableListOf(front)
    val glasses = mutableSetOf(front.recipe.glass)
    for (drink in pool) if (picks.size < 3 && glasses.add(drink.recipe.glass)) picks += drink
    for (drink in pool) if (picks.size < 3 && drink !in picks) picks += drink
    if (picks.size == 3 && (poses[picks[1].id] == 1 || poses[picks[2].id] == 2)) picks.add(1, picks.removeAt(2))
    return picks
}

/**
 * "配方": the whole catalog printed like a bar menu, made personal where it can be (iOS `MenuScreen`). The title and
 * the date; with an empty cabinet a slim note asking what's at home; one drink drawn large in the page's only frame;
 * while the cabinet makes only a few, the bottle that would add the most; the drink last logged highly; the collection
 * covers; then one section per base spirit, each line ticked when it can be made tonight.
 */
@Composable fun RecipesScreen(catalog: Catalog, state: AppState, onRecipe: (String) -> Unit, onSettings: () -> Unit, onWrite: () -> Unit,
    onReplay: (RecipeSnapshot) -> Unit, onSetUpCabinet: () -> Unit, onNextBottle: () -> Unit, plus: PlusStore,
    collectionRequest: String = "", requestVersion: Long = 0L) {
    val words = LocalWords.current
    val plusState by plus.state.collectAsStateWithLifecycle()
    val ink = LocalInk.current
    val context = LocalContext.current
    val configuration = LocalConfiguration.current
    val eastAsia = remember(configuration) { Market.isEastAsia(LanguageController.systemLanguageTags(context).firstOrNull()?.let { Locale.forLanguageTag(it).country }) }
    var family by rememberSaveable { mutableStateOf<String?>(null) }
    var openShelf by rememberSaveable { mutableStateOf<String?>(null) }
    var swapped by rememberSaveable { mutableIntStateOf(0) }
    var handledRequest by rememberSaveable { mutableLongStateOf(-1L) }
    LaunchedEffect(requestVersion) {
        if (handledRequest != requestVersion) { openShelf = collectionRequest.ifEmpty { null }?.let { if (it == "almost") "tonight" else it }; handledRequest = requestVersion }
    }
    val pantry = remember(state.cabinet) { Pantry(state.cabinetIngredientIDs) }
    val builder = remember(catalog) { MenuBuilder(catalog) }
    val menu = remember(catalog, pantry, state.preferredVersions, state.settings.showNonAlcoholic) {
        builder.menu(pantry, preferred = state.preferredVersions.associate { it.cocktail to it.recipe }, includesNonAlcoholic = state.settings.showNonAlcoholic)
    }
    val order = remember(catalog) { menuOrder(catalog) }
    val drinks = remember(menu) { menu.all.sortedWith(order) }
    val everything = remember(menu) { (menu.all + menu.nonAlcoholic).sortedWith(order) }
    val sections = remember(drinks) { drinks.groupBy { DrinkFamily.of(it.recipe, catalog) }.let { grouped -> DrinkFamily.entries.mapNotNull { f -> grouped[f]?.let { f to it } } } }
    val shelves = remember(drinks, everything, menu, state.favorites, words, eastAsia) {
        val poses = mutableMapOf<String, Int>()
        fun shelf(id: String, title: String, english: String, note: String, wash: String, members: List<DrinkSummary>, own: Boolean = false): Shelf {
            val picks = cover(members, poses)
            if (!own) picks.forEachIndexed { slot, drink -> poses[drink.id] = slot }
            return Shelf(id, title, english, note, wash, members, picks, own)
        }
        val collections = collectionOrder(eastAsia).mapNotNull { collection ->
            val (english, wash) = collectionLooks.getValue(collection)
            val everyDrink = collection == MenuCollection.alcoholFree
            val members = if (everyDrink) everything.filter { collection.contains(it, catalog) } else drinks.filter { collection.contains(it, catalog) }.take(8)
            if (members.size < 3) null else shelf(collection.name, words.tr(collection.sourceTitle), english, words.tr(collection.sourceNote), wash, members)
        }
        val favoriteCocktails = state.favoriteRecipeIDs.mapNotNull { catalog.recipe(it)?.cocktailID }.toSet()
        val favorites = everything.filter { it.recipe.cocktailID in favoriteCocktails }.takeIf { it.isNotEmpty() }?.let {
            shelf(FAVORITES, words.tr("我的收藏"), "Favorites", words.tr("收藏过的酒都在这儿，想喝了随时来翻。"), "#8B62C6", it)
        }
        // The cabinet's own cover: what it makes tonight, or failing that, what's one bottle away. Ready tonight counts
        // what needs no swap, as the page it opens does; drinks that all need one still count.
        val ready = menu.ready
        val own = (ready.ifEmpty { menu.almost }).takeIf { it.isNotEmpty() }?.let {
            val exact = ready.count { d -> !d.usesSubstitute }
            Shelf("tonight", words.tr(if (ready.isEmpty()) "只差一样" else "今晚能调"), if (ready.isEmpty()) "One bottle away" else "Tonight", "",
                OWN_WASH, it.sortedBy { d -> d.usesSubstitute }, it.take(3), own = true, count = if (exact > 0) exact else it.size)
        }
        listOfNotNull(own, favorites) + collections
    }
    val featured = remember(menu, everything, swapped) {
        if (menu.ready.isNotEmpty()) menu.ready[swapped.mod(menu.ready.size)] to "今晚这一杯"
        else MenuBuilder.featuring(everything.filter { catalog.famousRank(it.recipe.cocktailID) != Int.MAX_VALUE }.sortedBy { catalog.famousRank(it.recipe.cocktailID) }.ifEmpty { drinks })
            .firstOrNull()?.let { it to "今天推荐" }
    }
    val nextBottle by produceState<Pair<BottleSuggestion, Ingredient>?>(null, catalog, pantry, state.shoppingList, menu) {
        value = if (pantry.owned.isEmpty() || menu.ready.size >= FEW_READY) null else withContext(Dispatchers.Default) {
            val listed = state.shoppingList.map { it.ingredient }.toSet()
            NextBottleAdvisor(catalog).suggestions(pantry, limit = 3, includesNonAlcoholic = state.settings.showNonAlcoholic)
                .firstOrNull { it.ingredient !in listed && it.unlocks.isNotEmpty() }?.let { s -> catalog[s.ingredient]?.let { s to it } }
        }
    }
    val lastLiked = remember(state.journal) { state.journal.sortedByDescending { it.date }.firstNotNullOfOrNull { entry ->
        if (entry.rating < 4) null else entry.recipeSnapshot?.let { runCatching { StorageJson.format.decodeFromJsonElement(RecipeSnapshot.serializer(), it) }.getOrNull() }
    } }

    val shelf = shelves.firstOrNull { it.id == openShelf }
    val list = rememberLazyListState()
    BackHandler(shelf != null) { openShelf = null }
    Crossfade(shelf, label = "shelf") { current ->
        // Gated at the page, so a cover tap and a deep link to the collection meet the same paywall.
        if (current != null && current.locked(plusState.hasPlus)) LockedShelf(plus, plusState.checkedEntitlements, catalog) { openShelf = null }
        else if (current != null) ShelfPage(current, catalog, onRecipe) { openShelf = null }
        else {
            val pickerIndex = 3 + (if (lastLiked != null) 2 else 0) + 1
            val pinned by remember { derivedStateOf { list.firstVisibleItemIndex >= pickerIndex } }
            LazyColumn(Modifier.fillMaxSize(), list, contentPadding = PaddingValues(bottom = 40.dp)) {
                item("header") {
                    Row(Modifier.fillMaxWidth().padding(start = 22.dp, end = 8.dp, top = 8.dp)) {
                        Column(Modifier.weight(1f).padding(top = 6.dp)) {
                            Text(tr("配方"), Modifier.semantics { heading() }, style = LocalInkType.current.display(34f), color = ink.ink)
                            Text(dateLine(words), Modifier.padding(top = 2.dp), style = LocalInkType.current.body(15f), color = ink.inkSoft)
                        }
                        IconButton(onClick = onWrite) { Icon(Icons.Outlined.Add, tr("写配方"), tint = ink.ink) }
                        IconButton(onClick = onSettings) { Icon(Icons.Outlined.Settings, tr("设置"), tint = ink.ink) }
                    }
                }
                item("invite") {
                    if (pantry.owned.isEmpty()) MenuNote(words.tr("家里有哪些酒？"), words.tr("选好酒柜，看看今晚能调什么。"), onSetUpCabinet, Modifier.padding(start = 22.dp, end = 22.dp, top = 18.dp)) {
                        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                            Doodle(VesselShape.tallBottle, "#DCE8E4", Modifier.size(20.dp, 40.dp))
                            Doodle(VesselShape.squareBottle, "#C7843A", Modifier.size(24.dp, 44.dp))
                            Doodle(VesselShape.fruit, "#C5D86D", Modifier.size(18.dp, 26.dp))
                        }
                    }
                }
                item("featured") {
                    Column(Modifier.padding(horizontal = 22.dp)) {
                        featured?.let { (drink, label) ->
                            FeaturedDrinkCard(drink.recipe, words.tr(label), InkRandom.hash((menu.ready.firstOrNull() ?: drink).id),
                                swap = if (menu.ready.size > 1) { { swapped++ } } else null, modifier = Modifier.padding(top = 18.dp)) { onRecipe(drink.id) }
                        }
                        nextBottle?.let { (suggestion, ingredient) ->
                            val names = suggestion.unlocks.take(3).joinToString(words.listSeparator) { words.recipeName(it) } + if (suggestion.unlocks.size > 3) "…" else ""
                            MenuNote(words.count("买{1}，能多调 {0} 杯", suggestion.unlocks.size, words.ingredientName(ingredient)), names, onNextBottle, Modifier.padding(top = 20.dp)) {
                                BottleArtwork(ingredient, Modifier.size(28.dp, 46.dp))
                            }
                        }
                    }
                }
                if (lastLiked != null) {
                    item("replay-heading") { MenuSectionHeader(words.tr("再调上次喜欢的"), "Make it again", Modifier.padding(start = 22.dp, end = 22.dp, top = 30.dp, bottom = 8.dp)) }
                    item("replay") {
                        MenuLine(builder.summary(lastLiked.recipe, pantry), catalog, Modifier.padding(horizontal = 22.dp)) { onReplay(lastLiked) }
                    }
                }
                item("shelves") {
                    val row = rememberLazyListState()
                    LazyRow(Modifier.padding(top = 24.dp).semantics { contentDescription = words.tr("专题") }, row,
                        contentPadding = PaddingValues(horizontal = 22.dp), horizontalArrangement = Arrangement.spacedBy(10.dp),
                        flingBehavior = rememberSnapFlingBehavior(row)) {
                        items(shelves, key = { it.id }) { item -> CollectionCover(item, item.locked(plusState.hasPlus)) { openShelf = item.id } }
                    }
                }
                if (sections.size > 1) stickyHeader("picker") {
                    Column(Modifier.fillMaxWidth().paper(ink).padding(top = 20.dp)) {
                        CircleChoiceRow(sections.map { it.first }, sections.firstOrNull { it.first.name == family }?.first, { words.tr(it.sourceName) },
                            Modifier.padding(bottom = 6.dp)) { picked ->
                            family = picked?.name
                        }
                        if (pinned) HandRule(Modifier.padding(horizontal = 22.dp), seed = 61, color = ink.inkFaint)
                    }
                }
                sections.filter { family == null || it.first.name == family }.forEachIndexed { index, (spirit, members) ->
                    item("family-${spirit.name}") {
                        FamilyHeader(spirit, Modifier.padding(start = 22.dp, end = 22.dp, top = if (index == 0) 26.dp else 30.dp, bottom = 8.dp))
                    }
                    menuLines(members, catalog, onRecipe)
                }
            }
            // Once the picker is pinned, a new choice starts its list from the top, the picker staying where it is.
            LaunchedEffect(family) { if (pinned) list.scrollToItem(pickerIndex) }
        }
    }
}

/** "Sun, Oct 11 · Good evening", the date in the reader's own order and words. */
private fun dateLine(words: L10n): String {
    val greeting = when (LocalTime.now().hour) {
        in 5 until 11 -> "早上好"; in 11 until 14 -> "中午好"; in 14 until 18 -> "下午好"; in 18 until 23 -> "晚上好"
        else -> "夜深了，少喝一点"
    }
    val pattern = android.text.format.DateFormat.getBestDateTimePattern(words.locale, "EEEMMMd")
    return LocalDate.now().format(DateTimeFormatter.ofPattern(pattern, words.locale)) + " · " + words.tr(greeting)
}

/** A doodled vessel that stands for no particular ingredient. */
@Composable internal fun Doodle(vessel: VesselShape, color: String, modifier: Modifier) {
    BottleArtwork(remember(vessel, color) { Ingredient("doodle", "", kind = IngredientKind.pantry, vessel = vessel, color = color) }, modifier)
}

/** Drinks as printed lines, each opening its recipe. */
private fun LazyListScope.menuLines(drinks: List<DrinkSummary>, catalog: Catalog, open: (String) -> Unit) {
    items(drinks, key = { "line-${it.id}" }) { drink -> MenuLine(drink, catalog, Modifier.padding(horizontal = 22.dp)) { open(drink.id) } }
}

/**
 * One printed line of the menu: the drink's little drawing in the margin, then its name, ticked when it can be made
 * tonight. A drink one bottle away has no tick: its missing ingredient is printed in vermilion.
 */
@Composable fun MenuLine(drink: DrinkSummary, catalog: Catalog, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val recipe = drink.recipe
    val names = remember(drink, words) {
        val essentials = recipe.essentials
        val flagged = drink.missing.singleOrNull()?.id
        (essentials.filter { it.ingredient == recipe.base } + essentials.filter { it.ingredient != recipe.base }).map { item ->
            (catalog[item.ingredient]?.let(words::ingredientName) ?: item.ingredient) to (item.ingredient == flagged)
        }
    }
    val status = when {
        drink.needsConfirmation.isNotEmpty() -> words.tr("需确认材料品类")
        drink.missing.isEmpty() -> words.tr("现在能调")
        drink.missing.size == 1 -> words.tr("还差{0}", words.ingredientName(drink.missing[0]))
        else -> words.tr("还差 {0} 样", drink.missing.size)
    }
    Row(modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick)
        .semantics(mergeDescendants = true) { contentDescription = "${words.recipeName(recipe)}, $status, ${drink.strength.percent}%. ${names.joinToString(words.listSeparator) { it.first }}" }
        .padding(vertical = 10.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        if (LocalDensity.current.fontScale < 1.5f) DrinkArtwork(recipe, Modifier.marginArt(), watercolor = false)
        Column(Modifier.weight(1f).clearAndSetSemantics { }, verticalArrangement = Arrangement.spacedBy(5.dp)) {
            MenuNameLine(words.recipeName(recipe), recipe.nameEn, drink.strength.percent, ticked = drink.canMake)
            Text(buildAnnotatedString {
                names.forEachIndexed { index, (name, missing) ->
                    if (index > 0) append(words.listSeparator)
                    // Word joiners keep a name whole; a wrapped line breaks after the separator.
                    val whole = name.toList().joinToString("⁠")
                    if (missing) withStyle(SpanStyle(color = ink.accent)) { append(whole) } else append(whole)
                }
            }, style = type.caption(13.5f), color = ink.inkSoft)
        }
    }
}

/**
 * The glass in a menu line's margin, 44 × 62 dp: the empty paper round the widest rim meets the page margin, and tall
 * garnishes reach up into the line's padding instead of making every line taller.
 */
private fun Modifier.marginArt() = layout { measurable, _ ->
    val width = 44.dp.roundToPx(); val height = 62.dp.roundToPx()
    val placeable = measurable.measure(Constraints.fixed(width, height))
    val side = (width * 9 / 100f).toInt(); val top = (height * 28 / 140f).toInt()
    layout(width - side * 2, height - top) { placeable.place(-side, -top) }
}

/**
 * The top line of a printed menu entry: name, an optional tick, English name, a dotted leader and the strength flush
 * right. The strength never wraps; the name wraps if it must; the English name drops out whole rather than trailing off.
 */
@Composable fun MenuNameLine(name: String, english: String, percent: Int, ticked: Boolean = false) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val showEnglish = english.isNotEmpty() && !name.equals(english, ignoreCase = true)
    Layout({
        Row(verticalAlignment = Alignment.Bottom) {
            Text(name, Modifier.alignByBaseline(), style = type.item(), color = ink.ink)
            if (ticked) HandCheck(Modifier.padding(start = 4.dp, end = 3.dp, bottom = 3.dp).size(13.dp), ink.ink)
        }
        Text("$percent%", style = type.hand(20f), color = ink.ink, maxLines = 1, softWrap = false)
        if (showEnglish) Text(english, style = type.english(15f), color = ink.inkSoft, maxLines = 1, softWrap = false)
        LeaderDots()
    }) { measurables, constraints ->
        val gap = 7.dp.roundToPx(); val minLeader = 12.dp.roundToPx()
        val loose = Constraints(maxWidth = constraints.maxWidth)
        val percentPlaceable = measurables[1].measure(loose)
        val nameMax = (constraints.maxWidth - percentPlaceable.width - gap * 2 - minLeader).coerceAtLeast(0)
        val namePlaceable = measurables[0].measure(Constraints(maxWidth = nameMax))
        val middle = constraints.maxWidth - namePlaceable.width - percentPlaceable.width - gap * 2
        val englishPlaceable = if (showEnglish) measurables[2].measure(loose).takeIf { it.width + gap + minLeader <= middle } else null
        val leaderWidth = (middle - (englishPlaceable?.let { it.width + gap } ?: 0)).coerceAtLeast(0)
        val leader = measurables.last().measure(Constraints.fixedWidth(leaderWidth))
        val baseline = maxOf(namePlaceable[FirstBaseline], percentPlaceable[FirstBaseline], englishPlaceable?.get(FirstBaseline) ?: 0)
        val height = maxOf(namePlaceable.height, baseline + (percentPlaceable.height - percentPlaceable[FirstBaseline]))
        layout(constraints.maxWidth, height) {
            namePlaceable.placeRelative(0, baseline - namePlaceable[FirstBaseline])
            var x = namePlaceable.width + gap
            englishPlaceable?.let { it.placeRelative(x, baseline - it[FirstBaseline]); x += it.width + gap }
            leader.placeRelative(x, baseline + 2.dp.roundToPx() - leader.height)
            percentPlaceable.placeRelative(constraints.maxWidth - percentPlaceable.width, baseline - percentPlaceable[FirstBaseline])
        }
    }
}

/**
 * A section heading over a hand-drawn rule; the English echo is decoration in CJK and similar interfaces. `trailing`
 * sits at the heading's end, outside the heading's own semantics (a stepper, a quiet action); `below` between the
 * heading and its rule.
 */
@Composable fun MenuSectionHeader(title: String, english: String, modifier: Modifier = Modifier, count: Int? = null,
    trailing: (@Composable () -> Unit)? = null, below: (@Composable () -> Unit)? = null) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }, verticalAlignment = Alignment.Bottom,
                horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(title, Modifier.alignByBaseline(), style = type.headline(), color = ink.ink)
                if (english.isNotEmpty() && words.showsEnglishEcho(english, title)) Text(english, Modifier.alignByBaseline().clearAndSetSemantics { },
                    style = type.english(15f), color = ink.inkSoft, maxLines = 1)
                Spacer(Modifier.weight(1f))
                count?.let { Text("$it", Modifier.alignByBaseline(), style = type.hand(22f), color = ink.inkSoft) }
            }
            trailing?.invoke()
        }
        below?.invoke()
        HandRule(seed = InkRandom.hash(title), color = ink.ink.copy(alpha = .7f))
    }
}

/** The English echo only where the interface isn't written in Latin letters, and only when it says something new. */
fun L10n.showsEnglishEcho(english: String, title: String) =
    language in setOf("zh-Hans", "zh-Hant", "ja", "ko", "th-TH", "hi-IN", "ar", "ru-RU", "uk-UA") && !english.equals(title, ignoreCase = true)

/** A base spirit's heading: its little bottle stands on the right end of the rule, flush with the strengths below. */
@Composable private fun FamilyHeader(family: DrinkFamily, modifier: Modifier) {
    val (english, vessel, color) = familyLooks.getValue(family)
    Box(modifier) {
        MenuSectionHeader(LocalWords.current.tr(family.sourceName), english)
        if (LocalDensity.current.fontScale < 1.5f) Doodle(vessel, color, Modifier.align(Alignment.BottomEnd).offset(x = 6.dp, y = (-2).dp).size(24.dp, 40.dp))
    }
}

/** A cover: a few drinks standing together on a watercolour wash, then the title and how many; a lock while it waits for Plus. */
@Composable private fun CollectionCover(shelf: Shelf, locked: Boolean, onClick: () -> Unit) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    Column(Modifier.width(108.dp).clickable(role = Role.Button, onClick = onClick)
        .semantics(mergeDescendants = true) {
            contentDescription = words.count("{1}，{0} 杯", shelf.count, shelf.title)
            if (locked) stateDescription = words.tr("买断后解锁")
        },
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.size(108.dp, 112.dp).clearAndSetSemantics { }) {
            ColorWash(shelf.wash, InkRandom.hash(shelf.id), Modifier.offset(2.dp, 8.dp).size(100.dp, 92.dp))
            DrinkStack(shelf.cover.map { it.recipe }, Modifier.fillMaxSize(), flushLeading = true)
        }
        Column(Modifier.clearAndSetSemantics { }, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(shelf.title, style = type.item(16f), color = if (shelf.own) ink.accent else ink.ink, maxLines = 1)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                Text(words.count("{0} 杯", shelf.count), style = type.caption(13f), color = ink.inkSoft)
                if (locked) Icon(Icons.Outlined.Lock, null, Modifier.size(11.dp), tint = ink.inkSoft)
            }
        }
    }
}

/**
 * The hero of the menu: one drink drawn large inside a sketched frame, the only frame on the page. ↻ puts the next
 * drink the cabinet makes on the card.
 */
@Composable private fun FeaturedDrinkCard(recipe: Recipe, label: String, frameSeed: Long, swap: (() -> Unit)?, modifier: Modifier, open: () -> Unit) {
    val ink = LocalInk.current
    val words = LocalWords.current
    val stacked = LocalDensity.current.fontScale >= 1.5f
    val name = words.recipeName(recipe)
    Box(modifier.fillMaxWidth().handFrame(frameSeed, ink.ink.copy(alpha = .85f)).clickable(role = Role.Button, onClick = open)
        .semantics(mergeDescendants = true) { contentDescription = "$label: $name. ${words.recipeContent(recipe, recipe.tagline)}" }
        .padding(horizontal = 16.dp, vertical = 18.dp)) {
        Crossfade(recipe, label = "featured") { drink ->
            val art = @Composable { DrinkArtwork(drink, Modifier.size(if (stacked) 80.dp else 112.dp, if (stacked) 112.dp else 156.dp)) }
            // At large text sizes the drawing steps up above the words, which then have the whole width.
            if (stacked) Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { art(); FeaturedWords(drink, label, swap, Modifier.fillMaxWidth()) }
            else Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) { art(); FeaturedWords(drink, label, swap, Modifier.weight(1f)) }
        }
    }
}

@Composable private fun FeaturedWords(recipe: Recipe, label: String, swap: (() -> Unit)?, modifier: Modifier) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    val name = words.recipeName(recipe)
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(label, Modifier.weight(1f), style = type.caption(13f), color = ink.accent)
            if (swap != null) Icon(Icons.Outlined.Autorenew, words.tr("换一杯"), Modifier.clickable(role = Role.Button, onClick = swap).padding(4.dp).size(17.dp), tint = ink.inkSoft)
        }
        Text(name, style = type.title(26f), color = ink.ink)
        if (!name.equals(recipe.nameEn, ignoreCase = true)) Text(recipe.nameEn, style = type.english(17f), color = ink.inkSoft)
        Text(words.recipeContent(recipe, recipe.tagline), Modifier.padding(top = 2.dp), style = type.body(15f), color = ink.ink.copy(alpha = .85f))
        Row(Modifier.padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(words.tr("看配方"), style = type.item(16f), color = ink.ink)
            Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(16.dp), tint = ink.ink)
        }
    }
}

/**
 * A slim note on the menu that leads somewhere: a small drawing, a line, a smaller line and an arrow between two faint
 * rules, so the featured card keeps the page's only frame.
 */
@Composable private fun MenuNote(title: String, detail: String, onClick: () -> Unit, modifier: Modifier = Modifier, art: @Composable () -> Unit) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick)) {
        HandRule(seed = 52, color = ink.inkFaint)
        Row(Modifier.padding(vertical = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            if (LocalDensity.current.fontScale < 1.5f) Box(Modifier.clearAndSetSemantics { }) { art() }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(title, style = type.headline(18f), color = ink.ink)
                Text(detail, style = type.body(14.5f), color = ink.inkSoft)
            }
            Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(18.dp), tint = ink.ink)
        }
        HandRule(seed = 53, color = ink.inkFaint)
    }
}

/** A collection opened from its cover: the page header, then its drinks as printed lines. */
@Composable private fun ShelfPage(shelf: Shelf, catalog: Catalog, onRecipe: (String) -> Unit, onBack: () -> Unit) {
    val ink = LocalInk.current
    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 40.dp)) {
        item("back") { IconButton(onClick = onBack, Modifier.padding(start = 8.dp, top = 4.dp)) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = ink.ink) } }
        item("header") {
            Column {
                PageHeader(shelf.title, shelf.english, shelf.note.ifEmpty { null }, Modifier.padding(start = 22.dp, end = 22.dp, bottom = 18.dp))
                HandRule(Modifier.padding(horizontal = 22.dp), seed = InkRandom.hash(shelf.id), color = ink.ink.copy(alpha = .7f))
            }
        }
        menuLines(shelf.drinks, catalog, onRecipe)
    }
}

/** The alcohol-free collection before Plus: the paywall in place of the page, once Play has said what this account owns. */
@Composable private fun LockedShelf(plus: PlusStore, checked: Boolean, catalog: Catalog, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        IconButton(onClick = onBack, Modifier.padding(start = 8.dp, top = 4.dp)) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = LocalInk.current.ink) }
        if (checked) PlusPaywall(PlusReason.AlcoholFree, plus, catalog, Modifier.weight(1f), onDone = onBack)
        else Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = LocalInk.current.ink, strokeWidth = 2.dp) }
    }
}

/** Page header: a large title, its English echo and one line of explanation. */
@Composable fun PageHeader(title: String, english: String?, note: String?, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    Column(modifier.padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.Bottom) {
            Text(title, Modifier.alignByBaseline().semantics { heading() }, style = type.display(34f), color = ink.ink)
            if (english != null && words.showsEnglishEcho(english, title)) Text(english, Modifier.alignByBaseline().clearAndSetSemantics { },
                style = type.english(22f), color = ink.inkSoft)
        }
        note?.let { Text(it, style = if (words.language in InkType.latinLanguages) type.english(18f) else type.body(15f), color = ink.inkSoft) }
    }
}
