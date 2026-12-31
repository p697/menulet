package com.ziweiliu.xiaojiudan.ui.wall

import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.data.nowISO
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** Every menu as it is shown, archived ones among them. A menu this version cannot read is left where it is. */
internal fun shownMenus(menus: List<JsonObject>, words: L10n): List<DrinkMenu> =
    menus.mapNotNull { raw -> runCatching { displayedMenu(MenuDocument.decode(raw).menu.onDisplay(), raw, words) }.getOrNull() }

/** The printed ones, in the order they hang on the wall. A draft has no page to look at yet. */
internal fun prints(menus: List<DrinkMenu>): List<DrinkMenu> = DrinkMenu.sorted(menus).filterNot { it.isDraft }

@Composable private fun rememberShownMenus(state: AppState): List<DrinkMenu> {
    val words = LocalWords.current
    return remember(state.drinkMenus, words) { shownMenus(state.drinkMenus, words) }
}

@Composable private fun rememberPrograms(model: MenuletViewModel): Map<String, PreparationProgram> {
    val content by model.content.collectAsStateWithLifecycle()
    return content.bundle?.programs.orEmpty()
}

/** `onPrint` shows a menu's page, `onEdit` opens one that has none yet; `create` is told which panel the new menu opens on. */
@Composable internal fun WallRoute(catalog: Catalog, state: AppState, model: MenuletViewModel, onMonth: (MonthPage) -> Unit, onYear: () -> Unit, onEvening: () -> Unit,
    onPrint: (String) -> Unit, onEdit: (String) -> Unit, onCabinet: () -> Unit, create: (DrinkMenu, String) -> Unit, onArchive: () -> Unit) {
    val today = rememberToday()
    val month = (rememberDayBook(state, catalog, model) ?: return).month(today.year, today.month)
    val night by model.notes.night.collectAsStateWithLifecycle()
    val programs = rememberPrograms(model)
    val menus = rememberShownMenus(state)
    var creating by rememberSaveable { mutableStateOf(false) }
    PictureStage({ key ->
        if (key == month.cover) MonthPicture(month, rememberMonthSheet(month, catalog, programs), small = true)
        else menus.firstOrNull { it.cover == key }?.let { MenuCover(it, catalog, programs) }
    }) {
        Column(Modifier.fillMaxSize()) {
            MenuWall(month, menus, catalog, programs, night?.orders?.size, WallActions(
                month = { PictureZoom.leave(month.cover); onMonth(month) }, year = onYear, party = onEvening,
                open = { menu -> if (menu.isDraft) onEdit(menu.id) else { PictureZoom.leave(menu.cover); onPrint(menu.id) } }, create = { creating = true }, archive = onArchive))
        }
    }
    if (creating) MenuCreation(catalog, state, onCabinet, create) { creating = false }
}

/** The menu's own page: the print, the ways it can be painted, and everything that can be done with it. */
@Composable internal fun PrintsRoute(selected: String, catalog: Catalog, state: AppState, model: MenuletViewModel, onSelect: (String) -> Unit, onEdit: (String) -> Unit, onOrder: (String) -> Unit,
    onDrink: (RecipeSnapshot) -> Unit, onPaper: (DrinkMenu.Paper?) -> Unit, onCabinet: () -> Unit, create: (DrinkMenu, String) -> Unit, onWall: () -> Unit) {
    val programs = rememberPrograms(model)
    val menus = rememberShownMenus(state)
    val prints = remember(menus) { prints(menus) }
    // Deleted, or put away, from its editor.
    if (prints.none { it.id == selected }) { LaunchedEffect(Unit) { onWall() }; return }
    val menu = prints.first { it.id == selected }
    var creating by rememberSaveable { mutableStateOf(false) }
    fun back() { PictureZoom.leave(menu.cover); onWall() }
    BackHandler(onBack = ::back)
    PictureStage({ MenuCover(menu, catalog, programs) }, melts = true) {
        // Where a cover lands: a sky or a drop on its own paper starts behind the clock, anything else under the way back, or beside it.
        val bar = WindowInsets.statusBars.getTop(LocalDensity.current)
        val wide = LocalConfiguration.current.run { screenWidthDp > screenHeightDp }
        val runsUp = menu.selectedPaper.colors.night == LocalInk.current.night && menu.selectedPosterStyle.let { it == MenuPosterStyle.dusk || it == MenuPosterStyle.swatch }
        Box(Modifier.align(Alignment.TopCenter).offset { IntOffset(0, if (runsUp) -bar else if (wide) 0 else WAY_BACK.dp.roundToPx()) }.aspectRatio(1f / COVER_TALL).pictureStands(menu.cover))
        MenuGallery(prints, catalog, programs, selected, onSelect, ::back, { creating = true }, onEdit, onOrder, onDrink, onPaper, model.plus) { id, style -> model.repaintMenu(id, style) }
    }
    if (creating) MenuCreation(catalog, state, onCabinet, create) { creating = false }
}

/** How a sheet is painted is not an edit to the menu: its date and its place in the pile stay. */
private fun MenuletViewModel.repaintMenu(id: String, style: MenuPosterStyle) = change {
    update { old -> old.copy(drinkMenus = old.drinkMenus.map { raw ->
        if (menuId(raw) != id) raw else MenuDocument.decode(raw).let { it.withMenu(it.menu.onDisplay().withPosterStyle(style)) }.encode()
    }) }
}

@Composable internal fun ArchiveRoute(catalog: Catalog, state: AppState, model: MenuletViewModel, onEdit: (String) -> Unit, copied: (JsonObject) -> Unit, onBack: () -> Unit) {
    val words = LocalWords.current
    fun change(menu: DrinkMenu, transform: (DrinkMenu) -> DrinkMenu) = model.change { update { old -> old.copy(drinkMenus = old.drinkMenus.map { raw ->
        if (menuId(raw) != menu.id) raw else MenuDocument.decode(raw).let { it.withMenu(transform(it.menu).copy(modifiedAt = JsonPrimitive(nowISO()))) }.encode()
    }) } }
    ArchiveScreen(rememberShownMenus(state), catalog, rememberPrograms(model), ArchiveActions(
        open = { onEdit(it.id) },
        duplicate = { menu -> state.drinkMenus.firstOrNull { menuId(it) == menu.id }?.let { copied(MenuDocument.decode(it).duplicate(l10n = words).encode()) } },
        pin = { menu -> change(menu) { it.copy(isPinned = !it.isPinned) } },
        bringBack = { menu -> change(menu) { it.copy(isArchived = false) } },
        delete = { model.change { deleteDrinkMenu(it.id) } }), onBack)
}

/** `id` is `MonthPage.id`. */
@Composable internal fun MonthRoute(id: Int, catalog: Catalog, state: AppState, model: MenuletViewModel, onRecipe: (String) -> Unit, onBack: () -> Unit) {
    val words = LocalWords.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val today = rememberToday()
    val month = Math.floorMod(id - 1, 12) + 1
    val page = (rememberDayBook(state, catalog, model) ?: return).month((id - month) / 12, month)
    val programs = rememberPrograms(model)
    val sheet = rememberMonthSheet(page, catalog, programs)
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    fun share(gallery: Boolean) {
        val print = sheet ?: return
        if (busy) return
        busy = true
        scope.launch {
            try {
                val files = MenuImageExporter.export(context, listOf(print), gallery)
                if (gallery) message = "酒单已保存到相册" else context.startActivity(Intent.createChooser(menuShareIntent(context, files), words.tr("分享酒单")))
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { message = "导出失败，请重试。" }
            finally { busy = false }
        }
    }
    // Any style can be looked at and kept; Plus is asked for when the picture leaves.
    val handOut = rememberPlusGate<Boolean>(model.plus, remember(page, catalog, words) { page.painting(catalog, words) }, catalog, programs) { share(it) }
    fun back() { PictureZoom.leave(page.cover); onBack() }
    BackHandler(onBack = ::back)
    PictureStage({ MonthPicture(page, sheet, small = true) }) {
        MonthScreen(page, sheet, isCurrent = id == MonthPage.idOf(today.year, today.month), busy, ownsPlus(model.plus), repaint = { if (it != page.style) model.repaint(page, it) }, handOut, open = { onRecipe(it.id) }, onBack = ::back)
    }
    message?.let { text -> AlertDialog({ message = null }, text = { Text(words.tr(text)) }, confirmButton = { TextButton({ message = null }) { Text(words.tr("好")) } }) }
}

@Composable internal fun YearRoute(catalog: Catalog, state: AppState, model: MenuletViewModel, onMonth: (MonthPage) -> Unit, onBack: () -> Unit) {
    val today = rememberToday()
    var turned by rememberSaveable { mutableStateOf<Int?>(null) }
    val months = (rememberDayBook(state, catalog, model) ?: return).months
    // In January the pictures are still last year's.
    val year = turned ?: months.firstOrNull()?.year ?: today.year
    val programs = rememberPrograms(model)
    PictureStage({ key -> months.firstOrNull { it.cover == key }?.let { MonthPicture(it, rememberMonthSheet(it, catalog, programs), small = true) } }) {
        YearScreen(year, (months.map { it.year } + today.year).distinct().sorted(), months.filter { it.year == year }.associateBy { it.month }, today, catalog, programs,
            turn = { turned = it }, open = { PictureZoom.leave(it.cover); onMonth(it) }, onBack = onBack)
    }
}
