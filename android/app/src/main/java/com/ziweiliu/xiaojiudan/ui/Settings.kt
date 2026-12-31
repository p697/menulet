@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import com.ziweiliu.xiaojiudan.core.Market
import com.ziweiliu.xiaojiudan.platform.LanguageController
import com.ziweiliu.xiaojiudan.ui.ink.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.BuildConfig
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.data.*
import kotlinx.coroutines.launch
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * "设置" (iOS `SettingsScreen`): everyday preferences first in quiet cards (the art style shown on two little pictures,
 * appearance, language; units and alcohol-free drinks), Menulet Plus, then data, support, about, drinking responsibly, and the one
 * destructive line set apart at the end.
 */
@Composable fun SettingsScreen(state: AppState, model: MenuletViewModel, catalog: com.ziweiliu.xiaojiudan.core.Catalog, onBack: () -> Unit, onInfo: (String) -> Unit) {
    val words = LocalWords.current
    val plus by model.plus.state.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var choice by remember { mutableStateOf("") }
    val reminder = com.ziweiliu.xiaojiudan.reminder.rememberReminderSetting()
    var preparing by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var prepared by remember { mutableStateOf<PreparedImport?>(null) }
    var updateNewer by remember { mutableStateOf(false) }
    var confirmingReset by rememberSaveable { mutableStateOf(false) }
    val saves by model.saves.collectAsState()
    val resetting = saves["clear-user-data"] == SaveStatus.SAVING
    val busy = preparing || resetting || saves["backup-export"] == SaveStatus.SAVING || saves["backup-import"] == SaveStatus.SAVING
    LaunchedEffect(saves["backup-export"], saves["backup-import"]) {
        if (saves["backup-export"] == SaveStatus.SAVED) { model.consumeSave("backup-export"); message = words.tr("备份已保存") }
        if (saves["backup-import"] == SaveStatus.SAVED) { model.consumeSave("backup-import"); prepared?.close(); prepared = null; message = words.tr("导入完成") }
    }
    LaunchedEffect(saves["clear-user-data"]) {
        if (saves["clear-user-data"] == SaveStatus.SAVED) {
            model.consumeSave("clear-user-data")
            confirmingReset = false
            message = words.tr("数据已清除")
        }
    }
    val export = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/zip")) { uri ->
        uri?.let { model.save("backup-export") {
            withContext(Dispatchers.IO) { context.contentResolver.openOutputStream(it)?.let { stream -> exportBackup(stream) } ?: error(words.tr("无法打开文件")) }
        } }
    }
    val restore = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        uri?.let { scope.launch {
            preparing = true
            try { prepared?.close(); prepared = context.contentResolver.openInputStream(it)?.let { stream -> model.repository.prepareImport(stream) } ?: error(words.tr("无法打开文件")) }
            catch (cancelled: CancellationException) { throw cancelled }
            catch (error: Exception) { message = backupError(error, words) }
            finally { preparing = false }
        } }
    }
    DisposableEffect(Unit) { onDispose { prepared?.close() } }
    val ink = LocalInk.current
    val type = LocalInkType.current
    var showingAbout by rememberSaveable { mutableStateOf(false) }
    val languageName = if (state.settings.language == "system") tr("跟随系统") else L10n.languages[state.settings.language].orEmpty()
    val themeName = tr(when (state.settings.theme) { "light" -> "浅色"; "dark" -> "深色"; else -> "跟随系统" })
    val volumeName = when (state.settings.volumeUnit) { "ml" -> tr("毫升"); "oz" -> tr("盎司"); else -> words.tr("自动（{0}）", if (words.ounces) "oz" else "ml") }
    Column(Modifier.fillMaxSize()) {
        IconButton(onClick = onBack, Modifier.padding(start = 4.dp, top = 4.dp)) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = ink.ink) }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 22.dp)) {
            PageHeader(tr("设置"), "Settings", null)
            MenuSectionHeader(tr("显示与语言"), "Display & language", Modifier.padding(top = 24.dp, bottom = 12.dp))
            SettingsCard(enabled = !busy) {
                SettingsChoiceRow(tr("外观"), themeName, Icons.Outlined.Contrast) { choice = "theme" }
                SettingsDivider()
                SettingsChoiceRow(tr("语言"), languageName, Icons.Outlined.Language) { choice = "language" }
                SettingsDivider()
                SettingsChoiceRow(tr("每天那杯提醒我"), reminder.value, Icons.Outlined.Notifications) { choice = "reminder" }
            }
            MenuSectionHeader(tr("配方"), "Recipes", Modifier.padding(top = 26.dp, bottom = 12.dp))
            SettingsCard(enabled = !busy) {
                SettingsChoiceRow(tr("用量单位"), volumeName, Icons.Outlined.Scale) { choice = "volumeUnit" }
                SettingsDivider()
                Row(Modifier.fillMaxWidth().heightIn(min = 56.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(tr("配方里显示无酒精"), Modifier.weight(1f), style = type.item(17f), color = ink.ink)
                    Switch(state.settings.showNonAlcoholic, { show -> model.change { update { it.copy(settings = it.settings.copy(showNonAlcoholic = show)) } } },
                        colors = SwitchDefaults.colors(checkedTrackColor = ink.accent, checkedThumbColor = ink.shine))
                }
            }
            // Nothing to sell, nothing to say about it; whoever has Plus still finds it here.
            if (plus.hasPlus || com.ziweiliu.xiaojiudan.core.PlusAccess.paintings.isNotEmpty()) Box(Modifier.padding(top = 26.dp)) {
                SettingsCard {
                    SettingsLink(if (plus.hasPlus) tr("Menulet Plus · 已买断") else tr("解锁 Menulet Plus"),
                        if (plus.hasPlus) Icons.Outlined.Verified else Icons.Outlined.AutoAwesome, Modifier.testTag("settings.plus")) { onInfo("plus") }
                }
            }
            MenuSectionHeader(tr("数据与备份"), "Data & backup", Modifier.padding(top = 30.dp, bottom = 12.dp))
            SettingsCard {
                Column(Modifier.padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(tr("本机存储"), style = type.item(17f), color = ink.ink)
                    Text(tr("配方、酒柜和记录保存在这台设备上。"), style = type.caption(13.5f), color = ink.inkSoft)
                }
                SettingsLink(if (saves["backup-export"] == SaveStatus.SAVING) tr("保存中…") else tr("导出我的数据"), Icons.Outlined.IosShare, enabled = !busy) {
                    export.launch("Menulet-${java.time.LocalDate.now()}.zip")
                }
                Text(tr("酒柜、购物清单、收藏、自己写的配方和酒记（含照片），打包成一个 zip 文件。"), style = type.caption(13.5f), color = ink.inkSoft)
                SettingsLink(if (preparing || saves["backup-import"] == SaveStatus.SAVING) tr("正在读取备份…") else tr("恢复我的数据"), Icons.Outlined.Download,
                    Modifier.padding(top = 8.dp), enabled = !busy) { restore.launch(arrayOf("application/zip", "application/json", "application/octet-stream")) }
                Text(tr("选择小酒单导出的 zip 或 data.json，先核对内容，再合并恢复。"), Modifier.padding(bottom = 12.dp), style = type.caption(13.5f), color = ink.inkSoft)
            }
            MenuSectionHeader(tr("隐私与反馈"), "Support", Modifier.padding(top = 30.dp, bottom = 12.dp))
            SettingsCard {
                SettingsLink(tr("隐私说明"), Icons.AutoMirrored.Outlined.ArrowForward) { onInfo("privacy") }
                SettingsLink(tr("写信给我们"), Icons.Outlined.MailOutline) {
                    val uri = Uri.parse("mailto:hello@menulet.app?subject=" + Uri.encode("Menulet Android ${BuildConfig.VERSION_NAME}"))
                    runCatching { context.startActivity(Intent(Intent.ACTION_SENDTO, uri)) }
                        .onFailure { message = words.tr("没有可用的邮件应用。请联系 {0}。", "hello@menulet.app") }
                }
                SettingsLink(tr("开源与致谢"), Icons.AutoMirrored.Outlined.ArrowForward) { onInfo("licenses") }
            }
            Box(Modifier.padding(top = 30.dp)) {
                SettingsCard {
                    Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { showingAbout = !showingAbout }.heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(tr("关于 Menulet"), Modifier.weight(1f), style = type.item(17f), color = ink.ink)
                        Icon(if (showingAbout) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, null, Modifier.size(20.dp), tint = ink.inkSoft)
                    }
                    if (showingAbout) Column(Modifier.padding(top = 6.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text("Menulet · ${words.tr("小酒单")}", style = type.title(24f), color = ink.ink)
                        Text(words.tr("收录 {0} 款酒，离线也能查看配方。", catalog.drinks.size), style = type.body(15f), color = ink.inkSoft)
                        Text(tr("免费下载，可选一次性买断。没有广告。"), style = type.body(15f), color = ink.ink)
                    }
                }
            }
            MenuSectionHeader(tr("理性饮酒"), "Drink responsibly", Modifier.padding(top = 30.dp, bottom = 6.dp))
            val age = remember(context) { LanguageController.systemLanguageTags(context).firstOrNull()?.let { java.util.Locale.forLanguageTag(it).country }?.let(Market::drinkingAge) }
            SettingsNote(age?.let { words.count("未满 {0} 岁请不要使用小酒单 · 酒后请不要开车", it) } ?: tr("未到法定饮酒年龄请不要使用小酒单 · 酒后请不要开车"), strong = true)
            SettingsNote(tr("酒精度是估算值，仅供参考。慢慢喝，适可而止。"), strong = false)
            // Destructive last and set apart; written quietly, the red belongs to the confirmation that follows.
            HandRule(Modifier.padding(top = 30.dp, bottom = 8.dp), seed = 47, color = ink.inkFaint)
            SettingsLink(tr("清空所有数据"), Icons.Outlined.DeleteOutline, enabled = !busy && !resetting, soft = true) { confirmingReset = true }
            Text(tr("会删除这台设备上的酒柜、收藏、自己写的配方、酒记和购物清单，无法恢复。"), style = type.caption(13f), color = ink.inkSoft)
            Column(Modifier.fillMaxWidth().padding(top = 40.dp, bottom = 40.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(tr("在家，也好好喝一杯。"), style = type.caption(13.5f), color = ink.inkSoft)
                Text("Menulet ${BuildConfig.VERSION_NAME} · Android", style = type.caption(13.5f), color = ink.inkSoft)
            }
        }
    }
    if (choice.isNotEmpty()) {
        val choices = when (choice) {
            "language" -> listOf("system" to words.tr("跟随系统")) + L10n.languages.toList()
            "reminder" -> reminder.choices
            "theme" -> listOf("system" to words.tr("跟随系统"), "light" to words.tr("浅色"), "dark" to words.tr("深色"))
            else -> listOf("auto" to words.tr("自动"), "ml" to words.tr("毫升"), "oz" to words.tr("盎司"))
        }
        ModalBottomSheet(onDismissRequest = { choice = "" }) {
            LazyColumn(Modifier.heightIn(max = 540.dp), contentPadding = PaddingValues(bottom = 24.dp)) {
                items(choices) { (id, name) -> ListItem(headlineContent = { Text(name) }, modifier = Modifier.clickable {
                    val key = choice
                    if (key == "reminder") reminder.choose(id)
                    else if (key == "language") model.change { com.ziweiliu.xiaojiudan.platform.LanguageController.select(context, id, this) }
                    else model.change { update { old -> old.copy(settings = when (key) {
                        "theme" -> old.settings.copy(theme = id)
                        else -> old.settings.copy(volumeUnit = id)
                    }) } }; choice = ""
                }) }
            }
        }
    }
    if (confirmingReset) AlertDialog(
        onDismissRequest = { if (!resetting) confirmingReset = false },
        title = { Text(tr("清空小酒单的所有数据？")) },
        text = { Text(tr("清除后无法恢复。建议先导出备份。已导出的文件和相册中的图片会保留。")) },
        confirmButton = { TextButton(enabled = !resetting, onClick = { model.save("clear-user-data") { clearUserData() } }) { Text(tr("清空"), color = LocalInk.current.accent) } },
        dismissButton = { TextButton(enabled = !resetting, onClick = { confirmingReset = false }) { Text(tr("取消")) } }
    )
    prepared?.let { preview ->
        AlertDialog(onDismissRequest = { if (!busy) { preview.close(); prepared = null } }, title = { Text(tr("导入预览")) }, text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                val counts = preview.counts
                Text("${words.tr("酒柜")} ${counts.cabinet} · ${words.tr("收藏")} ${counts.favorites}\n${words.tr("配方")} ${counts.recipes} · ${words.tr("记录")} ${counts.journal} · ${words.tr("酒单")} ${counts.menus}" + if (counts.pours > 0) " · ${words.tr("倒过")} ${counts.pours}" else "")
                Text(tr("现有内容会保留，重复项目不会再次添加。"))
                if (preview.missingPhotos > 0) Text(words.tr("缺少照片：{0}", preview.missingPhotos))
                Row(verticalAlignment = Alignment.CenterVertically) { Checkbox(updateNewer, { updateNewer = it }); Text(tr("用备份中较新的版本更新配方和酒单"), style = MaterialTheme.typography.bodySmall) }
            }
        }, confirmButton = { TextButton(enabled = !busy, onClick = {
            model.save("backup-import") { mergeImport(preview, updateNewer) }
        }) { Text(tr("导入")) } }, dismissButton = { TextButton(enabled = !busy, onClick = { preview.close(); prepared = null }) { Text(tr("取消")) } })
    }
    message?.let { text -> AlertDialog(onDismissRequest = { message = null }, text = { Text(text) }, confirmButton = { TextButton(onClick = { message = null }) { Text(tr("好")) } }) }
}

/** Block changes during data transfers. */
@Composable private fun SettingsCard(enabled: Boolean = true, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxWidth().alpha(if (enabled) 1f else .5f)
        .then(if (enabled) Modifier else Modifier.pointerInput(Unit) {
            awaitPointerEventScope { while (true) awaitPointerEvent(PointerEventPass.Initial).changes.forEach { it.consume() } }
        })) {
        SettingsDivider()
        content()
        SettingsDivider()
    }
}

@Composable private fun SettingsDivider() {
    Spacer(Modifier.fillMaxWidth().height(.5.dp).background(LocalInk.current.inkFaint.copy(alpha = .35f)))
}

/** A setting with its current value: symbol, title, value and a chevron. */
@Composable private fun SettingsChoiceRow(title: String, value: String, icon: androidx.compose.ui.graphics.vector.ImageVector, onClick: () -> Unit) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick).heightIn(min = 56.dp).padding(vertical = 4.dp)
        .semantics(mergeDescendants = true) { contentDescription = "$title，$value" }, verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(icon, null, Modifier.size(20.dp), tint = ink.inkSoft)
        Text(title, Modifier.weight(1f), style = type.item(17f), color = ink.ink)
        Text(value, style = type.body(15f), color = ink.inkSoft)
        Icon(Icons.Outlined.ChevronRight, null, Modifier.size(16.dp), tint = ink.inkSoft)
    }
}

/** A tappable line in ink, its symbol on the right; a destructive one is written in soft ink. */
@Composable private fun SettingsLink(title: String, icon: androidx.compose.ui.graphics.vector.ImageVector, modifier: Modifier = Modifier, enabled: Boolean = true,
    soft: Boolean = false, onClick: () -> Unit) {
    val ink = LocalInk.current
    val color = if (soft) ink.inkSoft else ink.ink
    Row(modifier.fillMaxWidth().alpha(if (enabled) 1f else .45f).clickable(enabled = enabled, role = Role.Button, onClick = onClick).heightIn(min = 52.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(title, Modifier.weight(1f), style = LocalInkType.current.item(17f), color = color)
        Icon(icon, null, Modifier.size(18.dp), tint = color)
    }
}

/** "— 酒后请不要开车": a line of the back page. */
@Composable private fun SettingsNote(text: String, strong: Boolean) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    Row(Modifier.padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("—", Modifier.alignByBaseline(), style = type.body(15f), color = ink.inkSoft)
        Text(text, Modifier.alignByBaseline(), style = if (strong) type.item(17f) else type.body(15f), color = if (strong) ink.ink else ink.inkSoft)
    }
}

private fun backupError(error: Exception, words: L10n): String = words.tr(when ((error as? BackupException)?.reason) {
    BackupFailure.UNSUPPORTED -> "这个备份来自更新版本的小酒单，请先更新应用。"
    BackupFailure.TOO_LARGE -> "备份文件太大，请选择其他备份。"
    BackupFailure.MISSING_PHOTO -> "备份中的照片不完整，请重新导出。"
    else -> "无法读取这个备份，请确认文件完整。"
})
