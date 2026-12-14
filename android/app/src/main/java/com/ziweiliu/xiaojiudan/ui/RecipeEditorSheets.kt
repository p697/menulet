@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.CustomIngredientRecord
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

@Composable internal fun RecipeEditorMeasureSheet(item: EditableRecipeMeasure, catalog: Catalog, onDismiss: () -> Unit,
    onChange: (EditableRecipeMeasure) -> Unit, onReplace: () -> Unit, onRemove: () -> Unit) {
    val words = LocalWords.current
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).imePadding().padding(horizontal = 24.dp, vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Text(catalog[item.ingredient]?.let(words::ingredientName) ?: item.ingredient, style = MaterialTheme.typography.headlineMedium)
            OutlinedTextField(item.amount, { onChange(item.copy(amount = it.take(32))) }, singleLine = true,
                label = { Text(tr("用量")) }, suffix = { Text(item.unitLabel(item.unit, words)) }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                isError = item.item() == null, supportingText = { if (item.item() == null) Text(tr("用量要写成大于 0 的数字")) else item.reading(words)?.let { Text(it) } }, modifier = Modifier.fillMaxWidth())
            RecipeEditorEnumChoice(tr("单位"), item.unit.name, EditableRecipeMeasure.units.map { it.name to item.unitLabel(it, words) }) { onChange(item.copy(unit = AmountUnit.valueOf(it))) }
            Row(verticalAlignment = Alignment.CenterVertically) { Text(tr("可选材料"), Modifier.weight(1f)); Switch(item.optional, { onChange(item.copy(optional = it)) }) }
            OutlinedTextField(item.note, { onChange(item.copy(note = it.take(2000))) }, label = { Text(tr("笔记")) }, modifier = Modifier.fillMaxWidth(), minLines = 2)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                TextButton(onClick = onReplace) { Icon(Icons.Outlined.SwapHoriz, null); Text(tr("这次换一下")) }
                TextButton(onClick = onRemove, colors = ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colorScheme.error)) { Icon(Icons.Outlined.DeleteOutline, null); Text(tr("删掉")) }
            }
            Button(onClick = onDismiss, modifier = Modifier.fillMaxWidth()) { Text(tr("完成")) }
            Spacer(Modifier.height(16.dp))
        }
    }
}

/** Build the normalized names once per open picker. Exact names precede prefixes, then partial matches. */
@Composable internal fun ingredientChoices(
    catalog: Catalog, words: L10n, query: String, forBar: Boolean = false,
): List<Ingredient>? {
    val choices by produceState<List<IngredientTerm>?>(null, catalog, words, forBar) {
        value = withContext(Dispatchers.Default) {
            val rows = catalog.ingredients.values.mapNotNull { item ->
                ensureActive()
                if (forBar && !BarCup.accepts(item)) null else IngredientTerm(item, words)
            }
            if (forBar) rows else rows.sortedBy { it.name }
        }
    }
    val term = L10n.searchKey(query)
    val filtered by produceState<Pair<String, List<Ingredient>>?>(null, choices, term) {
        val index = choices ?: return@produceState
        value = withContext(Dispatchers.Default) {
            val results = Array(3) { mutableListOf<Ingredient>() }
            for (entry in index) {
                ensureActive()
                val rank = entry.rank(term)
                if (rank in results.indices) results[rank] += entry.item
            }
            term to results.flatMap { it }
        }
    }
    // Do not accept a tap against stale "Ginger" results while searching for "Gin".
    return filtered?.takeIf { it.first == term }?.second
}

@Composable internal fun RecipeEditorIngredientSheet(catalog: Catalog, model: MenuletViewModel, initialQuery: String, onDismiss: () -> Unit, onChoose: (Ingredient) -> Unit) {
    val words = LocalWords.current
    var query by rememberSaveable(initialQuery) { mutableStateOf(initialQuery) }
    var creating by rememberSaveable { mutableStateOf(false) }
    var name by rememberSaveable { mutableStateOf("") }
    var parent by rememberSaveable { mutableStateOf<String?>(null) }
    var kind by rememberSaveable { mutableStateOf(IngredientKind.syrup.name) }
    var abv by rememberSaveable { mutableStateOf("") }
    val saves by model.saves.collectAsState()
    val customID = rememberSaveable { "custom_" + UUID.randomUUID().toString() }
    val saveKey = "recipe-ingredient-$customID"
    val busy = saves[saveKey] == SaveStatus.SAVING
    val chosenParent = parent?.let(catalog::ingredient)
    val customIngredient = Ingredient(customID, name.trim(), kind = chosenParent?.kind ?: IngredientKind.valueOf(kind), parent = parent,
        abv = L10n.decimal(abv) ?: chosenParent?.abv, vessel = chosenParent?.vessel ?: VesselShape.tallBottle, color = chosenParent?.color ?: "#DCE8E4")
    LaunchedEffect(saves[saveKey]) {
        if (saves[saveKey] == SaveStatus.SAVED) { model.consumeSave(saveKey); onChoose(customIngredient) }
    }
    val choices = ingredientChoices(catalog, words, query)
    ModalBottomSheet(onDismissRequest = { if (!busy) onDismiss() }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().fillMaxHeight(.85f).imePadding()) {
            Text(tr(if (creating) "自建材料" else "选一种材料"), Modifier.padding(horizontal = 24.dp, vertical = 12.dp), style = MaterialTheme.typography.headlineMedium)
            if (!creating) {
                OutlinedTextField(query, { query = it.take(200) }, Modifier.fillMaxWidth().padding(horizontal = 24.dp), label = { Text(tr("搜索材料")) }, singleLine = true, leadingIcon = { Icon(Icons.Outlined.Search, null) })
                TextButton(onClick = { name = query; creating = true }, modifier = Modifier.padding(horizontal = 24.dp)) { Icon(Icons.Outlined.Add, null); Text(tr("自建材料")) }
                LazyColumn(Modifier.weight(1f)) { items(choices.orEmpty(), key = { it.id }) { ingredient ->
                    ListItem(headlineContent = { Text(words.ingredientName(ingredient)) }, supportingContent = { Text(listOf(ingredient.nameEn, words.label(ingredient.kind)).filter(String::isNotBlank).joinToString(" · ")) }, modifier = Modifier.clickable { onChoose(ingredient) })
                } }
            } else {
                val chosen = parent?.let(catalog::ingredient)
                val amount = L10n.decimal(abv)
                val valid = name.isNotBlank() && (abv.isBlank() || amount != null && amount in 0.0..100.0)
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 24.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    OutlinedTextField(name, { name = it.take(120) }, label = { Text(tr("名字")) }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                    RecipeEditorEnumChoice(tr("种类"), kind, IngredientKind.entries.map { it.name to words.label(it) }) { kind = it; parent = null }
                    Text(tr("选一种材料"), style = MaterialTheme.typography.titleMedium)
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        item { FilterChip(parent == null, { parent = null }, label = { Text(tr("都不是")) }) }
                        items(catalog.ingredients.values.filter { !it.isCustom && it.kind.name == kind }.sortedBy(words::ingredientName), key = { it.id }) { ingredient ->
                            FilterChip(parent == ingredient.id, { parent = ingredient.id }, label = { Text(words.ingredientName(ingredient)) })
                        }
                    }
                    OutlinedTextField(abv, { abv = it.take(10) }, label = { Text(tr("酒精度（%，选填）")) }, suffix = { Text("%") }, placeholder = { chosen?.abv?.let { Text(Serving.number(it, words)) } }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), isError = abv.isNotBlank() && (amount == null || amount !in 0.0..100.0), singleLine = true, modifier = Modifier.fillMaxWidth())
                    Button(enabled = valid && !busy, onClick = {
                        val ingredient = customIngredient
                        model.save(saveKey) {
                            update { it.copy(customIngredients = it.customIngredients.filterNot { old -> old.id == customID } + CustomIngredientRecord(customID, ingredient.name, ingredient.kind.name, parent, abv = amount)) }
                        }
                    }, modifier = Modifier.fillMaxWidth()) { Text(tr("保存")) }
                    TextButton(enabled = !busy, onClick = { creating = false }) { Text(tr("取消")) }
                    Spacer(Modifier.height(24.dp))
                }
            }
        }
    }
    if (busy) androidx.compose.ui.window.Dialog(onDismissRequest = {}) {
        Surface(shape = MaterialTheme.shapes.extraLarge) { Box(Modifier.padding(32.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator() } }
    }
}

@Composable internal fun RecipeEditorPasteSheet(catalog: Catalog, replacesContent: Boolean, onDismiss: () -> Unit, onApply: (RecipeText.Reading, String) -> Unit) {
    val words = LocalWords.current
    @Suppress("DEPRECATION") val clipboard = LocalClipboardManager.current
    var raw by rememberSaveable { mutableStateOf("") }
    var parsed by rememberSaveable { mutableStateOf(false) }
    var replacing by rememberSaveable { mutableStateOf(false) }
    var oversized by rememberSaveable { mutableStateOf(false) }
    val reading = remember(parsed, raw, catalog, words) { if (parsed) RecipeText.parse(raw, catalog, words) else null }
    fun input(value: String) { oversized = value.toByteArray().size > 50000 || value.lines().size > 250; if (!oversized) { raw = value; parsed = false } }
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().fillMaxHeight(.9f).imePadding().padding(horizontal = 24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(recipeEditorTr("粘贴配方"), style = MaterialTheme.typography.headlineMedium)
            LazyColumn(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                item { OutlinedTextField(raw, ::input, label = { Text(tr("配方")) }, minLines = 6, maxLines = 12, modifier = Modifier.fillMaxWidth()) }
                item { Row { TextButton(onClick = { input(clipboard.getText()?.text.orEmpty()) }) { Text(recipeEditorTr("粘贴")) }; TextButton(enabled = raw.isNotBlank() && !oversized, onClick = { parsed = true }) { Text(recipeEditorTr("识别配方")) } } }
                if (oversized || reading?.tooLong == true || (reading?.lines?.size ?: 0) > 100) item { Text(recipeEditorTr("内容太长，请缩短后重试。"), color = MaterialTheme.colorScheme.error) }
                reading?.takeUnless { it.tooLong }?.let { result ->
                    item { Text(result.name, style = MaterialTheme.typography.titleLarge) }
                    items(result.lines, key = { it.id }) { line ->
                        val found = line.ingredient?.let(catalog::ingredient)?.let(words::ingredientName)
                        ListItem(headlineContent = { Text(line.text) }, supportingContent = { Text(found ?: words.tr("选一种材料")) }, trailingContent = {
                            Icon(if (found != null && line.amount != null && line.parts == null) Icons.Outlined.CheckCircle else Icons.Outlined.Edit, words.tr("需确认"), tint = MaterialTheme.colorScheme.primary)
                        })
                    }
                    if (result.lines.isEmpty()) item { Text(tr("没读出配方材料，请粘贴中英文配方，并把每种材料写在单独一行。"), color = MaterialTheme.colorScheme.error) }
                    else if (result.lines.any { it.ingredient == null || it.resolvedAmount() == null }) item { Text(tr("先核对粘贴的材料和用量"), style = MaterialTheme.typography.bodyMedium) }
                }
            }
            Button(enabled = reading?.let { !it.tooLong && it.lines.size in 1..100 } == true && !oversized, onClick = {
                if (replacesContent) replacing = true else reading?.let { onApply(it, raw) }
            }, modifier = Modifier.fillMaxWidth()) { Text(recipeEditorTr("使用这份配方")) }
            Spacer(Modifier.height(24.dp))
        }
    }
    if (replacing) AlertDialog(onDismissRequest = { replacing = false }, title = { Text(tr("用粘贴的配方替换当前内容？")) }, confirmButton = { TextButton(onClick = { reading?.let { onApply(it, raw) }; replacing = false }) { Text(tr("替换")) } }, dismissButton = { TextButton(onClick = { replacing = false }) { Text(tr("先不了")) } })
}
