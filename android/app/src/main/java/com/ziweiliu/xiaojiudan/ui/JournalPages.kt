@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.ProductAnalytics
import com.ziweiliu.xiaojiudan.ProductEvent

import android.content.Intent
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.em
import kotlinx.coroutines.launch
import androidx.core.content.FileProvider
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.SaveStatus
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.coast.CoastPrint
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.serialization.json.jsonObject
import java.io.File
import java.time.*
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.WeekFields
import java.util.UUID

internal fun JournalEntry.snapshot(): RecipeSnapshot? = recipeSnapshot?.let { runCatching { StorageJson.format.decodeFromJsonElement(RecipeSnapshot.serializer(), it) }.getOrNull() }
private fun JournalEntry.localDate(): LocalDate = runCatching { Instant.parse(date).atZone(ZoneId.systemDefault()).toLocalDate() }.getOrDefault(LocalDate.now())
private fun localDateText(date: LocalDate, words: L10n) = date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(words.locale))

@Composable fun JournalEditor(recipe: Recipe?, model: MenuletViewModel, servings: Int, catalog: Catalog, state: AppState, onDone: () -> Unit, onBack: () -> Unit, existing: JournalEntry? = null,
    makingSnapshot: RecipeSnapshot? = null, beforeTasting: RecipeSnapshot? = null, allowRecipeSelection: Boolean = false,
    onSnapshotChange: ((RecipeSnapshot?) -> Unit)? = null, sessionID: String = "new") {
    val words = LocalWords.current
    val labels = LocalJournalTags.current
    val context = LocalContext.current
    val configuration = LocalConfiguration.current
    val draftKey = existing?.id ?: sessionID
    val originalTags = remember(existing, labels) { (existing?.storedTags ?: existing?.tags).orEmpty().map { labels.decode(it).stored } }
    val draft = rememberJournalDraft(draftKey) { JournalDraft.create(existing, recipe?.let(words::recipeName).orEmpty(), originalTags) }
    if (!draft.ready || draft.restorationFailed || draft.invalidated) {
        Column(Modifier.fillMaxSize()) {
            PageBar(tr(if (existing == null) "记一杯" else "编辑记录"), { draft.finish(); onBack() })
            if (!draft.ready) Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
            else EmptyMessage(tr(if (draft.invalidated) "数据已清除" else "无法读取数据"), "") {
                if (!draft.invalidated) Button(onClick = draft::retry) { Text(tr("重试")) }
                TextButton(onClick = { draft.finish(); onBack() }) { Text(tr("返回")) }
            }
        }
        return
    }
    val id = draft.value.id
    var rating by draft.field({ it.rating }) { copy(rating = it) }
    var note by draft.field({ it.note }) { copy(note = it) }
    var title by draft.field({ it.title }) { copy(title = it) }
    val initialDate = draft.value.initialDate
    var date by draft.field({ it.date }) { copy(date = it) }
    var tags by draft.field({ it.tags }) { copy(tags = it) }
    var customTag by draft.field({ it.customTag }) { copy(customTag = it) }
    var photoUri by draft.field({ it.photoUri }) { copy(photoUri = it) }
    var cameraUri by draft.field({ it.cameraUri }) { copy(cameraUri = it) }
    var removePhoto by draft.field({ it.removePhoto }) { copy(removePhoto = it) }
    var keepTweaks by draft.field({ it.keepTweaks }) { copy(keepTweaks = it) }
    var pickingRecipe by draft.field({ it.pickingRecipe }) { copy(pickingRecipe = it) }
    var adjusting by draft.field({ it.adjusting }) { copy(adjusting = it) }
    var snapshotEdited by draft.field({ it.snapshotEdited }) { copy(snapshotEdited = it) }
    var dateInput by draft.field({ it.dateInput }) { copy(dateInput = it) }
    val versionID = draft.value.versionID
    val actual = makingSnapshot ?: recipe?.let { captureFollowSnapshot(it, catalog, state, servings) }
    val tweaks = remember(beforeTasting, actual) { if (beforeTasting == null || actual == null) emptyList() else SpecDiff.diff(RecipeBaseline(beforeTasting.recipe, beforeTasting.brands, beforeTasting.ingredients), actual).changes }
    val saves by model.saves.collectAsStateWithLifecycle()
    val saveKey = "journal-$id"
    val saving = saves[saveKey] == SaveStatus.SAVING
    LaunchedEffect(saves[saveKey]) { if (saves[saveKey] == SaveStatus.SAVED) { draft.finish(); model.consumeSave(saveKey); onDone() } }
    var showDate by draft.field({ it.showDate }) { copy(showDate = it) }
    var showTime by draft.field({ it.showTime }) { copy(showTime = it) }
    var discard by remember { mutableStateOf(false) }
    var photoError by remember { mutableStateOf(false) }
    val changed = title != (existing?.title ?: recipe?.let(words::recipeName).orEmpty()) || rating != (existing?.rating ?: 0) || note != existing?.note.orEmpty() || tags != originalTags || customTag.isNotBlank() || photoUri != null || removePhoto || date != initialDate || keepTweaks || snapshotEdited
    fun back() { if (changed) discard = true else { draft.finish(); onBack() } }
    BackHandler { if (!saving) back() }
    val photoPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        uri?.let {
            runCatching { context.contentResolver.takePersistableUriPermission(it, Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            photoUri = it.toString(); removePhoto = false
        }
    }
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { taken -> if (taken) { photoUri = cameraUri; removePhoto = false } }
    val shownUri = photoUri ?: existing?.takeUnless { removePhoto }?.let { model.repository.photoFile(it) }?.takeIf(File::exists)?.let { Uri.fromFile(it).toString() }
    val zoned = remember(date) { runCatching { Instant.parse(date).atZone(ZoneId.systemDefault()) }.getOrNull() }
    val pickerDate = remember(date) { journalPickerDate(date, ZoneId.systemDefault()) }
    val ink = LocalInk.current
    val type = LocalInkType.current
    fun save() = model.save(saveKey) {
        val snapshot = if (existing != null) existing.recipeSnapshot else actual?.let { StorageJson.format.encodeToJsonElement(RecipeSnapshot.serializer(), it).jsonObject }
        val savedTags = (tags + customTag.trim().takeIf { it.isNotEmpty() }?.let { listOf(JournalTags.Tag(custom = it).stored) }.orEmpty()).distinct()
        val entry = (existing ?: JournalEntry(id = id, recipe = recipe?.id, title = title.trim())).copy(title = title.trim(), rating = rating, note = note.trim(), date = date,
            tags = savedTags.map { labels.decode(it).text(words) }, storedTags = savedTags, recipeSnapshot = snapshot)
        val input = photoUri?.let { JournalImages.jpeg(context.contentResolver, Uri.parse(it)).inputStream() }
        val version = if (keepTweaks && tweaks.isNotEmpty() && actual != null) FollowMeasureDraft.from(actual, words).copy(savesVersion = true).version(catalog, words)?.copy(id = versionID) else null
        saveJournal(entry, input, removePhoto, keeping = version?.let { PersonalRecipeRecord(it.id, recipe = RecipeEditorDraft.encodedRecipe(it)) })
        if (existing == null) ProductAnalytics.capture(ProductEvent.JOURNAL)
    }
    Column(Modifier.fillMaxSize()) {
        IconButton(onClick = { if (!saving) back() }, Modifier.padding(start = 4.dp, top = 4.dp)) { Icon(Icons.Outlined.Close, tr("返回"), tint = ink.ink) }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 24.dp)) {
            if (draft.failed) Row(verticalAlignment = Alignment.CenterVertically) {
                Text(tr("这次没能保存，请重试。刚才填写的内容还在。"), Modifier.weight(1f), style = type.caption(13f), color = ink.accent)
                InkButton(tr("重试"), draft::retry, kind = InkButtonKind.Quiet)
            }
            // The drink's name, written on the page; its English echo under it when it is a catalog drink.
            InkTextField(title, { title = it.take(2000) }, tr("名称"), style = type.title(30f), enabled = !saving, singleLine = true)
            recipe?.takeIf { !title.equals(it.nameEn, ignoreCase = true) }?.let { Text(it.nameEn, style = type.english(18f), color = ink.inkSoft) }
            // "今天 ⌄ · 16:59 ⌄"
            if (zoned != null) Row(Modifier.padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                JournalWhen(journalDayText(zoned.toLocalDate(), words), !saving) { dateInput = date; showDate = true }
                Text(" · ", style = type.body(15f), color = ink.inkSoft)
                JournalWhen(zoned.format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(words.locale)), !saving) { showTime = true }
            } else JournalWhen(date, !saving) { dateInput = date; showDate = true }
            if (shownUri != null) Box(Modifier.padding(top = 20.dp)) {
                JournalPhoto(shownUri, Modifier.fillMaxWidth().height(240.dp), title)
            } else if (recipe != null) Box(Modifier.fillMaxWidth().height(170.dp).padding(top = 16.dp), contentAlignment = Alignment.Center) {
                if (!CoastPrint.supports(recipe)) PortraitLight(washColor(recipe.look.colors), Modifier.size(140.dp))
                FolioDrink(recipe, Modifier.fillMaxSize())
            }
            FlowRow(Modifier.padding(top = 12.dp).offset(x = (-12).dp)) {
                InkButton(tr("拍一张"), {
                    val file = File(File(context.cacheDir, "exports").apply { mkdirs() }, "journal-camera-${UUID.randomUUID()}.jpg")
                    val uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
                    cameraUri = uri.toString()
                    runCatching { camera.launch(uri) }.onFailure { photoError = true }
                }, kind = InkButtonKind.Quiet, icon = Icons.Outlined.PhotoCamera, enabled = !saving)
                InkButton(tr("从相册选"), { photoPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) },
                    kind = InkButtonKind.Quiet, icon = Icons.Outlined.Image, enabled = !saving)
                if (shownUri != null || (existing?.photo != null && !removePhoto)) InkButton(tr("不要这张"), { photoUri = null; removePhoto = true }, kind = InkButtonKind.Quiet, enabled = !saving)
            }
            Text(if (photoError) tr("无法打开相机，请从相册选择。") else tr("照片、评价和笔记都可不填，先记下这一杯。"), style = type.caption(13f),
                color = if (photoError) ink.accent else ink.inkSoft)
            // What was made: "家用收录版 · 1 杯", and the measures to check.
            if (actual != null || (existing == null && allowRecipeSelection)) Row(Modifier.padding(top = 20.dp).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(actual?.let { words.recipeContent(it.recipe, it.recipe.versionName) + " · " + words.count("{0} 杯", it.servings) }.orEmpty(), Modifier.weight(1f),
                    style = type.body(17f), color = ink.ink)
                if (existing == null && onSnapshotChange != null) {
                    if (allowRecipeSelection) InkButton(tr("选一杯"), { pickingRecipe = true }, kind = InkButtonKind.Quiet, enabled = !saving)
                    if (actual != null) InkButton(tr("核对用量"), { adjusting = true }, Modifier.offset(x = 12.dp), InkButtonKind.Quiet, enabled = !saving)
                }
            }
            if (tweaks.isNotEmpty()) Column(Modifier.padding(top = 16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(tr("尝过之后改了"), style = type.item(17f), color = ink.ink)
                tweaks.forEach { Text(specChangeText(it, actual?.catalog(catalog) ?: catalog, words), style = type.body(15f), color = ink.ink.copy(alpha = .85f)) }
                Row(Modifier.clickable(enabled = !saving, role = Role.Checkbox) { keepTweaks = !keepTweaks }.heightIn(min = 44.dp).semantics(mergeDescendants = true) { },
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    TickCircle(keepTweaks)
                    Text(tr("下次就按这个比例？"), style = type.body(16f), color = ink.ink)
                }
            }
            Text(tr("怎么样"), Modifier.padding(top = 24.dp), style = type.caption(14f), color = ink.inkSoft)
            FlowRow(Modifier.offset(x = (-14).dp)) {
                (JournalTags.suggested + tags).distinct().forEach { tag ->
                    CircleChoice(labels.decode(tag).text(words), tag in tags, { if (!saving) tags = if (tag in tags) tags - tag else tags + tag })
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                InkTextField(customTag, { customTag = it.take(2000) }, tr("自定义标签"), Modifier.weight(1f), type.body(16f), enabled = !saving, singleLine = true)
                if (customTag.isNotBlank()) RingIconButton(tr("添加标签"), Icons.Outlined.Add, { tags = (tags + JournalTags.Tag(custom = customTag.trim()).stored).distinct(); customTag = "" })
            }
            InkTextField(note, { note = it.take(100000) }, tr("写两句：味道、比例、和谁一起喝……"), Modifier.padding(top = 18.dp), enabled = !saving, minLines = 3)
            JournalRating(rating, !saving, Modifier.padding(top = 20.dp)) { rating = it }
            Spacer(Modifier.height(24.dp))
        }
        Box(Modifier.fillMaxWidth().paperFade(ink).navigationBarsPadding().padding(start = 24.dp, end = 24.dp, top = 10.dp, bottom = 8.dp)) {
            InkButton(if (saving) tr("保存中…") else tr(if (existing == null) "记下这一杯" else "保存修改"), ::save, Modifier.fillMaxWidth(),
                icon = Icons.Outlined.Check, enabled = title.isNotBlank() && !saving)
        }
    }
    if (pickingRecipe) RecipePickerSheet(catalog, state, onDismiss = { pickingRecipe = false }, onPick = { picked ->
        if (title.isBlank() || title == recipe?.let(words::recipeName)) title = picked?.let(words::recipeName).orEmpty()
        onSnapshotChange?.invoke(picked?.let { captureFollowSnapshot(it, catalog, state) }); snapshotEdited = true; pickingRecipe = false
    })
    if (adjusting && actual != null) FollowAdjustmentSheet(actual, catalog, state, model, null, onDismiss = { adjusting = false }, onConfirm = { onSnapshotChange?.invoke(it); snapshotEdited = true; adjusting = false }, allowSaveVersion = false)
    if (showDate && pickerDate != null && zoned != null) {
        val picker = rememberDatePickerState(initialSelectedDateMillis = pickerDate.millis, yearRange = pickerDate.years)
        DatePickerDialog(onDismissRequest = { showDate = false }, confirmButton = { TextButton(onClick = {
            picker.selectedDateMillis?.let { millis -> date = Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC).toLocalDate().atTime(zoned.toLocalTime()).atZone(ZoneId.systemDefault()).toInstant().toString() }
            showDate = false
        }) { Text(tr("确定")) } }, dismissButton = { TextButton(onClick = { showDate = false }) { Text(tr("取消")) } }) {
            // Dialog supplies its own Android locals; restore the app locale inside that window.
            CompositionLocalProvider(LocalContext provides context, LocalConfiguration provides configuration) { DatePicker(picker) }
        }
    }
    if (showDate && pickerDate == null) AlertDialog(onDismissRequest = { showDate = false }, title = { Text(tr("日期")) }, text = {
        OutlinedTextField(dateInput, { dateInput = it.take(128) }, label = { Text("ISO 8601") }, singleLine = true,
            isError = runCatching { Instant.parse(dateInput) }.isFailure, modifier = Modifier.fillMaxWidth())
    }, confirmButton = { TextButton(enabled = runCatching { Instant.parse(dateInput) }.isSuccess, onClick = { date = dateInput; showDate = false }) { Text(tr("确定")) } }, dismissButton = { TextButton(onClick = { showDate = false }) { Text(tr("取消")) } })
    if (showTime && zoned != null) {
        val picker = rememberTimePickerState(zoned.hour, zoned.minute)
        AlertDialog(onDismissRequest = { showTime = false }, confirmButton = { TextButton(onClick = { date = zoned.withHour(picker.hour).withMinute(picker.minute).withSecond(0).withNano(0).toInstant().toString(); showTime = false }) { Text(tr("确定")) } },
            dismissButton = { TextButton(onClick = { showTime = false }) { Text(tr("取消")) } }, text = {
                CompositionLocalProvider(LocalContext provides context, LocalConfiguration provides configuration) { TimeInput(picker) }
            })
    }
    if (discard) AlertDialog(onDismissRequest = { discard = false }, title = { Text(tr("放弃未保存的修改？")) }, confirmButton = { TextButton(onClick = { draft.finish(); onBack() }) { Text(tr("放弃修改")) } }, dismissButton = { TextButton(onClick = { discard = false }) { Text(tr("继续编辑")) } })
}

/** "今天", "昨天", or the date: what the log line says above its time. */
private fun journalDayText(date: LocalDate, words: L10n): String = when (date) {
    LocalDate.now() -> words.tr("今天")
    LocalDate.now().minusDays(1) -> words.tr("昨天")
    else -> localDateText(date, words)
}

/** A date or time to tap and change, with its little chevron. */
@Composable private fun JournalWhen(text: String, enabled: Boolean, onClick: () -> Unit) {
    val ink = LocalInk.current
    Row(Modifier.clickable(enabled = enabled, role = Role.Button, onClick = onClick).heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(text, style = LocalInkType.current.body(15f), color = ink.inkSoft)
        Icon(Icons.Outlined.ExpandMore, null, Modifier.size(16.dp), tint = ink.inkSoft)
    }
}

/** iOS `LogSheet.verdicts`: the word beside the stars. */
private val ratingWords = listOf("", "不太行", "还行", "不错", "很好喝", "完美的一杯")

/** "打个分" and five stars; tapping the lit one again clears it. */
@Composable private fun JournalRating(rating: Int, enabled: Boolean, modifier: Modifier, set: (Int) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        Text(words.tr("打个分"), Modifier.padding(end = 12.dp), style = type.caption(14f), color = ink.inkSoft)
        (1..5).forEach { value ->
            Box(Modifier.size(44.dp).clickable(enabled = enabled, role = Role.Button, onClickLabel = words.tr("{0} 星", value)) { set(if (value == rating) 0 else value) },
                contentAlignment = Alignment.Center) {
                Icon(if (value <= rating) Icons.Outlined.Star else Icons.Outlined.StarBorder, words.tr("{0} 星", value), Modifier.size(28.dp),
                    tint = if (value <= rating) ink.ink else ink.inkSoft)
            }
        }
        if (rating > 0) Text(words.tr(ratingWords[rating.coerceIn(0, 5)]), Modifier.padding(start = 8.dp), style = type.body(15f), color = ink.inkSoft)
    }
}

/** Small stars beside a log line: a filled one per point, hollow up to five. */
@Composable internal fun JournalStars(rating: Int, size: Int = 13) {
    val ink = LocalInk.current
    Row(Modifier.clearAndSetSemantics { }, horizontalArrangement = Arrangement.spacedBy(1.dp)) {
        (1..5).forEach { Icon(if (it <= rating) Icons.Outlined.Star else Icons.Outlined.StarBorder, null, Modifier.size(size.dp), tint = if (it <= rating) ink.ink else ink.inkSoft) }
    }
}

/** One line of the journal's timeline: a month's heading, a day's heading, or an entry. */
private sealed interface JournalItem {
    val key: String
    data class Month(val month: YearMonth, val count: Int) : JournalItem { override val key get() = "month-$month" }
    data class Day(val date: LocalDate) : JournalItem { override val key get() = "day-$date" }
    data class Entry(val entry: JournalEntry) : JournalItem { override val key get() = "entry-${entry.id}" }
}

/** "十一月", or "2025年10月" outside the current year. */
private fun monthTitle(month: YearMonth, words: L10n): String =
    month.format(DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(words.locale, if (month.year == LocalDate.now().year) "LLLL" else "yMMMM"), words.locale))

/**
 * "记录" (iOS `JournalScreen`): the count and the drink made most; a month of hand-written days with a sticker on every
 * day something was made; then every entry, newest first, under its month and day. A sticker takes the timeline to
 * its day; entries open from their rows.
 */
@Composable fun JournalScreen(catalog: Catalog, state: AppState, model: MenuletViewModel, onEntry: (JournalEntry) -> Unit, onNew: () -> Unit, onVolume: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val scope = rememberCoroutineScope()
    var monthValue by rememberSaveable { mutableStateOf(YearMonth.now().toString()) }
    val month = YearMonth.parse(monthValue)
    val entries = remember(state.journal) { state.journal.sortedByDescending { it.date } }
    val items = remember(entries) {
        val perMonth = entries.groupingBy { YearMonth.from(it.localDate()) }.eachCount()
        buildList {
            var lastMonth: YearMonth? = null; var lastDay: LocalDate? = null
            entries.forEach { entry ->
                val day = entry.localDate(); val entryMonth = YearMonth.from(day)
                if (entryMonth != lastMonth) { add(JournalItem.Month(entryMonth, perMonth[entryMonth] ?: 0)); lastMonth = entryMonth; lastDay = null }
                if (day != lastDay) { add(JournalItem.Day(day)); lastDay = day }
                add(JournalItem.Entry(entry))
            }
        }
    }
    val favorite = remember(entries) {
        entries.groupBy { it.title }.maxWithOrNull(compareBy({ it.value.size }, { group -> group.value.maxOf { it.date } }))?.takeIf { it.value.size > 1 }?.key
    }
    val byDay = remember(entries, month) { entries.filter { YearMonth.from(it.localDate()) == month }.groupBy { it.localDate().dayOfMonth } }
    val earliest = entries.minOfOrNull { YearMonth.from(it.localDate()) } ?: YearMonth.now()
    val latest = maxOf(YearMonth.now(), entries.maxOfOrNull { YearMonth.from(it.localDate()) } ?: YearMonth.now())
    val list = rememberLazyListState()
    // Right under the calendar, the month it shows needs no second title.
    val leading = (items.firstOrNull() as? JournalItem.Month)?.month == month
    fun scrollTo(key: String) = scope.launch { val index = items.indexOfFirst { it.key == key }; if (index >= 0) list.animateScrollToItem(index + 2) }
    LazyColumn(Modifier.fillMaxSize(), list, contentPadding = PaddingValues(start = 22.dp, end = 22.dp, bottom = 40.dp)) {
        item("header") {
            Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.Top) {
                PageHeader(words.tr("记录"), "Journal", if (entries.isEmpty()) null
                    else favorite?.let { words.count("一共 {0} 杯 · 最常调 {1}", entries.size, it) } ?: words.count("一共 {0} 杯", entries.size),
                    Modifier.weight(1f).padding(top = 6.dp))
                IconButton(onClick = onNew, Modifier.offset(x = 12.dp)) { Icon(Icons.Outlined.EditNote, tr("记一杯"), tint = ink.ink) }
            }
            // One's own recipes, notes and practice, whether or not anything is written down here yet.
            InkButton(words.tr("我的酒谱"), onVolume, Modifier.padding(top = 6.dp).offset(x = (-12).dp).testTag("journal.volume"), InkButtonKind.Quiet, Icons.Outlined.Bookmark)
        }
        if (entries.isEmpty()) { item("empty") { JournalEmptyCard(catalog, onNew) }; return@LazyColumn }
        item("calendar") {
            Column(Modifier.padding(top = 26.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(monthTitle(month, words), Modifier.weight(1f).semantics { heading() }, style = type.headline(23f), color = ink.ink)
                    if (byDay.isNotEmpty()) Text(words.count("{0} 杯", byDay.values.sumOf { it.size }), Modifier.padding(end = 6.dp), style = type.caption(14f), color = ink.inkSoft)
                    IconButton(enabled = month > earliest, onClick = { monthValue = month.minusMonths(1).toString() }) {
                        Icon(Icons.AutoMirrored.Outlined.KeyboardArrowLeft, tr("上个月"), tint = if (month > earliest) ink.ink else ink.inkFaint) }
                    IconButton(enabled = month < latest, onClick = { monthValue = month.plusMonths(1).toString() }, modifier = Modifier.offset(x = 10.dp)) {
                        Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, tr("下个月"), tint = if (month < latest) ink.ink else ink.inkFaint) }
                }
                StickerCalendar(month, byDay, catalog) { day -> scrollTo("day-${month.atDay(day)}") }
                if (byDay.isNotEmpty() && !leading) InkButton(words.count("查看 {1} 的 {0} 杯", byDay.values.sumOf { it.size }, monthTitle(month, words)),
                    { scrollTo("month-$month") }, Modifier.offset(x = (-12).dp), InkButtonKind.Quiet, Icons.Outlined.ArrowDownward, iconTrailing = true)
            }
        }
        items(items, key = { it.key }, contentType = { it::class }) { item ->
            when (item) {
                is JournalItem.Month -> if (!(leading && item == items.first())) MenuSectionHeader(monthTitle(item.month, words), "", Modifier.padding(top = 34.dp, bottom = 4.dp), count = item.count)
                is JournalItem.Day -> DayHeading(item.date, words, Modifier.padding(top = 22.dp, bottom = 4.dp))
                is JournalItem.Entry -> JournalRow(item.entry, catalog, model) { onEntry(item.entry) }
            }
        }
    }
}

/** The month as hand-written days, a sticker on each day something was made (the day's best drink), today underlined. */
@Composable private fun StickerCalendar(month: YearMonth, byDay: Map<Int, List<JournalEntry>>, catalog: Catalog, select: (Int) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val firstWeekday = WeekFields.of(words.locale).firstDayOfWeek
    val offset = (month.atDay(1).dayOfWeek.value - firstWeekday.value + 7) % 7
    val today = LocalDate.now()
    Column {
        Box {
            Row(Modifier.padding(top = 10.dp, bottom = 8.dp).clearAndSetSemantics { }) { (0..6).forEach { index ->
                Text(firstWeekday.plus(index.toLong()).getDisplayName(java.time.format.TextStyle.NARROW, words.locale), Modifier.weight(1f),
                    style = type.caption(12.5f), color = ink.inkSoft, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            } }
            HandRule(Modifier.align(Alignment.BottomCenter), seed = 61, color = ink.inkFaint)
        }
        (0 until (offset + month.lengthOfMonth() + 6) / 7).forEach { week ->
            val days = (0..6).map { week * 7 + it - offset + 1 }
            // Weeks without a sticker fold down to a line of numbers.
            val stickers = days.any { byDay[it] != null }
            Row(Modifier.padding(top = 8.dp, bottom = if (stickers) 4.dp else 12.dp), verticalAlignment = Alignment.Top) {
                days.forEach { day ->
                    Box(Modifier.weight(1f), contentAlignment = Alignment.TopCenter) {
                        if (day in 1..month.lengthOfMonth()) {
                            val date = month.atDay(day)
                            val featured = byDay[day]?.maxWithOrNull(compareBy({ it.rating }, { it.date }))
                            Column(Modifier.then(if (featured != null) Modifier.clickable(role = Role.Button, onClickLabel = words.tr("轻点跳到这一天的记录")) { select(day) } else Modifier)
                                .semantics(mergeDescendants = true) {
                                    contentDescription = listOfNotNull(words.tr("今天").takeIf { date == today }, localDateText(date, words),
                                        byDay[day]?.joinToString(words.listSeparator) { it.title }).joinToString("，")
                                }, horizontalAlignment = Alignment.CenterHorizontally) {
                                Box(contentAlignment = Alignment.BottomCenter) {
                                    Text("$day", Modifier.widthIn(min = 26.dp), style = type.hand(20f), textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                                        color = when { date > today -> ink.inkFaint; featured == null -> ink.inkSoft; else -> ink.ink })
                                    // Today gets a quiet pencil line; circles mean "selected" elsewhere in the app.
                                    if (date == today) HandRule(Modifier.width(20.dp).offset(y = 3.dp), seed = 404, color = ink.inkSoft)
                                }
                                featured?.let { entry ->
                                    Box(contentAlignment = Alignment.BottomEnd) {
                                        DrinkSticker(entry.snapshot()?.recipe ?: entry.recipe?.let(catalog::recipe), InkRandom.hash(entry.id), Modifier.size(46.dp))
                                        val count = byDay[day].orEmpty().size
                                        if (count > 1) Box(Modifier.offset(2.dp, 2.dp).size(17.dp).background(ink.paper, CircleShape), contentAlignment = Alignment.Center) {
                                            HandRing(Modifier.matchParentSize(), ink.inkSoft)
                                            Text("${minOf(count, 99)}", style = type.caption(11f), color = ink.ink)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** A drink on a round wash, tilted a little like a sticker pressed on by hand; an empty glass when nothing was named. */
@Composable private fun DrinkSticker(recipe: Recipe?, seed: Long, modifier: Modifier) {
    val tilt = (seed.mod(13L) - 6).toFloat()
    Box(modifier.graphicsLayer { rotationZ = tilt }.clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
        PortraitLight(recipe?.let { washColor(it.look.colors) } ?: "#CFC6B8", Modifier.matchParentSize())
        // The drawing keeps room for a tall garnish; drawn a size up, the glass fills the sticker as on iOS.
        recipe?.let { FolioDrink(it, Modifier.fillMaxSize(), small = true) }
    }
}

/** "4 今天", "3 昨天", "1 周日": the day a group of entries was made. */
@Composable private fun DayHeading(date: LocalDate, words: L10n, modifier: Modifier) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val relative = when (date) { LocalDate.now() -> words.tr("今天"); LocalDate.now().minusDays(1) -> words.tr("昨天"); else -> null }
    Row(modifier.clearAndSetSemantics { }, verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("${date.dayOfMonth}", Modifier.alignByBaseline(), style = type.hand(24f), color = ink.ink)
        Text(relative ?: date.format(DateTimeFormatter.ofPattern("EEE", words.locale)), Modifier.alignByBaseline(), style = type.caption(13f), color = ink.inkSoft)
    }
}

/** One journal line: the drink (or its photo as a little print), name, stars, time and tags, and the note. */
@Composable private fun JournalRow(entry: JournalEntry, catalog: Catalog, model: MenuletViewModel, onClick: () -> Unit) {
    val words = LocalWords.current
    val labels = LocalJournalTags.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val recipe = remember(entry, catalog) { entry.snapshot()?.recipe ?: entry.recipe?.let(catalog::recipe) }
    val photo = remember(entry) { entry.photo?.let { model.repository.photoFile(entry) }?.takeIf(File::exists) }
    val time = runCatching { Instant.parse(entry.date).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(words.locale)) }.getOrDefault("")
    val tags = (entry.storedTags ?: entry.tags).map { labels.decode(it).text(words) }
    Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick).padding(vertical = 10.dp).semantics(mergeDescendants = true) {
        contentDescription = (listOf(localDateText(entry.localDate(), words) + " " + time, entry.title) +
            listOfNotNull(words.tr("{0} 颗星", entry.rating).takeIf { entry.rating > 0 }) + tags + listOfNotNull(entry.note.ifBlank { null })).joinToString("，")
    }, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Box(Modifier.size(48.dp, 66.dp).clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
            if (photo != null) Box(Modifier.graphicsLayer { rotationZ = -3f }.background(ink.shine).padding(2.5.dp)) {
                JournalPhoto(Uri.fromFile(photo).toString(), Modifier.size(42.dp, 56.dp), entry.title, 256)
            } else if (recipe != null) FolioDrink(recipe, Modifier.fillMaxSize())
        }
        Column(Modifier.weight(1f).clearAndSetSemantics { }, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(entry.title, Modifier.weight(1f), style = type.item(), color = ink.ink, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                if (entry.rating > 0) JournalStars(entry.rating.coerceIn(0, 5))
            }
            Text((listOf(time) + tags).joinToString(" · "), style = type.caption(13.5f), color = ink.inkSoft, maxLines = 1)
            if (entry.note.isNotBlank()) Text(entry.note, Modifier.padding(top = 2.dp), style = type.body(15f), color = ink.ink.copy(alpha = .85f), maxLines = 3)
        }
    }
}

/** First visit: three stickers fanned out, one sentence, one button. */
@Composable private fun JournalEmptyCard(catalog: Catalog, start: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(Modifier.fillMaxWidth().padding(top = 60.dp, start = 12.dp, end = 12.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(18.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy((-14).dp)) {
            listOf("mojito" to -9f, "daiquiri" to 2f, "negroni" to 10f).forEachIndexed { index, (id, tilt) ->
                Box(Modifier.offset(y = if (index == 1) (-8).dp else 0.dp).graphicsLayer { rotationZ = tilt }) {
                    DrinkSticker(catalog.recipe(id), 12L + index * 12, Modifier.size(84.dp))
                }
            }
        }
        Text(words.tr("调完一杯，拍下来记在这里。"), Modifier.padding(top = 8.dp), style = type.headline(19f), color = ink.ink)
        Text(words.tr("每记一杯，月历上就多一张小贴纸。写两句味道，下次就知道怎么调得更好。"), style = type.body(15f), color = ink.inkSoft,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        InkButton(words.tr("记下第一杯"), start, icon = Icons.Outlined.PhotoCamera)
    }
}

/**
 * One logged drink (iOS `LogEntryScreen`): the photo or the drawing, when it was, the name and stars, the note, what
 * it was made with, 照上次再调, and a quiet way to delete it.
 */
@Composable fun JournalDetail(entry: JournalEntry, catalog: Catalog, state: AppState, model: MenuletViewModel, onBack: () -> Unit, onEdit: () -> Unit, onRecipe: () -> Unit, onShare: () -> Unit) {
    val words = LocalWords.current
    val labels = LocalJournalTags.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val snapshot = remember(entry) { entry.snapshot() }
    val recipe = snapshot?.recipe ?: entry.recipe?.let(catalog::recipe)
    val readingCatalog = remember(snapshot, catalog) { snapshot?.catalog(catalog) ?: catalog }
    var deleting by rememberSaveable { mutableStateOf(false) }
    var measures by rememberSaveable { mutableStateOf(false) }
    val saves by model.saves.collectAsStateWithLifecycle()
    val deletingNow = saves["delete-journal-${entry.id}"] == SaveStatus.SAVING
    BackHandler(deletingNow) { }
    val photo = entry.photo?.let { model.repository.photoFile(entry) }?.takeIf(File::exists)
    val zoned = runCatching { Instant.parse(entry.date).atZone(ZoneId.systemDefault()) }.getOrNull()
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = ink.ink) }
            Spacer(Modifier.weight(1f))
            IconButton(onClick = onShare) { Icon(Icons.Outlined.Share, tr("分享这一杯"), tint = ink.ink) }
            IconButton(onClick = onEdit) { Icon(Icons.Outlined.Edit, tr("编辑"), tint = ink.ink) }
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 24.dp)) {
            if (photo != null) JournalPhoto(Uri.fromFile(photo).toString(), Modifier.fillMaxWidth().height(320.dp), entry.title)
            else if (recipe != null) Box(Modifier.fillMaxWidth().height(250.dp), contentAlignment = Alignment.Center) {
                if (!CoastPrint.supports(recipe)) PortraitLight(washColor(recipe.look.colors), Modifier.size(200.dp).offset(x = 14.dp, y = 6.dp))
                FolioDrink(recipe, Modifier.fillMaxSize())
            }
            Text(zoned?.let { localDayLine(it, words) } ?: localDateText(entry.localDate(), words), Modifier.padding(top = 18.dp), style = type.body(15f), color = ink.inkSoft)
            Text(entry.title, Modifier.semantics { heading() }, style = type.title(32f), color = ink.ink)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) {
                    recipe?.takeIf { !entry.title.equals(it.nameEn, ignoreCase = true) }?.let { Text(it.nameEn, style = type.english(20f), color = ink.inkSoft) }
                }
                if (entry.rating > 0) Box(Modifier.semantics { contentDescription = words.tr("{0} 颗星", entry.rating) }) { JournalStars(entry.rating.coerceIn(0, 5), 20) }
            }
            if (entry.note.isNotBlank()) Text(entry.note, Modifier.padding(top = 16.dp), style = type.body(16f).copy(lineHeight = 1.6.em), color = ink.ink)
            val tags = (entry.storedTags ?: entry.tags).map { labels.decode(it).text(words) }
            if (tags.isNotEmpty()) Text(tags.joinToString(" · "), Modifier.padding(top = 10.dp), style = type.caption(14f), color = ink.inkSoft)
            if (snapshot != null) {
                Text(words.tr("当时的配方 · {0} · {1} 杯", words.recipeContent(snapshot.recipe, snapshot.recipe.versionName), snapshot.servings),
                    Modifier.padding(top = 26.dp), style = type.item(18f), color = ink.ink)
                val baseline = snapshot.baseline ?: SpecDiff.reference(snapshot.recipe, catalog)?.let { RecipeBaseline(it) }
                val differences = baseline?.let { SpecDiff.diff(it, snapshot).changes }.orEmpty()
                differences.forEach { change -> Text(specChangeText(change, readingCatalog, words), Modifier.padding(top = 4.dp), style = type.body(15f), color = ink.accent) }
                Text(tr("其余照旧"), Modifier.padding(top = 4.dp), style = type.caption(13.5f), color = ink.inkSoft)
                Row(Modifier.padding(top = 8.dp).fillMaxWidth().clickable(role = Role.Button) { measures = !measures }.heightIn(min = 44.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(tr("材料 · 每杯用量"), Modifier.weight(1f), style = type.body(17f), color = ink.ink)
                    Icon(if (measures) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, null, Modifier.size(20.dp), tint = ink.ink)
                }
                if (measures) snapshot.recipe.items.forEach { item ->
                    InkMeasureLine(readingCatalog.ingredient(item.ingredient)?.let(words::ingredientName) ?: item.ingredient,
                        Serving.text(item.amount, ounces = words.ounces, l10n = words), null, item.optional, listOfNotNull(snapshot.brands[item.ingredient]))
                }
            } else if (recipe != null) Text(tr("这条旧记录没有保存当时用量，下面打开的是当前配方。"), Modifier.padding(top = 20.dp), style = type.caption(14f), color = ink.inkSoft)
            if (recipe != null) InkButton(tr("照上次再调"), onRecipe, Modifier.fillMaxWidth().padding(top = 24.dp), InkButtonKind.Secondary,
                Icons.AutoMirrored.Outlined.ArrowForward, iconTrailing = true)
            Text(tr("删掉这条记录"), Modifier.align(Alignment.CenterHorizontally).padding(top = 18.dp).clickable(role = Role.Button) { deleting = true }
                .heightIn(min = 44.dp).padding(horizontal = 12.dp, vertical = 12.dp), style = type.body(15f), color = ink.inkSoft)
            Spacer(Modifier.height(32.dp))
        }
    }
    if (deleting) AlertDialog(onDismissRequest = { if (!deletingNow) deleting = false }, title = { Text(tr("删除这条记录？")) }, text = { Text(entry.title) }, confirmButton = { TextButton(enabled = !deletingNow, onClick = { model.save("delete-journal-${entry.id}") { deleteJournal(entry.id) } }) { Text(tr("删除")) } }, dismissButton = { TextButton(enabled = !deletingNow, onClick = { deleting = false }) { Text(tr("取消")) } })
}

/** "11月4日 周三 · 16:59" */
private fun localDayLine(time: ZonedDateTime, words: L10n): String =
    time.format(DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(words.locale, "MMMEd"), words.locale)) + " · " +
        time.format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(words.locale))
