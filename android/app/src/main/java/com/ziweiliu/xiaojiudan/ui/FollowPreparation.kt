@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.lazy.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.serialization.Serializable

fun captureFollowSnapshot(recipe: Recipe, catalog: Catalog, state: AppState, servings: Int = 1): RecipeSnapshot {
    val brands = state.cabinet.groupBy { it.ingredient }.mapNotNull { (ingredient, bottles) ->
        val names = bottles.map { it.brand.orEmpty() }.distinctBy(String::lowercase)
        names.singleOrNull()?.takeIf(String::isNotBlank)?.let { ingredient to it }
    }.toMap()
    return FollowSnapshots.capture(recipe, catalog, servings, brands)
}

@Serializable private data class FollowPreparationState(val opened: RecipeSnapshot, val making: RecipeSnapshot)

@Composable fun PreparationScreen(snapshot: RecipeSnapshot, state: AppState, catalog: Catalog, model: MenuletViewModel,
    onBack: () -> Unit, onStart: (RecipeSnapshot) -> Unit, onDemonstration: ((RecipeSnapshot) -> Unit)? = null, canDemonstrate: (RecipeSnapshot) -> Boolean = { true },
    program: PreparationProgram? = null) {
    val words = LocalWords.current
    val saved = rememberFollowSavedState("prep-${snapshot.recipe.id}", FollowPreparationState.serializer()) { FollowPreparationState(snapshot, snapshot) }
    val making = saved.value.making
    val swapped = making.recipe.items.map { it.ingredient }.toSet() - saved.value.opened.recipe.items.map { it.ingredient }.toSet()
    val pantry = Pantry(state.cabinetIngredientIDs + swapped)
    val plan = remember(making, catalog, pantry, words, program) { FollowPlan(making, catalog, pantry, words, program) }
    var adjusting by rememberSaveable { mutableStateOf(false) }
    var suggested by rememberSaveable { mutableStateOf<Int?>(null) }
    var closing by rememberSaveable { mutableStateOf(false) }
    val view = LocalView.current
    DisposableEffect(view) { val previous = view.keepScreenOn; view.keepScreenOn = true; onDispose { view.keepScreenOn = previous } }
    fun close() { if (making != snapshot) closing = true else { saved.finish(); onBack() } }
    BackHandler { if (adjusting) adjusting = false else close() }
    val ink = LocalInk.current
    val type = LocalInkType.current
    val watercolor = state.settings.artStyle == "watercolor"
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(start = 4.dp, end = 24.dp, top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = ::close) { Icon(Icons.Outlined.Close, tr("返回"), tint = ink.ink) }
            InkProgress(0f, Modifier.weight(1f).padding(start = 8.dp))
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 24.dp)) {
            PrepHeader(plan, watercolor, Modifier.padding(top = 12.dp)) {
                if (onDemonstration != null && making.servings == 1 && canDemonstrate(making))
                    InkButton(words.tr("完整演示"), { onDemonstration(making) }, Modifier.offset(x = (-12).dp).padding(top = 6.dp), InkButtonKind.Quiet, Icons.Outlined.PlayCircleOutline)
            }
            PrepMeasures(plan, { suggested = null; adjusting = true }, Modifier.padding(top = 30.dp)) { measure ->
                val notes = buildList {
                    measure.brand?.let(::add)
                    measure.note?.let(::add)
                    when (val status = measure.status) {
                        is LineStatus.Substitute -> {
                            add(followText(words, "可用{0}代替", plan.catalog[status.owned]?.let(words::ingredientName) ?: status.owned))
                            status.note?.let { add(words.content(it)) }
                        }
                        is LineStatus.Uncertain -> add(words.tr("需确认材料品类"))
                        else -> {}
                    }
                }
                InkMeasureLine(measure.name, Serving.text(measure.item.amount, making.servings, words.ounces, words), measure.status, measure.item.optional, notes,
                    hand = true, nameSize = 19f) {
                    if (measure.status == LineStatus.Missing) ShoppingListButton(measure.name, state.shoppingList.any { it.ingredient == measure.item.ingredient }, {
                        model.change { upsertShopping(ShoppingItemRecord(measure.item.ingredient, reason = ShoppingReason.forRecipes(listOf(making.recipe)).stored)) }
                    }, Modifier.padding(start = 6.dp))
                }
                if (measure.status is LineStatus.Substitute) InkButton(tr("这次换一下"), { suggested = measure.id; adjusting = true },
                    Modifier.padding(start = 16.dp).offset(y = (-8).dp), InkButtonKind.Quiet)
            }
            GarnishAndTools(plan, making.servings)
            if (plan.steps.isEmpty()) Column(Modifier.padding(top = 24.dp)) {
                Text(followTr("这杯还没写做法。"), style = type.body(16f), color = ink.inkSoft)
                InkButton(tr("再看看配方"), ::close, Modifier.offset(x = (-12).dp), InkButtonKind.Quiet)
            }
            Spacer(Modifier.height(24.dp))
        }
        Column(Modifier.fillMaxWidth().paperFade(ink).navigationBarsPadding().padding(start = 24.dp, end = 24.dp, top = 10.dp, bottom = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (saved.failed) Text(if (saved.restorationFailed) followTr("未能恢复上次进度，原记录已保留。当前从头开始。") else tr("这次没能保存，请重试。刚才填写的内容还在。"),
                style = type.caption(13f), color = ink.accent)
            // Something still missing: the way on stays open but steps back, as on iOS.
            InkButton(tr("开始调"), { saved.finish(); onStart(making) }, Modifier.fillMaxWidth().testTag("follow-start"),
                if (plan.missingBase == null) InkButtonKind.Primary else InkButtonKind.Secondary, Icons.AutoMirrored.Outlined.ArrowForward, iconTrailing = true,
                enabled = plan.steps.isNotEmpty())
        }
    }
    if (adjusting) FollowAdjustmentSheet(making, plan.catalog, state, model, suggested, program = program, onDismiss = { adjusting = false }) { changed ->
        saved.update(saved.value.copy(making = changed)); suggested = null; adjusting = false
    }
    if (closing) AlertDialog(onDismissRequest = { closing = false }, title = { Text(tr("放弃这次编辑？")) }, confirmButton = { TextButton(onClick = { saved.finish(); onBack() }) { Text(tr("放弃编辑")) } }, dismissButton = { TextButton(onClick = { closing = false }) { Text(tr("取消")) } })
}
