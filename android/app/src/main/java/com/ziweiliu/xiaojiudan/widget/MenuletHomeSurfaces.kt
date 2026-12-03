package com.ziweiliu.xiaojiudan.widget

import android.content.Context
import android.content.Intent
import com.ziweiliu.xiaojiudan.data.LocalRepository
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.launch

/** Call observe once from Application.onCreate using its IO scope; updates never start an activity. */
object MenuletHomeSurfaces {
    const val ACTION_REFRESH = "com.ziweiliu.xiaojiudan.widget.REFRESH"

    fun refresh(context: Context) {
        context.applicationContext.sendBroadcast(Intent(context.applicationContext, MenuletWidgetProvider::class.java).setAction(ACTION_REFRESH))
    }

    @OptIn(FlowPreview::class)
    fun observe(context: Context, repository: LocalRepository, scope: CoroutineScope): Job = scope.launch {
        repository.state.map { state ->
            // Journal/photo writes do not force needless matching, bitmap allocation or shortcut publication.
            listOf(state.cabinet, state.customIngredients, state.personalRecipes, state.preferredVersions,
                state.settings.language, state.settings.theme, state.settings.artStyle, state.settings.showNonAlcoholic)
        }.distinctUntilChanged().debounce(250).catch {
            // A broken store is shown by the app and widget recovery UI; it must not kill Application.
            refresh(context)
        }.collect { refresh(context) }
    }
}
