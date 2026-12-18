@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.CatalogBundle
import com.ziweiliu.xiaojiudan.ui.coast.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.runtime.saveable.Saver
import com.ziweiliu.xiaojiudan.ui.ink.*
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState

@Composable internal fun RecipeWorkspace(
    source: Recipe?, catalog: Catalog, bundle: CatalogBundle, state: AppState, model: MenuletViewModel,
    onDone: (String) -> Unit, onBack: () -> Unit,
) {
    if (source != null) return RecipeEditor(source, catalog, model, onDone, onBack)
    val words = LocalWords.current
    val context = LocalContext.current.applicationContext
    var writing by rememberSaveable { mutableStateOf(false) }
    var discard by rememberSaveable { mutableStateOf(false) }
    val page = rememberRecipeEditorSession(null, catalog, words)
    val record = rememberUpdatedState<(BarCup) -> Unit> { cup ->
        page.update(cup.recordDraft(catalog, words))
        writing = true
    }
    fun create(log: BarLog) = BarSession(catalog, bundle.orders, bundle.letters,
        context.getSharedPreferences("coast_bar", android.content.Context.MODE_PRIVATE), log, bundle.barCollection,
        record = { record.value(it) })
    val session = rememberSaveable(saver = Saver(
        save = { bar: BarSession -> StorageJson.format.encodeToString(BarLog.serializer(), bar.log) },
        restore = { create(StorageJson.format.decodeFromString(BarLog.serializer(), it)) }
    )) { create(BarLog(BarDraft(BarRound()))) }
    if (writing) return RecipeEditor(null, catalog, model, onDone, { writing = false }, page)
    fun leave() { page.finish(); onBack() }
    fun back() { if (session.canUndo) discard = true else leave() }
    BackHandler { if (session.sheet != null) session.close() else back() }
    LaunchedEffect(session.note) { if (session.note != null) { kotlinx.coroutines.delay(3200); session.note = null } }
    BarPlayback(session)
    PaperCounter(session, state, null, ::back, {}, {})
    BarPanels(session, state, model) {}
    if (discard) AlertDialog(onDismissRequest = { discard = false }, title = { Text(tr("放弃这次编辑？")) },
        confirmButton = { TextButton(::leave) { Text(tr("放弃编辑")) } },
        dismissButton = { TextButton({ discard = false }) { Text(tr("先不了")) } })
}

@Composable internal fun RecipeEditor(source: Recipe?, catalog: Catalog, model: MenuletViewModel, onDone: (String) -> Unit, onBack: () -> Unit, page: RecipeEditorSession? = null) {
    val words = LocalWords.current
    val session = page ?: rememberRecipeEditorSession(source, catalog, words)
    val draft = session.draft
    val edit: (RecipeEditorDraft) -> Unit = session::update
    var sheet by rememberSaveable { mutableStateOf("") }
    var selectedItem by rememberSaveable { mutableStateOf<String?>(null) }
    var selectedPending by rememberSaveable { mutableStateOf<Int?>(null) }
    var replaceIngredient by rememberSaveable { mutableStateOf<String?>(null) }
    var confirmingBack by rememberSaveable { mutableStateOf(false) }
    var confirmingDelete by rememberSaveable { mutableStateOf(false) }
    var more by remember { mutableStateOf(false) }
    var information by rememberSaveable { mutableStateOf(source != null) }
    var partSize by rememberSaveable { mutableStateOf("") }
    val saves by model.saves.collectAsState()
    val saveKey = "recipe-${draft.id}"
    val deleteKey = "recipe-delete-${draft.id}"
    val busy = saves[saveKey] == SaveStatus.SAVING || saves[deleteKey] == SaveStatus.SAVING
    LaunchedEffect(saves[saveKey], saves[deleteKey]) {
        if (saves[saveKey] == SaveStatus.SAVED) { session.finish(); model.consumeSave(saveKey); onDone(draft.id) }
        else if (saves[deleteKey] == SaveStatus.SAVED) { session.finish(); model.consumeSave(deleteKey); onBack() }
    }
    val preview = remember(draft, catalog, words) { draft.preview(catalog, words) }
    val content by model.content.collectAsState()
    fun hasEdits() = if (page == null) session.changed else {
        val empty = BarCup()
        draft.hasUserInput(empty.glass.glass, empty.ice)
    }
    fun leave() { if (hasEdits()) confirmingBack = true else { if (page == null) session.finish(); onBack() } }
    BackHandler(enabled = !busy) { if (sheet.isNotEmpty()) sheet = "" else leave() }
    BackHandler(enabled = busy) { }
    val ink = LocalInk.current
    val type = LocalInkType.current
    fun save() {
        val recipe = draft.recipe(catalog, words) ?: return
        model.save(saveKey) {
            update { old ->
                val existing = old.personalRecipes.firstOrNull { it.id == recipe.id }?.recipe
                old.withPersonalRecipe(PersonalRecipeRecord(recipe.id, recipe = RecipeEditorDraft.encodedRecipe(recipe, existing)), preferredFor = recipe.cocktailID)
            }
        }
    }
    PlusSaveGate(model, saveKey, catalog, ::save)
    Column(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxWidth().padding(horizontal = 4.dp)) {
            IconButton(onClick = { if (!busy) leave() }, Modifier.align(Alignment.CenterStart)) { Icon(Icons.Outlined.Close, tr("返回"), tint = ink.ink) }
            Text(words.tr(if (source == null) "写一款配方" else "我的版本"), Modifier.align(Alignment.Center), style = type.item(18f), color = ink.ink)
            Box(Modifier.align(Alignment.CenterEnd)) {
                IconButton(enabled = !busy, onClick = { more = true }) { Icon(Icons.Outlined.MoreHoriz, tr("更多"), tint = ink.ink) }
                DropdownMenu(more, onDismissRequest = { more = false }) {
                    DropdownMenuItem(text = { Text(recipeEditorTr("粘贴配方")) }, leadingIcon = { Icon(Icons.Outlined.ContentPaste, null) }, onClick = { more = false; sheet = "paste" })
                    if (source?.isPersonal == true) DropdownMenuItem(text = { Text(tr("删除这个版本"), color = ink.accent) }, leadingIcon = { Icon(Icons.Outlined.DeleteOutline, null, tint = ink.accent) }, onClick = { more = false; confirmingDelete = true })
                }
            }
        }
        LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(start = 22.dp, end = 22.dp, bottom = 24.dp)) {
            item("hero") {
                Box(Modifier.fillMaxWidth().height(230.dp).padding(top = 8.dp), contentAlignment = Alignment.Center) {
                    if (!CoastPrint.supports(preview)) PortraitLight(washColor(preview.look.colors), Modifier.size(200.dp))
                    FolioDrink(preview, Modifier.fillMaxSize())
                }
            }
            item("name") {
                Column(Modifier.padding(top = 14.dp)) {
                    InkTextField(draft.name, { edit(draft.copy(name = it.take(2000))) }, tr("这一杯叫什么？"), Modifier.testTag("recipe-name"),
                        style = type.title(30f).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center), enabled = !busy, singleLine = true)
                    if (draft.isVersion) InkTextField(draft.versionName, { edit(draft.copy(versionName = it.take(120), versionLabelKey = null)) }, tr("版本名称"),
                        Modifier.padding(top = 8.dp).testTag("recipe-version-name"), style = type.body(17f).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center),
                        enabled = !busy, singleLine = true)
                }
            }
            item("appearance") { Column(Modifier.padding(top = 26.dp)) { RecipeEditorAppearance(draft, preview, edit) } }
            item("ingredients") { Text(tr("材料 · 每杯用量"), Modifier.padding(top = 30.dp, bottom = 4.dp), style = type.caption(15f), color = ink.inkSoft) }
            itemsIndexed(draft.items, key = { _, item -> item.id }) { index, item ->
                val measured = item.item()
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f).clickable(enabled = !busy) { selectedItem = item.id; sheet = "amount" }) {
                        InkMeasureLine(catalog[item.ingredient]?.let(words::ingredientName) ?: item.ingredient,
                            measured?.let { Serving.text(it.amount, ounces = item.ounces, l10n = words) } ?: "—", null, item.optional,
                            listOfNotNull(words.tr("用量要写成大于 0 的数字").takeIf { measured == null }, item.note.ifBlank { null }), nameSize = 18f)
                    }
                    Column {
                        IconButton(enabled = index > 0 && !busy, onClick = { edit(draft.moveItem(item.id, -1)) }, modifier = Modifier.size(32.dp)) {
                            Icon(Icons.Outlined.KeyboardArrowUp, tr("向上"), tint = if (index > 0) ink.inkSoft else ink.inkFaint) }
                        IconButton(enabled = index < draft.items.lastIndex && !busy, onClick = { edit(draft.moveItem(item.id, 1)) }, modifier = Modifier.size(32.dp)) {
                            Icon(Icons.Outlined.KeyboardArrowDown, tr("向下"), tint = if (index < draft.items.lastIndex) ink.inkSoft else ink.inkFaint) }
                    }
                }
            }
            items(draft.pending, key = { "pending-${it.id}" }) { line ->
                Row(Modifier.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f).clickable { selectedPending = line.id; replaceIngredient = null; sheet = "ingredient" }) {
                        Text(line.text, style = type.body(16f), color = ink.ink)
                        Text(line.ingredient?.let(catalog::ingredient)?.let(words::ingredientName) ?: words.tr("选一种材料"), style = type.item(16f), color = ink.accent)
                    }
                    IconButton(onClick = { edit(draft.copy(pending = draft.pending.filterNot { it.id == line.id })) }) { Icon(Icons.Outlined.Close, tr("删掉"), tint = ink.inkSoft) }
                }
            }
            if (draft.pending.any { it.parts != null }) item("parts") {
                val ml = L10n.decimal(partSize)
                val valid = ml != null && ml > 0 && draft.pending.all { it.parts == null || it.line().resolvedAmount(ml) != null }
                Row(Modifier.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    InkTextField(partSize, { partSize = it.take(32) }, tr("一份等于多少 ml？"), Modifier.weight(1f), singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
                    RingIconButton(tr("好"), Icons.Outlined.Check, { if (valid) { edit(draft.resolveParts(ml!!, words)); partSize = "" } })
                }
            }
            item("add") {
                Row(Modifier.padding(top = 4.dp).offset(x = (-12).dp).clickable(enabled = draft.items.size + draft.pending.size < 100 && !busy) {
                    selectedPending = null; replaceIngredient = null; sheet = "ingredient"
                }.heightIn(min = 48.dp).padding(horizontal = 12.dp).testTag("recipe.add-ingredient"), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Icon(Icons.Outlined.Add, null, Modifier.size(20.dp), tint = ink.accent)
                    Text(tr("添加材料"), style = type.item(18f), color = ink.accent)
                }
            }
            item("method") { Column(Modifier.padding(top = 24.dp)) { RecipeEditorEnumChoice(tr("调法"), draft.method.name, Method.entries.map { it.name to words.label(it) }) { edit(draft.copy(method = Method.valueOf(it))) } } }
            item("steps") {
                Column(Modifier.padding(top = 24.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(tr("做法"), style = type.caption(15f), color = ink.inkSoft)
                    InkTextField(draft.steps, { edit(draft.copy(steps = it.take(50000))) }, tr("每行写一步。不写也行，保存时按调法补上基本步骤。"), Modifier.testTag("recipe-steps"),
                        enabled = !busy, minLines = 3)
                    if (draft.steps.isBlank()) Text(draft.basicSteps(catalog, words).joinToString("\n"), Modifier.padding(top = 4.dp), style = type.caption(13.5f), color = ink.inkSoft)
                }
            }
            item("more") {
                Row(Modifier.padding(top = 16.dp).offset(x = (-12).dp).clickable { information = !information }.heightIn(min = 44.dp).padding(horizontal = 12.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(tr("更多信息"), style = type.item(17f), color = ink.ink)
                    Icon(if (information) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, null, Modifier.size(18.dp), tint = ink.inkSoft)
                }
            }
            if (information) item("information") {
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    InkTextField(draft.nameEn, { edit(draft.copy(nameEn = it.take(2000))) }, tr("英文名（选填）"), style = type.english(18f), enabled = !busy, singleLine = true)
                    if (!draft.isVersion) InkTextField(draft.versionName, { edit(draft.copy(versionName = it.take(120), versionLabelKey = null)) }, tr("版本名称"), enabled = !busy, singleLine = true)
                    InkTextField(draft.tagline, { edit(draft.copy(tagline = it.take(10000))) }, tr("一句话描述（选填）"), enabled = !busy)
                    InkTextField(draft.sourceURL, { edit(draft.copy(sourceURL = it.take(4096))) }, tr("来源链接（选填）"), enabled = !busy, singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri))
                    if (draft.invalidSource) Text(tr("来源链接需要以 https:// 或 http:// 开头。"), style = type.caption(13f), color = ink.accent)
                    InkTextField(draft.sourceNote, { edit(draft.copy(sourceNote = it.take(100000))) }, tr("作者或出处（选填）"), enabled = !busy)
                    if (draft.pastedText.isNotBlank()) Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(tr("配方"), style = type.caption(14f), color = ink.inkSoft)
                        Text(draft.pastedText, style = type.body(15f), color = ink.inkSoft, maxLines = 8)
                    }
                }
            }
            if (source?.isPersonal == true) item("delete") {
                Row(Modifier.padding(top = 20.dp).offset(x = (-12).dp).clickable { confirmingDelete = true }.heightIn(min = 44.dp).padding(horizontal = 12.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(Icons.Outlined.DeleteOutline, null, Modifier.size(18.dp), tint = ink.inkSoft)
                    Text(tr("删除这个版本"), style = type.body(16f), color = ink.inkSoft)
                }
            }
        }
        Column(Modifier.fillMaxWidth().paperFade(ink).navigationBarsPadding().imePadding().padding(start = 22.dp, end = 22.dp, top = 10.dp, bottom = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (session.recoveryFailed) Text(tr("这次没能保存，请重试。刚才填写的内容还在。"), style = type.caption(13f), color = ink.accent)
            if (session.restorationFailed) Text(recipeEditorTr("无法恢复上次的草稿，已保留原文件。"), style = type.caption(13f), color = ink.accent)
            val hint = draft.savingHint()
            if (hint.isNotEmpty()) Text(recipeEditorText(words, hint), style = type.caption(13f), color = ink.inkSoft)
            InkButton(tr(if (source?.isPersonal == true) "保存修改" else "保存"), ::save, Modifier.fillMaxWidth().testTag("recipe-save"), icon = Icons.Outlined.Check,
                enabled = draft.isValid && !busy)
        }
    }
    if (sheet == "amount") draft.items.firstOrNull { it.id == selectedItem }?.let { item ->
        RecipeEditorMeasureSheet(item, catalog, onDismiss = { sheet = "" }, onChange = { changed -> edit(session.draft.copy(items = session.draft.items.map { if (it.id == changed.id) changed else it })) },
            onReplace = { replaceIngredient = item.id; selectedPending = null; sheet = "ingredient" }, onRemove = { edit(draft.copy(items = draft.items.filterNot { it.id == item.id })); sheet = "" })
    }
    if (sheet == "ingredient") RecipeEditorIngredientSheet(catalog, model,
        initialQuery = selectedPending?.let { id -> draft.pending.firstOrNull { it.id == id }?.ingredientText }.orEmpty(), onDismiss = { sheet = "" }) { ingredient ->
        val pending = selectedPending; val replacing = replaceIngredient
        if (pending != null) edit(session.draft.resolveLine(pending, ingredient.id, words))
        else if (replacing != null) edit(session.draft.copy(items = session.draft.items.map { if (it.id == replacing) it.copy(ingredient = ingredient.id) else it }))
        else { val item = EditableRecipeMeasure.create(ingredient.id, draft.ounces); edit(session.draft.copy(items = session.draft.items + item)); selectedItem = item.id }
        selectedPending = null; replaceIngredient = null
        sheet = if (pending == null) "amount" else ""
    }
    if (sheet == "paste") RecipeEditorPasteSheet(catalog, if (page == null) draft.hasUserInput() else hasEdits(), onDismiss = { sheet = "" }) { reading, raw ->
        val replacement = RecipeEditorDraft.pasting(reading, raw, words)
        edit(if (source?.isPersonal == true) replacement.copy(id = draft.id, cocktailID = draft.cocktailID, original = draft.original) else replacement)
        information = true; sheet = ""
    }
    if (confirmingBack) AlertDialog(onDismissRequest = { confirmingBack = false }, title = { Text(tr("放弃这次编辑？")) },
        confirmButton = { TextButton(onClick = { if (page == null) session.finish(); confirmingBack = false; onBack() }) { Text(tr("放弃编辑"), color = LocalInk.current.accent) } }, dismissButton = { TextButton(onClick = { confirmingBack = false }) { Text(tr("编辑")) } })
    if (confirmingDelete) AlertDialog(onDismissRequest = { if (!busy) confirmingDelete = false }, title = { Text(tr("删除这个版本？已记录的配方仍会保留。")) },
        confirmButton = { TextButton(enabled = !busy, onClick = {
            val id = source?.id?.takeIf { source.isPersonal } ?: return@TextButton
            model.save(deleteKey) {
                update { old -> old.copy(personalRecipes = old.personalRecipes.filterNot { it.id == id }, preferredVersions = old.preferredVersions.filterNot { it.recipe == id }, favorites = old.favorites.filterNot { it.recipe == id }) }
            }
        }) { Text(tr("删除版本"), color = LocalInk.current.accent) } }, dismissButton = { TextButton(enabled = !busy, onClick = { confirmingDelete = false }) { Text(tr("取消")) } })
    if (busy && !confirmingDelete) androidx.compose.ui.window.Dialog(onDismissRequest = {}) {
        Box(Modifier.background(LocalInk.current.paper, RoundedCornerShape(16.dp)).padding(32.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = LocalInk.current.ink, strokeWidth = 2.dp)
        }
    }
}

/** A caption over a line of words to circle; one is always chosen. */
@Composable internal fun RecipeEditorEnumChoice(title: String, selected: String, values: List<Pair<String, String>>, onSelect: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(title, style = LocalInkType.current.caption(15f), color = LocalInk.current.inkSoft)
        Row(Modifier.offset(x = (-14).dp).horizontalScroll(rememberScrollState())) {
            values.forEach { (id, label) -> CircleChoice(label, selected == id, { onSelect(id) }, size = 19f) }
        }
    }
}
