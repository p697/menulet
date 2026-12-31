package com.ziweiliu.xiaojiudan.ui.party

import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalView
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
    val view = LocalView.current
    val night by model.notes.night.collectAsStateWithLifecycle()
    val plus by model.plus.state.collectAsStateWithLifecycle()
    val saves by model.saves.collectAsStateWithLifecycle()
    val content by model.content.collectAsStateWithLifecycle()
    var browsing by rememberSaveable { mutableStateOf(false) }
    var locked by remember { mutableStateOf(false) }
    var leaving by remember { mutableStateOf(false) }
    /** Nothing could be picked: there is too little at home. */
    var bare by remember { mutableStateOf(false) }
    /** The save that puts this evening away. It outlives the evening, which is gone once it is written. */
    var closing by rememberSaveable { mutableStateOf<String?>(null) }
    val drinks by produceState<List<DrinkSummary>?>(null, state.cabinet, state.preferredVersions, catalog) {
        value = withContext(Dispatchers.Default) { Evening.menu(state, catalog) }
    }
    LaunchedEffect(closing, saves) {
        val key = closing ?: return@LaunchedEffect
        when (saves[key]) {
            SaveStatus.SAVED -> { model.consumeSave(key); leaving = true; view.felt(kept = true); onKept() }
            SaveStatus.SAVING -> Unit
            null -> closing = null
        }
    }
    val all = drinks ?: return
    LaunchedEffect(night == null, all, closing == null) {
        if (leaving || closing != null) return@LaunchedEffect
        // Written away just before the app was stopped, it must not be put away again.
        if (night?.let(state::hasPutAway) == true) model.discardEvening()
        else if (night == null) Evening.picked(all, catalog, words, Random.nextLong()).let { if (it == null) bare = true else model.startEvening(it) }
    }
    // Stays as it was while its page turns away.
    val last = remember { arrayOfNulls<PartyNight>(1) }
    val current = night ?: last[0].takeIf { leaving || closing != null }
    if (current == null) { if (bare && !leaving) EveningBare(onShelf, { model.startEvening(Evening.blank(words)); browsing = true }, onBack); return }
    last[0] = current
    val candidates = remember(all) { PartyPick.candidates(all) }
    val known = remember(current.menu, catalog) { current.menu.catalog(catalog) }
    val lacking = remember(current.menu, catalog, state.cabinet) { current.lacking(catalog, Pantry(state.cabinetIngredientIDs)) }
    val shelf = remember(current, catalog, state.cabinet, content.bundle, plus.hasPlus, words) {
        EveningShelf(if (current.stage == PartyNight.Stage.closing) state.bottlesOpened(current, catalog, words) else emptyList(), content.bundle?.programs.orEmpty(), plus.hasPlus)
    }
    EveningScreen(current, model::changeEvening, candidates, lacking, known, busy = closing != null || leaving, actions = EveningActions(
        invite = { if (PlusAccess.canHandOut(current.menu, plus.hasPlus)) model.changeEvening { it.invite() } else locked = true },
        shuffle = { model.changeEvening { Evening.shuffled(it, all, catalog, Random.nextLong()) } },
        browse = { browsing = true },
        follow = onFollow,
        keep = { emptied -> closing = model.closeKey(current); model.closeEvening(emptied, catalog, words) },
        discard = { leaving = true; model.discardEvening(); onBack() },
    ), onBack = onBack, shelf = shelf)
    if (browsing) RecipePickerSheet(catalog, state, onDismiss = { browsing = false }, allowsNone = false) { recipe ->
        browsing = false
        recipe?.let { picked -> model.changeEvening { it.withMenu(it.menu.adding(picked, catalog)) } }
    }
    // Picked up again where it was asked for, once Plus is bought.
    if (locked) PlusPaywallSheet(PlusReason.General, model.plus, catalog) { locked = false; if (model.plus.hasPlus) model.changeEvening { it.invite() } }
}
