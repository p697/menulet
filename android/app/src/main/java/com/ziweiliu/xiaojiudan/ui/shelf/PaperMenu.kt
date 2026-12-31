package com.ziweiliu.xiaojiudan.ui.shelf

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.*

/** A slip of paper with a few things to choose from, beside what opened it (iOS `paperMenu`). */
@Composable internal fun PaperMenu(open: Boolean, dismiss: () -> Unit, title: String? = null, content: @Composable ColumnScope.() -> Unit) {
    val ink = LocalInk.current
    DropdownMenu(open, dismiss, containerColor = ink.paper, shape = RoundedCornerShape(5.dp), tonalElevation = 0.dp, shadowElevation = 5.dp,
        border = BorderStroke(.7.dp, ink.inkFaint.copy(alpha = .6f))) {
        if (title != null) Text(title, Modifier.padding(start = 18.dp, end = 18.dp, top = 6.dp, bottom = 4.dp).semantics { heading() },
            style = LocalInkType.current.body(14f), color = ink.inkSoft)
        content()
    }
}

@Composable internal fun PaperMenuItem(title: String, tag: String, icon: ImageVector? = null, note: String? = null, isOn: Boolean = false, go: () -> Unit) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    Row(Modifier.fillMaxWidth().widthIn(min = 176.dp).semantics { selected = isOn }.testTag(tag).clickable(role = Role.Button, onClick = go)
        .heightIn(min = 48.dp).padding(horizontal = 18.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        icon?.let { Icon(it, null, Modifier.padding(end = 12.dp).size(19.dp), tint = ink.ink) }
        Text(title, Modifier.weight(1f, fill = false), style = type.item(17f), color = if (isOn) ink.accent else ink.ink)
        if (note != null) { Spacer(Modifier.weight(1f).widthIn(min = 20.dp)); Text(note, style = type.body(15f), color = ink.inkSoft) }
    }
}

/** One question on a slip of paper, asked before something that was written down goes away. */
@Composable internal fun PaperAsk(title: String, detail: String, action: String, dismiss: () -> Unit, act: () -> Unit) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    Dialog(dismiss) {
        Column(Modifier.widthIn(max = 420.dp).fillMaxWidth().paper(ink).handFrame(29, ink.inkFaint).padding(start = 24.dp, end = 14.dp, top = 24.dp, bottom = 12.dp)) {
            Text(title, Modifier.padding(end = 10.dp).semantics { heading() }, style = type.title(23f), color = ink.ink)
            if (detail.isNotEmpty()) Text(detail, Modifier.padding(top = 8.dp, end = 10.dp), style = type.body(16f), color = ink.inkSoft)
            FlowRow(Modifier.fillMaxWidth().padding(top = 14.dp), horizontalArrangement = Arrangement.End) {
                Choice(LocalWords.current.tr("取消"), ink.inkSoft, "ask.cancel", dismiss)
                Choice(action, ink.accent, "ask.act", act)
            }
        }
    }
}

/** A word to tap, a finger tall. */
@Composable internal fun Choice(title: String, color: androidx.compose.ui.graphics.Color, tag: String, act: () -> Unit) {
    Box(Modifier.testTag(tag).clickable(role = Role.Button, onClick = act).defaultMinSize(minWidth = 48.dp, minHeight = 48.dp).padding(horizontal = 10.dp),
        contentAlignment = Alignment.Center) { Text(title, style = LocalInkType.current.item(17f), color = color) }
}
