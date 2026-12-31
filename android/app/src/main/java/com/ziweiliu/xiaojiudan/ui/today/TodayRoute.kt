package com.ziweiliu.xiaojiudan.ui.today

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.data.JournalEntry
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.paint.PaintStage

/** Writes a glass filled by hand down as its day's, the moment its last drop falls and on whichever page that is. */
@Composable internal fun PourKeeper(catalog: Catalog, model: MenuletViewModel) {
    val words = LocalWords.current
    val context = LocalContext.current
    DisposableEffect(catalog, model, words) {
        val stage = PaintStage.shared(context)
        stage.onFilled = { drink -> catalog.recipe(drink.id)?.let { model.pour(it, words) } }
        onDispose { stage.onFilled = null }
    }
}

/** Today's page over the records. Nothing is drawn before the journal is read, so a glass already poured never shows empty first. */
@Composable internal fun TodayRoute(catalog: Catalog, state: AppState, menu: HomeMenu, model: MenuletViewModel, insets: PaddingValues,
    onRecipe: (String) -> Unit, onCounter: () -> Unit, onEntry: (JournalEntry) -> Unit, onMonth: () -> Unit) {
    val words = LocalWords.current
    val haptics = LocalHapticFeedback.current
    val today = rememberToday()
    val book = rememberDayBook(state, catalog, model)
    val picks = rememberDailyPicks(state, catalog, book, today, model)
    if (book == null || picks == null) return
    val pick = picks.firstOrNull()
    TodayPage(pick?.day ?: today, pick?.let { catalog.recipe(it.recipe) }, pick?.reason?.text(catalog, words), book.days, book.drunk(today), TodayActions(
        drink = { recipe, made -> model.drink(recipe, catalog, words) { haptics.performHapticFeedback(HapticFeedbackType.Confirm); made(it) } },
        takeBack = model::takeBack,
        open = { recipe -> state.entryToday(recipe, catalog)?.let(onEntry) },
        month = onMonth, recipe = onRecipe, counter = onCounter, isFirstColour = model.notes::isFirstColour,
    ), menu.front, catalog, insets)
}
