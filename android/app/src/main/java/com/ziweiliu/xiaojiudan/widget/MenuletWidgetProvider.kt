package com.ziweiliu.xiaojiudan.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import com.ziweiliu.xiaojiudan.R
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.art.artGrain
import com.ziweiliu.xiaojiudan.ui.art.glassGeometry
import com.ziweiliu.xiaojiudan.ui.art.paintDrink
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeout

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
                        val snapshot = WidgetRepository(app).load()
                        if (ids.isNotEmpty()) {
                            val artwork = snapshot.featured?.let { renderArtwork(app, snapshot) }
                            ids.forEach { id -> manager.updateAppWidget(id, views(app, manager, id, snapshot, artwork)) }
                            scheduleTomorrow(app)
                        }
                        // A locked user or launcher rate limit must not undo a successful widget update.
                        runCatching { MenuletShortcuts.update(app, snapshot) }
                    }
                }
            } catch (_: Exception) {
                // Unreadable storage is not an empty cabinet; omit counts rather than show invented zeros.
                ids.forEach { id -> runCatching { manager.updateAppWidget(id, recoveryViews(app, id)) } }
            } finally {
                pending.finish()
            }
        }
    }

    companion object {
        private val updates = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        private val updateMutex = Mutex()

        private fun views(context: Context, manager: AppWidgetManager, id: Int, snapshot: WidgetSnapshot, artwork: Bitmap?): RemoteViews {
            val options = manager.getAppWidgetOptions(id)
            val compact = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250) < 220 || options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 180) < 150
            val night = snapshot.theme == "dark" || (snapshot.theme == "system" && context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES)
            val ink = if (night) 0xFFF2EBDD.toInt() else 0xFF2E443C.toInt()
            val muted = if (night) 0xFFB3BCAF.toInt() else 0xFF758173.toInt()
            val words = snapshot.words
            val recipe = snapshot.featured
            return RemoteViews(context.packageName, if (compact) R.layout.menulet_widget_compact else R.layout.menulet_widget).apply {
                setInt(R.id.widget_root, "setBackgroundResource", if (night) R.drawable.widget_background_dark else R.drawable.widget_background)
                setInt(R.id.widget_root, "setLayoutDirection", if (words.isRTL) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR)
                setTextViewText(R.id.widget_heading, snapshot.heading)
                setTextViewText(R.id.widget_recipe, recipe?.let(words::recipeName) ?: "Menulet")
                setTextViewText(R.id.widget_tagline, recipe?.let { words.recipeContent(it, it.tagline) }.orEmpty())
                setTextViewText(R.id.widget_ready, words.count("今晚能调 {0} 杯", snapshot.readyCount))
                setTextViewText(R.id.widget_almost, words.count("只差一样的 {0} 杯", snapshot.almostCount))
                setTextViewText(R.id.widget_open, words.tr(if (snapshot.hasCabinet) "查看配方" else "先整理一下酒柜"))
                setTextViewText(R.id.widget_bar, words.tr("我的酒柜"))
                listOf(R.id.widget_recipe, R.id.widget_ready, R.id.widget_open, R.id.widget_bar).forEach { setTextColor(it, ink) }
                listOf(R.id.widget_heading, R.id.widget_tagline, R.id.widget_almost).forEach { setTextColor(it, muted) }
                setViewVisibility(R.id.widget_ready, View.VISIBLE)
                setViewVisibility(R.id.widget_almost, if (compact) View.GONE else View.VISIBLE)
                if (artwork != null) { setImageViewBitmap(R.id.widget_art, artwork); setViewVisibility(R.id.widget_art, View.VISIBLE) }
                else setViewVisibility(R.id.widget_art, View.GONE)
                setContentDescription(R.id.widget_art, recipe?.let(words::recipeName).orEmpty())
                val recipeIntent = recipe?.let { pendingActivity(context, id, MenuletShortcuts.recipeUri(it.id)) }
                    ?: pendingActivity(context, id, MenuletShortcuts.tabUri("menu"))
                setOnClickPendingIntent(R.id.widget_root, recipeIntent)
                setOnClickPendingIntent(R.id.widget_recipe, recipeIntent)
                setOnClickPendingIntent(R.id.widget_art, recipeIntent)
                setOnClickPendingIntent(R.id.widget_open, if (snapshot.hasCabinet) recipeIntent else pendingActivity(context, id, MenuletShortcuts.tabUri("cabinet")))
                setOnClickPendingIntent(R.id.widget_bar, pendingActivity(context, id, MenuletShortcuts.tabUri("cabinet")))
            }
        }

        private fun recoveryViews(context: Context, id: Int) = RemoteViews(context.packageName, R.layout.menulet_widget_compact).apply {
            setTextViewText(R.id.widget_heading, "MENULET")
            setTextViewText(R.id.widget_recipe, "Menulet")
            setTextViewText(R.id.widget_open, context.getString(R.string.widget_recovery_open))
            listOf(R.id.widget_ready, R.id.widget_almost, R.id.widget_tagline, R.id.widget_art, R.id.widget_bar).forEach { setViewVisibility(it, View.GONE) }
            val pending = pendingActivity(context, id, MenuletShortcuts.tabUri("menu"))
            setOnClickPendingIntent(R.id.widget_root, pending); setOnClickPendingIntent(R.id.widget_open, pending)
        }

        private fun renderArtwork(context: Context, snapshot: WidgetSnapshot): Bitmap {
            val recipe = requireNotNull(snapshot.featured)
            // A single bounded 280 KiB bitmap; full updates replace images rather than retaining partial actions.
            val bitmap = Bitmap.createBitmap(224, 320, Bitmap.Config.ARGB_8888)
            val night = snapshot.theme == "dark" || (snapshot.theme == "system" && context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES)
            CanvasDrawScope().draw(Density(1f), LayoutDirection.Ltr, Canvas(bitmap.asImageBitmap()), Size(224f, 320f)) {
                paintDrink(recipe, glassGeometry(recipe.glass.name), recipe.look.colors.map { artColor(it) }.ifEmpty { listOf(artColor("#D9BB7B")) },
                    artGrain(recipe.id.hashCode()), 1f, snapshot.watercolor, Color(if (night) 0xFFF2EBDD else 0xFF2E443C), night)
            }
            return bitmap
        }

        private fun pendingActivity(context: Context, id: Int, uri: android.net.Uri) = PendingIntent.getActivity(context, id,
            MenuletShortcuts.destination(context, uri), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

        private fun refreshIntent(context: Context) = PendingIntent.getBroadcast(context, 0,
            Intent(context, MenuletWidgetProvider::class.java).setAction(MenuletHomeSurfaces.ACTION_REFRESH),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

        private fun scheduleTomorrow(context: Context) {
            // RTC is deliberately non-waking and inexact: a decorative daily pick must not wake the device.
            val tomorrow = LocalDate.now().plusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
            context.getSystemService(AlarmManager::class.java)?.set(AlarmManager.RTC, tomorrow, refreshIntent(context))
        }
    }
}
