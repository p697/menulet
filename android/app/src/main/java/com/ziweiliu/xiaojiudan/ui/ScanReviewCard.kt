package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.text.style.TextOverflow
import com.ziweiliu.xiaojiudan.core.Ingredient
import com.ziweiliu.xiaojiudan.scan.ScanReviewEntry
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork

@Composable internal fun ScanReviewCard(row: ScanReviewEntry, ingredient: Ingredient?, alreadyOwned: Boolean, enabled: Boolean,
    onChoose: () -> Unit, onSelect: (Boolean) -> Unit, onBrand: (String) -> Unit, onRemove: () -> Unit) {
    val words = LocalWords.current
    val name = ingredient?.let(words::ingredientName) ?: words.tr("选品类")
    ElevatedCard(colors = CardDefaults.elevatedCardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow), elevation = CardDefaults.elevatedCardElevation(defaultElevation = 0.dp)) {
        Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (ingredient != null) BottleArtwork(ingredient, Modifier.width(42.dp).height(70.dp))
                else Icon(Icons.AutoMirrored.Outlined.HelpOutline, null, Modifier.width(42.dp).height(52.dp), tint = MaterialTheme.colorScheme.outline)
                Column(Modifier.weight(1f).padding(start = 8.dp)) {
                    Text(name, style = MaterialTheme.typography.titleMedium)
                    if (alreadyOwned) Text(tr("已在酒柜"), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary)
                    else if (!row.confirmed || ingredient == null) Text(tr("需确认品类"), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.secondary)
                }
                Checkbox(checked = row.selected && row.confirmed && ingredient != null && !alreadyOwned, enabled = enabled && !alreadyOwned, onCheckedChange = onSelect,
                    modifier = Modifier.testTag("scan-select-${row.id}").semantics { contentDescription = words.tr("放进酒柜") + " · " + name })
                IconButton(onClick = onRemove, enabled = enabled, modifier = Modifier.testTag("scan-remove-${row.id}")) { Icon(Icons.Outlined.DeleteOutline, words.tr("删除识别结果：{0}", name)) }
            }
            if (ingredient == null) Text(row.evidence, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 4, overflow = TextOverflow.Ellipsis)
            OutlinedTextField(if (row.brandEdited) row.brand else words.tr(row.brand), { if (it.length <= 240) onBrand(it) }, enabled = enabled,
                label = { Text(tr("品牌（可不填）")) }, modifier = Modifier.fillMaxWidth().testTag("scan-brand-${row.id}"), singleLine = true)
            TextButton(onClick = onChoose, enabled = enabled, modifier = Modifier.testTag("scan-category-${row.id}")) {
                Icon(Icons.Outlined.SwapHoriz, null); Spacer(Modifier.width(6.dp)); Text(tr(if (!row.confirmed || ingredient == null) "需确认品类" else "换一种材料"))
            }
        }
    }
}

@Composable internal fun ScanPasteInput(value: String, enabled: Boolean, onChange: (String) -> Unit, onRead: () -> Unit) {
    @Suppress("DEPRECATION") val clipboard = LocalClipboardManager.current
    var oversized by remember { mutableStateOf(false) }
    fun input(text: String) { oversized = text.toByteArray().size > 1_000_000 || text.lineSequence().count() > 5000; if (!oversized) onChange(text) }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        OutlinedTextField(value, ::input, enabled = enabled, label = { Text(tr("粘贴清单")) }, placeholder = { Text(tr("一种材料写一行，也可以用逗号分隔。")) }, modifier = Modifier.fillMaxWidth().testTag("scan-paste-input"), minLines = 4, maxLines = 10)
        if (oversized) Text(tr("内容太长，请缩短后重试。"), color = MaterialTheme.colorScheme.error)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TextButton(enabled = enabled, onClick = { input(clipboard.getText()?.text.orEmpty()) }) { Icon(Icons.Outlined.ContentPaste, null); Spacer(Modifier.width(6.dp)); Text(tr("粘贴")) }
            FilledTonalButton(enabled = enabled && value.isNotBlank() && !oversized, onClick = onRead, modifier = Modifier.testTag("scan-paste-read")) { Text(tr("识别清单")) }
        }
    }
}
