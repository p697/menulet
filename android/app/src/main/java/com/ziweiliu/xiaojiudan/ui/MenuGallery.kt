package com.ziweiliu.xiaojiudan.ui

import android.content.Intent
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.automirrored.outlined.Undo
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlin.math.*

/**
 * A swipe is a proof, never a document edit. Saving only changes the current document's print;
 * sending uses exactly the same prepared pages, including unsaved choices of paper composition.
 */
@Composable internal fun MenuGallery(
    menus: List<DrinkMenu>, catalog: Catalog, programs: Map<String, PreparationProgram>,
    selected: String?, onSelect: (String) -> Unit, onShelf: () -> Unit, onCreate: () -> Unit, onOpen: (String) -> Unit, onOrder: (String) -> Unit,
    onDrink: (RecipeSnapshot) -> Unit, onSave: (String, MenuPosterStyle) -> Unit,
) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val motion = rememberMotionAllowed()
    val index = menus.indexOfFirst { it.id == selected }.coerceAtLeast(0)
    val menu = menus[index]
    LaunchedEffect(menu.id) { if (selected != menu.id) onSelect(menu.id) }
    var preview by key(menu.id, menu.modifiedAt) { rememberSaveable { mutableStateOf<MenuPosterStyle?>(null) } }
    val style = preview ?: menu.selectedPosterStyle
    val changed = style != menu.selectedPosterStyle
    val rendered = if (changed) menu.withPosterStyle(style) else menu
    val pages = rememberMenuPages(rendered, catalog, programs)
    var page by key(menu.id, style) { rememberSaveable { mutableIntStateOf(0) } }
    val current = pages.getOrNull(page) ?: pages.firstOrNull() ?: return
    var choosing by remember { mutableStateOf(false) }
    var showing by remember { mutableStateOf(false) }
    var sending by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    val range = if (menu.selectedPosterStyle.isPrint) MenuPosterStyle.prints else MenuPosterStyle.prints + menu.selectedPosterStyle
    fun turn(horizontal: Boolean, delta: Int) {
        if (busy || sending) return
        if (horizontal) preview = range[(range.indexOf(style) + delta).mod(range.size)]
        else {
            val next = page + delta
            if (next in pages.indices) page = next
            else if (index + delta == menus.size) onCreate()
            else onSelect(menus[(index + delta).mod(menus.size)].id)
        }
    }
    fun send(gallery: Boolean) {
        if (busy) return
        busy = true
        scope.launch {
            try {
                val files = MenuImageExporter.export(context, pages, gallery)
                if (gallery) message = words.tr("酒单已保存到相册")
                else context.startActivity(Intent.createChooser(menuShareIntent(context, files), words.tr("分享酒单")))
                sending = false
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { message = words.tr("导出失败，请重试。") }
            finally { busy = false }
        }
    }
    BackHandler(sending || changed) { if (!busy) { if (sending) sending = false else preview = null } }
    val scale by androidx.compose.animation.core.animateFloatAsState(if (sending) .81f else 1f,
        tween(if (motion) 430 else 0), label = "paper proof")
    Column(Modifier.fillMaxSize()) {
        Box(Modifier.weight(1f).fillMaxWidth().clipToBounds().testTag("menus.print")
            .pointerInput(current, sending, busy, menus) {
                awaitEachGesture {
                    val start = awaitFirstDown()
                    val end = waitForUpOrCancellation() ?: return@awaitEachGesture
                    val drag = end.position - start.position
                    if (drag.getDistance() > 35.dp.toPx()) {
                        val across = abs(drag.x) > abs(drag.y)
                        val forward = if (across) (drag.x < 0) != words.isRTL else drag.y < 0
                        turn(across, if (forward) 1 else -1)
                    } else if (!busy) {
                        if (sending) sending = false
                        else {
                            val layout = current.layout
                            val fit = min(size.width / layout.width, size.height / layout.height)
                            val x = (end.position.x - (size.width - layout.width * fit) / 2) / fit
                            val y = (end.position.y - (size.height - layout.height * fit) / 2) / fit
                            fun hitRect(rect: MenuRect) = x in rect.x..rect.right && y in rect.y..rect.bottom
                            val hit = layout.entries.firstOrNull { it.texts.any { text -> hitRect(text.bounds) } }
                                ?: layout.entries.lastOrNull { hitRect(it.illustration) }
                                ?: layout.entries.firstOrNull { hitRect(it.bounds) }
                            val snapshot = menu.drinks.firstOrNull { it.id == hit?.entry?.id }?.snapshot
                            if (snapshot != null) onDrink(snapshot) else showing = true
                        }
                    }
                    end.consume()
                }
            }.semantics {
                contentDescription = menu.displayTitle(words) + ". " + current.layout.entries.joinToString(". ") { it.entry.name }
                customActions = listOf(
                    CustomAccessibilityAction(words.tr("下一张")) { turn(false, 1); true },
                    CustomAccessibilityAction(words.tr("上一张")) { turn(false, -1); true },
                ) + current.layout.entries.mapNotNull { cell ->
                    menu.drinks.firstOrNull { it.id == cell.entry.id }?.let { drink ->
                        CustomAccessibilityAction(cell.entry.name) { onDrink(drink.snapshot); true }
                    }
                }
            }, contentAlignment = Alignment.Center) {
            Crossfade(current, animationSpec = tween(if (motion) 320 else 0), label = "wet paper") { proof ->
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    MenuArtwork(proof, Modifier.aspectRatio((proof.layout.width / proof.layout.height).toFloat())
                        .graphicsLayer { scaleX = scale; scaleY = scale; rotationZ = (scale - 1f) * 8 })
                }
            }
        }
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = 10.dp),
            horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            if (busy) {
                Text(words.tr("正在导出…"), style = type.item(), color = ink.ink)
                CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.dp, color = ink.ink)
            } else if (sending) {
                IconButton({ sending = false }) { Icon(Icons.Outlined.Close, words.tr("取消")) }
                if (Build.VERSION.SDK_INT >= 29) TextButton({ send(true) }) { Text(words.tr("保存到相册"), style = type.item(16f), color = ink.ink) }
                TextButton({ send(false) }) { Text(words.tr("分享高清图片"), style = type.item(16f), color = ink.ink) }
            } else {
                Box(Modifier.weight(1f)) {
                    TextButton({ choosing = true }, Modifier.testTag("menus.prints")) {
                        Text(words.tr(style.sourceName), style = type.item(17f), color = ink.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Icon(Icons.Outlined.ExpandMore, words.tr("画法"), Modifier.size(17.dp), tint = ink.inkSoft)
                    }
                    DropdownMenu(choosing, { choosing = false }, containerColor = ink.paper) {
                        range.forEach { option ->
                            DropdownMenuItem({ Text(words.tr(option.sourceName), style = type.item(17f)) },
                                { choosing = false; preview = option }, modifier = Modifier.semantics { this.selected = option == style })
                        }
                    }
                }
                if (changed) {
                    IconButton({ preview = null }) { Icon(Icons.AutoMirrored.Outlined.Undo, words.tr("撤销"), tint = ink.inkSoft) }
                    IconButton({ onSave(menu.id, style) }) { Icon(Icons.Outlined.Check, words.tr("保存"), tint = ink.accent) }
                } else if (pages.size > 1) TextButton({ turn(false, 1) }) {
                    Text("${current.layout.index + 1} / ${pages.size}", style = type.hand(), color = ink.inkSoft)
                }
                IconButton({ sending = true }, Modifier.testTag("menus.share")) { Icon(Icons.Outlined.IosShare, words.tr("分享酒单"), tint = ink.ink) }
                Box {
                    IconButton({ showing = true }, Modifier.testTag("menus.more")) { Icon(Icons.Outlined.MoreHoriz, words.tr("更多"), tint = ink.ink) }
                    DropdownMenu(showing, { showing = false }, containerColor = ink.paper) {
                        DropdownMenuItem({ Text(words.tr("编辑酒单")) }, { showing = false; onOpen(menu.id) })
                        DropdownMenuItem({ Text(words.tr("新建酒单")) }, { showing = false; onCreate() }, Modifier.testTag("menus.new"))
                        DropdownMenuItem({ Text(words.tr("给朋友点酒")) }, { showing = false; onOrder(menu.id) })
                        DropdownMenuItem({ Text(words.tr("酒单架")) }, { showing = false; onShelf() })
                        if (menus.size > 1 || pages.size > 1) {
                            DropdownMenuItem({ Text(words.tr("下一张")) }, { showing = false; turn(false, 1) })
                            DropdownMenuItem({ Text(words.tr("上一张")) }, { showing = false; turn(false, -1) })
                        }
                    }
                }
            }
        }
    }
    message?.let { text ->
        AlertDialog({ message = null }, text = { Text(text) }, confirmButton = { TextButton({ message = null }) { Text(tr("好")) } })
    }
}

internal fun menuShareIntent(context: android.content.Context, files: List<java.io.File>): Intent {
    val uris = ArrayList(files.map { FileProvider.getUriForFile(context, context.packageName + ".files", it) })
    return Intent(if (uris.size == 1) Intent.ACTION_SEND else Intent.ACTION_SEND_MULTIPLE).apply {
        type = "image/png"; addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        if (uris.size == 1) putExtra(Intent.EXTRA_STREAM, uris.first()) else putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
    }
}
