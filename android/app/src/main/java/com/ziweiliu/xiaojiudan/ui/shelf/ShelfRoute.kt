package com.ziweiliu.xiaojiudan.ui.shelf

import androidx.compose.runtime.*
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.colourKey
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.*

/** The shelf over the records. Photos and lists still go through the scanner's own page. */
@Composable internal fun ShelfRoute(catalog: Catalog, state: AppState, menu: HomeMenu, model: MenuletViewModel, onRecipe: (String) -> Unit, onScan: () -> Unit, onBack: () -> Unit) {
    val next = rememberNextBottle(catalog, state)
    val toggle = rememberPaintToggle(state, model, catalog, onRecipe)
    var adding by remember { mutableStateOf<String?>(null) }
    adding?.let { CabinetCustomIngredientEditor(catalog, state, model, suggestedName = it, onDismiss = { adding = null }) }
    PaintShelfPage(remember(catalog) { catalog.pans() },
        remember(menu, state.cabinet, next) { ShelfSupply(state.cabinetIngredientIDs, menu.ready.associate { it.recipe.colourKey to it.recipe }, next) },
        next?.let { catalog[it.ingredient] }, photo = null,
        actions = ShelfActions(toggle = { toggle(it.id) }, stock = model::stockPans, takePhoto = onScan, choosePhoto = onScan, bringList = onScan, custom = { adding = it }),
        close = onBack)
}
