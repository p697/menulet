package com.ziweiliu.xiaojiudan.ui.shelf

import android.view.HapticFeedbackConstants
import android.view.accessibility.AccessibilityManager
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.*
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.*
import com.ziweiliu.xiaojiudan.ui.paint.PaintShelf
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** Where the card leads. */
internal class ColourWays(
    val recipe: (String) -> Unit, val counter: () -> Unit, val search: () -> Unit, val journal: () -> Unit, val volume: () -> Unit,
    val album: () -> Unit, val settings: () -> Unit, val bringList: () -> Unit, val menu: (DrinkMenu) -> Unit,
)

/** A glass on its way from the card to its recipe: the drop that ran over the page draws back into it there. */
internal object CarriedGlass {
    private var stage: PaintStage? = null
    fun hand(over: PaintStage) { stage = over }
    /** Taken once, and only by the page it was meant for. */
    fun take(recipe: String): PaintStage? = stage.also { stage = null }?.takeIf { it.drink?.id == recipe }
}

private const val HEAD = 64f
/** What the card leaves free under it when nothing stands there. */
private const val FOOT = 10f

/**
 * "色谱" (iOS `ColourScreen`): every drink as a drop of its own colour, on one sheet, with the shelf at home as a paintbox under
 * it. Slide a finger over the sheet to read the names, lift it and that colour runs until it is the drink's page; slide off to
 * leave it. In another light every drop keeps its row and its column, and what the light has nothing to say about dries.
 */
@Composable internal fun ColourScreen(menu: HomeMenu, catalog: Catalog, state: AppState, model: MenuletViewModel, had: Set<String>, insets: PaddingValues, ways: ColourWays) {
    val context = LocalContext.current
    val density = LocalDensity.current
    val words = LocalWords.current
    val reading = remember { context.getSystemService(AccessibilityManager::class.java)?.isTouchExplorationEnabled == true }
    val lights = remember(menu, catalog, had, state.favorites) { ColourLights(menu.ready, menu.drinks.map { it.recipe }, state.favoriteRecipeIDs.mapNotNull(catalog::recipe), had) }
    var light by rememberSaveable { mutableStateOf(ColourLight.All) }
    var shelving by rememberSaveable { mutableStateOf(false) }
    if (light == ColourLight.Creations && lights.count(light) == 0) light = ColourLight.All
    val host = rememberShelfHost(catalog, state, menu, model, ways.bringList)
    val shelf = rememberShelfState()
    fun turn(to: ColourLight) { light = to; shelving = false }
    fun open() { light = ColourLight.Ready; shelving = true }
    fun close() { shelving = false; shelf.stocked = emptyList(); shelf.pointed = null; shelf.leaveSearch(); host.actions.closePhoto() }
    BackHandler(shelving, ::close)

    var selecting by rememberSaveable { mutableStateOf(false) }
    if (selecting) ReadyMenuPicker(lights.shown(ColourLight.Ready), catalog, state.cabinetIngredientIDs, { selecting = false }) { selecting = false; ways.menu(it) }
    val more = @Composable { dismiss: () -> Unit ->
        for (item in listOf(ColourLight.Mine, ColourLight.Liked, ColourLight.Creations, ColourLight.Zero)) {
            val count = lights.count(item)
            if (count > 0 || item == ColourLight.Mine || item == ColourLight.Liked)
                PaperMenuItem(words.tr(item.title), "colours.light." + item.name, note = count.toString(), isOn = light == item) { dismiss(); turn(item) }
        }
        HandRule(Modifier.padding(horizontal = 18.dp, vertical = 4.dp), color = LocalInk.current.inkFaint)
        if (lights.count(ColourLight.Ready) > 0) PaperMenuItem(words.tr("制作酒单"), "colours.create-menu") { dismiss(); selecting = true }
        PaperMenuItem(words.tr("个人配方"), "colours.volume") { dismiss(); ways.volume() }
        PaperMenuItem(words.tr("鸡尾酒画册"), "colours.album") { dismiss(); ways.album() }
        PaperMenuItem(words.tr("设置"), "colours.settings") { dismiss(); ways.settings() }
    }
    val heading = @Composable { recipe: Recipe? -> ColourHeading(recipe, light, lights, shelving, ways.search, more, ::turn) }
    val ledge = @Composable { modifier: Modifier, slide: ((ShelfSlide) -> Unit)? -> CardLedge(light, lights, host, ways, modifier, slide, ::open) }
    val box = @Composable { modifier: Modifier, slide: ((ShelfSlide) -> Unit)? -> PaintShelfPage(host.pans, host.supply, host.suggested, host.photo, host.actions, ::close, modifier, shelf, slide) }

    if (density.fontScale >= LARGE_TYPE || reading) {
        if (shelving) box(Modifier.padding(insets), null) else ColourList(lights.shown(light), insets, title = { heading(null); if (light != ColourLight.All) ledge(Modifier, null) }) { ways.recipe(it.id) }
        return
    }

    val view = LocalView.current
    val direction = LocalLayoutDirection.current
    val ink = LocalInk.current
    val motion = rememberMotionAllowed()
    val scope = rememberCoroutineScope()
    val hand = remember { CardHand(scope) }
    hand.motion = motion
    // How far a finger has the shelf's edge down from where it rests, and whether it still holds it.
    val slid = remember { Animatable(0f) }
    var sliding by remember { mutableStateOf(false) }
    val pace = if (motion && !sliding) SHEET_SPRING else snap()
    /** The ledge comes up with the finger and the open shelf goes down with it. Let go far or fast enough it goes the rest of the way. */
    fun slide(it: ShelfSlide) {
        val way = if (shelving) 1f else -1f
        val d = density.density
        when (it) {
            is ShelfSlide.Moved -> if (!hand.leaving) {
                sliding = true
                val gone = max(0f, it.down * way)
                // Opening, there is only paper under the ledge, so it grows heavier.
                val to = way * if (shelving) gone else 150 * d * (1 - exp(-gone / (150 * d)))
                scope.launch { slid.snapTo(to) }
            }
            is ShelfSlide.Let -> {
                sliding = false
                if (it.down * way > 56 * d || it.speed * way > 500 * d) { if (shelving) close() else open() }
                scope.launch { if (motion) slid.animateTo(0f, SHEET_SPRING) else slid.snapTo(0f) }
            }
        }
    }
    val dried = animateFloatAsState(if (light == ColourLight.All) 0f else 1f, tween(if (motion) 700 else 0, easing = LinearOutSlowInEasing), label = "dried")
    val said = animateFloatAsState(if (hand.leaving) 0f else 1f, tween(if (motion) 160 else 0), label = "words")
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val d = density.density
        val room = PaintRoom(insets, direction, density, constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat())
        val beside = room.beside
        val count = lights.drinks.size
        val ledgeHeight = ledgeHeight(light, lights)
        // The page alone settles the columns, as if the whole card lay on it. A light, a ledge or the shelf only makes the sheet
        // step back.
        val shelfTop = HEAD + max(132f, room.height / d * .38f)
        val whole = if (beside) room.aside(.38f, room.top + 8 * d, room.top + room.height - 8 * d).let { Rect(it.left + 7 * d, it.top, it.right - 7 * d, it.bottom) }
            else Rect(room.left + 14 * d, room.top + HEAD * d, room.left + room.width - 14 * d, room.top + room.height - FOOT * d)
        val area = when {
            beside && shelving -> room.aside(.5f, room.top + HEAD * d, room.top + room.height - 8 * d).let { Rect(it.left + 14 * d, it.top, it.right - 14 * d, it.bottom) }
            beside -> whole
            shelving -> whole.copy(bottom = minOf(whole.bottom, room.top + (shelfTop - 6) * d + slid.value))
            else -> whole.copy(bottom = room.top + room.height - ledgeHeight * d + slid.value.coerceAtMost(0f))
        }
        val columns = remember(count, whole) { ColourGrid.fit(count, whole.left, whole.top, whole.width, whole.height).columns }
        val grid = remember(count, area, columns) { ColourGrid.fit(count, columns, area.left, area.top, max(1f, area.width), max(1f, area.height)) }
        // A page of another shape has another arrangement; it is not a step of the same sheet.
        val drawn: () -> ColourGrid = key(columns, constraints) {
            val cell = animateFloatAsState(grid.cell, pace, label = "cell"); val x = animateFloatAsState(grid.x, pace, label = "x"); val y = animateFloatAsState(grid.y, pace, label = "y")
            remember(grid) { { grid.copy(cell = cell.value, x = x.value, y = y.value) } }
        }
        val drops = remember(lights, columns) { ColourDrop.arranged(lights.drinks.map { ColourDrop(it.colourKey, it.look.colors, false) }, columns) }
        val lit = remember(lights, light) { lights.lit(light) }
        val included = remember(lights, light) { lights.included(light) }
        // Back in the light of everything, the last ones lit keep their paint while the others get theirs back.
        val last = remember { arrayOf(emptySet<String>()) }
        val bright = (lit ?: last[0]).also { last[0] = it }
        val order = remember(drops) { drops.map { it.id } }
        val paint = remember(order) { SheetPaint(FloatArray(order.size) { if (order[it] in bright) 1f else 0f }) }
        LaunchedEffect(paint, bright) { paint.turn(FloatArray(order.size) { if (order[it] in bright) 1f else 0f }, animated = motion && dried.value > .05f) }
        LaunchedEffect(grid, included) { hand.calm() }
        LaunchedEffect(hand.chosen) { if (hand.chosen != null) view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }
        val recipe = hand.chosen?.let(drops::getOrNull)?.let { lights.recipe(light, it.id) }

        fun choose() {
            val picked = hand.chosen?.let(drops::getOrNull)?.let { lights.recipe(light, it.id) } ?: run { hand.calm(); return }
            view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
            val drink = PaintShelf.of(picked, catalog)
            if (drink == null || !motion || !PaintStage.paints) { hand.calm(); ways.recipe(picked.id); return }
            // The first page keeps its own glass; this one goes along to the recipe.
            val stage = PaintStage(context.applicationContext)
            stage.show(drink, PaintMotion.Entrance.Flooded)
            hand.leaving = true
            scope.launch {
                hand.bloom.animateTo(1f, tween(440, easing = CubicBezierEasing(.4f, .1f, .5f, 1f)))
                withTimeoutOrNull(600) { snapshotFlow { stage.sheet }.first { it != null } }
                CarriedGlass.hand(stage)
                ways.recipe(picked.id)
            }
        }

        val choosing by rememberUpdatedState(::choose)
        val bars = with(density) { WindowInsets.navigationBars.getBottom(density).toDp() }
        ColourSheet(drops, drawn, hand, paint, { dried.value }, Modifier.fillMaxSize().testTag("colours.card").pointerInput(grid, drops, included) {
            fun drop(at: Offset, slack: Float, over: Float = slack) = grid.drop(at.x, at.y, drops.size, slack * d, over * d, hand.chosen) { included == null || drops[it].id in included }
            awaitEachGesture {
                val down = awaitFirstDown()
                if (hand.leaving) return@awaitEachGesture
                val first = drop(down.position, 14f) ?: return@awaitEachGesture
                val aim = ColourAim().apply { move(first, down.uptimeMillis) }
                hand.hold(first, down.position, grid, included != null)
                var travelled = false
                var picked: Int? = null
                try {
                    while (true) {
                        val event = awaitPointerEvent()
                        val change = event.changes.singleOrNull { it.id == down.id } ?: break
                        if (change.isConsumed || event.changes.size > 1) break
                        if (!change.pressed) { change.consume(); picked = aim.released(change.uptimeMillis); break }
                        if ((change.position - down.position).getDistance() > 6 * d) travelled = true
                        if (travelled) {
                            val found = drop(change.position, 44f, 24f)
                            aim.move(found, change.uptimeMillis)
                            if (found == null) hand.calm() else hand.hold(found, change.position, grid, included != null)
                        }
                        change.consume()
                    }
                } finally {
                    if (picked == null) hand.calm() else { hand.chosen = picked; choosing() }
                }
            }
        }.clearAndSetSemantics { })
        // A recipe is paint only as far down as its glass. The colour gives way to paper there before the page turns.
        Spacer(Modifier.fillMaxSize().drawBehind {
            val gone = ((hand.bloom.value - .62f) / .38f).coerceIn(0f, 1f)
            if (gone <= 0) return@drawBehind
            val page = PaintRoom(PaddingValues(top = insets.calculateTopPadding(), bottom = bars), direction, density, size.width, size.height)
            val fade = RecipeStand.fade(RecipeStand.area(page, d), page, d)
            if (fade >= size.height) return@drawBehind
            drawRect(Brush.verticalGradient(listOf(ink.paper.copy(alpha = 0f), ink.paper), fade - RecipeStand.FADE * d, fade), Offset(0f, fade - RecipeStand.FADE * d),
                Size(size.width, size.height - fade + RecipeStand.FADE * d), alpha = gone)
        })
        Box(Modifier.fillMaxSize().padding(insets).graphicsLayer { alpha = said.value }) {
            val filling = shelving && shelf.searching && !beside
            AnimatedVisibility(!filling, Modifier.align(if (beside && shelving) Alignment.TopEnd else Alignment.TopStart).fillMaxWidth(if (!beside) 1f else if (shelving) .5f else .38f),
                enter = fadeIn(tween(if (motion) 160 else 0)), exit = fadeOut(tween(if (motion) 120 else 0))) { heading(recipe) }
            AnimatedVisibility(!shelving, Modifier.align(Alignment.BottomStart).fillMaxWidth(if (beside) .38f else 1f),
                enter = fadeIn(tween(if (motion) 220 else 0)), exit = fadeOut(tween(if (motion) 90 else 0))) { ledge(Modifier.height(ledgeHeight.dp + with(density) { (-slid.value).coerceAtLeast(0f).toDp() }), if (beside) null else ::slide) }
            val covered = animateFloatAsState(if (filling) 1f else 0f, tween(if (motion) 200 else 0), label = "covered")
            // Being searched it takes the whole page over the card, so that neither the keyboard nor the card is in its way.
            val page = (room.height / d).dp
            val tall by animateDpAsState(if (beside || filling) page else page - shelfTop.dp, if (motion) spring(.86f, 584f) else snap(), label = "shelf")
            AnimatedVisibility(shelving, Modifier.align(Alignment.BottomStart).fillMaxWidth(if (beside) .5f else 1f),
                enter = if (motion) slideInVertically(spring(.86f, 584f, IntOffset(1, 1))) { it } else fadeIn(tween(120)),
                exit = if (motion) slideOutVertically(spring(1f, 700f, IntOffset(1, 1))) { it } + fadeOut(tween(200, 60)) else fadeOut(tween(120))) {
                val below = insets.calculateBottomPadding()
                box(Modifier.offset { IntOffset(0, if (beside) 0 else slid.value.coerceAtLeast(0f).roundToInt()) }.height(tall).drawBehind {
                    // Its paper comes in softly over the card's, whose light at night is the lamp's.
                    val over = 14.dp.toPx(); val under = 10.dp.toPx(); val full = covered.value
                    val rtl = direction == LayoutDirection.Rtl
                    val top = -if (beside) room.top else over + (room.top - over).coerceAtLeast(0f) * full
                    val start = if (beside && rtl) -over else -room.left
                    val end = if (beside && !rtl) size.width + over else size.width + room.left
                    val page = Rect(start, top, end, size.height + below.toPx())
                    drawContext.canvas.saveLayer(page, Paint())
                    inset(page.left, page.top, size.width - page.right, size.height - page.bottom) { drawPaper(ink, PaperGrain.brush(ink.night, d)) }
                    val edge = listOf(Color.Black.copy(alpha = if (beside) 0f else full), Color.Black)
                    val mask = if (!beside) Brush.verticalGradient(edge, page.top, page.top + over + under)
                        else if (rtl) Brush.horizontalGradient(edge, page.left, page.left + over + under)
                        else Brush.horizontalGradient(edge.reversed(), page.right - over - under, page.right)
                    drawRect(mask, page.topLeft, page.size, blendMode = BlendMode.DstIn)
                    drawContext.canvas.restore()
                }, if (beside) null else ::slide)
            }
        }
    }
}

/** Said once under a card on which nothing is lit yet. */
private fun emptyNote(light: ColourLight, lights: ColourLights): String? = if (lights.count(light) > 0) null else when (light) {
    ColourLight.Mine -> "喝过一杯，就上一格色"
    ColourLight.Liked -> "收藏过的酒都在这儿，想喝了随时来翻。"
    else -> null
}

/** What the card stands on in this light, in dp: the shelf, the journal, or the counter. */
private fun ledgeHeight(light: ColourLight, lights: ColourLights): Float = when (light) {
    ColourLight.Ready -> 98f
    ColourLight.Mine, ColourLight.Creations -> 54f
    else -> FOOT
} + if (emptyNote(light, lights) == null) 0f else 44f

@Composable private fun CardLedge(light: ColourLight, lights: ColourLights, host: ShelfHost, ways: ColourWays, modifier: Modifier, slide: ((ShelfSlide) -> Unit)?, open: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    @Composable fun way(title: String, tag: String, go: () -> Unit) = Box(Modifier.fillMaxWidth().testTag(tag).clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClick = go)
        .heightIn(min = 48.dp).padding(horizontal = 19.dp), contentAlignment = Alignment.CenterStart) { Text(words.tr(title), style = type.body(17f), color = ink.accent, maxLines = 2) }
    Column(modifier.fillMaxWidth()) {
        emptyNote(light, lights)?.let {
            Box(Modifier.fillMaxWidth().heightIn(min = 44.dp).padding(horizontal = 19.dp), contentAlignment = Alignment.CenterStart) { Text(words.tr(it), style = type.body(15f), color = ink.inkSoft) }
        }
        when (light) {
            ColourLight.Ready -> ShelfLedge(host.pans, host.supply, slide = slide, open = open)
            ColourLight.Mine -> way("翻翻每一杯的记录", "colours.journal", ways.journal)
            ColourLight.Creations -> way("从空杯调一杯", "colours.counter", ways.counter)
            else -> Unit
        }
    }
}

/** Two lights to switch between; a rarer one takes the second place while it is on. Under a finger, the drink it points at. */
@Composable private fun ColourHeading(recipe: Recipe?, light: ColourLight, lights: ColourLights, shelving: Boolean, onSearch: () -> Unit,
    more: @Composable (() -> Unit) -> Unit, turn: (ColourLight) -> Unit) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    Row(Modifier.fillMaxWidth().padding(start = 19.dp, end = 9.dp, top = 4.dp).heightIn(min = (HEAD - 4).dp), verticalAlignment = Alignment.Top) {
        if (recipe != null) {
            val title = words.recipeName(recipe)
            BoxWithConstraints(Modifier.weight(1f).heightIn(min = 48.dp), contentAlignment = Alignment.CenterStart) {
                // One line of text, so both names change in the same frame while a finger runs over the card.
                fun line(scale: Float): AnnotatedString = buildAnnotatedString {
                    withStyle(type.display(26f * scale).toSpanStyle().copy(color = ink.ink)) { append(title) }
                    if (words.showsEnglishEcho(recipe.nameEn, title)) withStyle(type.english(20f * scale).toSpanStyle().copy(color = ink.inkSoft)) { append("\u2002" + recipe.nameEn) }
                }
                val text = remember(title, recipe.nameEn, constraints.maxWidth, type, ink) {
                    val wide = measurer.measure(line(1f), maxLines = 1, softWrap = false).size.width
                    line((constraints.maxWidth / max(1f, wide.toFloat()) * .985f).coerceIn(.6f, 1f))
                }
                Text(text, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.semantics { heading() }.testTag("colours.name"))
            }
            ColourGlimpse(recipe)
        } else {
            val second = if (light == ColourLight.All) ColourLight.Ready else light
            BoxWithConstraints(Modifier.weight(1f)) {
                fun titleStyle(on: Boolean, scale: Float) = if (on) type.display(25f * scale) else type.body(18f * scale)
                val scale = remember(light, second, lights, shelving, constraints.maxWidth, words, type) {
                    val wide = listOf(ColourLight.All, second).sumOf { item ->
                        measurer.measure(words.tr(item.title), titleStyle(item == light, 1f), maxLines = 1, softWrap = false).size.width +
                            if (shelving) 0 else measurer.measure(lights.count(item).toString(), type.body(15f), maxLines = 1, softWrap = false).size.width
                    }
                    val gaps = with(density) { (18 + if (shelving) 0 else 10).dp.toPx() }
                    ((constraints.maxWidth - gaps) / max(1, wide) * .985f).coerceIn(.55f, 1f)
                }
                Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                    for (item in listOf(ColourLight.All, second)) {
                        val on = item == light
                        val color = if (on) ink.ink else ink.inkSoft
                        Row(Modifier.alignByBaseline().semantics(mergeDescendants = true) { selected = on }.testTag("colours." + item.name.lowercase())
                            .clickable(remember { MutableInteractionSource() }, null, role = Role.Tab) { if (!on) turn(item) }.heightIn(min = 48.dp).wrapContentHeight(),
                            horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                            Text(words.tr(item.title), Modifier.alignByBaseline(), style = titleStyle(on, scale), color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            if (!shelving) Text(lights.count(item).toString(), Modifier.alignByBaseline(), style = type.body(15f * scale), color = color, maxLines = 1)
                        }
                    }
                }
            }
            // The open shelf has a magnifier and a count of its own.
            if (!shelving) {
                ShelfGlyph(Icons.Outlined.Search, words.tr("找酒"), "colours.search", act = onSearch)
                var open by remember { mutableStateOf(false) }
                Box {
                    ShelfGlyph(Icons.Outlined.MoreHoriz, words.tr("更多"), "colours.more") { open = true }
                    PaperMenu(open, { open = false }) { more { open = false } }
                }
            }
        }
    }
}

/** The drink a finger points at, at the end of the title: in the same place whatever the finger does, and never on the card. */
@Composable private fun ColourGlimpse(recipe: Recipe) {
    var shown by remember { mutableStateOf<Recipe?>(null) }
    // A finger sweeping past asks for no print.
    LaunchedEffect(recipe.id) { delay(50); shown = recipe }
    Box(Modifier.padding(start = 4.dp).size(58.dp, 54.dp)) {
        shown?.takeIf { it.id == recipe.id }?.let { FolioDrink(it, Modifier.size(54.dp), small = true) }
    }
}

/** Drinks by the colour they are called, for TalkBack and for the largest type. */
@Composable private fun ColourList(drinks: List<Recipe>, insets: PaddingValues, title: @Composable () -> Unit, choose: (Recipe) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val groups = remember(drinks) {
        val sorted = drinks.groupBy { SearchColor.of(it.look.colors.lastOrNull() ?: "#EEE9D7") }
        SearchColor.entries.mapNotNull { color -> sorted[color]?.let { color to it } }
    }
    LazyColumn(Modifier.fillMaxSize().padding(insets).testTag("colours.list"), contentPadding = PaddingValues(bottom = 40.dp)) {
        item("heading") { Column { title() } }
        for ((color, options) in groups) {
            item("color-" + color.name) {
                Text(words.tr(color.sourceName), Modifier.padding(start = 19.dp, end = 19.dp, top = 22.dp, bottom = 6.dp).semantics { heading() }, style = type.item(), color = ink.inkSoft)
            }
            items(options, key = { it.id }) { drink ->
                Row(Modifier.fillMaxWidth().testTag("colours.recipe." + drink.id).clickable(role = Role.Button) { choose(drink) }.heightIn(min = 60.dp).padding(horizontal = 19.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
                    val colors = drink.look.colors.map { Pigment.of(it).color }.reversed().let { if (it.size == 1) it + it else it.ifEmpty { listOf(Color.Transparent, Color.Transparent) } }
                    Spacer(Modifier.size(34.dp).background(Brush.verticalGradient(colors), CircleShape).border(.6.dp, ink.inkFaint, CircleShape))
                    Text(words.recipeName(drink), Modifier.weight(1f), style = type.body(19f), color = ink.ink)
                }
                Spacer(Modifier.padding(horizontal = 19.dp).fillMaxWidth().height(.6.dp).background(ink.inkFaint.copy(alpha = .4f)))
            }
        }
    }
}
