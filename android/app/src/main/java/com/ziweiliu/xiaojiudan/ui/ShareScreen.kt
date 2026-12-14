@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import android.app.Activity
import android.app.Application
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContract
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.shape.RoundedCornerShape
import com.ziweiliu.xiaojiudan.ui.ink.*
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFontFamilyResolver
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.dp
import androidx.compose.ui.text.style.TextAlign
import androidx.core.content.FileProvider
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewmodel.compose.viewModel
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.data.JournalEntry
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.decodeFromJsonElement
import java.io.File
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID

/** Exactly one source is supplied. A journal always shares its frozen snapshot and its own words. */
@Composable fun ShareScreen(snapshot: RecipeSnapshot?, journal: JournalEntry?, catalog: Catalog, state: AppState,
    model: MenuletViewModel, onBack: () -> Unit) {
    require((snapshot != null) != (journal != null))
    val words = LocalWords.current; val tags = LocalJournalTags.current
    val context = LocalContext.current; val app = context.applicationContext as Application
    val worker: ShareWorker = viewModel(key = "share-export", factory = remember(app) { object : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST") override fun <T : ViewModel> create(modelClass: Class<T>): T = ShareWorker(app) as T
    } })
    val session = rememberSaveable { UUID.randomUUID().toString() }
    val dateString = rememberSaveable { Instant.now().toString() }
    var styleName by rememberSaveable { mutableStateOf(if (journal == null) ShareCardStyle.recipe.name else ShareCardStyle.classic.name) }
    var paperName by rememberSaveable { mutableStateOf(SharePaper.paper.name) }
    var pendingPath by rememberSaveable { mutableStateOf<String?>(null) }
    var pendingKey by rememberSaveable { mutableStateOf<String?>(null) }
    val style = ShareCardStyle.valueOf(styleName); val paper = SharePaper.valueOf(paperName)
    val work by worker.work.collectAsState(); val photo by worker.photo.collectAsState()
    val contentModel by model.content.collectAsState()
    val source = remember(snapshot, journal, catalog) {
        snapshot ?: if (journal?.recipeSnapshot != null) runCatching { Catalog.json.decodeFromJsonElement<RecipeSnapshot>(journal.recipeSnapshot) }.getOrNull()
        else journal?.recipe?.let(catalog::recipe)?.let { FollowSnapshots.capture(it, catalog) }
    }
    val photoKey = journal?.photo?.let { "${journal.id}:$it:${journal.photoRevision.orEmpty()}" }
    val photoFile = remember(journal) { journal?.takeIf { it.photo != null }?.let { runCatching { model.repository.photoFile(it) }.getOrNull() } }
    LaunchedEffect(session) { worker.activate(session, photoKey, photoFile) }
    val photoReady = photoKey == null || photo.key == photoKey && !photo.loading && !photo.failed
    val picture = photo.bitmap?.takeIf { photo.key == photoKey && photoKey != null }
    val content = remember(source, journal, dateString, words, tags, photoKey) {
        val date = journal?.date ?: dateString
        val instant = runCatching { Instant.parse(date).atZone(ZoneId.systemDefault()) }.getOrNull()
        ShareCardContent(source, journal?.title ?: source?.recipe?.let(words::recipeName).orEmpty(),
            instant?.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT).withLocale(words.locale)) ?: date,
            instant?.format(DateTimeFormatter.ofPattern("EEEE", words.locale)).orEmpty(),
            instant?.format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(words.locale)).orEmpty(),
            journal?.rating ?: 0, journal?.note.orEmpty(), (journal?.storedTags ?: journal?.tags).orEmpty().map { tags.decode(it).text(words) }, journal != null, photoKey != null)
    }
    val resolver = LocalFontFamilyResolver.current
    var pages by remember { mutableStateOf<List<PreparedSharePage>?>(null) }
    var preparationFailed by remember { mutableStateOf(false) }
    var retry by remember { mutableIntStateOf(0) }
    val watercolor = state.settings.artStyle == "watercolor"
    LaunchedEffect(content, style, paper, catalog, app, words, resolver, retry, watercolor) {
        pages = null; preparationFailed = false
        try { pages = withContext(Dispatchers.Default) { ShareTypography(app, words, resolver).prepare(content, style, paper, catalog, watercolor) } }
        catch (cancelled: CancellationException) { throw cancelled }
        catch (_: Exception) { preparationFailed = true }
    }
    val key = "$session/$style/$paper/${words.language}/${words.ounces}/$watercolor/${content.hashCode()}"
    val publicURL = contentModel.bundle?.catalog?.let { ShareLinks.publicRecipe(source, it, journal != null) }
    val busy = work.phase != SharePhase.idle
    fun close() { worker.cancel(); onBack() }
    BackHandler { close() }
    val document = rememberLauncherForActivityResult(ShareDocumentContract()) { uri ->
        val path = pendingPath; val savedKey = pendingKey; pendingPath = null; pendingKey = null
        if (uri != null && path != null && savedKey != null) {
            val file = File(path)
            val directory = File(app.cacheDir, "exports/share-cards").canonicalFile
            if (file.canonicalFile.parentFile == directory && file.isFile) { worker.activate(session, photoKey, photoFile); worker.saveDocument(uri, file, savedKey) }
            else worker.error("保存失败，请重试。")
        }
    }
    LaunchedEffect(work.delivery?.id) {
        val delivery = work.delivery ?: return@LaunchedEffect
        worker.consumed(delivery.id)
        try {
            if (delivery.action == ShareAction.document) {
                val file = delivery.files.single(); pendingPath = file.path; pendingKey = delivery.key
                document.launch(ShareDocumentRequest(file.name, if (file.extension == "zip") "application/zip" else "image/png"))
            } else {
                val uris = ArrayList(delivery.files.map { FileProvider.getUriForFile(context, context.packageName + ".files", it) })
                val send = Intent(if (uris.size == 1) Intent.ACTION_SEND else Intent.ACTION_SEND_MULTIPLE).apply {
                    type = "image/png"; addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    if (uris.size == 1) putExtra(Intent.EXTRA_STREAM, uris.single()) else putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                    delivery.publicURL?.let { putExtra(Intent.EXTRA_TEXT, it) }
                    clipData = ClipData.newUri(context.contentResolver, content.title, uris.first()).apply { uris.drop(1).forEach { addItem(ClipData.Item(it)) } }
                }
                context.startActivity(Intent.createChooser(send, words.tr("分享")))
            }
        } catch (_: Exception) { pendingPath = null; pendingKey = null; worker.error("无法打开分享菜单，请重试。") }
    }
    val snackbar = remember { SnackbarHostState() }
    LaunchedEffect(work.error) { work.error?.let { snackbar.showSnackbar(words.tr(it)); worker.clearError() } }
    val ink = LocalInk.current
    val type = LocalInkType.current
    val ready = pages != null && photoReady
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            IconButton(onClick = ::close, Modifier.padding(start = 4.dp, top = 4.dp)) { Icon(Icons.Outlined.Close, tr("返回"), tint = ink.ink) }
            // Which card and which paper, circled like everything else you choose in the app.
            Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp).alpha(if (busy) .45f else 1f), horizontalArrangement = Arrangement.Center) {
                if (journal == null) ShareCardStyle.entries.forEach { choice ->
                    CircleChoice(words.tr(if (choice == ShareCardStyle.recipe) "配方卡" else "经典卡"), choice == style, { if (!busy) styleName = choice.name }, size = 19f)
                }
                if (journal == null) Spacer(Modifier.width(16.dp))
                SharePaper.entries.forEach { choice ->
                    CircleChoice(words.tr(if (choice == SharePaper.paper) "纸张" else "黑板"), choice == paper, { if (!busy) paperName = choice.name }, size = 19f)
                }
            }
            LazyColumn(Modifier.weight(1f).fillMaxWidth(), contentPadding = PaddingValues(horizontal = 24.dp, vertical = 20.dp), verticalArrangement = Arrangement.spacedBy(20.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                when {
                    photoKey != null && photo.key == photoKey && photo.failed -> item { ShareProblem(tr("日志照片暂时无法读取，请重试。")) { worker.loadPhoto(photoKey, photoFile) } }
                    preparationFailed -> item { ShareProblem(tr("生成分享图片失败，请重试。")) { retry++ } }
                    !photoReady || pages == null -> item { Box(Modifier.fillMaxWidth().height(300.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = ink.ink, strokeWidth = 2.dp) } }
                    else -> itemsIndexed(pages.orEmpty(), key = { _, page -> "$style/$paper/${page.layout.number}" }) { _, page ->
                        Column(Modifier.widthIn(max = 520.dp).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                            ShareCardArtwork(page, picture?.asImageBitmap(), watercolor, Modifier.fillMaxWidth().aspectRatio((page.layout.width / page.layout.height).toFloat())
                                .shadow(10.dp, RoundedCornerShape(3.dp), ambientColor = ink.ink.copy(alpha = .18f), spotColor = ink.ink.copy(alpha = .18f)).clip(RoundedCornerShape(3.dp))
                                .testTag("share-preview-${page.layout.number}").semantics(mergeDescendants = true) {
                                    contentDescription = words.tr("分享卡片预览") + ". " + page.layout.texts.filter { it.role !in setOf("site", "signature") }.joinToString(". ") { it.request.text }
                                })
                            if (page.layout.count > 1) Text("${page.layout.number} / ${page.layout.count}", Modifier.padding(top = 10.dp), style = type.hand(20f), color = ink.inkSoft)
                        }
                    }
                }
            }
            Column(Modifier.fillMaxWidth().paperFade(ink).navigationBarsPadding().padding(start = 24.dp, end = 24.dp, top = 10.dp, bottom = 8.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (busy) Row(Modifier.heightIn(min = 54.dp), verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.size(20.dp), color = ink.ink, strokeWidth = 2.dp)
                    Text(words.tr(if (work.phase == SharePhase.rendering) "正在生成图片" else "正在保存图片"), Modifier.weight(1f).padding(start = 12.dp), style = type.body(16f), color = ink.ink)
                    InkButton(tr("取消"), worker::cancel, Modifier.offset(x = 12.dp), InkButtonKind.Quiet)
                } else Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    val saved = work.savedKey == key
                    InkButton(words.tr(if (saved) "已保存" else if (Build.VERSION.SDK_INT >= 29) "存到相册" else "保存文件"), {
                        if (!saved) pages?.let { worker.export(if (Build.VERSION.SDK_INT >= 29) ShareAction.gallery else ShareAction.document, key, it, watercolor, publicURL) }
                    }, Modifier.weight(1f).testTag("share-save"), InkButtonKind.Secondary, if (saved) Icons.Outlined.Check else Icons.Outlined.FileDownload, enabled = ready)
                    InkButton(tr("分享"), { pages?.let { worker.export(ShareAction.share, key, it, watercolor, publicURL) } }, Modifier.weight(1f).testTag("share-send"),
                        icon = Icons.Outlined.IosShare, enabled = ready)
                }
            }
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter).padding(bottom = 96.dp))
    }
}

/** Something could not be prepared: what, and a way to try again. */
@Composable private fun ShareProblem(text: String, retry: () -> Unit) {
    val ink = LocalInk.current
    Column(Modifier.fillMaxWidth().padding(top = 40.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(text, style = LocalInkType.current.body(16f), color = ink.ink, textAlign = TextAlign.Center)
        InkButton(tr("重试"), retry, kind = InkButtonKind.Secondary)
    }
}

private data class ShareDocumentRequest(val title: String, val mime: String)
private class ShareDocumentContract : ActivityResultContract<ShareDocumentRequest, Uri?>() {
    override fun createIntent(context: Context, input: ShareDocumentRequest) = Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(input.mime).putExtra(Intent.EXTRA_TITLE, input.title)
    override fun parseResult(resultCode: Int, intent: Intent?): Uri? = intent?.data?.takeIf { resultCode == Activity.RESULT_OK }
}
