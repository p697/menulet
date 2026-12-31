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
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.ink.*
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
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

/** `start` is the panel a new menu opens on, once. A menu put away, copied or deleted leaves its page behind: `onWall`. */
@Composable fun MenuEditor(menu: JsonObject, catalog: Catalog, model: MenuletViewModel, onBack: () -> Unit, onRecipe: (RecipeSnapshot) -> Unit, onGuests: () -> Unit, onParty: () -> Unit,
    start: String = "", onStarted: () -> Unit = {}, onWall: () -> Unit = onBack) {
    val words = LocalWords.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val content by model.content.collectAsStateWithLifecycle()
    val document = remember(menu) { MenuDocument.decode(menu) }
    val saved = document.menu.onDisplay()
    val rendering = remember(saved, menu, words) { displayedMenu(saved, menu, words) }
    val pages = rememberMenuPages(rendering, catalog, content.bundle?.programs.orEmpty())
    var panel by rememberSaveable(saved.id) { mutableStateOf(start) }
    LaunchedEffect(saved.id) { onStarted() }
    var selectedDrink by rememberSaveable(saved.id) { mutableStateOf<String?>(null) }
    var page by rememberSaveable(saved.id) { mutableIntStateOf(0) }
    var zoom by rememberSaveable(saved.id) { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    var exporting by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    var exportMessage by remember { mutableStateOf<String?>(null) }
    /** The style this menu came in, for as long as it is being edited. */
    val arrived = rememberSaveable(saved.id) { saved.shownPosterStyle.name }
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
                    DropdownMenuItem(text = { Text(tr("复制酒单")) }, onClick = { more = false; model.change { upsertDrinkMenu(document.duplicate(l10n = words).encode()) }; onWall() }, leadingIcon = { Icon(Icons.Outlined.ContentCopy, null) })
                    DropdownMenuItem(text = { Text(tr(if (saved.isArchived) "取消归档" else "归档")) }, onClick = { more = false; change { it.copy(isArchived = !it.isArchived) }; onWall() }, leadingIcon = { Icon(Icons.Outlined.Inventory2, null) })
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
            "design" -> MenuDesignPanel(saved, MenuPosterStyle.valueOf(arrived), ownsPlus(model.plus), ::change)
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
        confirmButton = { TextButton(onClick = { model.change { deleteDrinkMenu(saved.id); onWall() } }) { Text(tr("删除")) } }, dismissButton = { TextButton(onClick = { deleting = false }) { Text(tr("取消")) } })
    exportMessage?.let { text -> AlertDialog(onDismissRequest = { exportMessage = null }, text = { Text(text) }, confirmButton = { TextButton(onClick = { exportMessage = null }) { Text(tr("好")) } }) }
}
