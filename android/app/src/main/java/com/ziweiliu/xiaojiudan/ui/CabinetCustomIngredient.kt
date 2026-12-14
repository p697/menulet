package com.ziweiliu.xiaojiudan.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import java.text.NumberFormat
import java.util.UUID

@Composable internal fun CabinetCustomIngredientEditor(catalog: Catalog, state: AppState, model: MenuletViewModel,
    existing: CustomIngredientRecord? = null, suggestedName: String = "", onDismiss: () -> Unit, onDeleted: () -> Unit = onDismiss) {
    val words = LocalWords.current
    val suggestion = remember(catalog, suggestedName) { suggestCabinetParent(suggestedName, catalog) }
    val id = rememberSaveable { existing?.id ?: "custom_" + UUID.randomUUID() }
    val initialName = rememberSaveable { existing?.name ?: suggestedName.trim() }
    val initialKind = rememberSaveable { existing?.kind ?: suggestion?.kind?.name ?: IngredientKind.spirit.name }
    val initialParent = rememberSaveable { (if (existing != null) existing.parent else suggestion?.id).orEmpty() }
    val initialPercent = rememberSaveable { existing?.abv?.let { NumberFormat.getNumberInstance(words.locale).apply { isGroupingUsed = false; maximumFractionDigits = 3 }.format(it * 100) }.orEmpty() }
    var name by rememberSaveable { mutableStateOf(initialName) }
    var kind by rememberSaveable { mutableStateOf(initialKind) }
    var parent by rememberSaveable { mutableStateOf(initialParent.ifBlank { null }) }
    var percent by rememberSaveable { mutableStateOf(initialPercent) }
    var parentQuery by rememberSaveable { mutableStateOf("") }
    var choosingParent by rememberSaveable { mutableStateOf(false) }
    val list = rememberLazyListState()
    LaunchedEffect(choosingParent) {
        // Reveal the chooser and the first options even when the name field was using the software keyboard.
        if (choosingParent) list.animateScrollToItem(2)
    }
    var discard by rememberSaveable { mutableStateOf(false) }
    var deleting by rememberSaveable { mutableStateOf(false) }
    val save = rememberCabinetSave(model, onDismiss)
    val deletion = rememberCabinetSave(model, onDeleted)
    val busy = save.saving || deletion.saving
    val dirty = name != initialName || kind != initialKind || parent.orEmpty() != initialParent || percent != initialPercent
    val close = { if (!busy) { if (dirty) discard = true else onDismiss() } }
    val parents = remember(catalog, kind, parentQuery, words) {
        val term = L10n.searchKey(parentQuery)
        catalog.ingredients.values.filter { ingredient -> !ingredient.isCustom && ingredient.id !in Catalog.stapleIDs && ingredient.kind.name == kind &&
            (term.isEmpty() || (listOf(words.ingredientName(ingredient), ingredient.nameEn) + ingredient.aliases).any { term in L10n.searchKey(it) }) }.sortedBy(words::ingredientName)
    }
    val duplicate = remember(catalog, name, id, words) { val term = L10n.searchKey(name)
        if (term.isEmpty()) null else catalog.ingredients.values.firstOrNull { it.id != id && term in (listOf(words.ingredientName(it), it.nameEn) + it.aliases).filter(String::isNotBlank).map(L10n::searchKey) }
    }
    val references = remember(state.customIngredients, state.personalRecipes, state.drinkMenus, state.journal, id) { state.cabinetReferences(id) }
    CabinetEditorSurface(close) {
        val focus = LocalFocusManager.current
        BackHandler { close() }
        Column {
            PageBar(tr(if (existing == null) "自定义材料" else "编辑材料"), close) {
                TextButton(modifier = Modifier.testTag("cabinet.custom.save"), enabled = !busy && validCustomIngredient(name, percent), onClick = {
                    val selectedParent = parent?.let(catalog::ingredient)
                    val record = CustomIngredientRecord(id, name.trim(), selectedParent?.kind?.name ?: kind,
                        parent = selectedParent?.id, abv = percent.takeIf(String::isNotBlank)?.let(L10n::decimal)?.div(100.0),
                        createdAt = existing?.createdAt ?: nowISO())
                    save.submit { update { old ->
                        // An imported/deleted record must not be silently recreated by a stale editor.
                        if (existing != null) require(old.customIngredients.any { it.id == id })
                        old.copy(customIngredients = old.customIngredients.filterNot { it.id == id } + record,
                            cabinet = if (existing == null && id !in old.cabinetIngredientIDs) old.cabinet + CabinetItem(id, name = record.name)
                                else old.cabinet.map { if (it.ingredient == id) it.copy(name = record.name) else it },
                            shoppingList = old.shoppingList.map { if (it.ingredient == id) it.copy(name = record.name) else it })
                    } }
                }) { Text(tr(if (save.saving) "保存中…" else "保存")) }
            }
            LazyColumn(state = list, contentPadding = PaddingValues(24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                item {
                    OutlinedTextField(name, { name = it }, enabled = !busy, label = { Text(tr("名称")) }, singleLine = true, modifier = Modifier.fillMaxWidth().testTag("cabinet.custom.name"),
                        isError = name.trim().codePointCount(0, name.trim().length) > 40,
                        supportingText = { Text(words.tr("名字短一点，{0} 个字以内就好。", 40)) })
                }
                if (duplicate != null && existing == null) item {
                    OutlinedCard(Modifier.fillMaxWidth()) {
                        Column(Modifier.padding(16.dp)) {
                            Text(words.tr("已有同名材料：{0}", words.ingredientName(duplicate)))
                            TextButton(enabled = !busy, onClick = { save.submit { update { old -> if (duplicate.id in old.cabinetIngredientIDs) old else old.copy(cabinet = old.cabinet + CabinetItem(duplicate.id)) } } }) { Text(tr("使用已有材料")) }
                        }
                    }
                }
                item { Text(tr("归类"), style = MaterialTheme.typography.titleMedium)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        IngredientKind.entries.forEach { value -> FilterChip(kind == value.name, enabled = !busy, onClick = {
                            if (kind != value.name) { parent = null; percent = ""; parentQuery = "" }; kind = value.name
                        }, label = { Text(words.label(value)) }) }
                    }
                }
                item {
                    Text(tr("相当于"), style = MaterialTheme.typography.titleMedium)
                    ListItem(modifier = Modifier.testTag("cabinet.custom.parent").clickable(enabled = !busy) { focus.clearFocus(); choosingParent = !choosingParent },
                        headlineContent = { Text(parent?.let(catalog::ingredient)?.let(words::ingredientName) ?: words.tr("都不是")) },
                        supportingContent = { Text(tr("选中后，需要这种材料的配方也会使用它。")) },
                        trailingContent = { Icon(if (choosingParent) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, tr("选择材料")) })
                    if (choosingParent) OutlinedTextField(parentQuery, { parentQuery = it }, enabled = !busy, label = { Text(tr("搜索材料")) }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                }
                if (choosingParent) {
                    item { TextButton(enabled = !busy, onClick = { parent = null; choosingParent = false }) { Text(tr("都不是")) } }
                    items(parents, key = { it.id }, contentType = { "parent" }) { ingredient ->
                        ListItem(modifier = Modifier.testTag("cabinet.custom.parent.${ingredient.id}").clickable(enabled = !busy) { parent = ingredient.id; kind = ingredient.kind.name; choosingParent = false },
                            headlineContent = { Text(words.ingredientName(ingredient)) }, supportingContent = { Text(ingredient.nameEn) },
                            trailingContent = { RadioButton(parent == ingredient.id, onClick = null) })
                    }
                }
                item {
                    OutlinedTextField(percent, { percent = it }, enabled = !busy, label = { Text(tr("酒精度")) }, suffix = { Text("%") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), singleLine = true, modifier = Modifier.fillMaxWidth().testTag("cabinet.custom.abv"),
                        isError = percent.isNotBlank() && L10n.decimal(percent)?.let { it in 0.0..100.0 } != true,
                        supportingText = { Text(tr("可留空，按所属材料估算；填写 0 到 100。")) })
                }
                if (existing != null) item {
                    HorizontalDivider()
                    if (references.total > 0) {
                        Text(tr("这项材料仍被使用，暂时不能删除。"), Modifier.padding(top = 16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text(listOfNotNull(
                            references.recipes.takeIf { it > 0 }?.let { words.count("{0} 份个人配方", it) },
                            references.menus.takeIf { it > 0 }?.let { words.count("{0} 份酒单", it) },
                            references.journal.takeIf { it > 0 }?.let { words.count("{0} 篇酒记", it) },
                            references.children.takeIf { it > 0 }?.let { words.count("{0} 样下级材料", it) },
                        ).joinToString(words.listSeparator), style = MaterialTheme.typography.bodySmall)
                    }
                    TextButton(enabled = !busy && references.total == 0, onClick = { deleting = true }) { Text(tr("删除自定义材料"), color = if (references.total == 0) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant) }
                }
            }
        }
    }
    if (discard) CabinetDiscardDialog(onDiscard = onDismiss, onKeep = { discard = false })
    if (deleting) AlertDialog(onDismissRequest = { if (!busy) deleting = false }, title = { Text(tr("删除自定义材料？")) },
        text = { Text(tr("将同时从酒柜和购物清单移除；此操作无法撤销。")) },
        confirmButton = { TextButton(enabled = !busy && references.total == 0, onClick = { deletion.submit { update { it.deleteCabinetCustomIngredient(id) } } }) { Text(tr("删除"), color = MaterialTheme.colorScheme.error) } },
        dismissButton = { TextButton(enabled = !busy, onClick = { deleting = false }) { Text(tr("取消")) } })
}
