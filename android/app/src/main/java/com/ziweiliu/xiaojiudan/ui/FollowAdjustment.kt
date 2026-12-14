@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import java.util.UUID

@Composable internal fun FollowAdjustmentSheet(snapshot: RecipeSnapshot, catalog: Catalog, state: AppState, model: MenuletViewModel, initialLine: Int?,
    allowSaveVersion: Boolean = true, program: PreparationProgram? = null, onDismiss: () -> Unit, onConfirm: (RecipeSnapshot) -> Unit) {
    val words = LocalWords.current
    val saved = rememberFollowSavedState("measure-${snapshot.recipe.id}", FollowMeasureDraft.serializer()) { FollowMeasureDraft.from(snapshot, words) }
    val draft = saved.value
    var open by rememberSaveable { mutableStateOf(initialLine?.let { draft.lines.getOrNull(it)?.measure?.id }) }
    var replacing by rememberSaveable { mutableStateOf<String?>(null) }
    val saveKey = rememberSaveable { "follow-version-${UUID.randomUUID()}" }
    val saves by model.saves.collectAsState()
    val busy = saves[saveKey] == SaveStatus.SAVING
    LaunchedEffect(saves[saveKey]) {
        if (saves[saveKey] == SaveStatus.SAVED) { model.consumeSave(saveKey); draft.snapshot(catalog)?.let { saved.finish(); onConfirm(it) } }
    }
    fun saveVersion(version: Recipe) = model.save(saveKey) {
        update { it.withPersonalRecipe(PersonalRecipeRecord(version.id, recipe = RecipeEditorDraft.encodedRecipe(version)), preferredFor = version.cocktailID) }
    }
    fun changeLine(changed: FollowMeasureLine) { saved.update(saved.value.copy(lines = saved.value.lines.map { if (it.measure.id == changed.measure.id) changed else it })) }
    ModalBottomSheet(onDismissRequest = { if (!busy) { saved.finish(); onDismiss() } }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().fillMaxHeight(.92f).imePadding()) {
            Row(Modifier.padding(horizontal = 24.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(tr("这次换一下"), Modifier.weight(1f), style = MaterialTheme.typography.headlineMedium)
                IconButton(enabled = !busy, onClick = { saved.finish(); onDismiss() }) { Icon(Icons.Outlined.Close, tr("取消")) }
            }
            LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(horizontal = 24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                item { Text(words.recipeName(snapshot.recipe), style = MaterialTheme.typography.titleMedium); FollowServings(draft.servings, { saved.update(draft.copy(servings = it)) }) }
                item { Text(tr("材料 · 每杯用量"), style = MaterialTheme.typography.titleLarge) }
                items(draft.lines, key = { it.measure.id }) { line ->
                    val measure = line.measure; val skipped = measure.id in draft.skipped
                    val name = catalog[measure.ingredient]?.let(words::ingredientName) ?: measure.ingredient
                    val bottles = state.cabinet.filter { it.ingredient == measure.ingredient }.mapNotNull { it.brand?.takeIf(String::isNotBlank) }.distinctBy(String::lowercase)
                    Surface(shape = MaterialTheme.shapes.large, color = MaterialTheme.colorScheme.surfaceContainerLow) {
                        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                if (measure.optional) Checkbox(!skipped, { checked -> saved.update(draft.copy(skipped = if (checked) draft.skipped - measure.id else draft.skipped + measure.id)) })
                                Column(Modifier.weight(1f).clickable { if (!skipped) open = if (open == measure.id) null else measure.id }) {
                                    Text(name, style = MaterialTheme.typography.titleMedium)
                                    Text(if (skipped) words.tr("这次不加") else measure.item()?.let { Serving.text(it.amount, ounces = measure.ounces, l10n = words) } ?: "?", color = MaterialTheme.colorScheme.primary)
                                }
                                IconButton(enabled = !skipped, onClick = { replacing = measure.id }) { Icon(Icons.Outlined.SwapHoriz, words.tr("把{0}换成别的", name)) }
                            }
                            if (open == measure.id && !skipped) {
                                OutlinedTextField(measure.amount, { changeLine(line.copy(measure = measure.copy(amount = it.take(32)))) }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), singleLine = true,
                                    label = { Text(tr("用量")) }, suffix = { Text(measure.unitLabel(measure.unit, words)) }, isError = measure.item() == null, modifier = Modifier.fillMaxWidth())
                                RecipeEditorEnumChoice(tr("单位"), measure.unit.name, EditableRecipeMeasure.units.map { it.name to measure.unitLabel(it, words) }) { changeLine(line.copy(measure = measure.copy(unit = AmountUnit.valueOf(it)))) }
                                measure.reading(words)?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
                                OutlinedTextField(measure.note, { changeLine(line.copy(measure = measure.copy(note = it.take(2000)))) }, label = { Text(tr("笔记")) }, modifier = Modifier.fillMaxWidth())
                            }
                            if (!skipped) {
                                OutlinedTextField(line.brand, { changeLine(line.copy(brand = it.take(200))) }, label = { Text(tr("用哪瓶")) }, singleLine = true, modifier = Modifier.fillMaxWidth())
                                if (bottles.isNotEmpty() || line.brand.isNotBlank()) LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    items(bottles) { brand -> FilterChip(line.brand == brand, { changeLine(line.copy(brand = brand)) }, label = { Text(brand) }) }
                                    item { FilterChip(line.brand.isBlank(), { changeLine(line.copy(brand = "")) }, label = { Text(tr("不写牌子")) }) }
                                }
                            }
                        }
                    }
                }
                item {
                    if (allowSaveVersion) Row(verticalAlignment = Alignment.CenterVertically) { Text(tr("同时保存为我的常用版本"), Modifier.weight(1f)); Switch(draft.savesVersion, { saved.update(draft.copy(savesVersion = it)) }) }
                    Text(tr("用量和牌子只记在这一杯上，酒柜里的不会少。"), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                item { Spacer(Modifier.height(12.dp)) }
            }
            Column(Modifier.fillMaxWidth().padding(24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (saved.failed) Text(if (saved.restorationFailed) followTr("未能恢复上次进度，原记录已保留。当前从头开始。") else tr("这次没能保存，请重试。刚才填写的内容还在。"), color = MaterialTheme.colorScheme.error)
                Button(enabled = draft.isValid && !busy, onClick = {
                    val made = draft.snapshot(catalog) ?: return@Button
                    val version = if (allowSaveVersion) draft.version(catalog, words, program) else null
                    if (version == null) { saved.finish(); onConfirm(made) } else saveVersion(version)
                }, modifier = Modifier.fillMaxWidth()) { Text(followTr("就按这个调")) }
            }
        }
    }
    if (replacing != null) RecipeEditorIngredientSheet(catalog, model, "", onDismiss = { replacing = null }) { ingredient ->
        replacing?.let { saved.update(saved.value.replace(it, ingredient.id)) }; replacing = null
    }
    PlusSaveGate(model, saveKey, catalog) { draft.version(catalog, words, program)?.let(::saveVersion) }
    if (busy) androidx.compose.ui.window.Dialog(onDismissRequest = {}) { Surface(shape = MaterialTheme.shapes.extraLarge) { Box(Modifier.padding(32.dp)) { CircularProgressIndicator() } } }
}

@Composable internal fun FollowServings(servings: Int, onChange: (Int) -> Unit) {
    val words = LocalWords.current
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(tr("调几杯"), Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
        IconButton(enabled = servings > 1, onClick = { onChange(servings - 1) }) { Icon(Icons.Outlined.Remove, followTr("减少")) }
        Text(words.count("{0} 杯", servings), style = MaterialTheme.typography.titleMedium)
        IconButton(enabled = servings < 12, onClick = { onChange(servings + 1) }) { Icon(Icons.Outlined.Add, followTr("增加")) }
    }
}
