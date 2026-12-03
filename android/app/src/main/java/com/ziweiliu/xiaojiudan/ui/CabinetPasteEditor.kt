package com.ziweiliu.xiaojiudan.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*

/** Kept in the cabinet owner because this editor needs durable selection plus success-gated dismissal. */
@Suppress("DEPRECATION")
@Composable internal fun CabinetPasteEditor(catalog: Catalog, model: MenuletViewModel, onDismiss: () -> Unit) {
    val words = LocalWords.current
    val clipboard = LocalClipboardManager.current
    var text by rememberSaveable { mutableStateOf("") }
    var parsedText by rememberSaveable { mutableStateOf<String?>(null) }
    var selected by rememberSaveable { mutableStateOf(listOf<Int>()) }
    var discard by rememberSaveable { mutableStateOf(false) }
    val result = remember(catalog, words, parsedText) { parsedText?.let { runCatching { LabelMatcher(catalog, words).matchList(PastedList.lines(it)) } } }
    val reading = result?.getOrNull()
    val save = rememberCabinetSave(model, onDismiss)
    val close = { if (!save.saving) { if (text.isNotBlank()) discard = true else onDismiss() } }
    fun parse() {
        parsedText = text
        selected = runCatching { LabelMatcher(catalog, words).matchList(PastedList.lines(text)).matches.indices.toList() }.getOrDefault(emptyList())
    }
    CabinetEditorSurface(close) {
        BackHandler { close() }
        Column {
            PageBar(tr("粘贴酒柜清单"), close)
            LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (reading == null) item {
                    OutlinedTextField(text, { text = it; parsedText = null }, enabled = !save.saving,
                        modifier = Modifier.fillMaxWidth().heightIn(min = 160.dp, max = 300.dp), minLines = 6, label = { Text(tr("每行一种酒或材料")) })
                    Row {
                        TextButton(enabled = !save.saving, onClick = { text = clipboard.getText()?.text.orEmpty(); parsedText = null }) { Text(tr("粘贴")) }
                        TextButton(enabled = !save.saving && text.isNotBlank(), onClick = ::parse) { Text(tr("识别清单")) }
                    }
                    if (result?.isFailure == true) Text(tr("内容太长，请缩短后重试。"), color = MaterialTheme.colorScheme.error)
                }
                if (reading != null) {
                    item { TextButton(enabled = !save.saving, onClick = { parsedText = null }) { Text(tr("修改文字")) } }
                    itemsIndexed(reading.matches) { index, match ->
                        fun toggle() { selected = if (index in selected) selected - index else selected + index }
                        ListItem(modifier = Modifier.clickable(enabled = !save.saving, onClick = ::toggle),
                            headlineContent = { Text(catalog.ingredient(match.ingredient)?.let(words::ingredientName).orEmpty()) },
                            supportingContent = { Text(match.product?.let { if (words.isChinese || it.brandEn.isBlank()) it.brand else it.brandEn } ?: match.evidence) },
                            trailingContent = { Checkbox(index in selected, enabled = !save.saving, onCheckedChange = { toggle() }) })
                    }
                    if (reading.unread.isNotEmpty()) {
                        item { Text(tr("未识别的内容"), style = MaterialTheme.typography.titleMedium) }
                        items(reading.unread) { Text(it, style = MaterialTheme.typography.bodySmall) }
                    }
                }
            }
            Surface(shadowElevation = 3.dp) {
                Button(enabled = reading != null && selected.isNotEmpty() && !save.saving, onClick = {
                    val matches = reading!!.matches.filterIndexed { index, _ -> index in selected }
                    save.submit { update { old ->
                        var updated = old
                        matches.groupBy { it.ingredient }.forEach { (id, sameIngredient) ->
                            val existing = cabinetBrands(updated.cabinet.filter { it.ingredient == id })
                            val additions = sameIngredient.map { CabinetBrand(it.product?.brand.orEmpty(), CabinetStock.HAVE) }
                                .distinctBy { it.key }.filterNot { added -> existing.any { it.key == added.key } }
                            updated = updated.applyCabinetBrands(id, existing, existing + additions)
                        }
                        updated.copy(shoppingList = updated.shoppingList.filterNot { it.ingredient in matches.map { match -> match.ingredient }.toSet() })
                    } }
                }, modifier = Modifier.fillMaxWidth().padding(20.dp)) { Text(tr(if (save.saving) "保存中…" else "放进酒柜")) }
            }
        }
    }
    if (discard) CabinetDiscardDialog(onDiscard = onDismiss, onKeep = { discard = false })
}
