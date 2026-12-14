package com.ziweiliu.xiaojiudan.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState

/** Compatibility only. New navigation uses PreparationScreen and FollowWorkspace's snapshot completion. */
@Composable fun FollowScreen(recipe: Recipe, state: AppState, program: PreparationProgram?, catalog: Catalog, onBack: () -> Unit, onFinish: () -> Unit) {
    val snapshot = remember(recipe.id) { captureFollowSnapshot(recipe, catalog, state) }
    FollowWorkspace(snapshot, state, catalog, onBack, onFinish = { _, _ -> onFinish() }, program = program)
}
