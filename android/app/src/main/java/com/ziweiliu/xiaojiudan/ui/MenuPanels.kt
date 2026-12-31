@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.MenuStickerArtwork
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
import androidx.compose.ui.platform.testTag
import androidx.compose.foundation.selection.toggleable
import androidx.compose.ui.semantics.Role
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonPrimitive
import java.time.*
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@Composable internal fun MenuDesignPanel(menu: DrinkMenu, ownsPlus: Boolean, change: ((DrinkMenu) -> DrinkMenu) -> Unit) {
    val words = LocalWords.current
    val design = menu.designOptions
    LazyColumn(Modifier.heightIn(max = 620.dp), contentPadding = PaddingValues(horizontal = 24.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item { Text(tr("样式与纸张"), style = MaterialTheme.typography.headlineMedium) }
        item { FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { PaintedStyles.choices.forEach { template ->
            StudioChoice(words.tr(template.sourceName), menu.shownPosterStyle == template, { PlusMark(template, ownsPlus, Modifier.padding(start = 5.dp)) }) { change { it.withPosterStyle(template) } }
        } } }
        item { FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { MenuPaper.entries.forEach { paper ->
            StudioChoice(words.tr(paper.sourceName), menu.selectedPaper == paper) { change { it.withPaper(paper) } }
        } } }
        item { MenuSwitch("显示标题", design.showsTitle) { checked -> change { it.copy(design = it.designOptions.copy(showsTitle = checked)) } } }
        item { MenuSwitch("显示描述", menu.showsDescriptions) { checked -> change { it.copy(showsDescriptions = checked) } } }
        item { MenuSwitch("显示用量", menu.showsMeasures) { checked -> change { it.copy(showsMeasures = checked) } } }
        item { MenuSwitch("显示酒精度", design.showsStrength) { checked -> change { it.copy(design = it.designOptions.copy(showsStrength = checked)) } } }
        item { MenuValueSlider("字号", design.textScale, .9f..1.2f) { value -> change { it.copy(design = it.designOptions.copy(textScale = value)) } } }
        item { MenuValueSlider("间距", design.spacing, .8f..1.3f) { value -> change { it.copy(design = it.designOptions.copy(spacing = value)) } } }
        if (menu.shownPosterStyle == MenuPosterStyle.signatureList) item {
            Text(tr("插画位置"), style = MaterialTheme.typography.titleMedium)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { listOf("alternating" to "交错", "left" to "左侧", "right" to "右侧").forEach { (value, source) ->
                StudioChoice(words.tr(source), design.layout == value) { change { it.copy(design = it.designOptions.copy(layout = value)) } }
            } }
        }
        item { MenuSwitch("长图", design.longImage) { checked -> change { it.copy(design = it.designOptions.copy(longImage = checked)) } } }
        if (!design.longImage && menu.drinks.isNotEmpty()) item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(tr("页数"), Modifier.weight(1f))
                TextButton(onClick = { change { it.copy(design = it.designOptions.copy(pageCount = null)) } }) { Text(tr("自动")) }
                val count = design.pageCount ?: MenuArtworkPlanning.recommendedPageCount(menu)
                IconButton(enabled = count > 1, onClick = { change { it.copy(design = it.designOptions.copy(pageCount = count - 1)) } }) { Icon(Icons.Outlined.Remove, tr("减少页数")) }
                Text(count.toString())
                IconButton(enabled = count < menu.drinks.size, onClick = { change { it.copy(design = it.designOptions.copy(pageCount = count + 1)) } }) { Icon(Icons.Outlined.Add, tr("增加页数")) }
            }
        }
    }
}

@Composable internal fun MenuValueSlider(source: String, current: Double, range: ClosedFloatingPointRange<Float>, onCommit: (Double) -> Unit) {
    var value by remember(current) { mutableFloatStateOf(current.toFloat().coerceIn(range)) }
    Column {
        Row { Text(tr(source), Modifier.weight(1f)); Text("${(value * 100).toInt()}%", color = MaterialTheme.colorScheme.onSurfaceVariant) }
        Slider(value, { value = it }, valueRange = range, colors = inkSliderColors(), onValueChangeFinished = {
            // Float endpoints such as 1.2f exceed the persisted Double bounds when widened directly.
            onCommit(value.toString().toDouble().coerceIn(range.start.toString().toDouble(), range.endInclusive.toString().toDouble()))
        })
    }
}
@Composable private fun MenuSwitch(source: String, value: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) { Text(tr(source), Modifier.weight(1f), style = LocalInkType.current.item(17f)); Switch(value, onChange, colors = inkSwitchColors()) }
}

@Composable internal fun MenuTitlePanel(menu: DrinkMenu, words: L10n, save: (String, String, JsonElement?, String) -> Unit) {
    var title by rememberSaveable(menu.id) { mutableStateOf(menu.title) }
    var subtitle by rememberSaveable(menu.id) { mutableStateOf(menu.subtitle) }
    var caption by rememberSaveable(menu.id) { mutableStateOf(menu.designOptions.caption) }
    var hasDate by rememberSaveable(menu.id) { mutableStateOf(menu.date != null) }
    var date by rememberSaveable(menu.id) { mutableStateOf((menu.date?.let { DrinkMenu.instant(it).atZone(ZoneId.systemDefault()).toLocalDate() } ?: LocalDate.now()).toString()) }
    var showDate by remember { mutableStateOf(false) }
    val context = LocalContext.current
    val configuration = LocalConfiguration.current
    LazyColumn(Modifier.heightIn(max = 600.dp), contentPadding = PaddingValues(24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        item { Text(tr("编辑标题"), style = MaterialTheme.typography.headlineMedium) }
        item { OutlinedTextField(title, { title = it.take(120) }, label = { Text(tr("酒单名称")) }, modifier = Modifier.fillMaxWidth()) }
        item { OutlinedTextField(subtitle, { subtitle = it.take(500) }, label = { Text(tr("副标题")) }, modifier = Modifier.fillMaxWidth()) }
        item { OutlinedTextField(caption, { caption = it.take(200) }, label = { Text(tr("页脚文字")) }, modifier = Modifier.fillMaxWidth()) }
        item { MenuSwitch("显示日期", hasDate) { hasDate = it } }
        if (hasDate) item { OutlinedButton(onClick = { showDate = true }) { Icon(Icons.Outlined.CalendarMonth, null); Spacer(Modifier.width(8.dp)); Text(LocalDate.parse(date).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(words.locale))) } }
        item { Button(onClick = { save(title.trim(), subtitle.trim(), if (!hasDate) null else JsonPrimitive(LocalDate.parse(date).atStartOfDay(ZoneId.systemDefault()).toInstant().toString()), caption.trim()) }, modifier = Modifier.fillMaxWidth()) { Text(tr("保存")) } }
    }
    if (showDate) {
        val state = rememberDatePickerState(LocalDate.parse(date).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli())
        DatePickerDialog(onDismissRequest = { showDate = false }, confirmButton = { TextButton(onClick = { state.selectedDateMillis?.let { date = Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate().toString() }; showDate = false }) { Text(tr("确定")) } }, dismissButton = { TextButton(onClick = { showDate = false }) { Text(tr("取消")) } }) {
            CompositionLocalProvider(LocalContext provides context, LocalConfiguration provides configuration) { DatePicker(state) }
        }
    }
}

/** Save only confirmed choices, in order, with a snapshot of the pantry that made them possible. */
internal fun readyMenu(
    choices: List<Recipe>, selected: List<String>, catalog: Catalog, owned: Set<String>, words: L10n,
): DrinkMenu? {
    val byID = choices.associateBy(Recipe::id)
    val drinks = selected.distinct().mapNotNull(byID::get)
    if (drinks.size !in 1..100) return null
    val initial = DrinkMenu.create(words.tr("今晚的酒单")).copy(
        usesIngredients = true, ingredients = (owned + Catalog.stapleIDs).sorted().mapNotNull(catalog::ingredient),
    )
    return drinks.fold(initial) { menu, recipe -> menu.adding(recipe, catalog) }
}

@Composable internal fun ReadyMenuPicker(
    choices: List<Recipe>, catalog: Catalog, owned: Set<String>, onCancel: () -> Unit, onCreate: (DrinkMenu) -> Unit,
) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    var selected by rememberSaveable { mutableStateOf(listOfNotNull(choices.singleOrNull()?.id)) }
    val draft = remember(choices, selected, catalog, owned, words) { readyMenu(choices, selected, catalog, owned, words) }
    ModalBottomSheet(onDismissRequest = onCancel, containerColor = ink.paper, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 19.dp, vertical = 8.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(words.tr("挑几杯喜欢的"), Modifier.weight(1f), style = type.title(23f), color = ink.ink)
                IconButton(onCancel) { Icon(Icons.Outlined.Close, words.tr("取消"), tint = ink.inkSoft) }
            }
            LazyColumn(Modifier.weight(1f, fill = false)) {
                items(choices, key = Recipe::id) { recipe ->
                    val chosen = recipe.id in selected
                    Row(Modifier.fillMaxWidth().heightIn(min = 72.dp)
                        .toggleable(chosen, enabled = chosen || selected.size < 100, role = Role.Checkbox) {
                            selected = if (it) selected + recipe.id else selected - recipe.id
                        }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        FolioDrink(recipe, Modifier.size(57.dp), small = true)
                        Column(Modifier.weight(1f)) {
                            Text(words.recipeName(recipe), style = type.item(18f), color = ink.ink)
                            Text(words.recipeContent(recipe, recipe.versionName), style = type.caption(14f), color = ink.inkSoft)
                        }
                        if (chosen) HandCheck(Modifier.padding(end = 13.dp).size(20.dp), ink.accent)
                    }
                }
            }
            InkButton(words.tr("制作酒单（{0}）", draft?.drinks?.size ?: 0), { draft?.let(onCreate) },
                Modifier.fillMaxWidth().padding(vertical = 10.dp).testTag("colours.confirm-menu"), enabled = draft != null)
        }
    }
}

@Composable internal fun MenuDrinksPanel(menu: DrinkMenu, catalog: Catalog, change: ((DrinkMenu) -> DrinkMenu) -> Unit, onEdit: (String) -> Unit, onIngredients: () -> Unit) {
    val words = LocalWords.current
    var query by rememberSaveable { mutableStateOf("") }
    var versions by rememberSaveable { mutableStateOf(false) }
    val candidates = remember(menu, catalog, words, versions) { if (versions) catalog.recipes else menu.candidates(catalog, words).map { it.recipe } }
    val filtered = remember(candidates, query, words) { candidates.filter { query.isBlank() || words.recipeName(it).contains(query, true) || it.nameEn.contains(query, true) || it.items.any { item -> catalog.ingredient(item.ingredient)?.let(words::ingredientName)?.contains(query, true) == true } } }
    LazyColumn(Modifier.heightIn(max = 640.dp), contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp)) {
        item { Text(tr("管理酒款"), style = MaterialTheme.typography.headlineMedium); TextButton(onClick = onIngredients) { Text(tr("按材料选酒")) } }
        itemsIndexed(menu.drinks, key = { _, it -> "selected-" + it.id }) { index, drink ->
            ListItem(headlineContent = { Text(menu.designOptions.copyFor(drink.id)?.name ?: words.recipeName(drink.snapshot.recipe)) }, modifier = Modifier.clickable { onEdit(drink.id) },
                supportingContent = { Text(words.recipeContent(drink.snapshot.recipe, drink.snapshot.recipe.versionName)) }, trailingContent = {
                    Row {
                        IconButton(enabled = index > 0, onClick = { change { current ->
                            val list = current.drinks.toMutableList(); val from = list.indexOfFirst { it.id == drink.id }; if (from > 0) { val item = list.removeAt(from); list.add(from - 1, item) }; current.copy(drinks = list)
                        } }) { Icon(Icons.Outlined.ArrowUpward, tr("上移")) }
                        IconButton(enabled = index < menu.drinks.lastIndex, onClick = { change { current ->
                            val list = current.drinks.toMutableList(); val from = list.indexOfFirst { it.id == drink.id }; if (from >= 0 && from < list.lastIndex) { val item = list.removeAt(from); list.add(from + 1, item) }; current.copy(drinks = list)
                        } }) { Icon(Icons.Outlined.ArrowDownward, tr("下移")) }
                        IconButton(onClick = { change { it.copy(drinks = it.drinks.filterNot { item -> item.id == drink.id }, design = it.designOptions.copy(text = it.designOptions.text.filterKeys { id -> !id.equals(drink.id, true) })) } }) { Icon(Icons.Outlined.Close, tr("移除")) }
                    }
                }, colors = ListItemDefaults.colors(containerColor = MaterialTheme.colorScheme.surface))
        }
        item { HorizontalDivider(Modifier.padding(vertical = 12.dp)); OutlinedTextField(query, { query = it }, label = { Text(tr("搜索配方")) }, modifier = Modifier.fillMaxWidth()); MenuSwitch("全部版本", versions) { versions = it } }
        items(filtered, key = { "candidate-" + it.id }) { recipe ->
            val selected = menu.drinks.any { it.snapshot.recipe.id == recipe.id }
            ListItem(headlineContent = { Text(words.recipeName(recipe)) }, supportingContent = { Text(words.recipeContent(recipe, recipe.versionName)) }, trailingContent = {
                Checkbox(selected, { add -> change { current -> if (add) current.adding(recipe, catalog) else current.copy(drinks = current.drinks.filterNot { it.snapshot.recipe.id == recipe.id }) } }, enabled = selected || menu.drinks.size < 100)
            }, colors = ListItemDefaults.colors(containerColor = MaterialTheme.colorScheme.surface))
        }
    }
}

@Composable internal fun MenuCopyPanel(menu: DrinkMenu, drink: MenuDrink, change: ((DrinkMenu) -> DrinkMenu) -> Unit, onRecipe: () -> Unit) {
    val words = LocalWords.current
    val original = menu.designOptions.copyFor(drink.id)
    var name by rememberSaveable(drink.id) { mutableStateOf(original?.name ?: words.recipeName(drink.snapshot.recipe)) }
    var note by rememberSaveable(drink.id) { mutableStateOf(original?.note ?: words.recipeContent(drink.snapshot.recipe, drink.snapshot.recipe.tagline)) }
    var side by rememberSaveable(drink.id) { mutableStateOf(original?.illustrationOnRight) }
    LazyColumn(Modifier.heightIn(max = 600.dp), contentPadding = PaddingValues(24.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        item { Text(tr("这杯酒怎么写"), style = MaterialTheme.typography.headlineMedium) }
        item { OutlinedTextField(name, { name = it.take(120) }, label = { Text(tr("展示名称")) }, modifier = Modifier.fillMaxWidth()) }
        item { OutlinedTextField(note, { note = it.take(500) }, label = { Text(tr("描述")) }, minLines = 3, modifier = Modifier.fillMaxWidth()) }
        item { FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { listOf(null to "自动", false to "左侧", true to "右侧").forEach { (value, title) -> StudioChoice(words.tr(title), side == value) { side = value } } } }
        item { Button(onClick = { change { current -> current.copy(design = current.designOptions.copy(text = current.designOptions.text + (drink.id to MenuDesign.Copy(name.trim().ifBlank { null }, note.trim(), side)))) } }, modifier = Modifier.fillMaxWidth()) { Text(tr("保存")) } }
        item { TextButton(onClick = { name = words.recipeName(drink.snapshot.recipe); note = words.recipeContent(drink.snapshot.recipe, drink.snapshot.recipe.tagline); side = null; change { current -> current.copy(design = current.designOptions.copy(text = current.designOptions.text.filterKeys { !it.equals(drink.id, true) })) } }) { Text(tr("恢复默认文案")) } }
        item { TextButton(onClick = onRecipe) { Text(tr("查看配方")) } }
    }
}

@Composable internal fun MenuIngredientsPanel(menu: DrinkMenu, catalog: Catalog, cabinet: Set<String>, change: ((DrinkMenu) -> DrinkMenu) -> Unit) {
    val words = LocalWords.current
    var query by rememberSaveable { mutableStateOf("") }
    LazyColumn(Modifier.heightIn(max = 620.dp), contentPadding = PaddingValues(24.dp)) {
        item { Text(tr("按材料选酒"), style = MaterialTheme.typography.headlineMedium); MenuSwitch("优先推荐这些材料能调的酒", menu.usesIngredients) { checked -> change { it.copy(usesIngredients = checked) } } }
        item { TextButton(onClick = { change { it.copy(usesIngredients = true, ingredients = cabinet.mapNotNull(catalog::ingredient)) } }) { Text(tr("使用我的酒柜")) } }
        item { OutlinedTextField(query, { query = it }, label = { Text(tr("搜索材料")) }, modifier = Modifier.fillMaxWidth()) }
        items(catalog.ingredients.values.filter { query.isBlank() || words.ingredientName(it).contains(query, true) }, key = { it.id }) { ingredient ->
            ListItem(headlineContent = { Text(words.ingredientName(ingredient)) }, trailingContent = { Checkbox(ingredient.id in menu.ingredientIDs, { add -> change { current -> current.copy(ingredients = if (add) (current.ingredients + ingredient).distinctBy { it.id } else current.ingredients.filterNot { it.id == ingredient.id }) } }) }, colors = ListItemDefaults.colors(containerColor = MaterialTheme.colorScheme.surface))
        }
    }
}

@Composable internal fun MenuStickersPanel(menu: DrinkMenu, catalog: Catalog, page: Int, change: ((DrinkMenu) -> DrinkMenu) -> Unit) {
    val words = LocalWords.current
    var selected by rememberSaveable(menu.id) { mutableStateOf<String?>(null) }
    val stickers = MenuArtworkPlanning.stickers(menu, catalog, words)
    val current = stickers.firstOrNull { it.id == selected }
    fun update(block: (MenuDesign.Sticker) -> MenuDesign.Sticker) { val id = selected; change { value -> value.copy(design = value.designOptions.copy(stickers = value.designOptions.stickers.orEmpty().map { if (it.id == id) block(it) else it })) } }
    LazyColumn(Modifier.heightIn(max = 640.dp), contentPadding = PaddingValues(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item { Text(tr("贴纸"), style = MaterialTheme.typography.headlineMedium) }
        item { Row { TextButton(enabled = menu.drinks.isNotEmpty(), onClick = { change { it.copy(design = it.designOptions.copy(stickers = MenuArtworkPlanning.arrangeStickers(it, catalog, words))) } }) { Text(tr("自动搭配")) }; TextButton(onClick = { change { it.copy(design = it.designOptions.copy(stickers = emptyList())) }; selected = null }) { Text(tr("清除贴纸")) } } }
        items(MenuStickerAsset.entries.chunked(4)) { row -> Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) { row.forEach { asset ->
            Column(Modifier.weight(1f).clickable(enabled = menu.drinks.isNotEmpty() && stickers.size < MenuDesign.maximumStickers) {
                val sticker = MenuArtworkPlanning.newSticker(asset, page, stickers.count { it.page == page }); selected = sticker.id
                change { it.copy(design = it.designOptions.copy(stickers = it.designOptions.stickers.orEmpty() + sticker)) }
            }, horizontalAlignment = Alignment.CenterHorizontally) { MenuStickerArtwork(asset.name, Modifier.size(56.dp)); Text(words.tr(asset.sourceName), style = MaterialTheme.typography.labelSmall) }
        } } }
        if (stickers.isNotEmpty()) item { Text(tr("已添加的贴纸"), style = MaterialTheme.typography.titleMedium); FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { stickers.forEachIndexed { index, sticker ->
            StudioChoice("${index + 1} · ${words.tr(MenuStickerAsset.fromID(sticker.asset)?.sourceName.orEmpty())}", selected == sticker.id) { selected = sticker.id }
        } } }
        if (current != null) {
            item { MenuValueSlider("水平位置", current.x, 0f..1f) { v -> update { it.copy(x = v) } } }
            item { MenuValueSlider("垂直位置", current.y, 0f..1f) { v -> update { it.copy(y = v) } } }
            item { MenuValueSlider("大小", current.size, .08f..0.5f) { v -> update { it.copy(size = v) } } }
            item {
                var rotation by remember(current.rotation) { mutableFloatStateOf(current.rotation.toFloat()) }
                Text(tr("旋转") + " · ${rotation.toInt()}°")
                Slider(rotation, { rotation = it }, valueRange = -180f..180f, colors = inkSliderColors(), onValueChangeFinished = { update { it.copy(rotation = rotation.toDouble()) } })
            }
            item { Row(verticalAlignment = Alignment.CenterVertically) {
                Text(words.tr("第 {0} 页", current.page + 1), Modifier.weight(1f))
                IconButton(enabled = current.page > 0, onClick = { update { it.copy(page = current.page - 1) } }) { Icon(Icons.Outlined.ChevronLeft, tr("上一页")) }
                IconButton(enabled = current.page < MenuArtworkPlanning.pages(menu, catalog, words).lastIndex, onClick = { update { it.copy(page = current.page + 1) } }) { Icon(Icons.Outlined.ChevronRight, tr("下一页")) }
            } }
            item { TextButton(onClick = { val id = current.id; change { it.copy(design = it.designOptions.copy(stickers = it.designOptions.stickers.orEmpty().filterNot { sticker -> sticker.id == id })) }; selected = null }) { Text(tr("删除贴纸"), color = MaterialTheme.colorScheme.error) } }
        }
    }
}

/** Quiet paper choices shared by the studio's panels (iOS `StudioChoice`): vermilion edged when chosen. */
@Composable internal fun StudioChoice(title: String, selected: Boolean, mark: (@Composable () -> Unit)? = null, onClick: () -> Unit) {
    val ink = LocalInk.current
    val shape = androidx.compose.foundation.shape.RoundedCornerShape(5.dp)
    Box(Modifier.heightIn(min = 42.dp).background(if (selected) ink.accent.copy(alpha = .065f) else ink.paper.copy(alpha = .4f), shape)
        .border(.7.dp, if (selected) ink.accent.copy(alpha = .65f) else ink.inkFaint.copy(alpha = .35f), shape)
        .clickable(role = androidx.compose.ui.semantics.Role.RadioButton, onClick = onClick)
        .semantics { this.selected = selected }.padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = LocalInkType.current.caption(14f), color = if (selected) ink.accent else ink.inkSoft)
            mark?.invoke()
        }
    }
}

@Composable internal fun inkSwitchColors() = LocalInk.current.let { ink -> SwitchDefaults.colors(checkedTrackColor = ink.accent, checkedThumbColor = ink.shine) }
@Composable internal fun inkSliderColors() = LocalInk.current.let { ink -> SliderDefaults.colors(thumbColor = ink.accent, activeTrackColor = ink.accent, inactiveTrackColor = ink.inkFaint.copy(alpha = .45f)) }
