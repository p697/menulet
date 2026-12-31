package com.ziweiliu.xiaojiudan.ui.wall

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.shelf.PaperAsk
import com.ziweiliu.xiaojiudan.ui.shelf.PaperMenu
import com.ziweiliu.xiaojiudan.ui.shelf.PaperMenuItem
import com.ziweiliu.xiaojiudan.ui.today.short

internal class ArchiveActions(val open: (DrinkMenu) -> Unit, val duplicate: (DrinkMenu) -> Unit, val pin: (DrinkMenu) -> Unit, val bringBack: (DrinkMenu) -> Unit, val delete: (DrinkMenu) -> Unit)

/** The menus put away, each with what can be done with it (iOS `DrinkMenuLibrary` without a start). */
@Composable internal fun ArchiveScreen(menus: List<DrinkMenu>, catalog: Catalog, programs: Map<String, PreparationProgram>, actions: ArchiveActions, onBack: () -> Unit) {
    val words = LocalWords.current
    val archived = remember(menus) { DrinkMenu.sorted(menus, archived = true) }
    Column(Modifier.fillMaxSize()) {
        WallBar(words.tr("已归档"), onBack)
        if (archived.isEmpty()) Text(words.tr("还没有归档的酒单"), Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 60.dp), style = LocalInkType.current.title(23f), color = LocalInk.current.ink, textAlign = TextAlign.Center)
        else BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val across = min(maxWidth - 42.dp, 820.dp)
            LazyVerticalGrid(GridCells.Fixed(coverColumns(across.value, LocalDensity.current.fontScale >= STACKED_TYPE)), Modifier.fillMaxSize(),
                contentPadding = PaddingValues(horizontal = (maxWidth - across) / 2, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                items(archived, { it.id }) { menu -> PutAway(menu, catalog, programs, actions) }
            }
        }
    }
}

@Composable private fun PutAway(menu: DrinkMenu, catalog: Catalog, programs: Map<String, PreparationProgram>, actions: ArchiveActions) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val title = menu.displayTitle(words)
    var managing by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(bottom = 26.dp)) {
        Column(Modifier.weight(1f)) {
            Column(Modifier.testTag("menus.open.${menu.id}").pictureButton { actions.open(menu) }) {
                MenuCover(menu, catalog, programs, Modifier.fillMaxWidth().pictureStands(menu.cover))
                Text(title, Modifier.padding(top = 8.dp), style = type.item(17f), color = ink.ink, maxLines = 3)
                menu.occasion(words) { it.short(words) }?.let { Text(it, Modifier.padding(top = 2.dp), style = type.caption(13f), color = ink.inkSoft, maxLines = 2) }
            }
            Box(Modifier.offset(x = (-12).dp).align(Alignment.Start)) {
                IconButton({ managing = true }, Modifier.testTag("menus.actions.${menu.id}").semantics { stateDescription = title }) { Icon(Icons.Outlined.MoreHoriz, words.tr("管理酒单"), tint = ink.ink) }
                PaperMenu(managing, { managing = false }) {
                    fun act(go: (DrinkMenu) -> Unit) { managing = false; go(menu) }
                    PaperMenuItem(words.tr("移出归档"), "menus.back", Icons.Outlined.Inventory2) { act(actions.bringBack) }
                    PaperMenuItem(words.tr("复制酒单"), "menus.duplicate", Icons.Outlined.ContentCopy) { act(actions.duplicate) }
                    PaperMenuItem(words.tr(if (menu.isPinned) "取消置顶" else "置顶"), "menus.pin", Icons.Outlined.PushPin) { act(actions.pin) }
                    PaperMenuItem(words.tr("删除"), "menus.delete", Icons.Outlined.DeleteOutline) { managing = false; deleting = true }
                }
            }
        }
    }
    if (deleting) PaperAsk(words.tr("删除这份酒单？"), title + "\n" + words.tr("酒单中的原配方会保留。"), words.tr("删除"), { deleting = false }) { deleting = false; actions.delete(menu) }
}
