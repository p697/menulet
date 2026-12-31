@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.ProductAnalytics
import com.ziweiliu.xiaojiudan.ProductEvent
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.coast.triedRecipe
import com.ziweiliu.xiaojiudan.ui.paint.*
import com.ziweiliu.xiaojiudan.ui.shelf.CarriedGlass

import android.content.Intent
import android.net.Uri
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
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
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.semantics.onClick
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
import com.ziweiliu.xiaojiudan.ui.coast.CoastPrint
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.launch

/**
 * A recipe, written like a page from a bartender's notebook (iOS `RecipeDetailScreen`). The first screen shows the
 * drink, what it still needs and the start of its ingredients; the method, tips, the story, drinks like it and where it
 * comes from follow. 跟着调 and 看调酒 stay pinned at the bottom.
 */
@Composable fun RecipeDetail(recipe: Recipe, catalog: Catalog, state: AppState, model: MenuletViewModel, insets: PaddingValues,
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
    val paint = rememberPaintToggle(state, model, availableCatalog, onRecipe)
    val match = remember(recipe, catalog, state.cabinet) { Matcher(catalog).match(recipe, Pantry(state.cabinetIngredientIDs)) }
    val strength = remember(recipe, catalog) { StrengthEstimator(catalog).estimate(recipe) }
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
    // The page asks for one thing: make it. One's own drink goes straight back to the counter; changing any other there is among
    // the page's quieter tools.
    val actions = @Composable { modifier: Modifier ->
        if (recipe.isPersonal && onMix != null) InkButton(tr("再调这一杯"), onMix, modifier.testTag("recipe.mix"))
        else InkButton(tr("跟着调"), { onFollow(servings) }, modifier.testTag("recipe.follow"), icon = Icons.AutoMirrored.Outlined.ArrowForward)
    }
    // The drink as paint, where there is a print to paint it on. The first page's glass comes along with its paint as it was left.
    val drink = remember(recipe, catalog) { PaintShelf.of(recipe, catalog) }
    val shared = remember { PaintStage.shared(context) }
    val stage = remember(recipe.id) { CarriedGlass.take(recipe.id) ?: if (drink != null && shared.drink?.id == recipe.id) shared else PaintStage(context.applicationContext) }
    val motion = rememberMotionAllowed()
    val arrived = remember { Animatable(if (drink == null || !motion) 1f else 0f) }
    // The first page hands its glass over just before it lands, and the words come up as it does.
    val from = remember { RecipeStand.from.takeIf { drink != null && RecipeStand.handed == recipe.id }.also { RecipeStand.from = null } }
    val landing = remember { Animatable(if (from == null) 1f else 0f) }
    LaunchedEffect(stage, drink) {
        if (drink == null) return@LaunchedEffect
        stage.show(drink, if (arrived.value > 0) PaintMotion.Entrance.Painted else PaintMotion.Entrance.Wet)
        launch { landing.animateTo(1f, tween(220, easing = LinearOutSlowInEasing)) }
        arrived.animateTo(1f, tween(240))
    }
    val scroll = rememberScrollState()
    val density = LocalDensity.current
    LaunchedEffect(scroll) { snapshotFlow { scroll.value < 60 * density.density }.collect { nearTop -> RecipeStand.isInSight = nearTop } }
    BoxWithConstraints(Modifier.fillMaxSize()) {
    val room = PaintRoom(insets, LocalLayoutDirection.current, density, constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat())
    val stand = RecipeStand.area(room, density.density)
    val fade = RecipeStand.fade(stand, room, density.density)
    // On a phone lying on its side the glass keeps its place while the recipe is read beside it.
    val beside = room.beside && drink != null
    // The sheet lies behind the page, bars included, and rides along as the page scrolls.
    if (drink != null) PaintCanvas(stage, drink, Modifier.fillMaxSize().graphicsLayer {
        if (!beside) { translationY = -scroll.value.toFloat(); alpha = if (scroll.value > fade) 0f else 1f }
    }) { shown, _ -> PaintStand.of(shown, stand, fade, 0f, density).let { from?.toward(it, landing.value) ?: it } }
    // Once the page moves, the bar is paper again and the glass goes under it.
    if (drink != null && !beside) Spacer(Modifier.fillMaxWidth().height(with(density) { room.top.toDp() } + RecipeStand.BAR.dp).graphicsLayer {
        alpha = (scroll.value / (48 * density.density)).coerceIn(0f, 1f)
    }.drawBehind { drawRect(ink.paper) })
    Column(Modifier.fillMaxSize().padding(insets)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = ink.ink) }
            Spacer(Modifier.weight(1f))
            IconButton(onClick = { model.change { toggleFavorite(recipe.id) } }) {
                Icon(if (favorite) Icons.Outlined.Favorite else Icons.Outlined.FavoriteBorder, tr(if (favorite) "取消收藏" else "收藏"), tint = if (favorite) ink.accent else ink.ink)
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
        Row(Modifier.weight(1f)) {
        Column(Modifier.weight(if (beside) RecipeStand.WORDS else 1f).fillMaxHeight().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
        Column(Modifier.widthIn(max = 720.dp).fillMaxWidth().padding(horizontal = 19.dp).graphicsLayer {
            // The glass is already in place when the page arrives; the words come in around it.
            alpha = arrived.value; translationY = (1 - arrived.value) * 8 * density.density
        }) {
            // The cabinet has a say only once there is something in it besides water and ice.
            val hasPantry = !recipe.isPersonal && match.lines.any { line -> when (val at = line.status) {
                is LineStatus.Have -> at.owned !in Catalog.stapleIDs
                is LineStatus.Substitute, is LineStatus.Uncertain -> true
                else -> false
            } }
            val status: (@Composable () -> Unit)? = if (hasPantry) { { MakeStatus(match, catalog, ::point) } } else null
            if (drink != null) PaintedHead(recipe, catalog, stage, if (beside) null else with(density) { (stand.height + 30 * density.density).toDp() }, status)
            else PrintedHead(recipe, status)
            if (versions.size > 1) VersionPicker(recipe, versions, onRecipe, Modifier.padding(top = 14.dp))
            if (stacked) actions(Modifier.fillMaxWidth().padding(top = 20.dp))
            FlowRow(Modifier.fillMaxWidth().padding(top = 14.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalArrangement = Arrangement.Center) {
                SectionName(words.tr("材料"), "Ingredients", Modifier.align(Alignment.CenterVertically))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    InkButton(words.tr("整瓶预调"), { onBatch(servings) }, kind = InkButtonKind.Quiet)
                    ServingsStepper(servings) { servings = it }
                }
            }
            HandRule(Modifier.padding(vertical = 6.dp), seed = 41, color = ink.ink.copy(alpha = .7f))
            PerDrinkNote(servings) { recipe.items.any { !it.note.isNullOrBlank() } }
            val paints = remember(recipe, catalog, drink) { drink ?: PaintDrink.of(recipe, catalog) }
            val marks = remember(match, paints) { paints?.let { PaintDrink.positions(match.lines.map { line -> line.item }, it) }.orEmpty() }
            val fullest = paints?.paints?.maxOfOrNull { it.volume } ?: 1.0
            val carts = hasPantry && match.lines.any { it.status == LineStatus.Missing }
            match.lines.forEachIndexed { index, line ->
                val mark = marks[index]
                IngredientLine(recipe, line, catalog, servings, historical?.brands?.get(line.item.ingredient), hasPantry, carts, line.item.ingredient in onList, pulses[index].value,
                    Modifier.bringIntoViewRequester(lineRequests[index]),
                    toggle = if (historical == null && line.item.ingredient !in Catalog.stapleIDs && availableCatalog[line.item.ingredient] != null)
                        { { paint(line.item.ingredient) } } else null, stroke = if (paints == null || mark == null) null else { modifier ->
                        PaintMeasure(stage.takeIf { drink != null }, paints, mark, (paints.paints[mark].volume / fullest).toFloat(), modifier)
                    }) {
                    model.change { upsertShopping(ShoppingItemRecord(line.item.ingredient, reason = ShoppingReason.forRecipes(listOf(recipe)).stored)) }
                }
            }
            if (recipe.garnish.isNotEmpty()) Text(words.tr("装饰：{0}", recipe.garnish.joinToString(words.listSeparator, transform = words::label)),
                Modifier.padding(start = if (hasPantry) 28.dp else 0.dp, top = 8.dp, bottom = 4.dp), style = type.body(15f), color = ink.inkSoft)
            measureNote(recipe.items, words)?.let { Text(it, Modifier.padding(top = 6.dp), style = type.caption(13f), color = ink.inkSoft) }
            SpecStrip(recipe, strength, Modifier.padding(top = 14.dp))
            FlowRow(Modifier.fillMaxWidth().padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally)) {
                if (recipe.isPersonal && onMix != null) {
                    InkButton(words.tr("跟着调"), { onFollow(servings) }, Modifier.testTag("recipe.follow"), InkButtonKind.Quiet, Icons.AutoMirrored.Outlined.ArrowForward)
                } else onMix?.let {
                    val tried = if (triedRecipe(recipe)) words.tr("已试调") else ""
                    InkButton(words.tr("调我的版本"), it, Modifier.testTag("recipe.mix").semantics { stateDescription = tried }, InkButtonKind.Quiet)
                }
                InkButton(words.tr("记一杯"), { onLog(servings) }, Modifier.testTag("recipe.log"), InkButtonKind.Quiet, Icons.Outlined.EditNote)
            }
            MenuSectionHeader(words.tr("做法"), "Method", Modifier.padding(top = 30.dp, bottom = 10.dp), trailing = {
                onDemonstration?.let { InkButton(words.tr("看调酒"), it, Modifier.offset(x = 12.dp), InkButtonKind.Quiet, Icons.Outlined.PlayCircleOutline) }
            })
            recipe.steps.forEachIndexed { index, step ->
                Row(Modifier.padding(vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Text("${index + 1}", Modifier.width(18.dp).alignByBaseline(), style = type.hand(26f), color = ink.inkSoft, textAlign = TextAlign.Center)
                    Text(words.recipeContent(recipe, step), Modifier.weight(1f).alignByBaseline(), style = type.body(17f).copy(lineHeight = 1.6.em), color = ink.ink)
                }
            }
            if (recipe.tips.isNotEmpty()) Tips(recipe.tips.map { words.recipeContent(recipe, it) }, Modifier.padding(top = 28.dp))
            recipe.story?.let { StoryNote(words.recipeContent(recipe, it), Modifier.padding(top = 28.dp)) }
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
        }
        if (beside) GlassTouch(recipe, stage, Modifier.weight(1 - RecipeStand.WORDS).fillMaxHeight())
        }
        if (!stacked) Box((if (beside) Modifier.fillMaxWidth(RecipeStand.WORDS) else Modifier.fillMaxWidth()).paperFade(ink), contentAlignment = Alignment.Center) {
            actions(Modifier.widthIn(max = 720.dp).fillMaxWidth().padding(start = 19.dp, end = 19.dp, top = 10.dp, bottom = 8.dp))
        }
    }
    }
    if (addingMenu) RecipeMenuPicker(historical ?: FollowSnapshots.capture(recipe, catalog), state, model, onDismiss = { addingMenu = false })
    if (linkFailure) AlertDialog(onDismissRequest = { linkFailure = false }, text = { Column { Text(tr("无法打开链接，请稍后重试。")); Text("hello@menulet.app") } }, confirmButton = { TextButton(onClick = { linkFailure = false }) { Text(tr("好")) } })
}

/** The painted page: the glass on the sheet behind, then its name (iOS `RecipeDetailScreen.painted`). */
@Composable private fun PaintedHead(recipe: Recipe, catalog: Catalog, stage: PaintStage, room: Dp?, status: (@Composable () -> Unit)?) {
    val words = LocalWords.current
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(5.dp)) {
        room?.let { GlassTouch(recipe, stage, Modifier.fillMaxWidth().height(it)) }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(11.dp)) { Names(recipe, 40f) { Modifier.alignByBaseline() } }
        PouringWords(stage, catalog) { Text(words.recipeContent(recipe, recipe.tagline), it, style = LocalInkType.current.body(15f), color = LocalInk.current.inkSoft) }
        status?.let { Box(Modifier.padding(vertical = 2.dp)) { it() } }
    }
}

/** Where a hand finds the glass on the sheet behind. */
@Composable private fun GlassTouch(recipe: Recipe, stage: PaintStage, modifier: Modifier) {
    val name = LocalWords.current.recipeName(recipe)
    Box(modifier.paintTouches(stage, null, key = recipe.id).testTag("recipe.glass").semantics { contentDescription = name; onClick { stage.finish(); true } })
}

/** The reader's own drinks and edited ones, which have no print to paint on. */
@Composable private fun PrintedHead(recipe: Recipe, status: (@Composable () -> Unit)?) {
    val words = LocalWords.current
    val height = with(LocalDensity.current) { (LocalWindowInfo.current.containerSize.height.toDp() * .32f).coerceIn(170.dp, 250.dp) }
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.dp)) {
        if (!recipe.isPersonal) Names(recipe, 36f) { Modifier }
        Box(Modifier.fillMaxWidth().height(height), contentAlignment = Alignment.Center) {
            if (!CoastPrint.supports(recipe)) PortraitLight(washColor(recipe.look.colors),
                Modifier.size(height * 230 / 270).offset(x = height * 18 / 270, y = height * 6 / 270))
            FolioDrink(recipe, Modifier.fillMaxSize())
        }
        if (recipe.isPersonal) Text(words.recipeName(recipe), Modifier.semantics { heading() }, style = LocalInkType.current.title(28f), color = LocalInk.current.ink, textAlign = TextAlign.Center)
        if (recipe.tagline.isNotEmpty()) Text(words.recipeContent(recipe, recipe.tagline), style = LocalInkType.current.body(15f), color = LocalInk.current.inkSoft, textAlign = TextAlign.Center)
        status?.invoke()
    }
}

/** The drink's name as it is printed: the English one large with the reader's own beside it, or the only one there is. */
@Composable private fun Names(recipe: Recipe, size: Float, place: @Composable () -> Modifier) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val name = words.recipeName(recipe)
    val echo = recipe.nameEn.isNotEmpty() && words.showsEnglishEcho(recipe.nameEn, name)
    val style = if (echo || words.language in InkType.latinLanguages) type.numeral(size).copy(lineHeight = 1.05.em) else type.title(30f)
    Text(if (echo) recipe.nameEn else name, place().semantics { heading() }, style = style, color = LocalInk.current.ink)
    if (echo) Text(name, place(), style = type.body(18f), color = LocalInk.current.ink)
}

/** A section's name with its small English echo, where the line under it belongs to more than the name. */
@Composable private fun SectionName(title: String, english: String, modifier: Modifier) {
    val type = LocalInkType.current
    Row(modifier.semantics(mergeDescendants = true) { heading() }, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, Modifier.alignByBaseline(), style = type.headline(), color = LocalInk.current.ink)
        if (LocalWords.current.showsEnglishEcho(english, title)) Text(english, Modifier.alignByBaseline().clearAndSetSemantics { }, style = type.english(15f), color = LocalInk.current.inkSoft)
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
    val specs = listOf(words.tr("调法") to words.label(recipe.method), words.tr("杯子") to words.label(recipe.glass), words.tr("冰") to words.label(recipe.ice),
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

/**
 * One line of the recipe: its mark once there is a cabinet to check, the name and the amount, and under them its paint, as long as
 * its measure. A missing one keeps its own cart, and every amount ends where that one does.
 */
@Composable private fun IngredientLine(recipe: Recipe, line: LineMatch, catalog: Catalog, servings: Int, brand: String?, marked: Boolean, carts: Boolean, isOnList: Boolean, pulse: Float,
    modifier: Modifier, toggle: (() -> Unit)?, stroke: (@Composable (Modifier) -> Unit)?, add: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val name = catalog[line.item.ingredient]?.let(words::ingredientName) ?: line.item.ingredient
    val amount = Serving.text(line.item.amount, servings, words.ounces, words)
    val missing = marked && line.status == LineStatus.Missing
    val note = remember(line, words, brand) { listOfNotNull(line.detailNote(recipe, catalog, words), brand) }
    val indent = if (marked) 28.dp else 0.dp
    Column(modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f).then(if (toggle != null) Modifier.clickable(role = Role.Button, onClick = toggle)
                else Modifier).heightIn(min = 48.dp).padding(vertical = 7.dp).semantics(mergeDescendants = true) {
                contentDescription = listOfNotNull(name, amount, words.tr("可省略").takeIf { line.item.optional }, words.tr("家里没有").takeIf { missing }).joinToString(words.listSeparator)
            }, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                FlowRow(Modifier.fillMaxWidth().clearAndSetSemantics { }, horizontalArrangement = Arrangement.SpaceBetween) {
                    Row(Modifier.alignByBaseline(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        if (marked) LineStatusMark(line.status, Modifier.padding(top = 3.dp).size(18.dp).scale(pulse))
                        Text(name, Modifier.alignByBaseline().weight(1f, fill = false), style = type.item(17f), color = ink.ink)
                        if (missing) Text(words.tr("家里没有"), Modifier.alignByBaseline(), style = type.caption(12f), color = ink.inkSoft)
                        if (line.item.optional) Text(words.tr("可省略"), Modifier.alignByBaseline(), style = type.caption(12f), color = ink.inkSoft)
                    }
                    Text(amount, Modifier.alignByBaseline().padding(start = 8.dp), style = type.body(16f).copy(fontFeatureSettings = "tnum"), color = ink.inkSoft, maxLines = 1, softWrap = false)
                }
                stroke?.invoke(Modifier.padding(start = indent).graphicsLayer { alpha = if (missing) .24f else 1f })
            }
            if (carts) Box(Modifier.width(54.dp), contentAlignment = Alignment.CenterEnd) {
                if (missing) { if (isOnList) HandCheck(Modifier.padding(end = 14.dp).size(18.dp).semantics { contentDescription = words.tr("已在清单") }) else ShoppingListButton(name, false, add) }
            }
        }
        note.forEach { Text(it, Modifier.padding(start = indent, bottom = 7.dp).offset(y = (if (stroke == null) -6 else -2).dp), style = type.caption(13f), color = ink.inkSoft) }
    }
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
