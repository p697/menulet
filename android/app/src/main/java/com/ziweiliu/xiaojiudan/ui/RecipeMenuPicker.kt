@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import kotlinx.serialization.json.JsonPrimitive
import java.util.UUID

@Composable internal fun RecipeMenuPicker(snapshot: RecipeSnapshot, state: AppState, model: MenuletViewModel, onDismiss: () -> Unit) {
    val words = LocalWords.current
    val token = rememberSaveable { UUID.randomUUID().toString() }
    val saveKey = "recipe-menu-$token"
    val saves by model.saves.collectAsState()
    val busy = saves[saveKey] == SaveStatus.SAVING
    var creating by rememberSaveable { mutableStateOf(false) }
    var title by rememberSaveable { mutableStateOf("") }
    LaunchedEffect(saves[saveKey]) { if (saves[saveKey] == SaveStatus.SAVED) { model.consumeSave(saveKey); onDismiss() } }
    ModalBottomSheet(onDismissRequest = { if (!busy) onDismiss() }) {
        LazyColumn(Modifier.heightIn(max = 620.dp), contentPadding = PaddingValues(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            item { Text(tr("加入酒单"), style = MaterialTheme.typography.headlineMedium) }
            items(state.drinkMenus.filter { !MenuDocument.decode(it).menu.isArchived }, key = ::menuId) { raw ->
                val menu = MenuDocument.decode(raw).menu
                val exists = menu.drinks.any { it.snapshot.recipe.id == snapshot.recipe.id }
                ListItem(headlineContent = { Text(displayedMenu(menu, raw, words).displayTitle(words)) },
                    supportingContent = { Text(words.count("{0} 杯", menu.drinks.size)) },
                    trailingContent = { Icon(if (exists) Icons.Outlined.CheckCircle else Icons.Outlined.Add, null) },
                    modifier = Modifier.clickable(enabled = !busy && !exists && menu.drinks.size < 100) {
                        model.save(saveKey) {
                            update { current -> current.copy(drinkMenus = current.drinkMenus.map { value ->
                                if (menuId(value) != menu.id) value else {
                                    val document = MenuDocument.decode(value)
                                    if (document.menu.drinks.any { it.snapshot.recipe.id == snapshot.recipe.id }) value
                                    else document.withMenu(document.menu.copy(drinks = document.menu.drinks + DrinkMenu.Drink(snapshot = snapshot.copy(servings = 1)), modifiedAt = JsonPrimitive(nowISO()))).encode()
                                }
                            }) }
                        }
                    })
            }
            item {
                TextButton(enabled = !busy, onClick = { creating = !creating }) { Icon(Icons.Outlined.Add, null); Spacer(Modifier.width(8.dp)); Text(tr("新建酒单")) }
                if (creating) {
                    OutlinedTextField(title, { title = it.take(120) }, enabled = !busy, label = { Text(tr("酒单名称")) }, modifier = Modifier.fillMaxWidth())
                    Button(enabled = !busy && title.isNotBlank(), onClick = { model.save(saveKey) {
                        val menu = DrinkMenu.create(title.trim()).copy(drinks = listOf(DrinkMenu.Drink(snapshot = snapshot.copy(servings = 1))))
                        update { it.copy(drinkMenus = it.drinkMenus + MenuDocument.create(menu).encode()) }
                    } }, modifier = Modifier.fillMaxWidth().padding(top = 12.dp)) { Text(tr("保存")) }
                }
                if (busy) LinearProgressIndicator(Modifier.fillMaxWidth().padding(vertical = 16.dp))
            }
        }
    }
}
