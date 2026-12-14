@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.ProductAnalytics
import com.ziweiliu.xiaojiudan.ProductEvent
import com.ziweiliu.xiaojiudan.ui.coast.triedRecipe

import android.content.Intent
import android.net.Uri
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.automirrored.outlined.OpenInNew
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.art.DrinkArtwork
import com.ziweiliu.xiaojiudan.ui.coast.CoastPrint
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.launch

/**
 * A recipe, written like a page from a bartender's notebook (iOS `RecipeDetailScreen`). The first screen shows the
 * drink, what it still needs and the start of its ingredients; the method, tips, the story, drinks like it and where it
 * comes from follow. 跟着调 and 看调酒 stay pinned at the bottom.
 */
@Composable fun RecipeDetail(recipe: Recipe, catalog: Catalog, state: AppState, model: MenuletViewModel,
    onBack: () -> Unit, onFollow: (Int) -> Unit, onLog: (Int) -> Unit, onEdit: () -> Unit, onRecipe: (String) -> Unit, initialServings: Int = 1, onBatch: (Int) -> Unit,
    onDemonstration: (() -> Unit)? = null, onShare: (Int) -> Unit = {}, historical: RecipeSnapshot? = null, availableCatalog: Catalog = catalog,
    onMix: (() -> Unit)? = null) {
    LaunchedEffect(Unit) { ProductAnalytics.capture(ProductEvent.RECIPE) }
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var servings by rememberSaveable(recipe.id) { mutableIntStateOf(initialServings) }
    var more by remember { mutableStateOf(false) }
    var addingMenu by rememberSaveable { mutableStateOf(false) }
    var linkFailure by remember { mutableStateOf(false) }
    val match = remember(recipe, catalog, state.cabinet) { Matcher(catalog).match(recipe, Pantry(state.cabinetIngredientIDs)) }
    val strength = remember(recipe, catalog) { StrengthEstimator(catalog).estimate(recipe) }
    val similar = remember(recipe, availableCatalog, state.cabinet, state.preferredVersions) {
        SimilarDrinks.pick(recipe, MenuBuilder(availableCatalog).menu(Pantry(state.cabinetIngredientIDs), preferred = state.preferredVersions.associate { it.cocktail to it.recipe }, includesNonAlcoholic = true).all, availableCatalog)
    }
    val onList = remember(state.shoppingList) { state.shoppingList.mapTo(mutableSetOf()) { it.ingredient } }
    val versions = remember(availableCatalog, recipe) { availableCatalog.versions(recipe.cocktailID) }
    val lineRequests = remember(match) { match.lines.map { BringIntoViewRequester() } }
    val pulses = remember(match) { match.lines.map { Animatable(1f) } }
    val favorite = recipe.id in state.favoriteRecipeIDs
    val stacked = LocalDensity.current.fontScale >= 1.5f
    fun openLink(uri: Uri, action: String = Intent.ACTION_VIEW) {
        runCatching { context.startActivity(Intent(action, uri)) }.onFailure { linkFailure = true }
    }
    /** Scrolls the ingredient list to a line and pulses its mark, so the status says what it means. */
    fun point(index: Int) = scope.launch {
        lineRequests[index].bringIntoView()
        pulses[index].animateTo(1.45f); pulses[index].animateTo(1f)
    }
    val actions = @Composable { modifier: Modifier ->
        val follow = @Composable { m: Modifier ->
            InkButton(tr("跟着调"), { onFollow(servings) }, m, if (onDemonstration == null) InkButtonKind.Primary else InkButtonKind.Secondary,
                Icons.AutoMirrored.Outlined.ArrowForward)
        }
        val watch = @Composable { m: Modifier -> onDemonstration?.let { InkButton(tr("看调酒"), it, m, icon = Icons.Outlined.PlayArrow) } }
        if (stacked) Column(modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) { follow(Modifier.fillMaxWidth()); watch(Modifier.fillMaxWidth()) }
        else Row(modifier, horizontalArrangement = Arrangement.spacedBy(12.dp)) { follow(Modifier.weight(1f)); if (onDemonstration != null) watch(Modifier.weight(1f)) }
    }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = ink.ink) }
            Spacer(Modifier.weight(1f))
            IconButton(onClick = { model.change { toggleFavorite(recipe.id) } }) {
                Icon(if (favorite) Icons.Outlined.Favorite else Icons.Outlined.FavoriteBorder, tr(if (favorite) "取消收藏" else "收藏"), tint = if (favorite) ink.accent else ink.ink)
            }
            onMix?.let {
                val tried = triedRecipe(recipe)
                val cue = if (tried) ink.accent else ink.ink
                val limit = with(LocalDensity.current) { LocalWindowInfo.current.containerSize.width.toDp() - 206.dp }
                Row(Modifier.testTag("recipe.mix").widthIn(max = limit.coerceIn(86.dp, 155.dp))
                    .heightIn(min = 48.dp).clickable(role = Role.Button, onClick = it).padding(horizontal = 5.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Icon(if (tried) Icons.Outlined.Verified else Icons.Outlined.WineBar,
                        if (tried) tr("已试调") else null, tint = cue, modifier = Modifier.size(21.dp))
                    Text(tr("去试调"), style = LocalInkType.current.item(15f), color = cue,
                        maxLines = 2, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                }
            }
            IconButton(onClick = { onShare(servings) }) { Icon(Icons.Outlined.Share, tr("分享"), tint = ink.ink) }
            Box {
                IconButton(onClick = { more = true }) { Icon(Icons.Outlined.MoreVert, tr("更多"), tint = ink.ink) }
                DropdownMenu(more, onDismissRequest = { more = false }) {
                    DropdownMenuItem(text = { Text(tr("加入酒单")) }, onClick = { more = false; addingMenu = true }, leadingIcon = { Icon(Icons.Outlined.AutoAwesome, null) })
                    DropdownMenuItem(text = { Text(tr(if (recipe.isPersonal) "编辑我的版本" else "存为我的版本")) }, onClick = { more = false; onEdit() }, leadingIcon = { Icon(Icons.Outlined.Edit, null) })
                }
            }
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 24.dp)) {
            // The drawing is 270 tall and gives way, down to 190, on a short screen so the first ingredients still show.
            val hero = with(LocalDensity.current) { (LocalWindowInfo.current.containerSize.height.toDp() * .34f).coerceIn(190.dp, 270.dp) }
            val watercolor = state.settings.artStyle == "watercolor"
            Box(Modifier.fillMaxWidth().height(hero).padding(top = 4.dp), contentAlignment = Alignment.Center) {
                // The hand-drawn style stands the drink on a wash of its own colour; watercolour brings its own bloom.
                if (!watercolor && !CoastPrint.supports(recipe)) ColorWash(washColor(recipe.look.colors), InkRandom.hash(recipe.id),
                    Modifier.size(hero * 230 / 270).offset(x = hero * 18 / 270, y = hero * 6 / 270))
                if (!watercolor && CoastPrint.supports(recipe)) FolioDrink(recipe, Modifier.fillMaxSize())
                else DrinkArtwork(recipe, Modifier.fillMaxSize(), animated = true, watercolor = watercolor)
            }
            TitleBlock(recipe, match, catalog, servings, onLog, ::point, Modifier.padding(top = 6.dp))
            if (versions.size > 1) VersionPicker(recipe, versions, onRecipe, Modifier.padding(top = 14.dp))
            if (stacked) actions(Modifier.fillMaxWidth().padding(top = 20.dp))
            SpecStrip(recipe, strength, Modifier.padding(top = 22.dp))
            MenuSectionHeader(words.tr("材料"), "Ingredients", Modifier.padding(top = 30.dp, bottom = 6.dp), trailing = {
                ServingsStepper(servings) { servings = it }
            }, below = { InkButton(words.tr("整瓶预调"), { onBatch(servings) }, Modifier.offset(x = (-12).dp), InkButtonKind.Quiet) })
            PerDrinkNote(servings) { recipe.items.any { !it.note.isNullOrBlank() } }
            match.lines.forEachIndexed { index, line ->
                IngredientLine(recipe, line, catalog, servings, historical?.brands?.get(line.item.ingredient), line.item.ingredient in onList, pulses[index].value,
                    Modifier.bringIntoViewRequester(lineRequests[index])) {
                    model.change { upsertShopping(ShoppingItemRecord(line.item.ingredient, reason = ShoppingReason.forRecipes(listOf(recipe)).stored)) }
                }
            }
            measureNote(recipe.items, words)?.let { Text(it, Modifier.padding(top = 6.dp), style = type.caption(13f), color = ink.inkSoft) }
            MenuSectionHeader(words.tr("做法"), "Method", Modifier.padding(top = 30.dp, bottom = 10.dp), trailing = {
                onDemonstration?.let { InkButton(words.tr("看调酒"), it, Modifier.offset(x = 12.dp), InkButtonKind.Quiet, Icons.Outlined.PlayCircleOutline) }
            })
            recipe.steps.forEachIndexed { index, step ->
                Row(Modifier.padding(vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Text("${index + 1}", Modifier.width(18.dp).alignByBaseline(), style = type.hand(26f), color = ink.accent, textAlign = TextAlign.Center)
                    Text(words.recipeContent(recipe, step), Modifier.weight(1f).alignByBaseline(), style = type.body(17f).copy(lineHeight = 1.6.em), color = ink.ink)
                }
            }
            if (recipe.tips.isNotEmpty()) Tips(recipe.tips.map { words.recipeContent(recipe, it) }, Modifier.padding(top = 28.dp))
            recipe.story?.let { StoryNote(words.recipeContent(recipe, it), Modifier.padding(top = 28.dp)) }
            if (similar.isNotEmpty()) {
                MenuSectionHeader(words.tr("相近的几杯"), "More like this", Modifier.padding(top = 34.dp, bottom = 4.dp))
                similar.forEach { drink -> MenuLine(drink, availableCatalog) { onRecipe(drink.id) } }
            }
            val link = recipe.sourceURL?.let(Uri::parse)?.takeIf { it.scheme in setOf("http", "https") }
            if (recipe.sourceNote != null || link != null) Column(Modifier.padding(top = 30.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(words.tr("出处"), Modifier.semantics { heading() }, style = type.caption(13f), color = ink.inkSoft)
                recipe.sourceNote?.let { Text(words.recipeContent(recipe, it), style = type.caption(13f), color = ink.inkSoft) }
                link?.let { url ->
                    Row(Modifier.clickable(role = Role.Button) { openLink(url) }.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(words.tr("查看配方来源"), style = type.caption(14f), color = ink.ink)
                        Icon(Icons.AutoMirrored.Outlined.OpenInNew, null, Modifier.size(14.dp), tint = ink.ink)
                    }
                }
            }
            if (!recipe.isPersonal) Row(Modifier.fillMaxWidth().padding(top = 24.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
                Text(words.tr("配方有不对的地方？"), style = type.caption(14f), color = ink.inkSoft)
                InkButton(words.tr("报告配方问题"), {
                    openLink(Uri.parse("mailto:hello@menulet.app?subject=" + Uri.encode(words.tr("配方问题：{0}", words.recipeName(recipe))) + "&body=" + Uri.encode(words.tr("这款配方的问题：") + "\n\n\nMenulet Android\nrecipe: ${recipe.id} · ${recipe.versionName}")), Intent.ACTION_SENDTO)
                }, kind = InkButtonKind.Quiet)
            }
            Spacer(Modifier.height(32.dp))
        }
        if (!stacked) actions(Modifier.fillMaxWidth().paperFade(ink).padding(start = 24.dp, end = 24.dp, top = 10.dp, bottom = 8.dp))
    }
    if (addingMenu) RecipeMenuPicker(historical ?: FollowSnapshots.capture(recipe, catalog), state, model, onDismiss = { addingMenu = false })
    if (linkFailure) AlertDialog(onDismissRequest = { linkFailure = false }, text = { Column { Text(tr("无法打开链接，请稍后重试。")); Text("hello@menulet.app") } }, confirmButton = { TextButton(onClick = { linkFailure = false }) { Text(tr("好")) } })
}

/** The name, what the drink still needs (a tap takes the list to that line), the English name, 记一杯 and the tagline. */
@Composable private fun TitleBlock(recipe: Recipe, match: RecipeMatch, catalog: Catalog, servings: Int, onLog: (Int) -> Unit, point: (Int) -> Unit, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val name = words.recipeName(recipe)
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        // The status beside the name while both fit on one line, under it otherwise.
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalArrangement = Arrangement.Bottom) {
            Text(name, Modifier.alignByBaseline().semantics { heading() }, style = type.title(32f), color = ink.ink)
            Box(Modifier.alignByBaseline().padding(start = 12.dp)) { MakeStatus(match, catalog, point) }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) {
                if (!name.equals(recipe.nameEn, ignoreCase = true)) Text(recipe.nameEn, style = type.english(20f), color = ink.inkSoft)
            }
            InkButton(words.tr("记一杯"), { onLog(servings) }, Modifier.offset(x = 12.dp), InkButtonKind.Quiet, Icons.Outlined.EditNote)
        }
        Text(words.recipeContent(recipe, recipe.tagline), Modifier.padding(top = 8.dp), style = type.body(17f), color = ink.ink.copy(alpha = .88f))
    }
}

/** 需确认品类 · 还差青柠 · 还差 3 样 · 替代后可调, each a link down to its line; or 材料齐了 with a tick. */
@Composable private fun MakeStatus(match: RecipeMatch, catalog: Catalog, point: (Int) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val lines = match.lines
    val uncertain = lines.indexOfFirst { it.status.needsConfirmation }
    val missing = lines.indexOfFirst { it.status == LineStatus.Missing }
    val swap = lines.indexOfFirst { it.status is LineStatus.Substitute }
    val (index, text, color) = when {
        uncertain >= 0 -> Triple(uncertain, words.tr("需确认品类"), ink.accent)
        missing >= 0 && match.missingCount == 1 -> Triple(missing, words.tr("还差{0}", lines[missing].item.ingredient.let { id -> catalog[id]?.let(words::ingredientName) ?: id }), ink.accent)
        missing >= 0 -> Triple(missing, words.count("还差 {0} 样", match.missingCount), ink.inkSoft)
        swap >= 0 -> Triple(swap, words.tr("替代后可调"), ink.inkSoft)
        else -> Triple(-1, words.tr("材料齐了"), ink.ink)
    }
    if (index < 0) Row(Modifier.semantics(mergeDescendants = true) { }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
        HandCheck(Modifier.size(15.dp))
        Text(text, style = type.caption(15f), color = color)
    } else Row(Modifier.clickable(role = Role.Button, onClickLabel = words.tr("查看材料")) { point(index) }.padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(text, style = type.item(16f), color = color)
        Icon(Icons.Outlined.ArrowDownward, null, Modifier.size(12.dp), tint = color)
    }
}

@Composable private fun VersionPicker(recipe: Recipe, versions: List<Recipe>, onRecipe: (String) -> Unit, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        Row(Modifier.clickable(role = Role.DropdownList) { open = true }.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(words.tr(recipe.versionName), style = LocalInkType.current.item(17f), color = ink.ink)
            Icon(Icons.Outlined.ExpandMore, null, Modifier.size(18.dp), tint = ink.ink)
        }
        DropdownMenu(open, onDismissRequest = { open = false }) {
            versions.forEach { version ->
                DropdownMenuItem(text = { Text(words.tr(version.versionName)) }, onClick = { open = false; if (version.id != recipe.id) onRecipe(version.id) },
                    leadingIcon = { Icon(if (version.id == recipe.id) Icons.Outlined.Check else Icons.Outlined.LocalBar, null) })
            }
        }
    }
}

/**
 * Method · glass · ice · strength, like the spec line on a menu. Chinese labels four short columns; other languages
 * write the values on one line, and on two where one does not fit.
 */
@Composable private fun SpecStrip(recipe: Recipe, strength: Strength, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val free = recipe.isNonAlcoholic && strength.isKnown && strength.abv == 0.0
    val strengthLabel = words.tr("酒精度")
    val estimate = if (free) words.tr("无酒精") else strength.text(words)
    val specs = listOf(words.tr("做法") to words.label(recipe.method), words.tr("杯子") to words.label(recipe.glass), words.tr("冰") to words.label(recipe.ice),
        strengthLabel to if (!strength.isKnown && words.isChinese) estimate.removePrefix(strengthLabel) else estimate)
    Column(modifier.fillMaxWidth().semantics(mergeDescendants = true) {
        contentDescription = specs.joinToString(words.listSeparator) { "${it.first} ${it.second}" }
    }) {
        HandRule(seed = 51, color = ink.inkFaint)
        Box(Modifier.fillMaxWidth().padding(vertical = 12.dp).clearAndSetSemantics { }) {
            if (words.isChinese && LocalDensity.current.fontScale < 1.5f) Row(verticalAlignment = Alignment.CenterVertically) {
                specs.forEachIndexed { index, (label, value) ->
                    if (index > 0) Spacer(Modifier.width(2.dp).height(30.dp).inkStroke(Pen(1f, .4f, 46f, 4f, 0f, .2f), 7, ink.inkFaint) { (w, h) ->
                        listOf(InkShapes.line(Offset(w / 2, 0f), Offset(w / 2, h)))
                    })
                    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(label, style = type.caption(12.5f), color = ink.inkSoft)
                        Text(value, style = type.item(16f), color = ink.ink, textAlign = TextAlign.Center)
                    }
                }
            } else {
                val values = specs.take(3).map { it.second } + if (free) specs[3].second else strength.text(words, labeled = true)
                val style = type.item(16f)
                val measurer = rememberTextMeasurer()
                BoxWithConstraints(Modifier.fillMaxWidth()) {
                    val one = values.joinToString("  ·  ")
                    val fits = remember(one, style, constraints.maxWidth) {
                        measurer.measure(one, style, maxLines = 1, softWrap = false, constraints = Constraints()).size.width <= constraints.maxWidth
                    }
                    val lines = if (fits) listOf(one) else listOf(values.take(2).joinToString("  ·  "), values.drop(2).joinToString("  ·  "))
                    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        lines.forEach { Text(it, style = style, color = ink.ink, textAlign = TextAlign.Center) }
                    }
                }
            }
        }
        HandRule(seed = 52, color = ink.inkFaint)
    }
}

/** − 2 杯 +, each sign in a faint pen ring. */
@Composable private fun ServingsStepper(servings: Int, set: (Int) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    @Composable fun sign(icon: androidx.compose.ui.graphics.vector.ImageVector, enabled: Boolean, onClick: () -> Unit) {
        Box(Modifier.size(36.dp, 44.dp).clickable(enabled, role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) {
            HandRing(Modifier.size(28.dp), ink.ink.copy(alpha = if (enabled) .55f else .2f))
            Icon(icon, null, Modifier.size(13.dp), tint = ink.ink.copy(alpha = if (enabled) 1f else .3f))
        }
    }
    val count = words.count("{0} 杯", servings)
    Row(Modifier.semantics(mergeDescendants = true) { contentDescription = words.tr("份数"); stateDescription = count }, verticalAlignment = Alignment.CenterVertically) {
        sign(Icons.Outlined.Remove, servings > 1) { set(servings - 1) }
        Text(count, Modifier.widthIn(min = 44.dp), style = LocalInkType.current.item(16f), color = ink.ink, textAlign = TextAlign.Center)
        sign(Icons.Outlined.Add, servings < 100) { set(servings + 1) }
    }
}

/** One line of the recipe: mark, name, dotted leader and amount; a missing one keeps its own cart button. */
@Composable private fun IngredientLine(recipe: Recipe, line: LineMatch, catalog: Catalog, servings: Int, brand: String?, isOnList: Boolean, pulse: Float,
    modifier: Modifier, add: () -> Unit) {
    val words = LocalWords.current
    val name = catalog[line.item.ingredient]?.let(words::ingredientName) ?: line.item.ingredient
    val missing = line.status == LineStatus.Missing
    val note = remember(line, words) { line.detailNote(recipe, catalog, words) }
    InkMeasureLine(name, Serving.text(line.item.amount, servings, words.ounces, words), line.status, line.item.optional, listOfNotNull(note, brand),
        modifier, pulse = pulse) { if (missing) ShoppingListButton(name, isOnList, add, Modifier.padding(start = 6.dp)) }
}

/** "1 抖 ≈ 0.8 ml · 1 吧勺 ≈ 5 ml": the bar's own measures in the units the rest is read in, when the recipe uses them. */
private fun measureNote(items: List<RecipeItem>, words: L10n): String? = listOf(AmountUnit.dash, AmountUnit.barspoon)
    .filter { unit -> items.any { it.amount.unit == unit } }
    .takeIf { it.isNotEmpty() }
    ?.joinToString(" · ") { unit ->
        val one = Amount(1.0, unit)
        "\u2068" + Serving.text(one, 1, words.ounces, words) + " ≈ " + Serving.volume(one.millilitres ?: 0.0, words.ounces, words) + "\u2069"
    }

/** Tips on a slightly deeper slip of paper, set a touch askew. */
@Composable private fun Tips(tips: List<String>, modifier: Modifier) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(modifier.fillMaxWidth().drawBehind {
        rotate(-.6f) { drawRoundRect(ink.paperShade, cornerRadius = androidx.compose.ui.geometry.CornerRadius(3.dp.toPx())) }
    }.padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(Modifier.semantics(mergeDescendants = true) { heading() }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Icon(Icons.Outlined.Edit, null, Modifier.size(15.dp), tint = ink.ink)
            Text(LocalWords.current.tr("小贴士"), style = type.item(17f), color = ink.ink)
        }
        tips.forEach { tip ->
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("—", Modifier.alignByBaseline(), style = type.body(15f), color = ink.inkSoft)
                Text(tip, Modifier.alignByBaseline(), style = type.body(15.5f), color = ink.ink.copy(alpha = .85f))
            }
        }
    }
}

/** The drink's back-story, set like a quotation in the margin. */
@Composable private fun StoryNote(text: String, modifier: Modifier) {
    val ink = LocalInk.current
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("“", Modifier.offset(y = (-8).dp).clearAndSetSemantics { }, style = TextStyle(fontFamily = LocalInkType.current.english().fontFamily, fontSize = 44.sp),
            color = ink.inkFaint)
        Text(text, style = LocalInkType.current.body(15f).copy(lineHeight = 1.65.em), color = ink.inkSoft)
    }
}
