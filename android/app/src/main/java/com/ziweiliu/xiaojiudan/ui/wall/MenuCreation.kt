package com.ziweiliu.xiaojiudan.ui.wall

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.coast.CoastImage
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * How the drinks of a new menu are chosen (iOS `MenuCreationSheet`). `create` is given the menu and the panel its editor
 * opens on. Picking from the colour card is not a way here yet; what can be made at home stands in its place.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable internal fun MenuCreation(catalog: Catalog, state: AppState, onCabinet: () -> Unit, create: (DrinkMenu, String) -> Unit, dismiss: () -> Unit) {
    val words = LocalWords.current
    var picking by rememberSaveable { mutableStateOf(false) }
    val ready by produceState<List<Recipe>?>(null, catalog, state.cabinet, state.preferredVersions, state.settings.showNonAlcoholic) {
        value = if (state.cabinet.isEmpty()) emptyList() else withContext(Dispatchers.Default) {
            MenuBuilder(catalog).menu(Pantry(state.cabinetIngredientIDs), preferred = state.preferredVersions.associate { it.cocktail to it.recipe },
                includesNonAlcoholic = state.settings.showNonAlcoholic).ready.filterNot { it.usesSubstitute }.map { it.recipe }
        }
    }
    val home = ready
    if (picking) {
        if (home != null) ReadyMenuPicker(home, catalog, state.cabinetIngredientIDs, dismiss) { create(it, ""); dismiss() }
        return
    }
    ModalBottomSheet(dismiss, containerColor = LocalInk.current.paper, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(start = 24.dp, end = 24.dp, bottom = 20.dp)) {
            Text(words.tr("新建酒单"), Modifier.semantics { heading() }.padding(bottom = 4.dp), style = LocalInkType.current.item(18f), color = LocalInk.current.inkSoft)
            Way("从原料开始", "选好这次的材料，再挑能调的酒。", "post0.webp", "menus.create-ingredients") { create(DrinkMenu.create(), "ingredients"); dismiss() }
            HandRule(seed = 141, color = LocalInk.current.inkFaint)
            Way("直接选酒", "加入喜欢的配方，也可以现场新建特调。", "post3.webp", "menus.create-drinks") { create(DrinkMenu.create(), "drinks"); dismiss() }
            if (home != null) {
                HandRule(seed = 140, color = LocalInk.current.inkFaint)
                if (home.isEmpty()) Way("我的酒柜", "手边的材料还少", "post1.webp", "menus.create-cabinet") { dismiss(); onCabinet() }
                else Way("用酒柜生成", "挑几杯喜欢的", "post1.webp", "menus.create-home") { picking = true }
            }
        }
    }
}

@Composable private fun Way(title: String, note: String, plate: String, tag: String, choose: () -> Unit) {
    val words = LocalWords.current
    val type = LocalInkType.current
    Row(Modifier.fillMaxWidth().testTag(tag).clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClick = choose).padding(vertical = 20.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
        if (LocalDensity.current.fontScale < STACKED_TYPE) CoastImage(plate, Modifier.size(70.dp, 56.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(words.tr(title), style = type.title(23f), color = LocalInk.current.ink)
            Text(words.tr(note), style = type.body(15f), color = LocalInk.current.inkSoft)
        }
    }
}
