package com.ziweiliu.xiaojiudan.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import com.ziweiliu.xiaojiudan.R
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeout

/** "今天这杯" on the home screen (iOS `DailyGlassWidget`). Its name and its links are older than what it shows: a widget already placed has to stay. */
class MenuletWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) = updateAsync(context, appWidgetIds)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) = updateAsync(context, intArrayOf(appWidgetId))

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            MenuletHomeSurfaces.ACTION_REFRESH, Intent.ACTION_LOCALE_CHANGED, Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_USER_UNLOCKED -> updateAsync(context, null)
            else -> super.onReceive(context, intent)
        }
    }

    override fun onDisabled(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(refreshIntent(context))
    }

    private fun updateAsync(context: Context, requestedIDs: IntArray?) {
        val pending = goAsync()
        val app = context.applicationContext
        updates.launch {
            val manager = AppWidgetManager.getInstance(app)
            val ids = requestedIDs ?: manager.getAppWidgetIds(ComponentName(app, MenuletWidgetProvider::class.java))
            try {
                // This is bounded local IO. A queue cannot hold a broadcast PendingResult indefinitely.
                withTimeout(8_000) {
                    updateMutex.withLock {
                        val snapshot = WidgetRepository(app).load(placed = ids.isNotEmpty())
                        if (ids.isNotEmpty()) {
                            val glass = DayGlassViews(app, snapshot)
                            ids.forEach { id -> manager.updateAppWidget(id, views(app, manager, id, glass)) }
                            scheduleTomorrow(app)
                        }
                        // A locked user or launcher rate limit must not undo a successful widget update.
                        runCatching { MenuletShortcuts.update(app, snapshot) }
                    }
                }
            } catch (_: Exception) {
                // Records that cannot be read say nothing about today: only the way into the app is left.
                ids.forEach { id -> runCatching { manager.updateAppWidget(id, recoveryViews(app, id)) } }
            } finally {
                pending.finish()
            }
        }
    }

    companion object {
        private val updates = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        private val updateMutex = Mutex()

        /** One set of views for each size the launcher may give this widget. */
        private fun views(context: Context, manager: AppWidgetManager, id: Int, glass: DayGlassViews): RemoteViews {
            val options = manager.getAppWidgetOptions(id)
            fun size(key: String, otherwise: Int) = options.getInt(key).takeIf { it > 0 } ?: otherwise
            fun view(width: Float, height: Float) = glass.of(width, height).apply {
                setOnClickPendingIntent(R.id.widget_root, pendingActivity(context, id, MenuletShortcuts.tabUri("menu")))
            }
            @Suppress("DEPRECATION")
            val sizes = if (Build.VERSION.SDK_INT >= 31) options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES).orEmpty().distinct().take(4) else emptyList()
            if (sizes.isNotEmpty() && Build.VERSION.SDK_INT >= 31) return RemoteViews(sizes.associateWith { view(it.width, it.height) })
            val narrow = size(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250).toFloat(); val low = size(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 180).toFloat()
            return RemoteViews(view(size(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 250).toFloat(), low), view(narrow, size(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 180).toFloat()))
        }

        private fun recoveryViews(context: Context, id: Int) = RemoteViews(context.packageName, R.layout.menulet_widget_compact).apply {
            (DayGlassViews.LINES + R.id.widget_art).forEach { setViewVisibility(it, View.GONE) }
            setViewVisibility(R.id.widget_message, View.VISIBLE)
            setTextViewText(R.id.widget_message, context.getString(R.string.widget_recovery_open))
            setOnClickPendingIntent(R.id.widget_root, pendingActivity(context, id, MenuletShortcuts.tabUri("menu")))
        }

        private fun pendingActivity(context: Context, id: Int, uri: android.net.Uri) = PendingIntent.getActivity(context, id,
            MenuletShortcuts.destination(context, uri), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

        private fun refreshIntent(context: Context) = PendingIntent.getBroadcast(context, 0,
            Intent(context, MenuletWidgetProvider::class.java).setAction(MenuletHomeSurfaces.ACTION_REFRESH),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

        private fun scheduleTomorrow(context: Context) {
            // RTC is deliberately non-waking and inexact: an empty glass must not wake the device.
            val tomorrow = LocalDate.now().plusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
            context.getSystemService(AlarmManager::class.java)?.set(AlarmManager.RTC, tomorrow, refreshIntent(context))
        }
    }
}
