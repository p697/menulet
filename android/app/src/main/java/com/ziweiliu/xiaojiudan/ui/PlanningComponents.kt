@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*

@Composable internal fun PlanningNumberStepper(label: String, count: Int, range: IntRange, onChange: (Int) -> Unit) {
    val words = LocalWords.current
    var editing by rememberSaveable { mutableStateOf(false) }
    var typed by rememberSaveable { mutableStateOf("") }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, modifier = Modifier.weight(1f))
        IconButton(enabled = count > range.first, onClick = { onChange(count - 1) }) { Icon(Icons.Outlined.Remove, words.tr("减少")) }
        TextButton(onClick = { typed = count.toString(); editing = true }, modifier = Modifier.testTag("planning.number.$label")) { Text(java.text.NumberFormat.getIntegerInstance(words.locale).format(count), style = MaterialTheme.typography.titleLarge) }
        IconButton(enabled = count < range.last, onClick = { onChange(count + 1) }) { Icon(Icons.Outlined.Add, words.tr("增加")) }
    }
    if (editing) {
        val value = L10n.decimal(typed)?.takeIf { it % 1 == 0.0 && it in range.first.toDouble()..range.last.toDouble() }?.toInt()
        AlertDialog(onDismissRequest = { editing = false }, title = { Text(label) }, text = {
            OutlinedTextField(typed, { typed = it }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                isError = typed.isNotEmpty() && value == null, supportingText = { Text("${range.first}–${range.last}") })
        }, confirmButton = { TextButton(enabled = value != null, onClick = { value?.let(onChange); editing = false }) { Text(words.tr("完成")) } },
            dismissButton = { TextButton(onClick = { editing = false }) { Text(words.tr("取消")) } })
    }
}

@Composable internal fun PlanningNoteRowView(row: PlanningNoteRow, checked: Boolean = false, onToggle: (() -> Unit)? = null) {
    val textColor = if (row.heading) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface
    Row(Modifier.fillMaxWidth().then(if (onToggle != null) Modifier.clickable(onClick = onToggle) else Modifier)
        .padding(vertical = if (row.heading) 10.dp else 6.dp), verticalAlignment = Alignment.Top) {
        if (row.checkID != null) Checkbox(checked, onCheckedChange = if (onToggle == null) null else { _ -> onToggle() })
        Column(Modifier.weight(1f).padding(top = if (row.checkID == null) 0.dp else 12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(row.title, style = if (row.heading) MaterialTheme.typography.titleLarge else MaterialTheme.typography.bodyLarge, color = textColor)
            row.detail?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        }
    }
}

/** The fill height and cumulative bands use actual container capacity, leaving the core's five percent headspace. */
@Composable internal fun PlanningBatchMeasure(plan: Batch.Plan, catalog: Catalog, modifier: Modifier = Modifier) {
    val ink = MaterialTheme.colorScheme.onSurface
    val water = Color(0xFF86B7C8)
    Canvas(modifier.height(240.dp).fillMaxWidth()) {
        val scale = minOf(size.width / 240f, size.height / 240f)
        withTransform({ translate((size.width - 240f * scale) / 2, (size.height - 240f * scale) / 2); scale(scale, scale, Offset.Zero) }) {
            val x = 52f; val y = 14f; val width = 126f; val height = 210f
            drawRoundRect(ink.copy(alpha = 0.08f), Offset(x + width - 1, y + 42), Size(30f, 90f), CornerRadius(14f))
            drawRoundRect(ink.copy(alpha = 0.45f), Offset(x + width - 1, y + 42), Size(30f, 90f), CornerRadius(14f), style = Stroke(1.4f))
            drawRoundRect(ink.copy(alpha = 0.04f), Offset(x, y), Size(width, height), CornerRadius(8f))
            val insideHeight = height - 12
            var bottom = y + height - 6
            val volumes = plan.lines.map { line -> line.amount.value to runCatching { Color(android.graphics.Color.parseColor(catalog[line.ingredient]?.color ?: "#D1B075")) }.getOrDefault(water) } + if (plan.waterML > 0) listOf(plan.waterML to water) else emptyList()
            volumes.forEach { (volume, color) ->
                val h = (volume / plan.capacityML.coerceAtLeast(1.0) * insideHeight).toFloat()
                drawRect(color.copy(alpha = 0.6f), Offset(x + 6, bottom - h), Size(width - 12, h))
                bottom -= h
                drawLine(ink.copy(alpha = 0.24f), Offset(x + 6, bottom), Offset(x + width - 6, bottom), 0.6f)
            }
            drawRoundRect(ink.copy(alpha = 0.7f), Offset(x, y), Size(width, height), CornerRadius(8f), style = Stroke(1.6f))
            repeat(10) { tick -> val tickY = y + height - 6 - insideHeight * (tick + 1) / 10f
                drawLine(ink.copy(alpha = 0.5f), Offset(x + width - if (tick % 2 == 0) 20 else 28, tickY), Offset(x + width - 6, tickY), 1f)
            }
            drawLine(ink.copy(alpha = 0.2f), Offset(x + 11, y + 8), Offset(x + 11, y + height - 9), 3f)
        }
    }
}
