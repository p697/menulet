package com.ziweiliu.xiaojiudan.ui.party

import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.random.Random

/** The evening under way, or a new one picked from what is at home the first time the page opens without one. */
@Composable internal fun EveningRoute(catalog: Catalog, state: AppState, model: MenuletViewModel, onFollow: (PartyNight.Round) -> Unit, onShelf: () -> Unit,
    onKept: () -> Unit, onBack: () -> Unit) {
    val words = LocalWords.current
    val night by model.notes.night.collectAsStateWithLifecycle()
    val plus by model.plus.state.collectAsStateWithLifecycle()
    val saves by model.saves.collectAsStateWithLifecycle()
    var browsing by remember { mutableStateOf(false) }
    var locked by remember { mutableStateOf(false) }
    var leaving by remember { mutableStateOf(false) }
    /** The save that puts this evening away. It outlives the evening, which is gone once it is written. */
    var closing by rememberSaveable { mutableStateOf<String?>(null) }
    val drinks by produceState<List<DrinkSummary>?>(null, state.cabinet, state.preferredVersions, catalog) {
        value = withContext(Dispatchers.Default) { Evening.menu(state, catalog) }
    }
    LaunchedEffect(closing, saves) {
        val key = closing ?: return@LaunchedEffect
        when (saves[key]) {
            SaveStatus.SAVED -> { model.consumeSave(key); leaving = true; onKept() }
            SaveStatus.SAVING -> Unit
            null -> closing = null
        }
    }
    val all = drinks ?: return
    LaunchedEffect(night == null, all) {
        if (night == null && !leaving && closing == null) Evening.picked(all, catalog, words, Random.nextLong())?.let(model::startEvening)
    }
    val current = night
    if (current == null) { if (!leaving && closing == null) EveningBare(onShelf, { model.startEvening(Evening.blank(words)) }, onBack); return }
    val candidates = remember(all) { PartyPick.candidates(all) }
    val known = remember(current.menu, catalog) { current.menu.catalog(catalog) }
    val lacking = remember(current.menu, catalog, state.cabinet) { current.lacking(catalog, Pantry(state.cabinetIngredientIDs)) }
    EveningScreen(current, model::changeEvening, candidates, lacking, known, busy = closing != null, actions = EveningActions(
        invite = { if (PlusAccess.canHandOut(current.menu, plus.hasPlus)) model.changeEvening { it.invite() } else locked = true },
        shuffle = { model.changeEvening { Evening.shuffled(it, all, catalog, Random.nextLong()) } },
        browse = { browsing = true },
        follow = onFollow,
        keep = { emptied -> closing = model.closeKey(current); model.closeEvening(emptied, catalog, words) },
        discard = { leaving = true; model.discardEvening(); onBack() },
    ), onBack = onBack)
    if (browsing) RecipePickerSheet(catalog, state, onDismiss = { browsing = false }) { recipe ->
        browsing = false
        recipe?.let { picked -> model.changeEvening { it.withMenu(it.menu.adding(picked, catalog)) } }
    }
    // Picked up again where it was asked for, once Plus is bought.
    if (locked) PlusPaywallSheet(PlusReason.General, model.plus, catalog) { locked = false; if (model.plus.hasPlus) model.changeEvening { it.invite() } }
}
