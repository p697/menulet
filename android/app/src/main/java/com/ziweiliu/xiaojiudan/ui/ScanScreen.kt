@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import android.content.Intent
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.automirrored.outlined.Undo
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.text.style.TextOverflow
import androidx.core.content.FileProvider
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.scan.*
import kotlinx.coroutines.CancellationException
import java.io.File
import java.util.UUID

@Composable fun ScanScreen(catalog: Catalog, traditional: Map<String, String>, model: MenuletViewModel, onBack: () -> Unit) =
    ScanWorkspace(catalog, traditional, model, onBack)

/** startWithPaste is also available to the cabinet's paste action; all sources use the same review. */
@Composable fun ScanWorkspace(catalog: Catalog, traditional: Map<String, String>, model: MenuletViewModel, onBack: () -> Unit, startWithPaste: Boolean = false) {
    val words = LocalWords.current
    val context = LocalContext.current
    // Only a UUID enters savedInstanceState; OCR text and corrections stay in private noBackup storage.
    val saved = rememberScanSavedState(ScanDraft(showPaste = startWithPaste))
    LaunchedEffect(saved.invalidated) { if (saved.invalidated) onBack() }
    if (!saved.ready) { Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }; return }
    val draft = saved.value
    val session = rememberSaveable { UUID.randomUUID().toString() }
    val saveKey = "scan-$session"
    val content by model.content.collectAsState()
    val owned = content.state?.cabinet.orEmpty()
    val saves by model.saves.collectAsState()
    val saving = saves[saveKey] == SaveStatus.SAVING
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var retry by remember { mutableIntStateOf(0) }
    var picking by rememberSaveable { mutableStateOf<String?>(null) }
    var showOriginal by rememberSaveable { mutableStateOf(false) }
    var closing by rememberSaveable { mutableStateOf(false) }
    val scanner = remember(catalog, words, traditional) { LocalTextScanner(context, catalog, words, traditional) }
    fun updateReview(update: (ScanReview) -> ScanReview) { saved.update(saved.value.copy(review = update(saved.value.review))) }
    fun removeCamera(uri: String?) = ScanMedia.removeCamera(context, uri)
    fun releaseGrants(uris: List<String>) = ScanMedia.releaseGrants(context, uris)
    fun finish() { removeCamera(saved.value.camera); releaseGrants(saved.value.acquiredGrants); saved.finish(); onBack() }
    fun close() { if (!saving) { if (draft.review.entries.isNotEmpty() || draft.paste.isNotBlank() || busy) closing = true else finish() } }
    BackHandler { close() }
    LaunchedEffect(saves[saveKey]) { if (saves[saveKey] == SaveStatus.SAVED) { model.consumeSave(saveKey); finish() } }
    fun input(images: List<Uri>) {
        if (images.isEmpty()) return
        val held = context.contentResolver.persistedUriPermissions.map { it.uri }.toSet()
        val acquired = images.filter { it !in held && runCatching { context.contentResolver.takePersistableUriPermission(it, Intent.FLAG_GRANT_READ_URI_PERMISSION) }.isSuccess }.map(Uri::toString)
        releaseGrants(saved.value.acquiredGrants.filterNot { old -> images.any { it.toString() == old } })
        saved.update(saved.value.copy(pending = images.map(Uri::toString), inputID = UUID.randomUUID().toString(), showPaste = false,
            acquiredGrants = (saved.value.acquiredGrants.filter { old -> images.any { it.toString() == old } } + acquired).distinct()))
    }
    val photos = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(10), ::input)
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { captured ->
        if (captured) saved.value.camera?.let { input(listOf(Uri.parse(it))) }
        else { removeCamera(saved.value.camera); saved.update(saved.value.copy(camera = null)) }
    }
    LaunchedEffect(draft.inputID, retry) {
        if (draft.pending.isEmpty() && !draft.inputID.startsWith("paste:")) return@LaunchedEffect
        val request = draft
        busy = true; error = null
        try {
            val review = if (request.inputID.startsWith("paste:")) {
                val (lines, reading) = scanner.pastedList(request.paste)
                saved.value.review.append(reading.matches, reading.unread, lines)
            } else {
                val scan = scanner.scan(request.pending.map(Uri::parse), request.mode)
                saved.value.review.append(scan.matches, scan.listReading?.unread.orEmpty(), scan.lines.map { it.text })
            }
            releaseGrants(request.acquiredGrants)
            saved.update(saved.value.copy(review = review, pending = emptyList(), inputID = "", acquiredGrants = emptyList(), paste = if (request.inputID.startsWith("paste:")) "" else saved.value.paste))
            if (request.camera in request.pending) { removeCamera(request.camera); saved.update(saved.value.copy(camera = null)) }
        } catch (cancelled: CancellationException) { throw cancelled }
        catch (_: IllegalArgumentException) { error = "内容太长，请缩短后重试。" }
        catch (_: Exception) { error = "识别失败，请重试或手动添加。" }
        finally { busy = false }
    }
    val additions = remember(draft.review, catalog, owned) { draft.review.additions(catalog, owned) }
    Scaffold(topBar = { PageBar(tr("识别材料"), ::close) }, bottomBar = {
        Surface(tonalElevation = 3.dp) {
            Button(enabled = !busy && !saving && additions.isNotEmpty(), modifier = Modifier.navigationBarsPadding().fillMaxWidth().padding(20.dp).heightIn(min = 54.dp).testTag("scan-confirm"), onClick = {
                val reviewed = saved.value.review
                model.save(saveKey) { update { current -> current.copy(cabinet = current.cabinet + reviewed.additions(catalog, current.cabinet)) } }
            }) { if (saving) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp) else Text(words.count("放进酒柜 {0} 样", additions.size)) }
        }
    }) { padding ->
        LazyColumn(Modifier.fillMaxSize().padding(padding).imePadding(), contentPadding = PaddingValues(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            item {
                Text(tr("本机识别，保存前请核对。"), style = MaterialTheme.typography.bodyLarge)
                Text(tr("低置信结果需确认品类，未识别的内容也可以手动归类。"), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 6.dp))
            }
            item {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(!draft.showPaste && draft.mode == ScanMode.BOTTLE_LABELS, { saved.update(draft.copy(mode = ScanMode.BOTTLE_LABELS, showPaste = false)) }, enabled = !busy && !saving, label = { Text(tr("酒瓶照片")) })
                    FilterChip(!draft.showPaste && draft.mode == ScanMode.CABINET_LIST, { saved.update(draft.copy(mode = ScanMode.CABINET_LIST, showPaste = false)) }, enabled = !busy && !saving, label = { Text(tr("酒柜截图")) })
                    FilterChip(draft.showPaste, { saved.update(draft.copy(showPaste = true)) }, enabled = !busy && !saving, label = { Text(tr("粘贴清单")) })
                }
            }
            if (draft.showPaste) item { ScanPasteInput(draft.paste, enabled = !busy && !saving, onChange = { saved.update(saved.value.copy(paste = it)) }, onRead = { saved.update(saved.value.copy(inputID = "paste:" + UUID.randomUUID(), pending = emptyList())) }) }
            else item { FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilledTonalButton(enabled = !busy && !saving, onClick = { photos.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }) { Icon(Icons.Outlined.PhotoLibrary, null); Spacer(Modifier.width(8.dp)); Text(tr("选择照片")) }
                OutlinedButton(enabled = !busy && !saving, onClick = {
                    removeCamera(saved.value.camera)
                    val file = File(File(context.cacheDir, "exports").apply { mkdirs() }, "scan-${UUID.randomUUID()}.jpg")
                    val uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
                    saved.update(saved.value.copy(camera = uri.toString())); saved.save()
                    runCatching { camera.launch(uri) }.onFailure { removeCamera(uri.toString()); saved.update(saved.value.copy(camera = null)); error = "识别失败，请重试或手动添加。" }
                }) { Icon(Icons.Outlined.CameraAlt, null); Spacer(Modifier.width(8.dp)); Text(tr("拍照")) }
            } }
            if (saved.failed) item { Text(tr(if (saved.restorationFailed) "无法恢复上次的草稿，已保留原文件。" else "这次没能保存，请重试。刚才填写的内容还在。"), color = MaterialTheme.colorScheme.error) }
            if (busy) item { Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { LinearProgressIndicator(Modifier.fillMaxWidth()); Row(verticalAlignment = Alignment.CenterVertically) { Text(tr("正在识别…"), Modifier.weight(1f)); TextButton(onClick = { releaseGrants(saved.value.acquiredGrants); removeCamera(saved.value.camera); saved.update(saved.value.copy(inputID = "", pending = emptyList(), acquiredGrants = emptyList(), camera = null)) }) { Text(tr("取消")) } } } }
            error?.let { message -> item { Text(tr(message), color = MaterialTheme.colorScheme.error); TextButton(onClick = { retry++ }) { Text(tr("重试")) } } }
            if (draft.review.reviewedInput && draft.review.entries.isEmpty()) item { EmptyMessage(tr("没有识别到材料"), tr("试试更清晰的酒标，或手动添加材料。")) }
            items(draft.review.visible, key = { it.id }) { row ->
                val ingredient = row.ingredient?.let(catalog::ingredient)
                val alreadyOwned = ingredient != null && owned.any { ScanReview.identity(it) == row.identity }
                ScanReviewCard(row, ingredient, alreadyOwned, enabled = !saving, onChoose = { picking = row.id },
                    onSelect = { selected -> if (!row.confirmed || ingredient == null) picking = row.id else updateReview { it.edit(row.id) { old -> old.copy(selected = selected) } } },
                    onBrand = { brand -> updateReview { it.edit(row.id) { old -> old.editingBrand(brand) } } }, onRemove = { updateReview { it.remove(row.id) } })
            }
            if (draft.review.removed.isNotEmpty()) item { TextButton(enabled = !saving, onClick = { updateReview(ScanReview::undoRemoval) }) { Icon(Icons.AutoMirrored.Outlined.Undo, null); Text(tr("撤销删除")) } }
            item { TextButton(enabled = !saving, onClick = { picking = "manual:" + UUID.randomUUID() }) { Icon(Icons.Outlined.Add, null); Text(tr("手动添加")) } }
            if (draft.review.originalLines.isNotEmpty()) {
                item { TextButton(onClick = { showOriginal = !showOriginal }) { Text(tr("识别原文")); Icon(if (showOriginal) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, null) } }
                if (showOriginal) items(draft.review.originalLines) { line ->
                    Row(verticalAlignment = Alignment.CenterVertically) { Text(line, Modifier.weight(1f), style = MaterialTheme.typography.bodySmall, maxLines = 8, overflow = TextOverflow.Ellipsis); TextButton(enabled = !saving, onClick = {
                        val id = "unread:${L10n.searchKey(line)}"
                        updateReview { it.append(emptyList(), listOf(line), emptyList()) }; picking = id
                    }) { Text(tr("选一个")) } }
                }
            }
        }
    }
    picking?.let { id ->
        val row = draft.review.entries.firstOrNull { it.id == id }
        RecipeEditorIngredientSheet(catalog, model, row?.evidence.orEmpty().take(200), onDismiss = { picking = null }, onChoose = { ingredient ->
            updateReview { review ->
                if (row == null) review.copy(entries = review.entries + ScanReviewEntry(id, ingredient.id, evidence = words.ingredientName(ingredient), confirmed = true, selected = true))
                else review.edit(id) { it.choosing(ingredient) }.copy(removed = review.removed.filterNot { it == id })
            }; picking = null
        })
    }
    if (closing) AlertDialog(onDismissRequest = { closing = false }, title = { Text(tr("放弃这次识别？")) }, text = { Text(tr("尚未加入酒柜的结果会丢弃。")) }, confirmButton = { TextButton(onClick = { closing = false; finish() }) { Text(tr("放弃")) } }, dismissButton = { TextButton(onClick = { closing = false }) { Text(tr("继续核对")) } })
}
