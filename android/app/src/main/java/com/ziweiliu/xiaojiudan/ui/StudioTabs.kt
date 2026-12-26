package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.Pigment
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.PaintStage
import com.ziweiliu.xiaojiudan.ui.paint.PaintStroke

internal val studioTabs = linkedMapOf("menu" to "调酒", "colours" to "色谱", "drinkMenus" to "酒单")

/** A single stroke below the current page. Keep the same baseline as the page changes. */
@Composable internal fun StudioTabs(current: String, navigate: (String) -> Unit) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val context = LocalContext.current
    val stage = remember { PaintStage.shared(context) }
    val color = stage.drink?.signature?.takeIf { it.low < .66 } ?: Pigment.of("#AE4028")
    Row(Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 13.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically) {
        studioTabs.entries.forEachIndexed { index, (key, title) ->
            val active = current == key
            val align = when (index) { 0 -> Alignment.CenterStart; 1 -> Alignment.Center; else -> Alignment.CenterEnd }
            Box(Modifier.weight(1f).heightIn(min = 52.dp).testTag("studio.$key")
                .clickable(remember { MutableInteractionSource() }, null, role = Role.Tab) { if (!active) navigate(key) }
                .semantics { selected = active }.padding(horizontal = 9.dp), contentAlignment = align) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(tr(title), style = type.item(19f), maxLines = 1, overflow = TextOverflow.Ellipsis,
                        color = if (active) ink.ink else ink.inkSoft)
                    if (active) PaintStroke(color, index + 91, Modifier.width(46.dp).height(7.dp))
                    else Spacer(Modifier.height(7.dp))
                }
            }
        }
    }
}
