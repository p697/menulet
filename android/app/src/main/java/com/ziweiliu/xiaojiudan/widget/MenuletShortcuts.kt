package com.ziweiliu.xiaojiudan.widget

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.net.Uri
import com.ziweiliu.xiaojiudan.R

/** Stable section entries plus real recipe IDs, bounded by the launcher's remaining dynamic slots. */
object MenuletShortcuts {
    private const val RECIPE_PREFIX = "menulet.recipe."
    private const val BAR_ID = "menulet.bar"
    private const val SEARCH_ID = "menulet.search"

    internal fun update(context: Context, snapshot: WidgetSnapshot) {
        val manager = context.getSystemService(ShortcutManager::class.java) ?: return
        if (manager.isRateLimitingActive) return
        val available = (manager.maxShortcutCountPerActivity - manager.manifestShortcuts.size).coerceAtLeast(0)
        if (available == 0) return
        val words = snapshot.words
        fun shortcut(id: String, label: String, uri: Uri, icon: Int, rank: Int) = ShortcutInfo.Builder(context, id)
            .setActivity(activity(context)).setShortLabel(label.take(40)).setLongLabel(label.take(100))
            .setIcon(Icon.createWithResource(context, icon)).setRank(rank).setIntent(destination(context, uri)).build()
        val shortcuts = buildList {
            add(shortcut(BAR_ID, words.tr("我的酒柜"), tabUri("cabinet"), R.drawable.widget_bar, 0))
            add(shortcut(SEARCH_ID, words.tr("搜索"), tabUri("search"), R.drawable.widget_search, 1))
            snapshot.recommendations.take(3).forEachIndexed { index, recipe ->
                add(shortcut(RECIPE_PREFIX + recipe.id, words.recipeName(recipe), recipeUri(recipe.id), R.drawable.widget_drink, index + 2))
            }
        }.take(available)
        // Rebuilding equal shortcuts wastes the platform's background rate limit.
        val current = manager.dynamicShortcuts.sortedBy { it.rank }
        val same = current.size == shortcuts.size && current.zip(shortcuts).all { (old, fresh) ->
            old.id == fresh.id && old.shortLabel.toString() == fresh.shortLabel.toString() && old.intent?.data == fresh.intent?.data
        }
        if (!same) manager.setDynamicShortcuts(shortcuts)
        // Do not remove/disable existing pinned recipes merely because tonight's recommendation rotates.
        // This module deliberately never calls requestPinShortcut or launches an Activity.
    }

    internal fun recipeUri(id: String): Uri = Uri.Builder().scheme("xiaojiudan").authority("recipe").appendPath(id).build()
    internal fun tabUri(tab: String): Uri = Uri.Builder().scheme("xiaojiudan").authority("tab").appendPath(tab).build()
    internal fun activity(context: Context) = ComponentName(context.packageName, "com.ziweiliu.xiaojiudan.MainActivity")
    internal fun destination(context: Context, uri: Uri) = Intent(Intent.ACTION_VIEW, uri)
        .setComponent(activity(context)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
}
