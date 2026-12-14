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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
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
private val starterMenus = listOf(
    StarterMenu("DC27A301-6373-4E04-983D-38A8A0B2D101", "不用摇壶，也能开吧", "加冰、倒入、轻轻一搅，五杯轻松上手。", listOf("gin_tonic", "whisky_highball", "screwdriver", "cuba_libre", "garibaldi")),
    StarterMenu("DC27A301-6373-4E04-983D-38A8A0B2D102", "可乐开派对", "一瓶可乐，五种相聚的味道。", listOf("cuba_libre", "whisky_cola", "kalimotxo", "batanga", "roy_rogers")),
    StarterMenu("DC27A301-6373-4E04-983D-38A8A0B2D103", "酒吧经典五杯", "从清爽酸甜到醇厚微苦，把经典带回家。", listOf("margarita", "negroni", "daiquiri", "whiskey_sour", "espresso_martini"))
)
/** Every initial copy predates user edits; the offsets keep the curated order without pinning samples above the user's own menus. */
private val StarterMenu.initialRevision: Instant get() = Instant.ofEpochSecond((3 - starterMenus.indexOf(this)).toLong())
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
    val initial = DrinkMenu.create(preset.title, now).copy(id = preset.id, subtitle = preset.subtitle, modifiedAt = JsonPrimitive(preset.initialRevision.toString()))
    MenuDocument.create(preset.recipes.mapNotNull(catalog::recipe).fold(initial) { menu, recipe -> menu.adding(recipe, catalog) }).encode()
}
/** Untouched starters read in the current language and, like iOS, show their line instead of the 1970 revision as a date. */
internal fun displayedMenu(menu: DrinkMenu, json: JsonObject, words: L10n): DrinkMenu {
    val preset = starterMenus.firstOrNull { it.id == menu.id && it.title == menu.title }
    return if (preset != null && json["androidTitleEdited"]?.jsonPrimitive?.booleanOrNull != true) menu.copy(title = words.tr(preset.title), subtitle = words.tr(preset.subtitle)) else menu
}

/**
 * "酒单" (iOS `DrinkMenuLibrary`): each menu as a little printed card beside its title and how many drinks it holds,
 * its actions behind "…"; the archived ones behind the archive box; "新建酒单" at the foot.
 */
@Composable fun MenusScreen(catalog: Catalog, state: AppState, model: MenuletViewModel, onCabinet: () -> Unit, onOpen: (String) -> Unit) {
    var archived by rememberSaveable { mutableStateOf(false) }
    var create by remember { mutableStateOf(false) }
    var name by rememberSaveable { mutableStateOf("") }
    var deleting by remember { mutableStateOf<DrinkMenu?>(null) }
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    var generating by rememberSaveable { mutableStateOf<String?>(null) }
    val saves by model.saves.collectAsStateWithLifecycle()
    LaunchedEffect(generating, saves, state.drinkMenus) {
        val id = generating ?: return@LaunchedEffect
        val key = "menu-from-bar-$id"
        when (saves[key]) {
            com.ziweiliu.xiaojiudan.SaveStatus.SAVED -> if (state.drinkMenus.any { menuId(it) == id }) {
                model.consumeSave(key)
                generating = null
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
    val documents = remember(state.drinkMenus) { state.drinkMenus.map { it to MenuDocument.decode(it).menu } }
    val menus = documents.filter { it.second.isArchived == archived }.sortedWith(compareByDescending<Pair<JsonObject, DrinkMenu>> { it.second.isPinned }.thenByDescending { DrinkMenu.instant(it.second.modifiedAt) })
    fun change(id: String, transform: (DrinkMenu) -> DrinkMenu) = model.change { update { old -> old.copy(drinkMenus = old.drinkMenus.map { raw ->
        if (menuId(raw) != id) raw else MenuDocument.decode(raw).let { it.withMenu(transform(it.menu).copy(modifiedAt = JsonPrimitive(nowISO()))).encode() }
    }) } }
    androidx.activity.compose.BackHandler(archived) { archived = false }
    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 22.dp, end = 22.dp, bottom = 32.dp)) {
        item("header") {
            Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.Top) {
                if (archived) IconButton(onClick = { archived = false }, Modifier.offset(x = (-12).dp)) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = ink.ink) }
                PageHeader(words.tr(if (archived) "已归档" else "酒单"), if (archived) null else "Menus", null, Modifier.weight(1f).padding(top = 6.dp))
                if (!archived) {
                    IconButton(onClick = { archived = true }) { Icon(Icons.Outlined.Inventory2, tr("已归档"), tint = ink.ink) }
                    IconButton(onClick = { create = true }, Modifier.offset(x = 12.dp)) { Icon(Icons.Outlined.Add, tr("新建酒单"), tint = ink.ink) }
                }
            }
        }
        if (!archived && ready != null) item("from-cabinet") {
            val chosen = ready.orEmpty()
            InkButton(words.tr(if (chosen.isNotEmpty()) "用酒柜生成" else "我的酒柜"), {
                if (chosen.isEmpty()) onCabinet()
                else {
                    val selected = chosen.fold(DrinkMenu.create(words.tr("今晚的酒单"))) { menu, recipe -> menu.adding(recipe, catalog) }
                    val saved = MenuDocument.create(selected).encode()
                    generating = selected.id
                    model.save("menu-from-bar-${selected.id}") { upsertDrinkMenu(saved) }
                }
            }, Modifier.fillMaxWidth().padding(top = 17.dp), InkButtonKind.Secondary, icon = Icons.Outlined.Liquor, enabled = generating == null)
        }
        if (menus.isEmpty()) item("empty") {
            Column(Modifier.fillMaxWidth().padding(vertical = 70.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(20.dp)) {
                Icon(Icons.AutoMirrored.Outlined.MenuBook, null, Modifier.size(44.dp), tint = ink.inkSoft)
                Text(words.tr(if (archived) "还没有归档的酒单" else "为下一次相聚，写一份酒单"), style = type.title(23f), color = ink.ink, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                if (!archived) Text(words.tr("从手边的原料开始，或直接加入喜欢的酒和自己的特调。"), style = type.body(15f), color = ink.inkSoft,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            }
        }
        items(menus, key = { it.second.id }) { (raw, menu) ->
            Column(Modifier.padding(top = 24.dp)) {
                Row(verticalAlignment = Alignment.Top) {
                    MenuDocumentRow(displayedMenu(menu, raw, words), state.settings.artStyle == "watercolor", Modifier.weight(1f)) { onOpen(menu.id) }
                    MenuDocumentActions(menu, duplicate = { model.change { upsertDrinkMenu(MenuDocument.decode(raw).duplicate(l10n = words).encode()) } },
                        pin = { change(menu.id) { it.copy(isPinned = !it.isPinned) } }, archive = { change(menu.id) { it.copy(isArchived = !it.isArchived) } },
                        delete = { deleting = menu })
                }
                HandRule(Modifier.padding(top = 24.dp), seed = InkRandom.hash(menu.id), color = ink.inkFaint)
            }
        }
        if (!archived) item("create") {
            InkButton(words.tr("新建酒单"), { create = true }, Modifier.fillMaxWidth().padding(top = if (menus.isEmpty()) 0.dp else 32.dp), icon = Icons.Outlined.Add)
        }
    }
    if (create) AlertDialog(onDismissRequest = { create = false }, title = { Text(tr("新建酒单")) }, text = {
        OutlinedTextField(name, { name = it.take(120) }, label = { Text(tr("酒单名称")) }, singleLine = true)
    }, confirmButton = { TextButton(onClick = {
        val menu = MenuDocument.create(DrinkMenu.create(name.trim(), Instant.now().truncatedTo(java.time.temporal.ChronoUnit.SECONDS))).encode()
        model.change { upsertDrinkMenu(menu); onOpen(menuId(menu)) }; create = false; name = ""
    }) { Text(tr("创建")) } }, dismissButton = { TextButton(onClick = { create = false }) { Text(tr("取消")) } })
    deleting?.let { menu -> AlertDialog(onDismissRequest = { deleting = null }, title = { Text(tr("删除这份酒单？")) }, text = { Text(tr("酒单中的原配方会保留。")) },
        confirmButton = { TextButton(onClick = { model.change { deleteDrinkMenu(menu.id) }; deleting = null }) { Text(tr("删除"), color = ink.accent) } },
        dismissButton = { TextButton(onClick = { deleting = null }) { Text(tr("取消")) } }) }
}

/** A menu as a little printed card, tilted on the page, then its title, how many drinks, and a date or its note. */
@Composable private fun MenuDocumentRow(menu: DrinkMenu, watercolor: Boolean, modifier: Modifier, open: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val chalk = menu.selectedPaper == DrinkMenu.Paper.chalkboard
    val card = if (chalk) InkColors.night else InkColors.day
    Row(modifier.clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = open), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
        Column(Modifier.graphicsLayer { rotationZ = if (chalk) 2f else -3f }.paper(card).handFrame(48, card.inkFaint).padding(12.dp)
            .clearAndSetSemantics { }, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text("MENU", style = type.caption(9f).copy(letterSpacing = androidx.compose.ui.unit.TextUnit(2f, androidx.compose.ui.unit.TextUnitType.Sp)), color = card.ink)
            Box(Modifier.size(48.dp, 64.dp), contentAlignment = Alignment.Center) {
                // The drawing reads its ink and paper from the theme: give it the card's, day or chalkboard.
                menu.drinks.firstOrNull()?.snapshot?.recipe?.let { recipe ->
                    MaterialTheme(colorScheme = MaterialTheme.colorScheme.copy(onSurface = card.ink, surface = card.paper)) { FolioDrink(recipe, Modifier.fillMaxSize(), watercolor, small = true) }
                }
                    ?: Icon(Icons.Outlined.Edit, null, Modifier.size(25.dp), tint = card.inkSoft)
            }
            HandRule(Modifier.width(34.dp), seed = 87, color = card.inkFaint)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (menu.isPinned) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Icon(Icons.Outlined.PushPin, null, Modifier.size(12.dp), tint = ink.inkSoft)
                Text(words.tr("常用"), style = type.caption(11f), color = ink.inkSoft)
            }
            Text(menu.displayTitle(words), style = type.title(22f), color = ink.ink)
            Text(if (menu.isDraft) words.tr("草稿") else words.tr("酒款：{0}", menu.drinks.size), style = type.caption(13f), color = ink.inkSoft)
            val day = DrinkMenu.instant(menu.date ?: menu.modifiedAt).atZone(java.time.ZoneId.systemDefault())
                .format(java.time.format.DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(words.locale, "MMMd"), words.locale))
            if (menu.subtitle.isNotBlank()) Text(menu.subtitle, style = type.caption(13f), color = ink.inkSoft)
            else Text(day, style = type.caption(12f), color = if (menu.date != null) ink.inkSoft else ink.inkFaint)
        }
    }
}

/** Duplicate, pin, archive and delete, behind "…". */
@Composable private fun MenuDocumentActions(menu: DrinkMenu, duplicate: () -> Unit, pin: () -> Unit, archive: () -> Unit, delete: () -> Unit) {
    var open by remember { mutableStateOf(false) }
    val ink = LocalInk.current
    Box {
        IconButton(onClick = { open = true }) { Icon(Icons.Outlined.MoreHoriz, tr("管理酒单"), tint = ink.ink) }
        DropdownMenu(open, onDismissRequest = { open = false }) {
            DropdownMenuItem(text = { Text(tr("复制酒单")) }, onClick = { open = false; duplicate() }, leadingIcon = { Icon(Icons.Outlined.ContentCopy, null) })
            DropdownMenuItem(text = { Text(tr(if (menu.isPinned) "取消置顶" else "置顶")) }, onClick = { open = false; pin() }, leadingIcon = { Icon(Icons.Outlined.PushPin, null) })
            DropdownMenuItem(text = { Text(tr(if (menu.isArchived) "移出归档" else "归档")) }, onClick = { open = false; archive() }, leadingIcon = { Icon(Icons.Outlined.Inventory2, null) })
            DropdownMenuItem(text = { Text(tr("删除"), color = ink.accent) }, onClick = { open = false; delete() }, leadingIcon = { Icon(Icons.Outlined.DeleteOutline, null, tint = ink.accent) })
        }
    }
}

/** One tool under the studio's page: a fine icon over its name. */
@Composable private fun StudioTab(title: String, icon: androidx.compose.ui.graphics.vector.ImageVector, enabled: Boolean, onClick: () -> Unit) {
    val ink = LocalInk.current
    Column(Modifier.widthIn(min = 64.dp).clickable(enabled = enabled, role = androidx.compose.ui.semantics.Role.Button, onClick = onClick).padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Icon(icon, null, Modifier.size(22.dp), tint = if (enabled) ink.inkSoft else ink.inkFaint)
        Text(title, style = LocalInkType.current.caption(13f), color = if (enabled) ink.inkSoft else ink.inkFaint)
    }
}

@Composable fun MenuEditor(menu: JsonObject, catalog: Catalog, model: MenuletViewModel, onBack: () -> Unit, onRecipe: (RecipeSnapshot) -> Unit, onParty: () -> Unit) {
    val words = LocalWords.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val content by model.content.collectAsStateWithLifecycle()
    val document = remember(menu) { MenuDocument.decode(menu) }
    val saved = document.menu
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
    val watercolor = content.state?.settings?.artStyle == "watercolor"
    val currentPage = page.coerceIn(0, (pages.size - 1).coerceAtLeast(0))
    fun change(transform: (DrinkMenu) -> DrinkMenu) {
        model.change { update { old -> old.copy(drinkMenus = old.drinkMenus.map { raw ->
            if (menuId(raw) != saved.id) raw else MenuDocument.decode(raw).let { current ->
                current.withMenu(transform(current.menu).copy(modifiedAt = JsonPrimitive(nowISO()))).encode()
            }
        }) } }
    }
    fun export(gallery: Boolean) {
        panel = ""; exporting = true
        scope.launch {
            try {
                val files = MenuImageExporter.export(context, pages, watercolor, gallery)
                if (gallery) exportMessage = words.tr("酒单已保存到相册") else {
                    val uris = ArrayList(files.map { FileProvider.getUriForFile(context, context.packageName + ".files", it) })
                    val intent = Intent(if (uris.size == 1) Intent.ACTION_SEND else Intent.ACTION_SEND_MULTIPLE).apply {
                        type = "image/png"; addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        if (uris.size == 1) putExtra(Intent.EXTRA_STREAM, uris.first()) else putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                    }
                    context.startActivity(Intent.createChooser(intent, words.tr("分享酒单")))
                }
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { exportMessage = words.tr("导出失败，请重试。") }
            finally { exporting = false }
        }
    }
    val ink = LocalInk.current
    val type = LocalInkType.current
    var more by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = ink.ink) }
            Text(rendering.displayTitle(words), Modifier.weight(1f).padding(horizontal = 4.dp), style = type.item(17f), color = ink.inkSoft, maxLines = 1,
                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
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
                        layout.layout.entries.firstOrNull { x >= it.bounds.x && x <= it.bounds.right && y >= it.bounds.y && y <= it.bounds.bottom }?.let { selectedDrink = it.entry.id; panel = "copy" }
                    }) }, watercolor)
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
            "design" -> MenuDesignPanel(saved, ::change)
            "title" -> MenuTitlePanel(rendering, words) { title, subtitle, date, caption ->
                model.change { update { old -> old.copy(drinkMenus = old.drinkMenus.map { raw -> if (menuId(raw) != saved.id) raw else {
                    val current = MenuDocument.decode(raw)
                    JsonObject(current.withMenu(current.menu.copy(title = title, subtitle = subtitle, date = date, design = current.menu.designOptions.copy(caption = caption), modifiedAt = JsonPrimitive(nowISO()))).encode() + ("androidTitleEdited" to JsonPrimitive(true)))
                } }) } }; panel = ""
            }
            "drinks" -> MenuDrinksPanel(saved, catalog, ::change, onEdit = { selectedDrink = it; panel = "copy" }, onIngredients = { panel = "ingredients" })
            "ingredients" -> MenuIngredientsPanel(saved, catalog, content.state?.cabinetIngredientIDs.orEmpty(), ::change)
            "copy" -> saved.drinks.firstOrNull { it.id == selectedDrink }?.let { drink -> MenuCopyPanel(saved, drink, ::change, onRecipe = { panel = ""; onRecipe(drink.snapshot) }) }
            "stickers" -> MenuStickersPanel(saved, catalog, currentPage, ::change)
            "export" -> Column(Modifier.padding(horizontal = 24.dp, vertical = 8.dp)) {
                Text(tr("导出酒单"), style = type.headline(22f), color = ink.ink)
                Text(words.count("{0} 页", pages.size), Modifier.padding(top = 4.dp, bottom = 12.dp), style = type.caption(14f), color = ink.inkSoft)
                InkButton(tr("分享高清图片"), { export(false) }, Modifier.fillMaxWidth(), icon = Icons.Outlined.Share)
                if (Build.VERSION.SDK_INT >= 29) InkButton(tr("保存到相册"), { export(true) }, Modifier.fillMaxWidth().padding(top = 10.dp), InkButtonKind.Secondary, Icons.Outlined.SaveAlt)
            }
        }
        Spacer(Modifier.height(24.dp))
    }
    if (deleting) AlertDialog(onDismissRequest = { deleting = false }, title = { Text(tr("删除这张酒单？")) }, text = { Text(rendering.displayTitle(words)) },
        confirmButton = { TextButton(onClick = { model.change { deleteDrinkMenu(saved.id); onBack() } }) { Text(tr("删除")) } }, dismissButton = { TextButton(onClick = { deleting = false }) { Text(tr("取消")) } })
    exportMessage?.let { text -> AlertDialog(onDismissRequest = { exportMessage = null }, text = { Text(text) }, confirmButton = { TextButton(onClick = { exportMessage = null }) { Text(tr("好")) } }) }
}
