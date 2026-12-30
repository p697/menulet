package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.accessibility.AccessibilityManager
import androidx.annotation.RequiresApi
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.activity.compose.BackHandler
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.*
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.LocalTime

/** A way from the card to the rest of the app. */
internal class ColourDoor(val title: String, val id: String, val go: () -> Unit)

/** Keep the actual pourable recipe for a lit drop. Personal mixes and favourites are recipe-specific. */
internal fun colourSheet(all: List<Recipe>, filtered: List<Recipe>): List<Pair<Recipe, Boolean>> {
    val chosen = filtered.associateBy(Recipe::colourKey)
    return (all + filtered).distinctBy(Recipe::colourKey).map { recipe ->
        chosen[recipe.colourKey]?.let { it to true } ?: (recipe to false)
    }
}

internal fun colourFilters(menu: HomeMenu, catalog: Catalog, had: Set<String>, favorites: Set<String>): Map<String, List<Recipe>> {
    val all = menu.drinks.map { it.recipe }
    val choices = linkedMapOf(
        "全部" to all,
        "家里能调" to menu.ready.map { it.recipe },
        "喝过" to all.filter { it.colourKey in had },
        "喜欢" to favorites.mapNotNull(catalog::recipe).distinctBy(Recipe::colourKey),
    )
    all.filter(Recipe::isPersonal).takeIf { it.isNotEmpty() }?.let { choices["我调的"] = it }
    return choices
}

/**
 * "色谱" (iOS `ColourScreen`): every drink as a drop of its own colour, on one sheet. Slide a finger over it to read the
 * names, lift it and that colour runs until it is the first page; slide off the card to leave it.
 */
@Composable internal fun ColourPage(menu: HomeMenu, catalog: Catalog, state: AppState, model: MenuletViewModel, had: Set<String>, doors: List<ColourDoor>, insets: PaddingValues,
    onPicked: () -> Unit, onOpen: (String) -> Unit, onCounter: () -> Unit, onSearch: () -> Unit, onMenu: (DrinkMenu) -> Unit) {
    val context = LocalContext.current
    val density = LocalDensity.current
    val stage = remember { PaintStage.shared(context) }
    val reading = remember { context.getSystemService(AccessibilityManager::class.java)?.isTouchExplorationEnabled == true }
    var filter by rememberSaveable { mutableStateOf("全部") }
    var opened by rememberSaveable { mutableStateOf(false) }
    val filters = remember(menu, catalog, had, state.favorites) { colourFilters(menu, catalog, had, state.favoriteRecipeIDs) }
    val active = filter.takeIf(filters::containsKey) ?: "全部"
    val filtered = filters.getValue(active)
    val sheet = remember(filters, active) { colourSheet(filters.getValue("全部"), filtered) }
    var selecting by rememberSaveable { mutableStateOf(false) }
    val actions = if (active == "家里能调" && filtered.isNotEmpty()) {
        listOf(ColourDoor("制作酒单", "create-menu") { selecting = true }) + doors
    } else doors
    if (selecting) ReadyMenuPicker(filtered, catalog, state.cabinetIngredientIDs, { selecting = false }) {
        selecting = false
        onMenu(it)
    }
    val toggle = rememberPaintToggle(state, model, catalog, onOpen)
    BackHandler(opened) { opened = false }
    val heading: @Composable (Recipe?, Boolean, () -> Unit) -> Unit = { recipe, blank, reset ->
        ColourHeading(recipe, blank, active, filters, actions, onSearch, opened) {
            reset()
            filter = it
            opened = it == "家里能调"
        }
    }
    if (density.fontScale >= 1.5f || reading) {
        ColourList(filtered, insets, title = { heading(null, false) {} },
            box = { if (opened) PaintBox(catalog, state, { opened = false }, toggle) }) { recipe ->
            val drink = PaintShelf.of(recipe, catalog)
            if (drink == null) onOpen(recipe.id) else {
                DrinkDeck.picked = filtered.filter(PaintShelf::has)
                stage.show(drink, PaintMotion.Entrance.Painted); onPicked()
            }
        }
        return
    }
    val view = LocalView.current
    val direction = LocalLayoutDirection.current
    val ink = LocalInk.current
    val motion = rememberMotionAllowed()
    val scope = rememberCoroutineScope()
    val hand = remember { CardHand(scope) }
    hand.motion = motion
    val dried = animateFloatAsState(if (active != "全部") 1f else 0f, tween(if (motion) 900 else 0), label = "mine")
    val words = animateFloatAsState(if (hand.leaving) 0f else 1f, tween(160), label = "words")
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val d = density.density
        val room = PaintRoom(insets, direction, density, constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat())
        val beside = room.beside
        val restricted = active != "全部"
        val count = sheet.size + if (restricted) 0 else 1
        val shelf = if (opened) 202 * d else 0f
        val cardHeight = (room.height - if (beside) 0f else shelf).coerceAtLeast(40 * d)
        val grid = remember(count, constraints, room.top, room.height, direction, d, shelf) {
            if (beside) {
                val words = room.width * .38f
                ColourGrid.fit(count, room.left + if (room.rtl) 14 * d else words, room.top + 8 * d, room.width - words - 14 * d, cardHeight - 16 * d)
            } else ColourGrid.fit(count, room.left + 14 * d, room.top + HEAD * d, room.width - 28 * d, (cardHeight - (HEAD + FOOT) * d).coerceAtLeast(24 * d))
        }
        val drops = remember(sheet, grid.columns, restricted) {
            val paints = ColourDrop.arranged(sheet.map { (recipe, lit) -> ColourDrop(recipe.id, recipe.look.colors, lit) }, grid.columns)
            if (restricted) paints else paints + ColourDrop.blank
        }
        fun represented(drop: ColourDrop) = if (drop.had) catalog.recipe(drop.id) else null
        val chosen = hand.chosen?.let(drops::getOrNull)
        val recipe = chosen?.let(::represented)
        LaunchedEffect(hand.chosen) { if (hand.chosen != null) view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }

        fun choose() {
            val drop = hand.chosen?.let(drops::getOrNull) ?: return
            val picked = represented(drop) ?: run {
                hand.calm()
                if (!restricted && drop == ColourDrop.blank) onCounter()
                return
            }
            val drink = PaintShelf.of(picked, catalog) ?: run { hand.calm(); onOpen(picked.id); return }
            DrinkDeck.picked = drops.mapNotNull(::represented).filter(PaintShelf::has)
            if (!motion || !PaintStage.paints) { stage.show(drink, PaintMotion.Entrance.Painted); onPicked(); return }
            stage.warm(listOf(drink.id))
            hand.leaving = true
            scope.launch {
                hand.bloom.animateTo(1f, tween(420, easing = FastOutLinearInEasing))
                DrinkDeck.isArriving = true
                stage.show(drink, PaintMotion.Entrance.Flooded)
                onPicked()
            }
        }

        val choosing by rememberUpdatedState(::choose)
        ColourCard(drops, grid, hand, { dried.value }, Modifier.fillMaxSize().testTag("colours.card").pointerInput(grid, drops, restricted) {
            fun drop(at: Offset, slack: Float, over: Float = slack) = grid.drop(at.x, at.y, drops.size, slack * d, over * d, hand.chosen) { !restricted || drops[it].had }
            awaitEachGesture {
                val down = awaitFirstDown()
                if (hand.leaving) return@awaitEachGesture
                val first = drop(down.position, 14f) ?: return@awaitEachGesture
                val aim = ColourAim().apply { move(first, down.uptimeMillis) }
                hand.hold(first, down.position, grid, restricted)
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
                            if (found == null) hand.calm() else hand.hold(found, change.position, grid, restricted)
                        }
                        change.consume()
                    }
                } finally {
                    if (picked == null) hand.calm() else { hand.chosen = picked; choosing() }
                }
            }
        }.clearAndSetSemantics { })
        // The last ring is empty: a drink nobody has made yet.
        if (!restricted) Spacer(Modifier.fillMaxSize().drawBehind {
            val last = drops.size - 1; val arm = grid.cell * .13f; val at = Offset(grid.centerX(last), grid.centerY(last))
            val shown = if (hand.lift.value > .1f) 0f else words.value
            if (shown <= 0) return@drawBehind
            drawLine(ink.inkSoft, at - Offset(arm, 0f), at + Offset(arm, 0f), .9f * d, StrokeCap.Round, alpha = shown)
            drawLine(ink.inkSoft, at - Offset(0f, arm), at + Offset(0f, arm), .9f * d, StrokeCap.Round, alpha = shown)
        })
        Box(Modifier.fillMaxSize().padding(insets).graphicsLayer { alpha = words.value }) {
            Box(if (beside) Modifier.fillMaxWidth(.38f) else Modifier.fillMaxWidth()) {
                heading(recipe, chosen?.id == "") { hand.calm() }
            }
            if (opened) Box(if (beside) Modifier.align(Alignment.BottomStart).fillMaxWidth(.38f) else Modifier.align(Alignment.BottomCenter)) {
                PaintBox(catalog, state, { opened = false; hand.calm() }) { id -> hand.calm(); toggle(id) }
            }
        }
    }
}

private const val HEAD = 75f
private const val FOOT = 10f

/** What a finger is doing to the card. */
private class CardHand(private val scope: CoroutineScope) {
    var motion = true
    var chosen by mutableStateOf<Int?>(null)
    var leaving by mutableStateOf(false)
    /** Where on the flat sheet the glass looks; see `ColourGrid.gaze`. */
    val gaze = Animatable(Offset.Zero, Offset.VectorConverter)
    val lift = Animatable(0f)
    val bloom = Animatable(0f)
    private val pace = spring<Float>(.86f, 580f)
    private val step = spring<Offset>(.86f, 1500f)

    /** Among unlit rings the glass leaps from one lit drop to the next; everywhere else it is where the finger is. */
    fun hold(index: Int, at: Offset, grid: ColourGrid, leaps: Boolean) {
        val glides = motion && leaps && chosen != null && chosen != index
        val target = grid.gaze(at.x, at.y, index).let { Offset(it.first, it.second) }
        chosen = index
        scope.launch { if (glides) gaze.animateTo(target, step) else gaze.snapTo(target) }
        if (lift.targetValue < 1f) swell(1f)
    }
    fun calm() { chosen = null; if (lift.targetValue > 0f) swell(0f) }
    private fun swell(to: Float) { scope.launch { if (motion) lift.animateTo(to, pace) else lift.snapTo(to) } }
}

@Composable private fun ColourCard(drops: List<ColourDrop>, grid: ColourGrid, hand: CardHand, mine: () -> Float, modifier: Modifier) {
    val ink = LocalInk.current
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        val brush = remember(drops) { CardBrush(drops) }
        Spacer(modifier.drawBehind {
            brush.set(size, grid, hand.gaze.value, hand.lift.value, mine(), ink.night, hand.chosen, hand.bloom.value, density)
            drawRect(brush.paint)
        })
    } else Spacer(modifier.drawBehind { drawDrops(drops, grid, hand.chosen, mine(), ink.inkFaint, ink.ink) })
}

/** The card where the system cannot paint it: the same drops, laid out the same way. */
private fun DrawScope.drawDrops(drops: List<ColourDrop>, grid: ColourGrid, chosen: Int?, mine: Float, line: Color, mark: Color) {
    drops.forEachIndexed { index, drop ->
        val at = Offset(grid.centerX(index), grid.centerY(index)); val radius = grid.cell * .38f * if (drop.had) 1f else 1f - .31f * mine
        val kept = if (drop.id.isEmpty()) 0f else if (drop.had) 1f else 1 - mine
        if (kept > 0) drawCircle(Brush.verticalGradient(listOf(drop.high.color, drop.low.color), at.y - radius, at.y + radius), radius, at, alpha = kept)
        drawCircle(if (index == chosen) mark else line, radius * if (index == chosen) 1.2f else 1f, at, style = Stroke((if (index == chosen) 1.6f else .6f) * density))
    }
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private class CardBrush(private val drops: List<ColourDrop>) {
    private val shader = RuntimeShader(PaintShaders.COLOURS)
    val paint = ShaderBrush(shader)
    private val rows = (drops.size + 63) / 64
    private val a = FloatArray(22)

    init {
        // One texel per drink: its foot, its head, and whether it has been had or painted at all.
        val pixels = IntArray(64 * rows * 3) { -1 }
        drops.forEachIndexed { index, drop ->
            fun put(color: Pigment, band: Int) { pixels[index + 64 * rows * band] = color.rgb or (0xFF shl 24) }
            put(drop.low, 0); put(drop.high, 1)
            put(Pigment(if (drop.had) 1.0 else 0.0, if (drop.id.isEmpty()) 0.0 else 1.0, 0.0), 2)
        }
        val picture = Bitmap.createBitmap(pixels, 64, rows * 3, Bitmap.Config.ARGB_8888)
        shader.setInputBuffer("image", BitmapShader(picture, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { filterMode = BitmapShader.FILTER_MODE_NEAREST })
    }

    fun set(size: Size, grid: ColourGrid, gaze: Offset, lift: Float, mine: Float, night: Boolean, chosen: Int?, bloom: Float, density: Float) {
        val lens = grid.lens(gaze.x, gaze.y, density)
        val sky = PaintLight.daylight(LocalTime.now().hour).sky
        floatArrayOf(size.width, size.height, grid.x, grid.y, grid.cell, grid.columns.toFloat(), drops.size.toFloat(), gaze.x, gaze.y, lift, mine,
            if (night) 1f else 0f, 1f, (chosen ?: -1).toFloat(), bloom, sky.r.toFloat(), sky.g.toFloat(), sky.b.toFloat(), rows.toFloat(),
            lens.first, lens.second, grid.swell(density)).copyInto(a)
        shader.setFloatUniform("a", a)
    }
}

@Composable private fun ColourHeading(recipe: Recipe?, blank: Boolean, current: String,
    filters: Map<String, List<Recipe>>, doors: List<ColourDoor>, onSearch: () -> Unit, opened: Boolean, pick: (String) -> Unit) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    var filterOpen by remember { mutableStateOf(false) }
    var more by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(start = 17.dp, end = 8.dp, top = 5.dp).heightIn(min = 60.dp),
        verticalAlignment = Alignment.CenterVertically) {
        if (recipe != null || blank) {
            val title = recipe?.let(words::recipeName) ?: words.tr("空杯")
            Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = type.title(25f), color = ink.ink, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, false).semantics { heading() })
                if (recipe != null && words.showsEnglishEcho(recipe.nameEn, title))
                    Text(recipe.nameEn, Modifier.padding(start = 10.dp), style = type.english(18f), color = ink.inkSoft,
                        maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            recipe?.let { ColourGlimpse(it) }
        } else {
            Box(Modifier.weight(1f)) {
                Row(Modifier.heightIn(min = 48.dp).testTag("colours.filter")
                    .clickable(role = Role.Button) { filterOpen = true }, verticalAlignment = Alignment.CenterVertically) {
                    Text(words.tr(current), Modifier.weight(1f, fill = false), style = type.title(25f), color = ink.ink,
                        maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(filters.getValue(current).size.toString(), Modifier.padding(start = 8.dp),
                        style = type.hand(20f), color = ink.inkSoft)
                    Icon(Icons.Outlined.ExpandMore, null, Modifier.size(18.dp), tint = ink.inkSoft)
                }
                DropdownMenu(filterOpen, { filterOpen = false }, containerColor = ink.paper) {
                    filters.forEach { (name, drinks) ->
                        DropdownMenuItem(text = { Text(words.tr(name), style = type.item(18f), color = ink.ink) },
                            trailingIcon = { Text(drinks.size.toString(), style = type.hand(), color = ink.inkSoft) },
                            modifier = Modifier.semantics { selected = current == name },
                            onClick = { filterOpen = false; pick(name) })
                    }
                }
            }
            if (!opened && current == "家里能调") IconButton({ pick(current) }, Modifier.testTag("colours.pans")) {
                Icon(Icons.Outlined.Palette, words.tr("选择材料"), tint = ink.ink)
            }
            IconButton(onSearch, Modifier.testTag("colours.search")) { Icon(Icons.Outlined.Search, words.tr("找酒"), tint = ink.ink) }
            Box {
                IconButton({ more = true }, Modifier.testTag("colours.more")) { Icon(Icons.Outlined.MoreHoriz, words.tr("更多"), tint = ink.ink) }
                DropdownMenu(more, { more = false }, containerColor = ink.paper) {
                    doors.forEach { door ->
                        DropdownMenuItem(text = { Text(words.tr(door.title), style = type.body(), color = ink.ink) },
                            modifier = Modifier.testTag("colours." + door.id), onClick = { more = false; door.go() })
                    }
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
    Box(Modifier.padding(start = 6.dp).size(58.dp)) {
        shown?.takeIf { it.id == recipe.id }?.let { FolioDrink(it, Modifier.fillMaxSize(), small = true) }
    }
}

/** Drinks by the colour they are called, for TalkBack and for the largest type. */
@Composable private fun ColourList(drinks: List<Recipe>, insets: PaddingValues, title: @Composable () -> Unit,
    box: @Composable () -> Unit, choose: (Recipe) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val groups = remember(drinks) {
        val sorted = drinks.groupBy { SearchColor.of(it.look.colors.lastOrNull() ?: "#EEE9D7") }
        SearchColor.entries.mapNotNull { color -> sorted[color]?.let { color to it } }
    }
    LazyColumn(Modifier.fillMaxSize().padding(insets), contentPadding = PaddingValues(bottom = 40.dp)) {
        item("heading") { title() }
        item("box") { box() }
        groups.forEach { (color, options) ->
            item("color-" + color.name) {
                Text(words.tr(color.sourceName), Modifier.padding(start = 19.dp, end = 19.dp, top = 22.dp, bottom = 6.dp).semantics { heading() }, style = type.item(), color = ink.inkSoft)
            }
            items(options, key = { it.id }) { drink ->
                Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { choose(drink) }
                    .heightIn(min = 60.dp).padding(horizontal = 19.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
                    FolioDrink(drink, Modifier.size(54.dp), small = true)
                    Text(words.recipeName(drink), Modifier.weight(1f), style = type.body(19f), color = ink.ink)
                }
                HorizontalDivider(color = ink.inkFaint.copy(alpha = .4f))
            }
        }
    }
}
