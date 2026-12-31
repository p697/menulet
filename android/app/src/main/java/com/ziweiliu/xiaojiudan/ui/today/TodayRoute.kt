package com.ziweiliu.xiaojiudan.ui.today

import androidx.compose.runtime.Composable
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.data.JournalEntry
import com.ziweiliu.xiaojiudan.ui.*

/** Today's page over the records. Nothing is drawn before the journal is read, so a glass already poured never shows empty first. */
@Composable internal fun TodayRoute(catalog: Catalog, state: AppState, model: MenuletViewModel, onEntry: (JournalEntry) -> Unit, onMonth: () -> Unit) {
    val words = LocalWords.current
    val haptics = LocalHapticFeedback.current
    val today = rememberToday()
    val book = rememberDayBook(state, catalog, model)
    val picks = rememberDailyPicks(state, catalog, book, today, model)
    if (book == null || picks == null) return
    val pick = picks.firstOrNull()
    TodayPage(pick?.day ?: today, pick?.let { catalog.recipe(it.recipe) }, pick?.reason?.text(catalog, words), book.days, book.drunk(today), TodayActions(
        pour = { model.pour(it, words) },
        drink = { recipe -> model.drink(recipe, catalog, words) { haptics.performHapticFeedback(HapticFeedbackType.Confirm) } },
        open = { recipe -> state.entryToday(recipe, catalog)?.let(onEntry) },
        month = onMonth,
    ))
}
