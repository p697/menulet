@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package com.ziweiliu.xiaojiudan.ui

import android.content.Intent
import android.os.Build
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.paint.PigmentPress
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.ink.BalancedText
import com.ziweiliu.xiaojiudan.ui.ink.*
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import java.time.Instant
import kotlin.math.min

fun menuId(menu: JsonObject) = menu["id"]?.jsonPrimitive?.content.orEmpty()
fun menuRecipes(menu: JsonObject): List<Recipe> = runCatching { MenuDocument.decode(menu).menu.drinks.map { it.snapshot.recipe } }.getOrDefault(emptyList())
/** iOS `DefaultDrinkMenus`: stable IDs and source-language copy, translated on display. */
private class StarterMenu(val id: String, val title: String, val subtitle: String, val recipes: List<String>)
private val legacyStarters = listOf(
    StarterMenu("DC27A301-6373-4E04-983D-38A8A0B2D101", "不用摇壶，也能开吧", "加冰、倒入、轻轻一搅，五杯轻松上手。", listOf("gin_tonic", "whisky_highball", "screwdriver", "cuba_libre", "garibaldi")),
    StarterMenu("DC27A301-6373-4E04-983D-38A8A0B2D102", "可乐开派对", "一瓶可乐，五种相聚的味道。", listOf("cuba_libre", "whisky_cola", "kalimotxo", "batanga", "roy_rogers")),
    StarterMenu("DC27A301-6373-4E04-983D-38A8A0B2D103", "酒吧经典五杯", "从清爽酸甜到醇厚微苦，把经典带回家。", listOf("margarita", "negroni", "daiquiri", "whiskey_sour", "espresso_martini"))
)
private val starterMenus = listOf(
    StarterMenu(legacyStarters[0].id, "海边的午后", "An afternoon by the sea", listOf("spritz", "mojito", "tequila_sunrise", "gin_tonic", "daiquiri")),
    StarterMenu(legacyStarters[1].id, "晚餐之后", "After dinner", listOf("negroni", "espresso_martini", "ramos_gin_fizz", "old_fashioned")),
    StarterMenu(legacyStarters[2].id, "无酒精", "Zero proof", listOf("shirley_temple", "virgin_mojito", "lemon_mint", "half_and_half", "agua_de_jamaica", "espresso_tonic")),
)
/** Every initial copy predates user edits; the offsets keep the curated order without pinning samples above the user's own menus. */
private val StarterMenu.initialRevision: Instant get() = Instant.ofEpochSecond((3 - starterMenus.indexOf(this)).toLong())
/** A sample as it was seeded: it belongs to no evening of the reader's. */
internal val DrinkMenu.isUneditedStarter: Boolean get() = starterMenus.any { it.id == id && it.initialRevision == DrinkMenu.instant(modifiedAt) }
private val starterPrints = listOf(MenuPosterStyle.dusk, MenuPosterStyle.group, MenuPosterStyle.swatch)

/** Upgrade only the *appearance* of pristine samples. Keep stored IDs, text, ingredients and snapshots. */
internal fun DrinkMenu.onDisplay(): DrinkMenu {
    if (shownPosterStyle.isPrint || design != null || isPinned || isArchived) return this
    val preset = starterMenus.indexOfFirst { it.id == id && it.initialRevision == DrinkMenu.instant(modifiedAt) }
    if (preset < 0) return this
    val source = listOf(starterMenus[preset], legacyStarters[preset]).firstOrNull {
        it.title == title && it.recipes == drinks.map { drink -> drink.snapshot.recipe.id }
    } ?: return this
    if (subtitle.isNotEmpty() && subtitle != source.subtitle) return this
    return withPosterStyle(starterPrints[preset]).copy(showsDescriptions = false)
}

/** A card retains its illustration when pinned, reordered, or moved between the shelf and guest view. */
internal val DrinkMenu.coverArt: String get() {
    val index = when (starterMenus.indexOfFirst { it.id == id }) {
        0 -> 1
        1 -> 2
        2 -> 0
        else -> id.hashCode().mod(4)
    }
    return "post$index.webp"
}

fun defaultMenus(catalog: Catalog, now: Instant = Instant.now()): List<JsonObject> = starterMenus.map { preset ->
    val initial = DrinkMenu.create(preset.title, now).withPosterStyle(starterPrints[starterMenus.indexOf(preset)]).copy(id = preset.id, subtitle = preset.subtitle, modifiedAt = JsonPrimitive(preset.initialRevision.toString()))
    MenuDocument.create(preset.recipes.mapNotNull(catalog::recipe).fold(initial) { menu, recipe -> menu.adding(recipe, catalog) }).encode()
}
/** Untouched starters read in the current language and, like iOS, show their line instead of the 1970 revision as a date. */
internal fun displayedMenu(menu: DrinkMenu, json: JsonObject, words: L10n): DrinkMenu {
    val preset = (starterMenus + legacyStarters).firstOrNull { it.id == menu.id && it.title == menu.title }
    return if (preset != null && json["androidTitleEdited"]?.jsonPrimitive?.booleanOrNull != true) menu.copy(title = words.tr(preset.title), subtitle = words.tr(preset.subtitle)) else menu
}

/**
 * "酒单" (iOS `DrinkMenuLibrary`): the menus as printed posters on a shelf. The menu in use (pinned, else the latest
 * edited) leads beside its cover with "给朋友点酒"; every cover opens its poster in one tap; archived menus wait at the foot.
 */
@Composable fun MenusScreen(catalog: Catalog, state: AppState, model: MenuletViewModel, initialMenu: String, onCabinet: () -> Unit, onOpen: (String) -> Unit, onOrder: (String) -> Unit, onDrink: (RecipeSnapshot) -> Unit, onPaper: (DrinkMenu.Paper?) -> Unit = {}) {
    var shelf by rememberSaveable { mutableStateOf(false) }
    var archived by rememberSaveable { mutableStateOf(false) }
    var create by remember { mutableStateOf(false) }
    var name by rememberSaveable { mutableStateOf("") }
    var deleting by remember { mutableStateOf<DrinkMenu?>(null) }
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val content by model.content.collectAsStateWithLifecycle()
    val programs = content.bundle?.programs.orEmpty()
    var selected by rememberSaveable { mutableStateOf(initialMenu.takeIf(String::isNotBlank)) }
    var generating by rememberSaveable { mutableStateOf<String?>(null) }
    val saves by model.saves.collectAsStateWithLifecycle()
    LaunchedEffect(generating, saves, state.drinkMenus) {
        val id = generating ?: return@LaunchedEffect
        val key = "menu-from-bar-$id"
        when (saves[key]) {
            com.ziweiliu.xiaojiudan.SaveStatus.SAVED -> if (state.drinkMenus.any { menuId(it) == id }) {
                model.consumeSave(key)
                generating = null
                selected = id
                onOpen(id)
            }
            null -> generating = null
            else -> Unit
        }
    }
    val ready by produceState<List<Recipe>?>(null, catalog, state.cabinet, state.preferredVersions, state.settings.showNonAlcoholic) {
        value = if (state.cabinet.isEmpty()) emptyList() else withContext(Dispatchers.Default) {
            MenuBuilder(catalog).menu(Pantry(state.cabinetIngredientIDs),
                preferred = state.preferredVersions.associate { it.cocktail to it.recipe },
                includesNonAlcoholic = state.settings.showNonAlcoholic).ready.asSequence()
                .filterNot { it.usesSubstitute }.take(6).map { it.recipe }.toList()
        }
    }
    val documents = remember(state.drinkMenus, words) { state.drinkMenus.map { raw -> MenuDocument.decode(raw).menu.let { raw to displayedMenu(it.onDisplay(), raw, words) } } }
    val archivedCount = documents.count { it.second.isArchived }
    val menus = documents.filter { it.second.isArchived == archived }.sortedWith(compareByDescending<Pair<JsonObject, DrinkMenu>> { it.second.isPinned }.thenByDescending { DrinkMenu.instant(it.second.modifiedAt) })
    LaunchedEffect(archivedCount) { if (archivedCount == 0) archived = false }
    fun change(id: String, transform: (DrinkMenu) -> DrinkMenu) = model.change { update { old -> old.copy(drinkMenus = old.drinkMenus.map { raw ->
        if (menuId(raw) != id) raw else MenuDocument.decode(raw).let { it.withMenu(transform(it.menu).copy(modifiedAt = JsonPrimitive(nowISO()))).encode() }
    }) } }
    @Composable fun actions(raw: JsonObject, menu: DrinkMenu) = MenuDocumentActions(menu, order = { onOrder(menu.id) },
        duplicate = { model.change { upsertDrinkMenu(MenuDocument.decode(raw).duplicate(l10n = words).encode()) } },
        pin = { change(menu.id) { it.copy(isPinned = !it.isPinned) } }, archive = { change(menu.id) { it.copy(isArchived = !it.isArchived) } },
        delete = { deleting = menu })
    val large = LocalDensity.current.fontScale >= 1.6f
    val gallery = remember(menus) { menus.map { it.second }.filterNot { it.isDraft } }
    androidx.activity.compose.BackHandler(shelf && gallery.isNotEmpty()) { shelf = false }
    androidx.activity.compose.BackHandler(archived) { archived = false }
    if (!shelf && !archived && gallery.isNotEmpty()) {
        MenuGallery(gallery, catalog, programs, selected, { selected = it }, { shelf = true }, { create = true }, onOpen, onOrder, onDrink, onPaper, model.plus) { id, style ->
            // How a sheet is painted is not an edit to the menu: its date and its place in the pile stay.
            model.change { update { old -> old.copy(drinkMenus = old.drinkMenus.map { raw ->
                if (menuId(raw) != id) raw else MenuDocument.decode(raw).let { it.withMenu(it.menu.onDisplay().withPosterStyle(style)) }.encode()
            }) } }
        }
    } else BoxWithConstraints(Modifier.fillMaxSize()) {
        val columns = if (large) 1 else ((maxWidth - 44.dp) / 170.dp).toInt().coerceIn(2, 4)
        val lead = if (archived) null else menus.firstOrNull()
        val cells: List<Pair<JsonObject, DrinkMenu>?> = menus.drop(if (lead == null) 0 else 1) + if (archived) emptyList() else listOf(null)
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 22.dp, end = 22.dp, bottom = 32.dp)) {
            item("header") {
                if (archived) Column(Modifier.padding(top = 4.dp)) {
                    TextButton(onClick = { archived = false }, Modifier.offset(x = (-12).dp)) {
                        Icon(Icons.AutoMirrored.Outlined.ArrowBack, null, Modifier.size(18.dp), tint = ink.accent)
                        Text(words.tr("酒单"), Modifier.padding(start = 6.dp), style = type.body(16f), color = ink.accent)
                    }
                    PageHeader(words.tr("已归档"), null, null)
                } else Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (gallery.isNotEmpty()) IconButton({ shelf = false }) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("返回"), tint = ink.ink) }
                    Text(words.tr(if (menus.isEmpty()) "酒单" else "酒单架"), Modifier.semantics { heading() }, style = type.title(25f), color = ink.ink, maxLines = 1)
                    com.ziweiliu.xiaojiudan.ui.coast.CoastImage("tool-mintLeaves.webp", Modifier.size(40.dp).graphicsLayer { rotationZ = -16f }.offset(y = 4.dp))
                    Spacer(Modifier.weight(1f))
                    if (menus.isNotEmpty()) TextButton(onClick = { create = true }, Modifier.offset(x = 10.dp)) {
                        Icon(Icons.Outlined.Add, null, Modifier.size(20.dp), tint = ink.ink)
                        Text(words.tr("新建酒单"), Modifier.padding(start = 6.dp), style = type.body(17f), color = ink.ink, maxLines = 1)
                    }
                }
                HandRule(Modifier.padding(top = 6.dp), seed = 730, color = ink.inkFaint)
            }
            if (menus.isEmpty()) item("empty") {
                Column(Modifier.fillMaxWidth().padding(vertical = 60.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(20.dp)) {
                    Icon(Icons.AutoMirrored.Outlined.MenuBook, null, Modifier.size(44.dp), tint = ink.inkSoft)
                    Text(words.tr(if (archived) "还没有归档的酒单" else "为下一次相聚，写一份酒单"), style = type.title(23f), color = ink.ink, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                    if (!archived) InkButton(words.tr("新建酒单"), { create = true }, icon = Icons.Outlined.Add)
                }
            } else {
                lead?.let { (raw, menu) -> item("lead") {
                    LeadMenu(menu, catalog, programs, large, open = { onOpen(menu.id) }, order = { onOrder(menu.id) }) { actions(raw, menu) }
                    HandRule(Modifier.padding(top = 26.dp), seed = 731, color = ink.inkFaint)
                } }
                items(cells.chunked(columns), key = { row -> row.joinToString { it?.second?.id ?: "create" } }) { row ->
                    Row(Modifier.fillMaxWidth().padding(top = 28.dp), horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                        row.forEach { cell ->
                            Box(Modifier.weight(1f)) {
                                if (cell == null) CreateCover { create = true }
                                else ShelfMenu(cell.second, catalog, programs, open = { onOpen(cell.second.id) }) { actions(cell.first, cell.second) }
                            }
                        }
                        repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
            }
            if (!archived && menus.isNotEmpty() && ready != null) item("from-cabinet") {
                val chosen = ready.orEmpty()
                InkButton(words.tr(if (chosen.isNotEmpty()) "用酒柜生成" else "我的酒柜"), {
                    if (chosen.isEmpty()) onCabinet()
                    else {
                        val selected = chosen.fold(DrinkMenu.create(words.tr("今晚的酒单"))) { menu, recipe -> menu.adding(recipe, catalog) }
                        val saved = MenuDocument.create(selected).encode()
                        generating = selected.id
                        model.save("menu-from-bar-${selected.id}") { upsertDrinkMenu(saved) }
                    }
                }, Modifier.fillMaxWidth().padding(top = 32.dp), InkButtonKind.Secondary, icon = Icons.Outlined.Liquor, enabled = generating == null)
            }
            if (!archived && archivedCount > 0) item("archive") {
                HandRule(Modifier.padding(top = 30.dp), seed = 733, color = ink.inkFaint)
                Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).clickable(role = Role.Button) { archived = true },
                    horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Outlined.Inventory2, null, Modifier.size(16.dp), tint = ink.inkSoft)
                    Text(words.tr("已归档") + " · " + archivedCount, Modifier.padding(start = 6.dp), style = type.body(15f), color = ink.inkSoft)
                }
            }
        }
    }
    if (create) AlertDialog(onDismissRequest = { create = false }, title = { Text(tr("新建酒单")) }, text = {
        OutlinedTextField(name, { name = it.take(120) }, label = { Text(tr("酒单名称")) }, singleLine = true)
    }, confirmButton = { TextButton(onClick = {
        val menu = MenuDocument.create(DrinkMenu.create(name.trim(), Instant.now().truncatedTo(java.time.temporal.ChronoUnit.SECONDS))).encode()
        val id = menuId(menu)
        generating = id
        model.save("menu-from-bar-$id") { upsertDrinkMenu(menu) }
        create = false; name = ""; archived = false
    }) { Text(tr("创建")) } }, dismissButton = { TextButton(onClick = { create = false }) { Text(tr("取消")) } })
    deleting?.let { menu -> AlertDialog(onDismissRequest = { deleting = null }, title = { Text(tr("删除这份酒单？")) }, text = { Text(tr("酒单中的原配方会保留。")) },
        confirmButton = { TextButton(onClick = { model.change { deleteDrinkMenu(menu.id) }; deleting = null }) { Text(tr("删除"), color = ink.accent) } },
        dismissButton = { TextButton(onClick = { deleting = null }) { Text(tr("取消")) } }) }
}

/** How many drinks, and when: an untouched starter menu has no date of its own. */
@Composable private fun menuCaption(menu: DrinkMenu): String {
    val words = LocalWords.current
    val count = if (menu.isDraft) words.tr("草稿") else words.tr("酒款：{0}", menu.drinks.size)
    if (menu.isUneditedStarter) return count
    val day = DrinkMenu.instant(menu.date ?: menu.modifiedAt).atZone(java.time.ZoneId.systemDefault())
        .format(java.time.format.DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(words.locale, "MMMd"), words.locale))
    return "$count · $day"
}

/** The leading menu: its name large beside its cover, and the evening's first action. */
@Composable private fun LeadMenu(menu: DrinkMenu, catalog: Catalog, programs: Map<String, PreparationProgram>, large: Boolean,
    open: () -> Unit, order: () -> Unit, actions: @Composable () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val text: @Composable (Modifier) -> Unit = { modifier ->
        Column(modifier) {
            if (menu.isPinned) Text("✳︎ " + words.tr("常用"), Modifier.padding(bottom = 8.dp), style = type.body(14f), color = ink.accent)
            Column(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = open), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                BalancedText(menu.displayTitle(words), style = type.title(27f), color = ink.ink)
                if (menu.subtitle.isNotBlank() && menu.subtitle != menu.displayTitle(words)) {
                    val latin = menu.subtitle.all { it.code < 128 }
                    ShrunkLine(menu.subtitle, if (latin) type.english(18f) else type.body(15f), if (latin) ink.accent else ink.inkSoft)
                }
            }
            // "…" sits beside the count, so the name has the whole column to itself.
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(menuCaption(menu), Modifier.weight(1f).clickable(role = Role.Button, onClick = open), style = type.caption(13f), color = ink.inkSoft)
                Box(Modifier.offset(x = 10.dp)) { actions() }
            }
            if (menu.drinks.isNotEmpty()) InkButton(words.tr("给朋友点酒"), order, Modifier.padding(top = 8.dp), icon = Icons.AutoMirrored.Outlined.MenuBook)
        }
    }
    val cover: @Composable (Modifier) -> Unit = { modifier ->
        MenuCover(menu, catalog, programs, modifier.graphicsLayer { rotationZ = 1.5f }.clickable(role = Role.Button, onClickLabel = menu.displayTitle(words), onClick = open)
            .clearAndSetSemantics { })
    }
    if (large) Column(Modifier.fillMaxWidth().padding(top = 18.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        text(Modifier.fillMaxWidth()); cover(Modifier.width(230.dp))
    } else Row(Modifier.fillMaxWidth().padding(top = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        text(Modifier.weight(1f)); cover(Modifier.width(150.dp))
    }
}

/** Slightly smaller type before a second line: a subtitle one word too long leaves that word on its own. */
@Composable private fun ShrunkLine(text: String, style: androidx.compose.ui.text.TextStyle, color: androidx.compose.ui.graphics.Color) {
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val fit = remember(text, style, constraints.maxWidth) {
            constraints.maxWidth / measurer.measure(text, style, softWrap = false, maxLines = 1).size.width.coerceAtLeast(1).toFloat()
        }
        Text(text, style = if (fit < 1f && fit >= SMALLEST_LINE) style.copy(fontSize = style.fontSize * (fit * .985f)) else style, color = color)
    }
}

private const val SMALLEST_LINE = .74f

/** A cover on the shelf, its name beneath and its actions behind "…". */
@Composable private fun ShelfMenu(menu: DrinkMenu, catalog: Catalog, programs: Map<String, PreparationProgram>, open: () -> Unit, actions: @Composable () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        MenuCover(menu, catalog, programs, Modifier.fillMaxWidth().graphicsLayer { rotationZ = (InkRandom.hash(menu.id).mod(5L).toInt() - 2) * .6f }
            .clickable(role = Role.Button, onClick = open).clearAndSetSemantics { })
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f).heightIn(min = 44.dp).clickable(role = Role.Button, onClick = open), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    if (menu.isPinned) Icon(Icons.Outlined.PushPin, words.tr("常用"), Modifier.size(12.dp), tint = ink.inkSoft)
                    Text(menu.displayTitle(words), style = type.item(17f), color = ink.ink, maxLines = 3)
                }
                Text(menuCaption(menu), style = type.caption(12f), color = ink.inkSoft)
            }
            Box(Modifier.offset(x = 12.dp, y = (-10).dp)) { actions() }
        }
    }
}

/** The last place on the shelf: a dashed outline the size of a cover. */
@Composable private fun CreateCover(onClick: () -> Unit) {
    val ink = LocalInk.current
    val words = LocalWords.current
    Column(Modifier.fillMaxWidth().aspectRatio(1f / 1.3f).background(ink.ink.copy(alpha = .025f))
        .drawBehind {
            drawRect(ink.ink.copy(alpha = .3f), style = androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx(),
                pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))))
        }
        .clickable(role = Role.Button, onClick = onClick).padding(12.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Icon(Icons.Outlined.Add, null, Modifier.size(30.dp), tint = ink.accent)
        Text(words.tr("新建酒单"), Modifier.padding(top = 10.dp), style = LocalInkType.current.body(16f), color = ink.ink,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center)
    }
}

internal const val COVER_DRINKS = 6

/** The first page as printed, or its first drinks on a single page when that page is long, so a cover costs the same for any menu. */
internal fun coverMenu(menu: DrinkMenu, catalog: Catalog, words: L10n): DrinkMenu {
    val first = MenuArtworkPlanning.pages(menu, catalog, words).firstOrNull() ?: return menu
    val cut = first.size > COVER_DRINKS
    val stickers = menu.designOptions.stickers?.let { if (cut) emptyList() else MenuArtworkPlanning.stickers(menu, catalog, words).filter { it.page == 0 } }
    return menu.copy(drinks = first.take(COVER_DRINKS), design = menu.designOptions.copy(longImage = false, pageCount = 1, stickers = stickers))
}

/** The top of a menu's first page, drawn by the same planner and painter as the editor and export. */
@Composable private fun MenuCover(menu: DrinkMenu, catalog: Catalog, programs: Map<String, PreparationProgram>, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val cover = remember(menu, catalog, words) { coverMenu(menu, catalog, words) }
    val page = rememberMenuPages(cover, catalog, programs).firstOrNull()
    val chalk = menu.selectedPaper == DrinkMenu.Paper.chalkboard
    val paper = page?.let { artColor(it.layout.palette.paper) } ?: (if (chalk) InkColors.night else InkColors.day).paper
    BoxWithConstraints(modifier.aspectRatio(1f / 1.3f).shadow(4.dp, RectangleShape).background(paper).clipToBounds()
        .border(.5.dp, ink.ink.copy(alpha = .18f))) {
        if (page != null) {
            val height = maxWidth * (page.layout.height / page.layout.width).toFloat()
            MenuArtwork(page, Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).size(maxWidth, height), width = PigmentPress.COVER)
        } else {
            // A draft has no page yet: its name on the sheet it will be printed on.
            val card = if (chalk) InkColors.night else InkColors.day
            Column(Modifier.fillMaxSize().padding(14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(menu.displayTitle(words), Modifier.padding(top = 18.dp), style = LocalInkType.current.title(17f), color = card.ink,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center, maxLines = 3)
                HandRule(Modifier.width(40.dp).padding(top = 10.dp), seed = 87, color = card.inkFaint)
            }
        }
    }
}

/** Hand to guests, duplicate, pin, archive and delete, behind "…". */
@Composable private fun MenuDocumentActions(menu: DrinkMenu, order: () -> Unit, duplicate: () -> Unit, pin: () -> Unit, archive: () -> Unit, delete: () -> Unit) {
    var open by remember { mutableStateOf(false) }
    val ink = LocalInk.current
    Box {
        IconButton(onClick = { open = true }) { Icon(Icons.Outlined.MoreHoriz, tr("管理酒单"), tint = ink.ink) }
        DropdownMenu(open, onDismissRequest = { open = false }) {
            if (menu.drinks.isNotEmpty() && !menu.isArchived) DropdownMenuItem(text = { Text(tr("给朋友点酒")) }, onClick = { open = false; order() },
                leadingIcon = { Icon(Icons.AutoMirrored.Outlined.MenuBook, null) })
            DropdownMenuItem(text = { Text(tr("复制酒单")) }, onClick = { open = false; duplicate() }, leadingIcon = { Icon(Icons.Outlined.ContentCopy, null) })
            DropdownMenuItem(text = { Text(tr(if (menu.isPinned) "取消置顶" else "置顶")) }, onClick = { open = false; pin() }, leadingIcon = { Icon(Icons.Outlined.PushPin, null) })
            DropdownMenuItem(text = { Text(tr(if (menu.isArchived) "移出归档" else "归档")) }, onClick = { open = false; archive() }, leadingIcon = { Icon(Icons.Outlined.Inventory2, null) })
            DropdownMenuItem(text = { Text(tr("删除"), color = ink.accent) }, onClick = { open = false; delete() }, leadingIcon = { Icon(Icons.Outlined.DeleteOutline, null, tint = ink.accent) })
        }
    }
}

/** One tool under the studio's page: a fine icon over its name. */
@Composable private fun RowScope.StudioTab(title: String, icon: androidx.compose.ui.graphics.vector.ImageVector, enabled: Boolean, onClick: () -> Unit) {
    val ink = LocalInk.current
    Column(Modifier.weight(1f).clickable(enabled = enabled, role = androidx.compose.ui.semantics.Role.Button, onClick = onClick).padding(horizontal = 3.dp, vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Icon(icon, null, Modifier.size(22.dp), tint = if (enabled) ink.inkSoft else ink.inkFaint)
        val large = LocalInkType.current.caption(13f).upTo(1.65f)
        val measurer = androidx.compose.ui.text.rememberTextMeasurer()
        BoxWithConstraints {
            // Two lines at most, and never a word broken across them.
            val style = remember(title, large, constraints.maxWidth) {
                generateSequence(large) { it.copy(fontSize = it.fontSize * .92f) }.take(10).firstOrNull { style ->
                    val within = androidx.compose.ui.unit.Constraints(maxWidth = constraints.maxWidth)
                    !measurer.measure(title, style, maxLines = 2, constraints = within).hasVisualOverflow &&
                        title.split(' ').all { measurer.measure(it, style, softWrap = false, maxLines = 1).size.width <= constraints.maxWidth }
                } ?: large.copy(fontSize = large.fontSize * .5f)
            }
            Text(title, style = style, color = if (enabled) ink.inkSoft else ink.inkFaint, maxLines = 2,
                textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        }
    }
}

@Composable fun MenuEditor(menu: JsonObject, catalog: Catalog, model: MenuletViewModel, onBack: () -> Unit, onRecipe: (RecipeSnapshot) -> Unit, onGuests: () -> Unit, onParty: () -> Unit) {
    val words = LocalWords.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val content by model.content.collectAsStateWithLifecycle()
    val document = remember(menu) { MenuDocument.decode(menu) }
    val saved = document.menu.onDisplay()
    val rendering = remember(saved, menu, words) { displayedMenu(saved, menu, words) }
    val pages = rememberMenuPages(rendering, catalog, content.bundle?.programs.orEmpty())
    var panel by rememberSaveable(saved.id) { mutableStateOf("") }
    var selectedDrink by rememberSaveable(saved.id) { mutableStateOf<String?>(null) }
    var page by rememberSaveable(saved.id) { mutableIntStateOf(0) }
    var zoom by rememberSaveable(saved.id) { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    var exporting by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    var exportMessage by remember { mutableStateOf<String?>(null) }
    val currentPage = page.coerceIn(0, (pages.size - 1).coerceAtLeast(0))
    fun change(transform: (DrinkMenu) -> DrinkMenu) {
        model.change { update { old -> old.copy(drinkMenus = old.drinkMenus.map { raw ->
            if (menuId(raw) != saved.id) raw else MenuDocument.decode(raw).let { current ->
                current.withMenu(transform(current.menu.onDisplay()).copy(modifiedAt = JsonPrimitive(nowISO()))).encode()
            }
        }) } }
    }
    fun export(gallery: Boolean) {
        exporting = true
        scope.launch {
            try {
                val files = MenuImageExporter.export(context, pages, gallery)
                if (gallery) exportMessage = words.tr("酒单已保存到相册") else {
                    val intent = menuShareIntent(context, files)
                    context.startActivity(Intent.createChooser(intent, words.tr("分享酒单")))
                }
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { exportMessage = words.tr("导出失败，请重试。") }
            finally { exporting = false }
        }
    }
    val handOut = rememberPlusGate<Boolean>(model.plus, rendering, catalog, content.bundle?.programs.orEmpty(), go = ::export)
    val ink = LocalInk.current
    val type = LocalInkType.current
    var more by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = ink.ink) }
            Text(rendering.displayTitle(words), Modifier.weight(1f).padding(horizontal = 4.dp), style = type.item(17f), color = ink.inkSoft, maxLines = 1,
                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            // In large type it gives way before the buttons beside it do.
            if (saved.drinks.isNotEmpty()) TextButton(enabled = !exporting, onClick = onGuests,
                modifier = if (LocalDensity.current.fontScale > 1.2f) Modifier.weight(2f, fill = false) else Modifier) {
                Icon(Icons.AutoMirrored.Outlined.MenuBook, null, Modifier.size(18.dp), tint = ink.accent)
                Text(tr("给朋友点酒"), Modifier.padding(start = 6.dp), style = type.item(16f).upTo(1.3f), color = ink.accent, maxLines = 1,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            }
            Box {
                IconButton(enabled = !exporting, onClick = { more = true }) { Icon(Icons.Outlined.MoreHoriz, tr("更多"), tint = ink.ink) }
                DropdownMenu(more, onDismissRequest = { more = false }) {
                    DropdownMenuItem(text = { Text(tr("编辑标题")) }, onClick = { more = false; panel = "title" }, leadingIcon = { Icon(Icons.Outlined.Edit, null) })
                    DropdownMenuItem(text = { Text(tr("聚会备料")) }, enabled = saved.drinks.isNotEmpty(), onClick = { more = false; onParty() }, leadingIcon = { Icon(Icons.Outlined.Celebration, null) })
                    DropdownMenuItem(text = { Text(tr(if (saved.isPinned) "取消置顶" else "置顶")) }, onClick = { more = false; change { it.copy(isPinned = !it.isPinned) } }, leadingIcon = { Icon(Icons.Outlined.PushPin, null) })
                    DropdownMenuItem(text = { Text(tr("复制酒单")) }, onClick = { more = false; model.change { upsertDrinkMenu(document.duplicate(l10n = words).encode()) } }, leadingIcon = { Icon(Icons.Outlined.ContentCopy, null) })
                    DropdownMenuItem(text = { Text(tr(if (saved.isArchived) "取消归档" else "归档")) }, onClick = { more = false; change { it.copy(isArchived = !it.isArchived) }; onBack() }, leadingIcon = { Icon(Icons.Outlined.Inventory2, null) })
                    DropdownMenuItem(text = { Text(tr("删除酒单"), color = ink.accent) }, onClick = { more = false; deleting = true }, leadingIcon = { Icon(Icons.Outlined.DeleteOutline, null, tint = ink.accent) })
                }
            }
            IconButton(enabled = !exporting && pages.isNotEmpty(), onClick = { panel = "export" }) { Icon(Icons.Outlined.IosShare, tr("分享酒单"), tint = ink.ink) }
        }
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth().clipToBounds().padding(16.dp), contentAlignment = Alignment.Center) {
            val layout = pages.getOrNull(currentPage)
            if (layout == null) Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Text(tr("挑几杯喜欢的"), style = type.title(23f), color = ink.ink)
                Text(tr("从配方开始，做一张属于你的酒单。"), style = type.body(15f), color = ink.inkSoft)
                InkButton(tr("添加酒款"), { panel = "drinks" }, icon = Icons.Outlined.Add)
            } else {
                val density = LocalDensity.current
                val fit = min(maxWidth.value / layout.layout.width, maxHeight.value / layout.layout.height).toFloat()
                val width = (layout.layout.width * fit).toFloat().dp
                val height = (layout.layout.height * fit).toFloat().dp
                val transform = rememberTransformableState { scale, pan, _ -> zoom = (zoom * scale).coerceIn(.7f, 6f); offset += pan }
                // The page lies on the paper with a hairline edge, as a printed sheet would.
                MenuArtwork(layout, Modifier.size(width, height).graphicsLayer { scaleX = zoom; scaleY = zoom; translationX = offset.x; translationY = offset.y }
                    .border(.7.dp, ink.inkFaint.copy(alpha = .6f))
                    .transformable(transform).semantics {
                        contentDescription = layout.layout.texts.joinToString("\n") { it.request.text }
                        customActions = layout.layout.entries.map { entry -> CustomAccessibilityAction(entry.entry.name) { selectedDrink = entry.entry.id; panel = "copy"; true } }
                    }.pointerInput(layout, fit, density) { detectTapGestures(onDoubleTap = { zoom = 1f; offset = Offset.Zero }, onTap = { tap ->
                        val x = tap.x / (fit * density.density); val y = tap.y / (fit * density.density)
                        layout.layout.drinkAt(x.toDouble(), y.toDouble())?.let { selectedDrink = it.entry.id; panel = "copy" }
                    }) })
            }
            if (exporting) Row(Modifier.background(ink.paper, RoundedCornerShape(12.dp)).border(.7.dp, ink.inkFaint, RoundedCornerShape(12.dp)).padding(24.dp),
                verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(24.dp), color = ink.ink, strokeWidth = 2.dp); Spacer(Modifier.width(16.dp)); Text(tr("正在导出…"), style = type.body(16f), color = ink.ink)
            }
        }
        if (pages.size > 1) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            IconButton(enabled = currentPage > 0 && !exporting, onClick = { page = currentPage - 1; offset = Offset.Zero }) { Icon(Icons.Outlined.ChevronLeft, tr("上一页"), tint = ink.ink) }
            Text("${currentPage + 1} / ${pages.size}", style = type.hand(20f), color = ink.inkSoft)
            IconButton(enabled = currentPage < pages.lastIndex && !exporting, onClick = { page = currentPage + 1; offset = Offset.Zero }) { Icon(Icons.Outlined.ChevronRight, tr("下一页"), tint = ink.ink) }
        }
        HandRule(Modifier.padding(horizontal = 16.dp), seed = 71, color = ink.inkFaint)
        Row(Modifier.fillMaxWidth().navigationBarsPadding().padding(vertical = 4.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
            StudioTab(tr("酒款"), Icons.Outlined.LocalBar, !exporting) { panel = "drinks" }
            StudioTab(tr("设计"), Icons.Outlined.Palette, !exporting) { panel = "design" }
            StudioTab(tr("贴纸"), Icons.Outlined.AutoAwesome, !exporting) { panel = "stickers" }
            StudioTab(tr("本次原料"), Icons.Outlined.Inventory2, !exporting) { panel = "ingredients" }
        }
    }
    if (panel.isNotEmpty()) ModalBottomSheet(onDismissRequest = { panel = "" }, containerColor = ink.paper) {
        when (panel) {
            "design" -> MenuDesignPanel(saved, ownsPlus(model.plus), ::change)
            "title" -> MenuTitlePanel(rendering, words) { title, subtitle, date, caption ->
                model.change { update { old -> old.copy(drinkMenus = old.drinkMenus.map { raw -> if (menuId(raw) != saved.id) raw else {
                    val current = MenuDocument.decode(raw)
                    JsonObject(current.withMenu(current.menu.onDisplay().copy(title = title, subtitle = subtitle, date = date, design = current.menu.designOptions.copy(caption = caption), modifiedAt = JsonPrimitive(nowISO()))).encode() + ("androidTitleEdited" to JsonPrimitive(true)))
                } }) } }; panel = ""
            }
            "drinks" -> MenuDrinksPanel(saved, catalog, ::change, onEdit = { selectedDrink = it; panel = "copy" }, onIngredients = { panel = "ingredients" })
            "ingredients" -> MenuIngredientsPanel(saved, catalog, content.state?.cabinetIngredientIDs.orEmpty(), ::change)
            "copy" -> saved.drinks.firstOrNull { it.id == selectedDrink }?.let { drink -> MenuCopyPanel(saved, drink, ::change, onRecipe = { panel = ""; onRecipe(drink.snapshot) }) }
            "stickers" -> MenuStickersPanel(saved, catalog, currentPage, ::change)
            "export" -> Column(Modifier.padding(horizontal = 24.dp, vertical = 8.dp)) {
                Text(tr("导出酒单"), style = type.headline(22f), color = ink.ink)
                Text(words.count("{0} 页", pages.size), Modifier.padding(top = 4.dp, bottom = 12.dp), style = type.caption(14f), color = ink.inkSoft)
                InkButton(tr("分享高清图片"), { panel = ""; handOut(false) }, Modifier.fillMaxWidth(), icon = Icons.Outlined.Share)
                if (Build.VERSION.SDK_INT >= 29) InkButton(tr("保存到相册"), { panel = ""; handOut(true) }, Modifier.fillMaxWidth().padding(top = 10.dp), InkButtonKind.Secondary, Icons.Outlined.SaveAlt)
            }
        }
        Spacer(Modifier.height(24.dp))
    }
    if (deleting) AlertDialog(onDismissRequest = { deleting = false }, title = { Text(tr("删除这张酒单？")) }, text = { Text(rendering.displayTitle(words)) },
        confirmButton = { TextButton(onClick = { model.change { deleteDrinkMenu(saved.id); onBack() } }) { Text(tr("删除")) } }, dismissButton = { TextButton(onClick = { deleting = false }) { Text(tr("取消")) } })
    exportMessage?.let { text -> AlertDialog(onDismissRequest = { exportMessage = null }, text = { Text(text) }, confirmButton = { TextButton(onClick = { exportMessage = null }) { Text(tr("好")) } }) }
}
