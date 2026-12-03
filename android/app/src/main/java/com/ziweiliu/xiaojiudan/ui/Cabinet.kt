@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.animation.Crossfade
import androidx.compose.foundation.clickable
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
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalContext
import com.ziweiliu.xiaojiudan.platform.LanguageController
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * "酒柜" (iOS `CabinetScreen`): what is at home, drawn as bottles on hand-drawn shelves; the one bottle worth buying
 * next; and the shopping list that brings new bottles in. Top to bottom: the title and a one-line count; 翻翻冰箱 while
 * the cabinet makes few drinks, a nudge for everyday things when nothing can be made, or else the next bottle; the
 * shopping list, folded after three rows; then the shelves. An empty cabinet shows a ghost shelf with one "add" button.
 *
 * Selection mode, entered from the header or by holding a bottle: a tap circles a bottle instead of opening it,
 * everything above the shelves steps back, and a bar pinned to the bottom acts on the picked ones.
 */
@Composable fun CabinetScreen(catalog: Catalog, state: AppState, model: MenuletViewModel, onAdd: () -> Unit, onRecipe: (String) -> Unit, onKitchen: () -> Unit, onNextBottle: () -> Unit, onScan: () -> Unit, onCreateMenu: (Set<String>) -> Unit = {}) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val context = LocalContext.current
    var detail by rememberSaveable { mutableStateOf<String?>(null) }
    var selection by rememberSaveable { mutableStateOf<List<String>?>(null) }
    var removing by rememberSaveable { mutableStateOf(false) }
    var editingCustom by rememberSaveable { mutableStateOf<String?>(null) }
    val owned = state.cabinetIngredientIDs
    var kitchenDismissedFor by rememberSaveable { mutableStateOf<List<String>>(emptyList()) }
    val picked = selection.orEmpty().toSet().intersect(owned)
    val saver = rememberCabinetSave(model) { removing = false; selection = null }
    val pantry = remember(state.cabinet) { Pantry(owned) }
    val matches = remember(catalog, pantry, state.settings.showNonAlcoholic) {
        Matcher(catalog).matchAll(pantry).filter { it.canMake && (state.settings.showNonAlcoholic || !it.recipe.isNonAlcoholic) }
    }
    val readyCount = remember(matches) { matches.filter { !it.usesSubstitute }.distinctBy { it.recipe.cocktailID }.size }
    val swapCount = remember(matches) { matches.distinctBy { it.recipe.cocktailID }.size - readyCount }
    val suggestions by produceState(emptyList<BottleSuggestion>(), catalog, pantry, state.settings.showNonAlcoholic) {
        value = if (owned.isEmpty()) emptyList() else withContext(Dispatchers.Default) {
            NextBottleAdvisor(catalog).suggestions(pantry, limit = 6, includesNonAlcoholic = state.settings.showNonAlcoholic)
        }
    }
    val bottles = remember(catalog, state.cabinet, words) { shelfBottles(catalog, state.cabinet, words) }
    val onList = remember(state.shoppingList) { state.shoppingList.mapTo(mutableSetOf()) { it.ingredient } }
    val next = suggestions.firstOrNull { it.ingredient !in onList && it.unlocks.isNotEmpty() }?.let { s -> catalog[s.ingredient]?.let { s to it } }
    val runningLow = remember(bottles, onList) { bottles.filter { it.isRunningLow && it.ingredient.id !in onList }.map { it.ingredient }.distinctBy { it.id } }
    val pounds = remember(context) { LanguageController.systemLanguageTags(context).firstOrNull()?.let { java.util.Locale.forLanguageTag(it).country == "US" } == true }
    val makes = readyCount + swapCount
    val showsKitchen = owned.isNotEmpty() && readyCount < 3 && kitchenDismissedFor != owned.sorted()
    // Bottles at home, yet nothing to make and no single bottle that would change that.
    val starting = owned.isNotEmpty() && makes == 0 && suggestions.isEmpty()
    val hasList = state.shoppingList.isNotEmpty() || runningLow.isNotEmpty()
    val selecting = selection != null
    val fontScale = LocalDensity.current.fontScale
    fun addToList(id: String, reason: String) = model.change { upsertShopping(ShoppingItemRecord(id, reason = reason)) }
    androidx.activity.compose.BackHandler(selecting) { if (!saver.saving) selection = null }
    Column(Modifier.fillMaxSize()) {
        BoxWithConstraints(Modifier.weight(1f)) {
            // Bottles per plank: fewer as names get bigger, so they never collide.
            val columns = run {
                val phone = if (fontScale >= 1.5f) 2 else if (fontScale >= 1.3f) 3 else 4
                maxOf(phone, minOf(10, ((maxWidth.value - 44) / if (fontScale >= 1.5f) 180 else if (fontScale >= 1.3f) 145 else 110).toInt()))
            }
            val lines = remember(bottles, columns) { ShelfLine.layout(bottles, columns) }
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 22.dp, end = 22.dp, bottom = 40.dp)) {
                item("header") {
                    Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.Top) {
                        if (selecting) Text(words.count("已选 {0} 样", picked.size), Modifier.weight(1f).padding(top = 10.dp), style = type.display(28f), color = ink.ink)
                        else PageHeader(words.tr("酒柜"), "Home Bar", null, Modifier.weight(1f).padding(top = 6.dp))
                        if (selecting) InkButton(words.tr("完成"), { if (!saver.saving) selection = null }, Modifier.offset(x = 12.dp).padding(top = 8.dp), InkButtonKind.Quiet)
                        else Row(Modifier.offset(x = 12.dp)) {
                            IconButton(onClick = onScan) { Icon(Icons.Outlined.PhotoCamera, tr("识别材料"), tint = ink.ink) }
                            if (owned.isNotEmpty()) IconButton(onClick = { selection = emptyList() }) { Icon(Icons.Outlined.Checklist, tr("选择"), tint = ink.ink) }
                            IconButton(onClick = onAdd) { Icon(Icons.Outlined.Add, tr("添加材料"), tint = ink.ink) }
                        }
                    }
                    if (owned.isNotEmpty()) {
                        val drinks = when { readyCount > 0 -> words.count("今晚能调 {0} 杯", readyCount); swapCount > 0 -> words.count("换一样材料能调 {0} 杯", swapCount)
                            else -> words.tr("还调不出一杯") }
                        Text(words.count("{0} 样材料", owned.size) + " · " + drinks, Modifier.padding(top = 4.dp), style = type.body(15f), color = ink.inkSoft)
                        if (readyCount > 0 && swapCount > 0) Text(words.count("另有 {0} 杯换一样材料也能调", swapCount), style = type.body(15f), color = ink.inkSoft)
                    }
                }
                // Picking bottles: what sits above the shelves steps back, in place, so the shelves do not jump.
                item("notes") {
                    Column(Modifier.alpha(if (selecting) .35f else 1f).then(if (selecting) Modifier.clearAndSetSemantics { } else Modifier)) {
                        val enabled = !selecting
                        when {
                            owned.isEmpty() -> EmptyShelf(onAdd, Modifier.padding(top = if (hasList) 30.dp else 90.dp))
                            showsKitchen -> FridgeNote({ if (enabled) onKitchen() }, { kitchenDismissedFor = owned.sorted() }, Modifier.padding(top = 20.dp))
                            starting -> StarterNote({ if (enabled) onAdd() }, Modifier.padding(top = 20.dp))
                            // Handed to the list: the next best takes its place.
                            makes < FEW_READY -> Crossfade(next?.first?.ingredient, label = "next") { shown ->
                                next?.takeIf { it.first.ingredient == shown }?.let { (suggestion, ingredient) ->
                                    NextBottleNote(suggestion, ingredient, { if (enabled) addToList(ingredient.id, ShoppingReason.forRecipes(suggestion.unlocks).stored) },
                                        { if (enabled) onNextBottle() }, Modifier.padding(top = 20.dp))
                                }
                            }
                        }
                        if (hasList) ShoppingList(state.shoppingList, runningLow, catalog, pounds,
                            // Bought: off the list and into the cabinet, and a restocked bottle is no longer running low.
                            markBought = { ids -> model.change { update { old -> old.copy(
                                cabinet = old.cabinet.map { if (it.ingredient in ids && it.isRunningLow) it.copy(isRunningLow = false) else it } +
                                    ids.filter { it !in old.cabinetIngredientIDs }.map { CabinetItem(it) },
                                shoppingList = old.shoppingList.filterNot { it.ingredient in ids }) } } },
                            remove = { id -> model.change { removeShopping(id) } },
                            addRunningLow = { runningLow.forEach { addToList(it.id, ShoppingReason.RunningLow.stored) } },
                            modifier = Modifier.padding(top = 30.dp))
                    }
                }
                if (owned.isNotEmpty()) {
                    item("shelves-heading") { MenuSectionHeader(words.tr("柜子里"), "On the shelves", Modifier.padding(top = 34.dp)) }
                    items(lines, key = { it.key }, contentType = { it::class }) { line ->
                        when (line) {
                            is ShelfLine.Label -> ShelfLabel(line.tier, line.count, Modifier.padding(top = if (line.tier == lines.firstOrNull()?.let { (it as? ShelfLine.Label)?.tier }) 16.dp else 18.dp, bottom = 8.dp))
                            is ShelfLine.Row -> ShelfRow(line.bottles, columns, InkRandom.hash(line.tier.name) + line.index, selection?.toSet(),
                                tap = { bottle -> val id = bottle.ingredient.id
                                    if (selection == null) detail = id else if (!saver.saving) selection = selection.orEmpty().let { if (id in it) it - id else it + id } },
                                hold = { bottle -> if (!saver.saving) selection = (selection.orEmpty() + bottle.ingredient.id).distinct() },
                                modifier = Modifier.padding(top = if (line.index == 0) 0.dp else 16.dp))
                        }
                    }
                    if (!selecting) item("more") {
                        Row(Modifier.padding(top = 24.dp).offset(x = (-12).dp)) {
                            if (makes >= FEW_READY && suggestions.isNotEmpty()) InkButton(words.tr("下一瓶买什么"), onNextBottle, kind = InkButtonKind.Quiet,
                                icon = Icons.AutoMirrored.Outlined.ArrowForward, iconTrailing = true)
                            if (!showsKitchen) InkButton(words.tr("翻翻冰箱"), onKitchen, kind = InkButtonKind.Quiet, icon = Icons.AutoMirrored.Outlined.ArrowForward, iconTrailing = true)
                        }
                    }
                }
            }
        }
        if (selecting) Column(Modifier.fillMaxWidth().paperFade(ink, 18f).padding(start = 22.dp, end = 22.dp, top = 18.dp, bottom = 8.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            val enabled = picked.isNotEmpty() && !saver.saving
            val allLow = picked.isNotEmpty() && state.cabinet.filter { it.ingredient in picked }.all { it.isRunningLow }
            InkButton(words.tr("用这些原料制作酒单"), { onCreateMenu(picked) }, Modifier.fillMaxWidth(), InkButtonKind.Quiet, enabled = enabled)
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                InkButton(words.tr(if (allLow) "取消快用完" else "标为快用完"), {
                    val ids = picked.toSet(); saver.submit { update { old -> old.copy(cabinet = old.cabinet.map { if (it.ingredient in ids) it.copy(isRunningLow = !allLow) else it }) } }
                }, Modifier.weight(1f), InkButtonKind.Secondary, enabled = enabled)
                InkButton(words.tr("拿走"), { removing = true }, Modifier.weight(1f), enabled = enabled)
            }
        }
    }
    detail?.let(catalog::ingredient)?.let { ingredient ->
        CabinetIngredientDetail(ingredient, catalog, state, model, onDismiss = { detail = null }, onRecipe = onRecipe, onEditCustom = {
            editingCustom = state.customIngredients.firstOrNull { it.id == ingredient.id }?.let { StorageJson.format.encodeToString(CustomIngredientRecord.serializer(), it) }
        })
    }
    editingCustom?.let { encoded ->
        val record = remember(encoded) { StorageJson.format.decodeFromString(CustomIngredientRecord.serializer(), encoded) }
        CabinetCustomIngredientEditor(catalog, state, model, record, onDismiss = { editingCustom = null }, onDeleted = { editingCustom = null; detail = null })
    }
    if (removing) CabinetRemovalDialog(catalog, state, picked, saver.saving, { removing = false }) {
        val ids = picked.toSet(); saver.submit { update { old -> old.copy(cabinet = old.cabinet.filterNot { it.ingredient in ids }) } }
    }
}
