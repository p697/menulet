package com.ziweiliu.xiaojiudan.reminder

import android.Manifest
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import android.text.format.DateFormat
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import com.ziweiliu.xiaojiudan.core.DailyReminder
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.ui.LocalWords
import java.time.LocalTime
import java.time.format.DateTimeFormatter

/** The settings' row for `DailyReminder`: what it says now, what can be chosen, and the choosing. */
internal class ReminderSetting(val value: String, val choices: List<Pair<String, String>>, val choose: (String) -> Unit)

/** Asks for the permission when an hour is picked and never before, and says so plainly when there is none. */
@Composable internal fun rememberReminderSetting(): ReminderSetting {
    val context = LocalContext.current
    val words = LocalWords.current
    var hour by remember { mutableStateOf(DailyReminders.load(context).hour) }
    var allowed by remember { mutableStateOf(DailyReminders.allowed(context)) }
    // Picked, but not allowed yet: it stands once the reader comes back from the system's settings with it turned on.
    var wanted by rememberSaveable { mutableStateOf<Int?>(null) }
    var refused by rememberSaveable { mutableStateOf(false) }
    fun set(to: Int?) { DailyReminders.setHour(context, to); hour = to; wanted = null; refused = false }
    fun settle() {
        allowed = DailyReminders.allowed(context)
        val picked = wanted ?: return
        if (allowed) set(picked) else refused = true
    }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { settle() }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        allowed = DailyReminders.allowed(context)
        if (allowed) wanted?.let(::set)
    }
    if (refused) AlertDialog(onDismissRequest = { refused = false; wanted = null }, title = { Text(words.tr("通知没有打开")) },
        confirmButton = { TextButton(onClick = {
            refused = false
            runCatching { context.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)) }
        }) { Text(words.tr("去打开")) } },
        dismissButton = { TextButton(onClick = { refused = false; wanted = null }) { Text(words.tr("好的")) } })
    return ReminderSetting(
        value = hour.let { if (it == null) words.tr("不提醒") else if (!allowed) words.tr("通知没有打开") else clock(context, it, words) },
        choices = listOf("" to words.tr("不提醒")) + DailyReminder.hours.map { it.toString() to clock(context, it, words) },
        choose = { choice ->
            val picked = choice.toIntOrNull()
            if (picked == null) set(null) else {
                wanted = picked
                if (Build.VERSION.SDK_INT >= 33 && !DailyReminders.permitted(context)) ask.launch(Manifest.permission.POST_NOTIFICATIONS) else settle()
            }
        })
}

/** "19:00" or "下午7:00", as the phone's own clock is set. */
private fun clock(context: Context, hour: Int, words: L10n): String = LocalTime.of(hour, 0).format(
    DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(words.locale, if (DateFormat.is24HourFormat(context)) "Hmm" else "hmm"), words.locale))
