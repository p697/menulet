@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.clickable
import com.ziweiliu.xiaojiudan.platform.LanguageController
import androidx.compose.foundation.lazy.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

@Composable fun NextBottleScreen(catalog: Catalog, state: AppState, model: MenuletViewModel, onBack: () -> Unit, onRecipe: (String) -> Unit, onAdd: (() -> Unit)? = null) {
    val words = LocalWords.current
    var detail by rememberSaveable { mutableStateOf<String?>(null) }
    val saver = rememberCabinetSave(model) {}
    val suggestions by produceState<List<BottleSuggestion>?>(null, catalog, state.cabinetIngredientIDs, state.settings.showNonAlcoholic) {
        value = null
        value = withContext(Dispatchers.Default) { NextBottleAdvisor(catalog).suggestions(Pantry(state.cabinetIngredientIDs), limit = 1000, includesNonAlcoholic = state.settings.showNonAlcoholic) }
    }
    val onList = state.shoppingList.map { it.ingredient }.toSet()
    val rows = suggestions.orEmpty().sortedBy { it.ingredient in onList }
    Column {
        PageBar(tr("下一瓶买什么"), onBack)
        LazyColumn(contentPadding = PaddingValues(bottom = 24.dp)) {
            item { Text(tr("按你酒柜里现有的算：买哪一样，能多调几杯。"), Modifier.padding(24.dp), color = MaterialTheme.colorScheme.onSurfaceVariant) }
            if (suggestions == null) item { LinearProgressIndicator(Modifier.fillMaxWidth()) }
            if (suggestions?.isEmpty() == true) item { EmptyMessage(tr("暂时没有哪一瓶能立刻多调一杯"), tr("把果汁、糖浆和汽水也都摆上来，建议会准很多。")) {
                if (onAdd != null) Button(onClick = onAdd) { Text(tr("去添几样常用的")) }
            } }
            items(rows, key = { it.id }) { suggestion ->
                val ingredient = catalog.ingredient(suggestion.ingredient) ?: return@items
                Card(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 10.dp), colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow)) {
                    Row(Modifier.fillMaxWidth().clickable { detail = ingredient.id }.padding(20.dp), verticalAlignment = Alignment.CenterVertically) {
                        BottleArtwork(ingredient, Modifier.width(64.dp).height(100.dp))
                        Column(Modifier.weight(1f).padding(start = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(words.ingredientName(ingredient), style = MaterialTheme.typography.headlineMedium)
                            Text(words.count("多调 {0} 杯", suggestion.unlocks.size), color = MaterialTheme.colorScheme.primary)
                            TextButton(enabled = ingredient.id !in onList && !saver.saving, onClick = {
                                val reason = ShoppingReason.forRecipes(suggestion.unlocks).stored
                                saver.submit { upsertShopping(ShoppingItemRecord(ingredient.id, reason = reason)) }
                            }) { Text(tr(if (ingredient.id in onList) "已在清单" else "加入购物清单")) }
                        }
                    }
                    suggestion.unlocks.take(5).forEach { RecipeRow(it, onClick = { onRecipe(it.id) }) }
                    if (suggestion.unlocks.size > 5) TextButton(onClick = { detail = ingredient.id }, modifier = Modifier.padding(horizontal = 12.dp)) { Text(words.count("还有 {0} 杯", suggestion.unlocks.size - 5)) }
                    if (suggestion.nearer.isNotEmpty()) Text(words.tr("买了它，{0}也只差一样了", suggestion.nearer.take(3).joinToString(words.listSeparator, transform = words::recipeName)), Modifier.padding(20.dp), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
    detail?.let(catalog::ingredient)?.let { CabinetIngredientDetail(it, catalog, state, model, onDismiss = { detail = null }, onRecipe = onRecipe, onEditCustom = {}) }
}

@Composable fun KitchenScreen(catalog: Catalog, state: AppState, model: MenuletViewModel, onBack: () -> Unit) {
    val words = LocalWords.current
    val context = androidx.compose.ui.platform.LocalContext.current
    val systemRegion = LanguageController.systemLanguageTags(context).firstOrNull()?.let { java.util.Locale.forLanguageTag(it).country }.orEmpty()
    var market by rememberSaveable { mutableStateOf("") }
    var chooseMarket by rememberSaveable { mutableStateOf(false) }
    var selected by rememberSaveable { mutableStateOf(listOf<String>()) }
    var discard by rememberSaveable { mutableStateOf(false) }
    val pending = selected.filterNot { it in state.cabinetIngredientIDs }.toSet()
    val saver = rememberCabinetSave(model, onBack)
    val close = { if (!saver.saving) { if (pending.isNotEmpty()) discard = true else onBack() } }
    androidx.activity.compose.BackHandler { close() }
    val region = market.ifEmpty { systemRegion }
    val advisor = remember(catalog, state.cabinetIngredientIDs, state.settings.showNonAlcoholic, region) { KitchenAdvisor(catalog, Pantry(state.cabinetIngredientIDs), Kitchen.items(region), state.settings.showNonAlcoholic) }
    val advice by produceState<KitchenAdvisor.Advice?>(null, advisor, pending) { value = null; value = withContext(Dispatchers.Default) { advisor.advice(pending) } }
    Column(Modifier.fillMaxSize()) {
        PageBar(tr("翻翻冰箱"), close) { IconButton(onClick = { chooseMarket = true }, enabled = !saver.saving) { Icon(Icons.Outlined.Public, tr("市场地区")) } }
        SectionHeading(tr("家里还有这些吗？"), advice?.let { words.count("多调 {0} 杯", it.gained) }, Modifier.padding(horizontal = 24.dp))
        TextButton(onClick = { chooseMarket = true }, modifier = Modifier.padding(horizontal = 16.dp)) { Text(words.tr("市场地区") + " · " + words.tr(when (market) { "CN" -> "东亚"; "US" -> "其他地区"; else -> "跟随系统" })) }
        LazyColumn(Modifier.weight(1f)) {
            items((advisor.items + pending).distinct(), key = { it }) { id ->
                val ingredient = catalog.ingredient(id) ?: return@items
                ListItem(modifier = Modifier.clickable(enabled = !saver.saving) { selected = if (id in selected) selected - id else selected + id }, headlineContent = { Text(words.ingredientName(ingredient)) }, supportingContent = {
                    when (val hint = advice?.hints?.get(id)) {
                        is KitchenHint.Adds -> Text(words.count("多调 {0} 杯", hint.count))
                        is KitchenHint.Pairs -> Text(words.tr("配 有了{0}，能多调 {1} 杯", catalog.ingredient(hint.partner)?.let(words::ingredientName).orEmpty(), hint.adds))
                        else -> Unit
                    }
                }, leadingContent = { BottleArtwork(ingredient, Modifier.width(44.dp).height(66.dp)) }, trailingContent = {
                    Checkbox(id in pending, enabled = !saver.saving, onCheckedChange = { checked -> selected = if (checked) selected + id else selected - id })
                })
            }
        }
        Button(enabled = pending.isNotEmpty() && !saver.saving, onClick = {
            val ids = pending.toSet()
            saver.submit { update { current -> current.copy(cabinet = current.cabinet + ids.filterNot { it in current.cabinetIngredientIDs }.map { CabinetItem(it) }, shoppingList = current.shoppingList.filterNot { it.ingredient in ids }) } }
        }, modifier = Modifier.fillMaxWidth().padding(20.dp).heightIn(min = 52.dp)) { Text(tr(if (saver.saving) "保存中…" else "放进酒柜")) }
    }
    if (discard) CabinetDiscardDialog(onDiscard = onBack, onKeep = { discard = false })
    if (chooseMarket) AlertDialog(onDismissRequest = { chooseMarket = false }, title = { Text(tr("市场地区")) }, text = {
        Column { listOf("" to "跟随系统", "CN" to "东亚", "US" to "其他地区").forEach { (id, label) ->
            ListItem(modifier = Modifier.clickable { market = id; chooseMarket = false }, headlineContent = { Text(words.tr(label)) }, leadingContent = { RadioButton(market == id, onClick = null) })
        } }
    }, confirmButton = { TextButton(onClick = { chooseMarket = false }) { Text(tr("完成")) } })
}

@Composable fun BatchScreen(recipe: Recipe, catalog: Catalog, onBack: () -> Unit, onFollow: (Recipe, Int) -> Unit = { _, _ -> }, initialServings: Int? = null, onParty: ((Recipe, Int) -> Unit)? = null) {
    val words = LocalWords.current
    val context = androidx.compose.ui.platform.LocalContext.current
    var mode by rememberSaveable(recipe.id) { mutableStateOf(if (initialServings == null) "container" else "servings") }
    var capacity by rememberSaveable(recipe.id) { mutableIntStateOf(750) }
    var servings by rememberSaveable(recipe.id) { mutableIntStateOf((initialServings ?: 4).coerceIn(1, 200)) }
    var pendingParty by rememberSaveable { mutableStateOf<Int?>(null) }
    val plan = remember(recipe, mode, capacity, servings, catalog) { Batch.plan(recipe, if (mode == "container") Batch.Container.Millilitres(capacity) else Batch.Container.Servings(servings), catalog) }
    val note = remember(plan, catalog, words) { planningBatchNote(plan, catalog, words) }
    Column(Modifier.fillMaxSize()) {
        PageBar(tr("整瓶预调"), onBack) { PlanningShareButton(note, plan.canBatch) }
        LazyColumn(contentPadding = PaddingValues(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            item { Text(words.recipeName(recipe), style = MaterialTheme.typography.headlineLarge) }
            item {
                Text(tr("按容器"), style = MaterialTheme.typography.titleMedium)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(500, 750, 1000, 2000).forEach { ml -> FilterChip(mode == "container" && capacity == ml, onClick = { mode = "container"; capacity = ml }, label = { Text(Serving.volume(ml.toDouble(), words.ounces, words)) }) }
                    FilterChip(mode == "servings", onClick = { mode = "servings" }, label = { Text(tr("按杯数")) })
                }
                if (mode == "servings") PlanningNumberStepper(tr("份数"), servings, 1..200) { servings = it }
                Text(tr("容器留出 5% 空间，最多按 2 L 计算。"), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (!plan.canBatch) {
                item { com.ziweiliu.xiaojiudan.ui.coast.FolioDrink(recipe, Modifier.fillMaxWidth().height(180.dp)) }
                item { Text(tr(when (plan.unavailable) {
                    Batch.Unavailable.dairy -> "蛋奶和奶油类需要现调。"
                    Batch.Unavailable.technique -> "这杯需要现做，不能直接整瓶预调。"
                    Batch.Unavailable.capacity -> "容器装不下一杯，换个大些的。"
                    else -> "用量不明确，先核对配方。"
                }), style = MaterialTheme.typography.bodyLarge) }
                item { PlanningNumberStepper(tr("并排调制杯数"), servings.coerceIn(1, 12), 1..12) { servings = it }
                    Button(onClick = { onFollow(recipe, servings.coerceIn(1, 12)) }, modifier = Modifier.fillMaxWidth()) { Text(words.count("并排调制 {0} 杯", servings.coerceIn(1, 12))) }
                }
            } else {
                item { Text(words.count("{0} 杯", plan.servings), style = MaterialTheme.typography.displayMedium)
                    PlanningBatchMeasure(plan, catalog)
                    if (plan.limited) Text(tr("已按 2 L 容器的容量减少杯数。"), color = MaterialTheme.colorScheme.secondary)
                }
                items(note.rows) { PlanningNoteRowView(it) }
                item { FilledTonalButton(onClick = { onFollow(recipe, plan.servings.coerceAtMost(12)) }, modifier = Modifier.fillMaxWidth()) { Text(words.count("并排调制 {0} 杯", plan.servings.coerceAtMost(12))) }
                    if (plan.servings > 12) Text(tr("跟调一次最多 12 杯；整瓶备料量保持不变。"), Modifier.padding(top = 8.dp), style = MaterialTheme.typography.bodySmall)
                    if (onParty != null) OutlinedButton(onClick = {
                        val previous = PlanningPartyDraft.decode(context.getSharedPreferences("party_planning", 0).getString("draft", null))
                        if (previous?.let { it.recipeIDs.isNotEmpty() || it.alcoholFreeID != null } == true) pendingParty = plan.servings else onParty(recipe, plan.servings)
                    }, modifier = Modifier.fillMaxWidth().padding(top = 8.dp)) { Text(tr("把这瓶放进备料单")) }
                }
            }
        }
    }
    pendingParty?.let { count -> AlertDialog(onDismissRequest = { pendingParty = null }, title = { Text(tr("这会替换本机的上一份备料单。")) },
        confirmButton = { TextButton(onClick = { pendingParty = null; onParty?.invoke(recipe, count) }) { Text(tr("好")) } },
        dismissButton = { TextButton(onClick = { pendingParty = null }) { Text(tr("取消")) } }) }
}
