@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork
import java.util.UUID

internal class CabinetSave(val saving: Boolean, val submit: (suspend LocalRepository.() -> Unit) -> Unit)

/** The ViewModel owns the operation; an Activity recreated during an IO write observes the same key. */
@Composable internal fun rememberCabinetSave(model: MenuletViewModel, onSaved: () -> Unit): CabinetSave {
    val key = rememberSaveable { "cabinet-" + UUID.randomUUID() }
    val saves by model.saves.collectAsState()
    val currentOnSaved by rememberUpdatedState(onSaved)
    LaunchedEffect(saves[key]) { if (saves[key] == SaveStatus.SAVED) { model.consumeSave(key); currentOnSaved() } }
    return CabinetSave(saves[key] == SaveStatus.SAVING) { block -> model.save(key, block) }
}

@Composable internal fun CabinetEditorSurface(onDismiss: () -> Unit, content: @Composable () -> Unit) {
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false, dismissOnClickOutside = false)) {
        Surface(Modifier.fillMaxSize()) { Box(Modifier.safeDrawingPadding().imePadding()) { content() } }
    }
}

@Composable internal fun CabinetDiscardDialog(onDiscard: () -> Unit, onKeep: () -> Unit) {
    AlertDialog(onDismissRequest = onKeep, title = { Text(tr("放弃修改？")) }, text = { Text(tr("刚才填写的内容还没有保存。")) },
        confirmButton = { TextButton(onClick = onDiscard) { Text(tr("放弃修改")) } },
        dismissButton = { TextButton(onClick = onKeep) { Text(tr("继续编辑")) } })
}

private val BrandSaver = listSaver<List<CabinetBrand>, String>(
    save = { it.flatMap { brand -> listOf(brand.name, brand.stock.name) } },
    restore = { it.chunked(2).map { row -> CabinetBrand(row[0], CabinetStock.valueOf(row[1])) } },
)

@Composable internal fun CabinetBrandEditor(ingredient: Ingredient, catalog: Catalog, state: AppState, model: MenuletViewModel, onDismiss: () -> Unit) {
    val words = LocalWords.current
    val initial = rememberSaveable(ingredient.id, saver = BrandSaver) { cabinetBrands(state.cabinet.filter { it.ingredient == ingredient.id }) }
    var brands by rememberSaveable(ingredient.id, stateSaver = BrandSaver) { mutableStateOf(initial) }
    var newBrand by rememberSaveable { mutableStateOf("") }
    var discard by rememberSaveable { mutableStateOf(false) }
    var confirming by rememberSaveable { mutableStateOf(false) }
    val saver = rememberCabinetSave(model, onDismiss)
    val dirty = brands != initial || newBrand.isNotBlank()
    val close = { if (!saver.saving) { if (dirty) discard = true else onDismiss() } }
    val suggestions = remember(catalog, ingredient.id, words, newBrand) {
        val term = L10n.searchKey(newBrand)
        catalog.products.filter { ingredient.id in catalog.lineage(it.ingredient) && (term.isEmpty() ||
            (listOf(it.brand, it.brandEn) + it.keywords).any { name -> term in L10n.searchKey(name) }) }
            .distinctBy { it.brand }.take(8)
    }
    fun addBrand() {
        val typed = newBrand.trim()
        val name = catalog.products.firstOrNull { ingredient.id in catalog.lineage(it.ingredient) &&
            (it.brand.equals(typed, true) || it.brandEn.isNotBlank() && it.brandEn.equals(typed, true)) }?.brand ?: typed
        if (name.isEmpty()) return
        val added = CabinetBrand(name, CabinetStock.HAVE)
        brands = if (brands.any { it.key == added.key }) brands.map { if (it.key == added.key) it.copy(stock = CabinetStock.HAVE) else it } else brands + added
        newBrand = ""
    }
    fun save() {
        val chosen = brands.toList()
        saver.submit { update { it.applyCabinetBrands(ingredient.id, initial, chosen) } }
    }
    CabinetEditorSurface(close) {
        BackHandler { close() }
        Column {
            PageBar(words.tr("家里的{0}", words.ingredientName(ingredient)), close) {
                TextButton(modifier = Modifier.testTag("cabinet.brand.save"), enabled = !saver.saving && newBrand.isBlank(), onClick = {
                    if (brands.none { it.stock != CabinetStock.GONE } && initial.isNotEmpty()) confirming = true else save()
                }) { Text(tr(if (saver.saving) "保存中…" else "保存")) }
            }
            LazyColumn(contentPadding = PaddingValues(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                item { Text(tr("标记为没有会从酒柜移除这瓶；同品类的其他品牌会保留。快用完仍计入今晚能调。"), color = MaterialTheme.colorScheme.onSurfaceVariant) }
                items(brands, key = { it.key }) { brand ->
                    OutlinedCard(Modifier.fillMaxWidth()) {
                        Column(Modifier.padding(16.dp)) {
                            val product = catalog.products.firstOrNull { it.brand == brand.name }
                            Text(if (brand.name.isBlank()) words.tr("未记品牌") else if (!words.isChinese && !product?.brandEn.isNullOrBlank()) product!!.brandEn else brand.name, style = MaterialTheme.typography.titleMedium)
                            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                CabinetStock.entries.forEach { stock ->
                                    FilterChip(brand.stock == stock, onClick = { brands = brands.map { if (it.key == brand.key) it.copy(stock = stock) else it } },
                                        modifier = Modifier.testTag("cabinet.brand.${brand.key}.${stock.name}"), enabled = !saver.saving, label = { Text(words.tr(stock.label)) })
                                }
                            }
                        }
                    }
                }
                item {
                    Text(tr("再加一个品牌"), style = MaterialTheme.typography.titleMedium)
                    OutlinedTextField(newBrand, { if (it.length <= 120) newBrand = it }, enabled = !saver.saving,
                        modifier = Modifier.fillMaxWidth().padding(top = 12.dp).testTag("cabinet.brand.name"), label = { Text(tr("品牌与产品名称")) }, singleLine = true,
                        trailingIcon = { IconButton(enabled = newBrand.isNotBlank() && !saver.saving, onClick = ::addBrand) { Icon(Icons.Outlined.Add, tr("再加一个品牌")) } })
                    if (newBrand.isNotBlank()) Text(tr("先点加号加入品牌，再保存。"), Modifier.padding(top = 8.dp), style = MaterialTheme.typography.bodySmall)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        suggestions.forEach { product -> SuggestionChip(enabled = !saver.saving, onClick = { newBrand = product.brand; addBrand() }, label = { Text(if (words.isChinese || product.brandEn.isBlank()) product.brand else product.brandEn) }) }
                    }
                }
            }
        }
    }
    if (discard) CabinetDiscardDialog(onDiscard = onDismiss, onKeep = { discard = false })
    if (confirming) CabinetRemovalDialog(catalog, state, setOf(ingredient.id), saver.saving, { confirming = false }, ::save)
}

@Composable internal fun CabinetIngredientDetail(ingredient: Ingredient, catalog: Catalog, state: AppState, model: MenuletViewModel,
    onDismiss: () -> Unit, onRecipe: (String) -> Unit, onEditCustom: () -> Unit) {
    val words = LocalWords.current
    var brands by rememberSaveable { mutableStateOf(false) }
    var removing by rememberSaveable { mutableStateOf(false) }
    var expanded by rememberSaveable { mutableStateOf(listOf<String>()) }
    val owned = ingredient.id in state.cabinetIngredientIDs
    val bottles = remember(state.cabinet, ingredient.id) { cabinetBrands(state.cabinet.filter { it.ingredient == ingredient.id }) }
    val low = bottles.isNotEmpty() && bottles.all { it.stock == CabinetStock.LOW }
    val saving = rememberCabinetSave(model) { removing = false }
    val removal = rememberCabinetSave(model, onDismiss)
    val covers = remember(catalog, state.cabinetIngredientIDs, ingredient.id) { Matcher(catalog).index(Pantry(state.cabinetIngredientIDs)).covering(ingredient.id)?.let(catalog::ingredient) }
    val relatedMatches = remember(catalog, state.cabinetIngredientIDs, ingredient.id) {
        Matcher(catalog).matchAll(Pantry(state.cabinetIngredientIDs)).filter { match -> match.recipe.items.any {
            ingredient.id in catalog.lineage(it.ingredient) || it.ingredient in catalog.lineage(ingredient.id)
        } }.sortedWith(compareBy<RecipeMatch> { it.missingCount }.thenBy { it.recipe.name }).distinctBy { it.recipe.cocktailID }
    }
    val groups = relatedMatches.groupBy { match -> when {
        match.canMake -> "现在就能调"
        match.missing.all { ingredient.id in catalog.lineage(it) || it in catalog.lineage(ingredient.id) } -> "有了它就能调"
        else -> "还差别的"
    } }
    CabinetEditorSurface(onDismiss) {
        Column {
            PageBar(words.ingredientName(ingredient), onDismiss) {
                if (ingredient.isCustom) IconButton(onClick = onEditCustom) { Icon(Icons.Outlined.Edit, tr("编辑材料")) }
                TextButton(onClick = { brands = true }) { Text(tr("管理品牌")) }
            }
            LazyColumn(contentPadding = PaddingValues(bottom = 24.dp)) {
                item {
                    Column(Modifier.padding(horizontal = 24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        BottleArtwork(ingredient, Modifier.fillMaxWidth().height(176.dp))
                        Text(words.ingredientName(ingredient), style = MaterialTheme.typography.headlineLarge)
                        if (ingredient.nameEn.isNotBlank() && ingredient.nameEn != words.ingredientName(ingredient)) Text(ingredient.nameEn, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        ingredient.note?.let { Text(words.content(it)) }
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            SuggestionChip({}, label = { Text((ingredient.abv?.let { "${java.text.NumberFormat.getNumberInstance(words.locale).format(it * 100)}%" } ?: words.tr("无酒精"))) })
                            SuggestionChip({}, label = { Text(ingredient.parent?.let(catalog::ingredient)?.let(words::ingredientName) ?: words.label(ingredient.kind)) })
                        }
                        if (owned) {
                            Text(bottles.joinToString(words.listSeparator) { it.name.ifBlank { words.tr("未记品牌") } }, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            ListItem(headlineContent = { Text(tr("快用完了")) }, trailingContent = {
                                Switch(low, enabled = !saving.saving, onCheckedChange = { value -> saving.submit { update { old -> old.copy(cabinet = old.cabinet.map { if (it.ingredient == ingredient.id) it.copy(isRunningLow = value) else it }) } } })
                            })
                        } else if (covers != null) Text(words.tr("你有{0}，可以直接用。", words.ingredientName(covers)))
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            if (!owned) FilledTonalButton(enabled = !saving.saving, onClick = { saving.submit { update { old -> if (ingredient.id in old.cabinetIngredientIDs) old else old.copy(cabinet = old.cabinet + CabinetItem(ingredient.id)) } } }) { Text(tr(if (covers == null) "我已经有了" else "也想备一份")) }
                            OutlinedButton(enabled = !saving.saving && state.shoppingList.none { it.ingredient == ingredient.id }, onClick = {
                                saving.submit { upsertShopping(ShoppingItemRecord(ingredient.id, name = ingredient.name.takeIf { ingredient.isCustom })) }
                            }) { Text(tr(if (state.shoppingList.any { it.ingredient == ingredient.id }) "已在清单" else "加入购物清单")) }
                        }
                    }
                }
                item { SectionHeading(tr("能用它调的酒"), modifier = Modifier.padding(horizontal = 24.dp)) }
                if (groups.isEmpty()) item { Text(tr("现有的配方里还没用到它。"), Modifier.padding(24.dp)) }
                listOf("现在就能调", "有了它就能调", "还差别的").forEach { group ->
                    val rows = groups[group].orEmpty()
                    if (rows.isNotEmpty()) {
                        item { Text(words.tr(group), Modifier.padding(horizontal = 24.dp, vertical = 8.dp), style = MaterialTheme.typography.labelLarge) }
                        items(if (group in expanded) rows else rows.take(5), key = { it.recipe.id }) { match -> RecipeRow(match.recipe, match) { onDismiss(); onRecipe(match.recipe.id) } }
                        if (rows.size > 5 && group !in expanded) item { TextButton(onClick = { expanded = expanded + group }, modifier = Modifier.padding(horizontal = 16.dp)) { Text(words.count("全部 {0} 杯", rows.size)) } }
                    }
                }
                if (owned) item { TextButton(enabled = !removal.saving, onClick = { removing = true }, modifier = Modifier.padding(16.dp)) { Text(tr("移出酒柜"), color = MaterialTheme.colorScheme.error) } }
            }
        }
    }
    if (brands) CabinetBrandEditor(ingredient, catalog, state, model) { brands = false }
    if (removing) CabinetRemovalDialog(catalog, state, setOf(ingredient.id), removal.saving, { removing = false }) {
        removal.submit { update { old -> old.copy(cabinet = old.cabinet.filterNot { it.ingredient == ingredient.id }) } }
    }
}

@Composable internal fun CabinetRemovalDialog(catalog: Catalog, state: AppState, selected: Set<String>, saving: Boolean, onDismiss: () -> Unit, onConfirm: () -> Unit) {
    val words = LocalWords.current
    val lost = remember(catalog, state.cabinetIngredientIDs, selected) { cabinetDrinksLost(catalog, state.cabinetIngredientIDs, selected) }
    AlertDialog(onDismissRequest = { if (!saving) onDismiss() }, title = { Text(words.count("拿走这 {0} 样？", selected.size)) },
        text = { Text(if (lost > 0) words.count("拿走后，能调的酒会少 {0} 杯。", lost) else words.tr("拿走后，现在能调的酒都还能调。")) },
        confirmButton = { TextButton(enabled = !saving, onClick = onConfirm) { Text(tr("拿走"), color = MaterialTheme.colorScheme.error) } },
        dismissButton = { TextButton(enabled = !saving, onClick = onDismiss) { Text(tr("留着")) } })
}
