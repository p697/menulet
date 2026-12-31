package com.ziweiliu.xiaojiudan.reminder

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import com.ziweiliu.xiaojiudan.R
import com.ziweiliu.xiaojiudan.core.DailyReminder
import com.ziweiliu.xiaojiudan.core.Day
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.widget.DayGlass
import com.ziweiliu.xiaojiudan.widget.MenuletShortcuts
import com.ziweiliu.xiaojiudan.widget.WidgetRepository
import java.time.Duration
import java.time.Instant
import java.time.ZoneId

/**
 * "每天那杯提醒我" on this phone: the hour the reader picked, one inexact alarm for the next line, and the line itself. When
 * to speak is `DailyReminder`'s to say. Nothing here runs for a reader who never turned it on.
 */
internal object DailyReminders {
    private const val FILE = "daily_reminder"
    private const val HOUR = "hour"
    private const val OPENED = "opened"
    private const val SAID = "said"
    private const val CHANNEL = "daily"
    private const val NOTE = 1

    /** The first page already shows the glass; a line above it would only repeat it. */
    @Volatile private var isInFront = false

    private fun store(context: Context) = context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun load(context: Context): DailyReminder = store(context).let {
        DailyReminder(it.getInt(HOUR, -1).takeIf { hour -> hour in 0..23 }, it.getLong(OPENED, 0).takeIf { at -> at > 0 }?.let(Instant::ofEpochMilli), it.getString(SAID, null)?.let(Day::parse))
    }

    fun setHour(context: Context, hour: Int?) {
        store(context).edit { if (hour == null) remove(HOUR) else putInt(HOUR, hour).putLong(OPENED, System.currentTimeMillis()) }
        arm(context)
        if (hour == null) NotificationManagerCompat.from(context).cancel(NOTE)
    }

    /** The app has come to the front: its week starts again, and the page takes over from a line still showing. */
    fun opened(context: Context) {
        isInFront = true
        if (!seen(context)) return
        arm(context)
        NotificationManagerCompat.from(context).cancel(NOTE)
    }

    fun closed(context: Context) { isInFront = false; seen(context) }

    private fun seen(context: Context): Boolean {
        if (load(context).hour == null) return false
        store(context).edit { putLong(OPENED, System.currentTimeMillis()) }
        return true
    }

    /** One alarm, always for the next line. The system may let it wait a little; nobody needs it to the minute. */
    fun arm(context: Context, now: Instant = Instant.now()) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val intent = PendingIntent.getBroadcast(context, 0, Intent(context, DailyReminderReceiver::class.java).setAction(DailyReminderReceiver.ACTION_SPEAK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val next = load(context).next(now, ZoneId.systemDefault())
        if (next == null) alarms.cancel(intent) else alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.toEpochMilli(), intent)
    }

    /** Whether a line would be seen: neither the app nor this one kind of line is turned off in the system's settings. */
    fun allowed(context: Context): Boolean = permitted(context) && NotificationManagerCompat.from(context).areNotificationsEnabled() &&
        context.getSystemService(NotificationManager::class.java)?.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE

    /** Android 13 asks the reader, and is only asked to once they pick an hour. */
    fun permitted(context: Context): Boolean =
        Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    /** The alarm went off, or was lost or moved on its way. The records are read only now, so a glass filled since, or a drink changed since, is known. */
    suspend fun speak(context: Context) {
        val reminder = load(context); val zone = ZoneId.systemDefault()
        try {
            if (reminder.due(Instant.now(), zone, emptySet()) == null || isInFront || !allowed(context)) return
            val glass = DayGlass.load(context, saying = true, zone)
            val day = reminder.due(Instant.now(), zone, glass.poured)
            val note = glass.pick?.takeIf { it.day == day }?.let { DailyReminder.note(it, glass.catalog, WidgetRepository.words(context)) } ?: return
            show(context, note, WidgetRepository.words(context), zone)
            store(context).edit { putString(SAID, note.day.key) }
        } finally { arm(context) }
    }

    @SuppressLint("MissingPermission") // `allowed` has just been asked.
    private fun show(context: Context, note: DailyReminder.Note, words: L10n, zone: ZoneId) {
        // Seen, not heard. Made again each time, which only brings its name into the language read now.
        context.getSystemService(NotificationManager::class.java)?.createNotificationChannel(
            NotificationChannel(CHANNEL, words.tr("今天这杯"), NotificationManager.IMPORTANCE_DEFAULT).apply { setSound(null, null); enableVibration(false); setShowBadge(false) })
        val open = PendingIntent.getActivity(context, 0, MenuletShortcuts.destination(context, MenuletShortcuts.tabUri("menu")), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val left = Duration.between(Instant.now(), note.day.adding(1).date.atStartOfDay(zone).toInstant()).toMillis()
        NotificationManagerCompat.from(context).notify(NOTE, NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_glass).setColor(0xFFAE4028.toInt()).setContentTitle(note.title).setContentText(note.body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(note.body)).setCategory(Notification.CATEGORY_REMINDER)
            .setContentIntent(open).setAutoCancel(true).setOnlyAlertOnce(true).setTimeoutAfter(left.coerceAtLeast(1_000)).build())
    }
}
