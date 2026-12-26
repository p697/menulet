@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Search
import com.ziweiliu.xiaojiudan.ui.coast.*
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.billing.PlusStore
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.PaintShelf
import java.time.LocalDate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** iOS `MenuScreen.fewReady`: below this many drinks tonight's list and the cabinet suggest the next bottle. */
internal const val FEW_READY = 5
private const val OWN_WASH = "#D2452F"
private const val FAVORITES = "favorites"

/** What a collection's page adds to the core collections: the English echo, as iOS `MenuCollection`. */
private val collectionEchoes = mapOf(
    MenuCollection.starter to "First pours", MenuCollection.cornerStore to "Corner store", MenuCollection.party to "For a crowd",
    MenuCollection.house to "House specials", MenuCollection.classics to "The classics", MenuCollection.gentle to "Low & light",
    MenuCollection.afterDinner to "After dinner", MenuCollection.winter to "Winter nights", MenuCollection.alcoholFree to "Zero-proof",
)

internal val familyLooks = mapOf(
    DrinkFamily.gin to Triple("Gin", VesselShape.tallBottle, "#6FA08E"), DrinkFamily.vodka to Triple("Vodka", VesselShape.slimBottle, "#E4ECEF"),
    DrinkFamily.rum to Triple("Rum", VesselShape.roundBottle, "#D8B47A"), DrinkFamily.whiskey to Triple("Whisky", VesselShape.squareBottle, "#C7843A"),
    DrinkFamily.agave to Triple("Agave", VesselShape.squatBottle, "#E2C66A"), DrinkFamily.brandy to Triple("Brandy", VesselShape.roundBottle, "#A8602E"),
    DrinkFamily.aperitif to Triple("Spritz & Aperitivo", VesselShape.wineBottle, "#C8102E"), DrinkFamily.liqueur to Triple("Liqueurs", VesselShape.syrupBottle, "#7A1538"),
    DrinkFamily.other to Triple("More", VesselShape.smallBottle, "#CFE8C9"),
)

/** The menu as iOS orders it: makeable first, then one short, then the rest; the drinks people know by name first. */
private fun menuOrder(catalog: Catalog) = compareBy<DrinkSummary> { minOf(it.neededCount, 2) }
    .thenBy { catalog.famousRank(it.recipe.cocktailID) }.thenBy { it.recipe.difficulty }.thenBy { it.id }

/** The menu for the cabinet at hand, shared by the first page, the card and the lists behind it (iOS `MenuScreen.Model`). */
internal class HomeMenu(private val menu: MenuBuilder.Menu, private val catalog: Catalog) {
    private val order = menuOrder(catalog)
    val ready get() = menu.ready
    val almost get() = menu.almost
    val drinks = menu.all.sortedWith(order)
    /** The drinks kept off the menu too. */
    val everything = if (menu.nonAlcoholic.isEmpty()) drinks else (drinks + menu.nonAlcoholic).sortedWith(order)
    private val byID = everything.associateBy { it.id }
    fun recipe(id: String): Recipe? = byID[id]?.recipe

    /** The first page's drinks, a different one leading each day. Only what this menu has. */
    val front: List<Recipe> = run {
        val painted = FRONT.mapNotNull(::recipe).filter(PaintShelf::has).ifEmpty { drinks.map { it.recipe }.filter(PaintShelf::has).take(24) }
        if (painted.isEmpty()) painted else {
            val lead = Math.floorMod(MenuBuilder.dayNumber(LocalDate.now()), painted.size.toLong()).toInt()
            painted.drop(lead) + painted.take(lead)
        }
    }

    private companion object {
        /** Drinks people know, painted by hand, that a first page can carry on their own. */
        val FRONT = listOf("new_york_sour", "bramble", "whiskey_sour", "mai_tai", "blue_hawaii", "tom_collins", "pisco_sour", "jungle_bird",
            "irish_coffee", "hurricane", "appletini", "americano", "singapore_sling", "white_russian", "swimming_pool", "strawberry_daiquiri",
            "penicillin", "dark_n_stormy", "pina_colada", "hugo_spritz", "bloody_mary", "rusty_nail", "sangria", "bywater")
    }
}

@Composable internal fun rememberHomeMenu(catalog: Catalog, state: AppState): HomeMenu =
    remember(catalog, state.cabinet, state.preferredVersions, state.settings.showNonAlcoholic) {
        HomeMenu(MenuBuilder(catalog).menu(Pantry(state.cabinetIngredientIDs), preferred = state.preferredVersions.associate { it.cocktail to it.recipe },
            includesNonAlcoholic = state.settings.showNonAlcoholic, separatePersonal = true), catalog)
    }

/** The lists behind the first page and the card: `tonight`, `favorites`, or one of the collections by name. */
internal object MenuShelf { const val TONIGHT = "tonight"; const val FAVORITES = "favorites" }

@Composable internal fun ShelfPage(id: String, menu: HomeMenu, catalog: Catalog, state: AppState, plus: PlusStore, onRecipe: (String) -> Unit, onBack: () -> Unit,
    onCabinet: () -> Unit, onNextBottle: () -> Unit, onSearch: () -> Unit, onWrite: () -> Unit) {
    val words = LocalWords.current
    val plusState by plus.state.collectAsStateWithLifecycle()
    val collection = MenuCollection.entries.firstOrNull { it.name == id }
    if (collection != null && PlusAccess.locks(collection, plusState.hasPlus)) { LockedShelf(plus, plusState.checkedEntitlements, catalog, onBack); return }
    val ink = LocalInk.current
    val drinks = remember(id, menu, state.favorites) {
        when {
            id == MenuShelf.FAVORITES -> {
                val favorites = state.favoriteRecipeIDs.mapNotNull(catalog::recipe).associateBy(Recipe::colourKey)
                val builder = MenuBuilder(catalog)
                val pantry = Pantry(state.cabinetIngredientIDs)
                menu.everything.mapNotNull { value ->
                    favorites[value.recipe.colourKey]?.let { if (it.id == value.id) value else builder.summary(it, pantry) }
                }
            }
            // Water alone makes nothing: an empty cabinet is asked what is in it instead.
            collection == null -> menu.ready.ifEmpty { if (state.cabinet.isEmpty()) emptyList() else menu.almost }.sortedBy { it.usesSubstitute }
            collection == MenuCollection.alcoholFree -> menu.everything.filter { collection.contains(it, catalog) }
            else -> menu.drinks.filter { collection.contains(it, catalog) }.take(8)
        }
    }
    val tonight = id != MenuShelf.FAVORITES && collection == null
    val title = when { id == MenuShelf.FAVORITES -> "我的收藏"; collection != null -> collection.sourceTitle; menu.ready.isEmpty() && drinks.isNotEmpty() -> "只差一样"; else -> "今晚能调" }
    val echo = when { id == MenuShelf.FAVORITES -> "Favorites"; collection != null -> collectionEchoes.getValue(collection); menu.ready.isEmpty() && drinks.isNotEmpty() -> "One bottle away"; else -> "Tonight" }
    val note = when { id == MenuShelf.FAVORITES -> "收藏过的酒都在这儿，想喝了随时来翻。"; collection != null -> collection.sourceNote; else -> null }
    val nextBottle by produceState<Pair<BottleSuggestion, Ingredient>?>(null, tonight, catalog, state.cabinet, state.shoppingList, menu) {
        value = if (!tonight || state.cabinet.isEmpty() || menu.ready.size >= FEW_READY) null else withContext(Dispatchers.Default) {
            val listed = state.shoppingList.map { it.ingredient }.toSet()
            NextBottleAdvisor(catalog).suggestions(Pantry(state.cabinetIngredientIDs), limit = 3, includesNonAlcoholic = state.settings.showNonAlcoholic)
                .firstOrNull { it.ingredient !in listed && it.unlocks.isNotEmpty() }?.let { s -> catalog[s.ingredient]?.let { s to it } }
        }
    }
    val asks = tonight && state.cabinet.isEmpty()
    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 40.dp)) {
        item("back") { IconButton(onClick = onBack, Modifier.padding(start = 8.dp, top = 4.dp)) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = ink.ink) } }
        item("header") {
            Column {
                PageHeader(words.tr(title), echo, note?.let(words::tr), Modifier.padding(start = 22.dp, end = 22.dp, bottom = 18.dp))
                // A note below brings its own rule.
                if (!asks && nextBottle == null) HandRule(Modifier.padding(horizontal = 22.dp), seed = InkRandom.hash(id), color = ink.ink.copy(alpha = .7f))
            }
        }
        if (asks) item("cabinet") {
            MenuNote(words.tr("家里有哪些酒？"), words.tr("选好酒柜，看看今晚能调什么。"), onCabinet, Modifier.padding(horizontal = 22.dp)) {
                CoastImage("i0.webp", Modifier.size(38.dp, 60.dp), sample = 2)
            }
        }
        nextBottle?.let { (suggestion, ingredient) -> item("bottle") {
            val names = suggestion.unlocks.take(3).joinToString(words.listSeparator) { words.recipeName(it) } + if (suggestion.unlocks.size > 3) "…" else ""
            MenuNote(words.count("买{1}，能多调 {0} 杯", suggestion.unlocks.size, words.ingredientName(ingredient)), names, onNextBottle,
                Modifier.padding(horizontal = 22.dp)) { BottleArtwork(ingredient, Modifier.size(28.dp, 46.dp)) }
        } }
        if (id == MenuShelf.FAVORITES) item("ways") {
            Row(Modifier.padding(horizontal = 10.dp, vertical = 6.dp)) {
                InkButton(words.tr("写配方"), onWrite, kind = InkButtonKind.Quiet, icon = Icons.Outlined.Add)
                if (drinks.isEmpty()) InkButton(words.tr("找一杯"), onSearch, kind = InkButtonKind.Quiet, icon = Icons.Outlined.Search)
            }
        }
        menuLines(drinks, catalog, onRecipe)
    }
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
        .semantics(mergeDescendants = true) { contentDescription = "${words.recipeName(recipe)}, $status, ${drink.strength.text(words)}. ${names.joinToString(words.listSeparator) { it.first }}" }
        .padding(vertical = 10.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        if (LocalDensity.current.fontScale < 1.5f) FolioDrink(recipe, Modifier.marginArt(), small = true)
        Column(Modifier.weight(1f).clearAndSetSemantics { }, verticalArrangement = Arrangement.spacedBy(5.dp)) {
            MenuNameLine(words.recipeName(recipe), recipe.nameEn, drink.strength.compact, ticked = drink.canMake)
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
@Composable fun MenuNameLine(name: String, english: String, percent: String, ticked: Boolean = false) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val showEnglish = english.isNotEmpty() && !name.equals(english, ignoreCase = true)
    Layout({
        Row(verticalAlignment = Alignment.Bottom) {
            Text(name, Modifier.alignByBaseline(), style = type.item(), color = ink.ink)
            if (ticked) HandCheck(Modifier.padding(start = 4.dp, end = 3.dp, bottom = 3.dp).size(13.dp), ink.ink)
        }
        Text(percent, style = type.hand(20f), color = ink.ink, maxLines = 1, softWrap = false)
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
