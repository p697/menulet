@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.ContentPaste
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.platform.LanguageController
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import com.ziweiliu.xiaojiudan.ui.coast.CoastImage
import com.ziweiliu.xiaojiudan.ui.coast.LocalWatercolor
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Locale

/** A titled shelf of the picker: the common things people actually have at home (iOS `PickerGroup.defaultGroups`). */
private class PickerShelf(val title: String, val english: String, val ids: List<String>)

private fun pickerShelves(eastAsia: Boolean): List<PickerShelf> = if (!eastAsia) listOf(
    // Fresh limes and lemons rather than juice: they give their juice too, and are what an American kitchen has.
    PickerShelf(ShelfTier.Spirits.title, ShelfTier.Spirits.english, listOf("gin", "vodka", "white_rum", "dark_rum", "whiskey", "bourbon", "rye_whiskey", "scotch", "tequila", "mezcal", "brandy")),
    PickerShelf(ShelfTier.LiqueursAndWine.title, ShelfTier.LiqueursAndWine.english, listOf("campari", "aperol", "sweet_vermouth", "dry_vermouth", "prosecco", "triple_sec",
        "coffee_liqueur", "irish_cream", "amaretto", "elderflower_liqueur", "maraschino_liqueur", "peach_schnapps", "angostura_bitters", "orange_bitters")),
    PickerShelf(ShelfTier.Mixers.title, ShelfTier.Mixers.english, listOf("soda_water", "tonic_water", "cola", "lemon_lime_soda", "ginger_ale", "ginger_beer", "orange_juice",
        "cranberry_juice", "pineapple_juice", "grapefruit_juice", "simple_syrup", "grenadine", "agave_syrup")),
    PickerShelf(ShelfTier.FridgeAndPantry.title, ShelfTier.FridgeAndPantry.english, listOf("lime", "lemon", "mint", "egg", "cream", "cocktail_cherry", "honey", "sugar", "salt",
        "espresso", "coconut_cream")),
) else listOf(
    PickerShelf("基酒", "Spirits", listOf("gin", "vodka", "white_rum", "dark_rum", "whiskey", "bourbon", "scotch", "tequila", "brandy", "baijiu")),
    PickerShelf("利口酒、味美思和苦精", "Liqueurs & bitters", listOf("campari", "aperol", "sweet_vermouth", "dry_vermouth", "triple_sec", "coffee_liqueur", "irish_cream",
        "amaretto", "peach_schnapps", "elderflower_liqueur", "umeshu", "angostura_bitters")),
    PickerShelf("汽水", "Sodas", listOf("soda_water", "tonic_water", "cola", "lemon_lime_soda", "ginger_ale", "ginger_beer")),
    PickerShelf("果汁与水果", "Juice & fruit", listOf("lime_juice", "lemon_juice", "orange_juice", "pineapple_juice", "grapefruit_juice", "cranberry_juice", "apple_juice", "white_peach")),
    PickerShelf("便利店饮品", "From the corner store", listOf("vitamin_c_drink", "jasmine_tea", "oolong_tea", "green_tea", "lemon_tea", "yakult", "coconut_water", "milk")),
    PickerShelf("其他", "Pantry & more", listOf("simple_syrup", "grenadine", "honey", "sugar", "cream", "coconut_cream", "espresso", "mint", "egg", "salt")),
)

/** A quick start: what a well-known drink needs, circled in one tap (iOS `PickerPreset.defaults`). */
private fun pickerPresets(eastAsia: Boolean): List<Pair<String, List<String>>> {
    val lime = if (eastAsia) "lime_juice" else "lime"
    return listOf("gin_tonic" to listOf("gin", "tonic_water"), "whisky_highball" to listOf("whiskey", "soda_water"),
        "cuba_libre" to listOf("white_rum", lime, "cola"),
        if (eastAsia) "jasmine_breeze" to listOf("vodka", "vitamin_c_drink", "jasmine_tea") else "moscow_mule" to listOf("vodka", "ginger_beer", lime))
}

private const val RESULT_LIMIT = 60

/**
 * "添加到酒柜" in iOS's shape (`IngredientPickerScreen`): a search over every ingredient, a quick start for a cabinet just
 * starting out, then the common things on their shelves as bottles to circle. Unlike iOS this page only adds: what is
 * already home stays circled, and tapping it opens its brands, as before.
 */
@Composable fun IngredientPicker(catalog: Catalog, state: AppState, model: MenuletViewModel, onBack: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val context = LocalContext.current
    var query by rememberSaveable { mutableStateOf("") }
    var selected by rememberSaveable { mutableStateOf(listOf<String>()) }
    var custom by rememberSaveable { mutableStateOf(false) }
    var customName by rememberSaveable { mutableStateOf("") }
    var customDraft by rememberSaveable { mutableStateOf<String?>(null) }
    var brandID by rememberSaveable { mutableStateOf<String?>(null) }
    var paste by rememberSaveable { mutableStateOf(false) }
    var discard by rememberSaveable { mutableStateOf(false) }
    val save = rememberCabinetSave(model, onBack)
    val owned = state.cabinetIngredientIDs
    val pending = selected.filter { it !in owned }.toSet()
    val close = { if (!save.saving) { if (pending.isNotEmpty()) discard = true else onBack() } }
    BackHandler { close() }
    val eastAsia = remember(context) { Market.isEastAsia(LanguageController.systemLanguageTags(context).firstOrNull()?.let { Locale.forLanguageTag(it).country }) }
    val shelves = remember(eastAsia, catalog) { pickerShelves(eastAsia).map { shelf -> shelf to shelf.ids.mapNotNull(catalog::ingredient) }.filter { it.second.isNotEmpty() } }
    val presets = remember(eastAsia, catalog) { pickerPresets(eastAsia).mapNotNull { (drink, ids) -> catalog.recipe(drink)?.let { it to ids.filter { id -> catalog[id] != null } } } }
    val shelved = remember(shelves) { shelves.flatMap { (shelf, _) -> shelf.ids }.toSet() }
    // Anything circled or at home that no shelf shows: kept in view on its own shelf, by kind then name.
    val extras = remember(owned, pending, shelved, catalog, words) {
        (owned + pending - shelved).mapNotNull(catalog::ingredient).filter { it.id !in Catalog.stapleIDs }
            .sortedWith(compareBy({ IngredientKind.entries.indexOf(it.kind) }, { words.ingredientName(it) }))
    }
    val searchTerms = remember(catalog, words) {
        val products = catalog.products.groupBy { it.ingredient }
        catalog.ingredients.values.filter { it.id !in Catalog.stapleIDs }.associate { ingredient -> ingredient.id to
            (listOf(words.ingredientName(ingredient), ingredient.nameEn) + ingredient.aliases +
                products[ingredient.id].orEmpty().flatMap { listOf(it.brand, it.brandEn) + it.keywords }).map(L10n::searchKey)
        }
    }
    val term = L10n.searchKey(query)
    val found = remember(term, searchTerms, catalog, words) {
        if (term.isEmpty()) emptyList() else searchTerms.filter { (_, names) -> names.any { term in it } }.keys.mapNotNull(catalog::ingredient)
            .sortedWith(compareBy({ ingredient -> if (searchTerms[ingredient.id].orEmpty().any { it == term }) 0 else 1 }, { L10n.searchKey(words.ingredientName(it)) }))
    }
    // How many drinks the cabinet would make with what is circled, and what each quick start would add: off the main thread.
    val tally by produceState(Pair(0, emptyList<Int>()), owned, pending, presets, catalog, state.settings.showNonAlcoholic) {
        value = withContext(Dispatchers.Default) {
            val matcher = Matcher(catalog)
            fun makes(ids: Set<String>) = matcher.matchAll(Pantry(ids)).filter { it.canMake && (state.settings.showNonAlcoholic || !it.recipe.isNonAlcoholic) }
                .map { it.recipe.cocktailID }.toSet().size
            val now = makes(owned + pending)
            (if (pending.isEmpty()) 0 else now) to presets.map { (_, ids) -> makes(owned + pending + ids) - now }
        }
    }
    fun toggle(ingredient: Ingredient) {
        if (save.saving) return
        if (ingredient.id in owned) brandID = ingredient.id else selected = if (ingredient.id in selected) selected - ingredient.id else selected + ingredient.id
    }
    fun editCustom(ingredient: Ingredient) {
        customDraft = state.customIngredients.firstOrNull { it.id == ingredient.id }?.let { StorageJson.format.encodeToString(CustomIngredientRecord.serializer(), it) }
    }
    val tile = @Composable { ingredient: Ingredient ->
        PickerTile(ingredient, ingredient.id in owned, ingredient.id in pending, { toggle(ingredient) }, if (ingredient.isCustom) ({ editCustom(ingredient) }) else null)
    }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = close) { Icon(Icons.Outlined.Close, tr("返回"), tint = ink.ink) }
            Spacer(Modifier.weight(1f))
            IconButton(enabled = !save.saving, onClick = { paste = true }) { Icon(Icons.Outlined.ContentPaste, tr("粘贴酒柜清单"), tint = ink.ink) }
        }
        LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(start = 22.dp, end = 22.dp, bottom = 24.dp)) {
            item("header") {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    PageHeader(words.tr("添加到酒柜"), null, null, Modifier.weight(1f))
                    Text(tr("清空"), Modifier.alpha(if (pending.isEmpty()) .45f else 1f).clickable(enabled = pending.isNotEmpty() && !save.saving) { selected = emptyList() }
                        .heightIn(min = 44.dp).padding(horizontal = 6.dp, vertical = 12.dp), style = type.item(15f), color = ink.inkSoft)
                }
                InkTextField(query, { query = it.take(500) }, words.tr("搜索全部材料，比如「青柠」"), Modifier.padding(top = 16.dp).testTag("cabinet.picker.search"),
                    enabled = !save.saving, singleLine = true)
            }
            if (term.isNotEmpty()) {
                if (found.isEmpty()) item("not-found") {
                    Column(Modifier.fillMaxWidth().padding(top = 48.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
                        Text(words.tr("材料库里还没有「{0}」", query.trim()), style = type.headline(18f), color = ink.ink, textAlign = TextAlign.Center)
                        Text(words.tr("换个叫法试试，比如写品类而不是品牌。"), style = type.body(15f), color = ink.inkSoft, textAlign = TextAlign.Center)
                        InkButton(words.tr("添加「{0}」", query.trim()), { customName = query.trim(); custom = true }, kind = InkButtonKind.Secondary)
                    }
                } else {
                    item("found") {
                        val shown = minOf(found.size, RESULT_LIMIT)
                        Text(words.count(if (found.size > shown) "材料库里找到 {0} 多样" else "材料库里找到 {0} 样", shown), Modifier.padding(top = 22.dp, bottom = 10.dp),
                            style = type.caption(14f), color = ink.inkSoft)
                    }
                    pickerGrid("found", found.take(RESULT_LIMIT), tile)
                    item("not-these") {
                        PickerLink(words.tr("都不是？"), words.tr("添加「{0}」", query.trim()), Modifier.padding(top = 30.dp)) { customName = query.trim(); custom = true }
                    }
                }
            } else {
                if (presets.isNotEmpty()) {
                    item("quick-start") {
                        MenuSectionHeader(words.tr("快速开始"), "Quick start", Modifier.padding(top = 26.dp))
                        Text(words.tr("圈上后，留下家里有的材料。"), Modifier.padding(top = 12.dp, bottom = 8.dp), style = type.body(15f), color = ink.inkSoft)
                    }
                    items(presets.chunked(2), key = { row -> "preset-${row.first().first.id}" }) { row ->
                        Row(Modifier.padding(vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            row.forEach { (drink, ids) ->
                                val index = presets.indexOfFirst { it.first.id == drink.id }
                                PresetCard(drink, ids.mapNotNull(catalog::ingredient), tally.second.getOrElse(index) { 0 }, ids.all { it in owned || it in pending }, Modifier.weight(1f)) {
                                    if (!save.saving) selected = (selected + ids.filter { it !in owned }).distinct()
                                }
                            }
                            if (row.size == 1) Spacer(Modifier.weight(1f))
                        }
                    }
                    item("paste-link") { PickerLink(words.tr("在别的 App 里记过？"), words.tr("粘贴酒柜清单"), Modifier.padding(top = 18.dp)) { paste = true } }
                }
                if (extras.isNotEmpty()) {
                    item("extras") { MenuSectionHeader(words.tr("家里还有"), "Also at home", Modifier.padding(top = 26.dp, bottom = 10.dp)) }
                    pickerGrid("extras", extras, tile)
                }
                shelves.forEach { (shelf, ingredients) ->
                    item("shelf-${shelf.title}") { MenuSectionHeader(words.tr(shelf.title), shelf.english, Modifier.padding(top = 26.dp, bottom = 10.dp)) }
                    pickerGrid(shelf.title, ingredients, tile)
                }
                item("custom") { PickerLink(words.tr("没看到你家那瓶？"), words.tr("自己添一样"), Modifier.padding(top = 36.dp)) { customName = ""; custom = true } }
            }
        }
        Row(Modifier.fillMaxWidth().paperFade(ink).navigationBarsPadding().padding(start = 22.dp, end = 22.dp, top = 10.dp, bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            PickerTally(pending.size, tally.first, Modifier.weight(1f))
            InkButton(if (save.saving) words.tr("保存中…") else words.tr("放进酒柜"), {
                val ids = pending.toSet()
                save.submit { update { old ->
                    require(ids.none { it.startsWith("custom_") && old.customIngredients.none { ingredient -> ingredient.id == it } })
                    old.copy(cabinet = old.cabinet + ids.filter { it !in old.cabinetIngredientIDs }.map { CabinetItem(it) },
                        shoppingList = old.shoppingList.filterNot { it.ingredient in ids })
                } }
            }, Modifier.testTag("cabinet.picker.save"), if (pending.isEmpty()) InkButtonKind.Secondary else InkButtonKind.Primary, enabled = pending.isNotEmpty() && !save.saving)
        }
    }
    if (discard) CabinetDiscardDialog(onDiscard = onBack, onKeep = { discard = false })
    if (paste) CabinetPasteEditor(catalog, model, onDismiss = { paste = false })
    if (custom) CabinetCustomIngredientEditor(catalog, state, model, suggestedName = customName, onDismiss = { custom = false })
    customDraft?.let { encoded -> val record = remember(encoded) { StorageJson.format.decodeFromString(CustomIngredientRecord.serializer(), encoded) }
        CabinetCustomIngredientEditor(catalog, state, model, record, onDismiss = { customDraft = null }, onDeleted = { customDraft = null; selected = selected - record.id }) }
    brandID?.let(catalog::ingredient)?.let { ingredient -> CabinetBrandEditor(ingredient, catalog, state, model) { brandID = null } }
}

/** Ingredients four to a row, as bottles to circle. */
private fun androidx.compose.foundation.lazy.LazyListScope.pickerGrid(key: String, ingredients: List<Ingredient>, tile: @Composable (Ingredient) -> Unit) {
    items(ingredients.chunked(4), key = { row -> "$key-${row.first().id}" }) { row ->
        Row(Modifier.padding(vertical = 7.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            row.forEach { Box(Modifier.weight(1f)) { tile(it) } }
            repeat(4 - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

/**
 * One bottle: tapping circles it in vermilion, like marking a menu with a pen. What is already at home stays circled in
 * ink and opens its brands; a custom ingredient can be edited by holding it.
 */
@Composable private fun PickerTile(ingredient: Ingredient, owned: Boolean, picked: Boolean, onClick: () -> Unit, onEdit: (() -> Unit)?) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val name = words.ingredientName(ingredient)
    val circle by animateFloatAsState(if (owned || picked) 1f else 0f, tween(350), label = "picked")
    Column(Modifier.fillMaxWidth().combinedClickable(role = Role.Button, onClick = onClick, onLongClick = onEdit)
        .semantics(mergeDescendants = true) {
            if (owned) stateDescription = words.tr("已在酒柜")
            selected = owned || picked
        }, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Box(Modifier.size(76.dp, 94.dp).clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
            HandCircle(Modifier.size(66.dp, 90.dp), circle, if (owned) ink.inkSoft else ink.accent, InkRandom.hash(ingredient.id))
            val motif = CoastArt.objectArt(ingredient.id)
            if (motif != null && !LocalWatercolor.current) CoastImage(motif, Modifier.size(70.dp))
            else BottleArtwork(ingredient, Modifier.size(42.dp, 70.dp))
        }
        Text(name, style = LocalInkType.current.item(15f), color = if (owned || picked) ink.ink else ink.ink.copy(alpha = .72f),
            textAlign = TextAlign.Center, maxLines = 2)
    }
}

/** A quick-start card: its drink, what it needs, and how many more drinks it would add. */
@Composable private fun PresetCard(drink: Recipe, ingredients: List<Ingredient>, gain: Int, circled: Boolean, modifier: Modifier, add: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val circle by animateFloatAsState(if (circled) 1f else 0f, tween(350), label = "preset")
    Column(modifier.clickable(role = Role.Button, onClick = add).semantics(mergeDescendants = true) { selected = circled },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Box(Modifier.size(84.dp).clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
            HandCircle(Modifier.matchParentSize(), circle, ink.accent, InkRandom.hash(drink.id))
            FolioDrink(drink, Modifier.size(82.dp), small = true)
        }
        Text(words.recipeName(drink), style = type.item(16f), color = ink.ink, textAlign = TextAlign.Center)
        Text(ingredients.joinToString(words.listSeparator) { words.ingredientName(it) }, style = type.caption(13f), color = ink.inkSoft, textAlign = TextAlign.Center)
        Box(Modifier.heightIn(min = 28.dp), contentAlignment = Alignment.Center) {
            when {
                gain > 0 -> CountLine(words.count("多调 {0} 杯", gain), gain, ink.accent)
                circled -> Text(words.tr("已圈上"), style = type.caption(13f), color = ink.inkSoft)
            }
        }
    }
}

/** A sentence with its number written by hand, as iOS `CountText`. */
@Composable private fun CountLine(text: String, count: Int, color: androidx.compose.ui.graphics.Color, size: Float = 20f) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val number = "$count"
    val at = text.indexOf(number)
    Text(buildAnnotatedString {
        if (at < 0) append(text) else {
            append(text.substring(0, at))
            withStyle(type.hand(size).toSpanStyle().copy(color = color)) { append(number) }
            append(text.substring(at + number.length))
        }
    }, style = type.caption(14f), color = ink.inkSoft)
}

/** "圈了 3 样 · 能调 4 杯", with gentler words while nothing is circled or nothing can be made yet. */
@Composable private fun PickerTally(count: Int, drinks: Int, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    if (count == 0) Text(words.tr("圈几样你家有的"), modifier, style = type.item(16f), color = ink.inkSoft)
    else Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        CountLine(words.count("圈了 {0} 样", count), count, ink.ink, 27f)
        Text(" · ", style = type.item(16f), color = ink.inkSoft)
        if (drinks == 0) Text(words.tr("还调不出"), style = type.item(16f), color = ink.inkSoft)
        else CountLine(words.count("能调 {0} 杯", drinks), drinks, ink.accent, 27f)
    }
}

/** "没看到你家那瓶？ 自己添一样": a quiet question and the way to act on it. */
@Composable private fun PickerLink(question: String, action: String, modifier: Modifier, onClick: () -> Unit) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
        Text(question, style = type.body(15f), color = ink.inkSoft)
        Column(Modifier.clickable(role = Role.Button, onClick = onClick).heightIn(min = 44.dp).padding(horizontal = 8.dp).width(IntrinsicSize.Max),
            verticalArrangement = Arrangement.Center) {
            Text(action, style = type.item(16f), color = ink.ink)
            HandRule(seed = 404, color = ink.inkSoft)
        }
    }
}
