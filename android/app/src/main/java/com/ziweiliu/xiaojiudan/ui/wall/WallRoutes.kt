package com.ziweiliu.xiaojiudan.ui.wall

import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.*

/** Every menu as it is shown, archived ones among them. A menu this version cannot read is left where it is. */
@Composable internal fun WallRoute(catalog: Catalog, state: AppState, model: MenuletViewModel, onMonth: (MonthPage) -> Unit, onYear: () -> Unit, onEvening: () -> Unit,
    onOpen: (String) -> Unit, onCreate: () -> Unit, onArchive: () -> Unit) {
    val words = LocalWords.current
    val today = rememberToday()
    val month = (rememberDayBook(state, catalog, model) ?: return).month(today.year, today.month)
    val night by model.notes.night.collectAsStateWithLifecycle()
    val menus = remember(state.drinkMenus, words) {
        state.drinkMenus.mapNotNull { raw -> runCatching { displayedMenu(MenuDocument.decode(raw).menu.onDisplay(), raw, words) }.getOrNull() }
    }
    MenuWall(month, menus, catalog, night?.orders?.size, WallActions({ onMonth(month) }, onYear, onEvening, { onOpen(it.id) }, onCreate, onArchive))
}

/** `id` is `MonthPage.id`. */
@Composable internal fun MonthRoute(id: Int, catalog: Catalog, state: AppState, model: MenuletViewModel, onRecipe: (String) -> Unit, onBack: () -> Unit) {
    val today = rememberToday()
    val month = Math.floorMod(id - 1, 12) + 1
    val page = (rememberDayBook(state, catalog, model) ?: return).month((id - month) / 12, month)
    MonthScreen(page, catalog, isCurrent = id == MonthPage.idOf(today.year, today.month), repaint = { model.repaint(page, it) }, open = { onRecipe(it.id) }, onBack = onBack)
}

@Composable internal fun YearRoute(catalog: Catalog, state: AppState, model: MenuletViewModel, onMonth: (MonthPage) -> Unit, onBack: () -> Unit) {
    val today = rememberToday()
    var year by rememberSaveable { mutableIntStateOf(today.year) }
    val months = (rememberDayBook(state, catalog, model) ?: return).months
    YearScreen(year, (months.map { it.year } + today.year).distinct().sorted(), months.filter { it.year == year }.associateBy { it.month }, catalog, { year = it }, onMonth, onBack)
}
