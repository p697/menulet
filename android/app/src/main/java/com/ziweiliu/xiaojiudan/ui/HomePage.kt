@file:OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.clickable
import androidx.compose.ui.semantics.Role
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.util.lerp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.*
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.max

/**
 * The first page (iOS `MenuScreen` and `DrinkFront`): one drink, painted, and nothing under it. Hold to pour it, swipe for
 * another; pushed up, or by its button, it becomes its recipe. The rest of the menu is a sheet of colours away.
 */
@Composable internal fun HomePage(menu: HomeMenu, catalog: Catalog, insets: PaddingValues, onRecipe: (String) -> Unit, onCounter: () -> Unit) {
    val context = LocalContext.current
    val density = LocalDensity.current
    val direction = LocalLayoutDirection.current
    val words = LocalWords.current
    val stage = remember { PaintStage.shared(context) }
    val motion = rememberMotionAllowed()
    val scope = rememberCoroutineScope()
    val deck = DrinkDeck.picked.ifEmpty { menu.front }
    val large = density.fontScale >= 1.5f
    // The recipe page gives its glass back where it had it, and it comes home from there.
    val returning = remember {
        (motion && RecipeStand.isInSight && RecipeStand.handed != null && RecipeStand.handed == stage.drink?.id).also { RecipeStand.handed = null }
    }
    val pushed = remember { Animatable(if (returning) 1f else 0f) }
    var leaving by remember { mutableStateOf(returning || DrinkDeck.isArriving) }
    LaunchedEffect(Unit) {
        if (returning) {
            launch { pushed.animateTo(0f, tween(440)) }
            // The words wait until the glass has made room for them.
            delay(200)
        } else if (DrinkDeck.isArriving) { DrinkDeck.isArriving = false; delay(420) }
        leaving = false
    }
    LaunchedEffect(deck.firstOrNull()?.id) {
        if (stage.drink != null) return@LaunchedEffect
        val first = deck.firstOrNull()?.let { PaintShelf.of(it, catalog) } ?: return@LaunchedEffect
        stage.show(first, PaintMotion.Entrance.Pencil)
        stage.warm(listOf(deck.last().id, deck[1 % deck.size].id))
    }
    LaunchedEffect(Unit) { delay(700); stage.pourItself() }

    fun step(by: Int, speed: Double = 0.0) {
        if (deck.size < 2) return
        val from = deck.indexOfFirst { it.id == stage.heading?.id }.let { if (it < 0) (if (by > 0) -1 else 0) else it }
        val next = Math.floorMod(from + by, deck.size)
        val drink = PaintShelf.of(deck[next], catalog) ?: return
        stage.turn(drink, by.toDouble(), speed)
        stage.warm(listOf(deck[Math.floorMod(next + by, deck.size)].id))
    }
    /** The glass goes first, and its recipe opens around it. */
    fun enter(recipe: Recipe) {
        if (leaving) return
        if (!motion || stage.drink?.id != recipe.id) { onRecipe(recipe.id); return }
        leaving = true
        scope.launch { pushed.animateTo(1f, tween(300)); RecipeStand.handed = recipe.id; onRecipe(recipe.id) }
    }
    /** Pushed far or fast enough the page goes on to the recipe; let go sooner, it comes back down. */
    fun push(lift: PaintLift, recipe: Recipe) {
        if (leaving) return
        val up = lift.up / density.density; val speed = lift.speed?.div(density.density)
        if (speed == null) { if (motion) scope.launch { pushed.snapTo((up / 260).coerceIn(0f, 1f)) } }
        else if (up > 91 || speed > 600) enter(recipe)
        else scope.launch { pushed.animateTo(0f, spring(.86f, 220f)) }
    }

    val position = deck.indexOfFirst { it.id == stage.drink?.id }
    val recipe = deck.getOrNull(position) ?: stage.drink?.let { catalog.recipe(it.id) } ?: deck.firstOrNull() ?: return
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val room = PaintRoom(insets, direction, density, constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat())
        val d = density.density; val beside = room.beside
        val upright = !large && !beside && (words.isChinese || words.language == "ja")
        val head = if (large) 168 else 113; val foot = if (large) 104 else 88
        val here = if (beside) room.aside(.5f, room.top + 8 * d, room.top + room.height - 26 * d) else {
            val top = room.top + head * d
            Rect(room.left, top, room.left + room.width, max(top + 120 * d, room.top + room.height - foot * d))
        }
        // The recipe has no primary navigation. Account for the strip it will gain.
        val recipeRoom = PaintRoom(PaddingValues(top = insets.calculateTopPadding(), bottom = with(density) {
            WindowInsets.navigationBars.getBottom(density).toDp()
        }, start = insets.calculateStartPadding(direction), end = insets.calculateEndPadding(direction)),
            direction, density, constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat())
        val there = RecipeStand.area(recipeRoom, d)
        PaintCanvas(stage, remember(recipe, catalog) { PaintShelf.of(recipe, catalog) }, Modifier.fillMaxSize()) { drink, _ ->
            val way = pushed.value
            val area = Rect(lerp(here.left, there.left, way), lerp(here.top, there.top, way), lerp(here.right, there.right, way), lerp(here.bottom, there.bottom, way))
            PaintStand.of(drink, area, lerp(area.bottom + room.height, RecipeStand.fade(there, recipeRoom, d), way), if (upright && room.height < 595 * d) 40 * d * (1 - way) else 0f, density)
        }
        // The sheet itself, for a finger or for TalkBack.
        val hint = words.tr("按住倒酒，左右滑换一杯"); val another = words.tr("换一杯")
        Box(Modifier.fillMaxSize().padding(insets).testTag("home.glass")
            .paintTouches(stage, if (deck.size > 1) { way, speed -> step(way.toInt(), speed) } else null, { push(it, recipe) }, key = deck to recipe.id)
            .semantics {
                contentDescription = words.recipeName(recipe)
                onClick(hint) { stage.finish(); true }
                if (deck.size > 1) customActions = listOf(CustomAccessibilityAction(another) { step(1); true })
            })
        val hidden = leaving || stage.isTurning
        val shown = animateFloatAsState(if (hidden) 0f else 1f, tween(if (motion) 240 else 0), label = "words")
        val name = animateFloatAsState(if (stage.pouring == null) 1f else .12f, tween(if (motion) 300 else 0), label = "name")
        val tools = animateFloatAsState(if (leaving) 0f else 1f, tween(if (motion) 240 else 0), label = "actions")
        fun clear() = (1 - pushed.value * 2.2f).coerceIn(0f, 1f)
        Box(Modifier.fillMaxSize().padding(insets), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.widthIn(max = 900.dp).fillMaxSize().padding(horizontal = 19.dp).padding(top = 12.dp, bottom = 5.dp)) {
                val side = if (beside) Modifier.fillMaxWidth(.5f) else Modifier.fillMaxWidth()
                // The pour falls through the name, which steps back for it.
                key(recipe.id) { HomeTitle(recipe, large, upright, side.graphicsLayer { alpha = shown.value * name.value * clear() }) }
                Spacer(Modifier.weight(1f))
                remember(recipe, catalog) { PaintShelf.of(recipe, catalog) }?.let {
                    PaintBar(stage, it, side.graphicsLayer { alpha = shown.value * clear() })
                }
                HomeActions(catalog, stage, onCounter, { enter(recipe) },
                    side.graphicsLayer { alpha = tools.value * clear() })
            }
        }
    }
}

@Composable private fun HomeTitle(recipe: Recipe, large: Boolean, uprightNames: Boolean, modifier: Modifier) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    val name = words.recipeName(recipe)
    val echo = recipe.nameEn.isNotEmpty() && words.showsEnglishEcho(recipe.nameEn, name)
    val upright = echo && uprightNames && name.length <= 9
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            PosterTitle(if (echo) recipe.nameEn else name, serif = echo || words.language in InkType.latinLanguages)
            if (echo && !upright) Text(name, style = type.body(19f), color = ink.ink)
        }
        if (upright) Column(Modifier.padding(top = 14.dp).clearAndSetSemantics { contentDescription = name }, verticalArrangement = Arrangement.spacedBy(3.dp),
            horizontalAlignment = Alignment.CenterHorizontally) {
            name.forEach { Text("$it", style = type.body(18f).copy(lineHeight = 21.sp), color = ink.ink) }
        }
    }
}

/** A drink's name, set large: on one line while it fits, else on two that sit close together, as on a poster. */
@Composable private fun PosterTitle(name: String, serif: Boolean) {
    val type = LocalInkType.current
    val measurer = rememberTextMeasurer()
    fun style(size: Float): TextStyle = if (serif) type.numeral(size).copy(letterSpacing = (-.8).sp) else type.display(size * .7f)
    BoxWithConstraints(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = name; heading() }) {
        val width = constraints.maxWidth
        val (lines, size) = remember(name, serif, width, type) {
            fun fits(text: String, size: Float) = measurer.measure(text, style(size), softWrap = false, maxLines = 1, constraints = Constraints()).size.width <= width
            // Broken at the space nearest the middle.
            val parts = name.split(" ").filter(String::isNotEmpty)
            val halves = (1 until parts.size).map { listOf(parts.take(it).joinToString(" "), parts.drop(it).joinToString(" ")) }
                .minByOrNull { half -> half.maxOf(String::length) }
            listOf(54f, 46f).firstOrNull { fits(name, it) }?.let { listOf(name) to it }
                ?: halves?.let { half -> listOf(50f, 38f, 32f).firstOrNull { size -> half.all { fits(it, size) } }?.let { half to it } }
                ?: (listOf(name) to (listOf(38f, 32f, 27f, 23f).firstOrNull { fits(name, it) } ?: 23f))
        }
        Column { lines.forEach { Text(it, style = style(size), color = LocalInk.current.ink, maxLines = if (lines.size == 1) 2 else 1, overflow = TextOverflow.Ellipsis) } }
    }
}

@Composable private fun HomeActions(catalog: Catalog, stage: PaintStage,
    counter: () -> Unit, read: () -> Unit, modifier: Modifier) {
    val type = LocalInkType.current
    val ink = LocalInk.current
    val partial by remember(stage) { derivedStateOf { stage.poured > .001 && stage.poured < 1 } }
    Row(modifier.heightIn(min = 55.dp), horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(tr("空杯"), Modifier.widthIn(min = 48.dp).testTag("home.counter")
            .clickable(role = Role.Button, onClick = counter).padding(vertical = 12.dp),
            style = type.item(17f), color = ink.ink, maxLines = 1)
        Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
            if (stage.pouring != null) PourLabel(stage, catalog)
            else if (PaintStage.paints && rememberMotionAllowed()) Text(tr(if (partial) "按住，接着倒" else "按住，倒酒"),
                style = type.body(16f), color = ink.lamplit, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Text(tr("配方") + " ↑", Modifier.widthIn(min = 48.dp).testTag("home.recipe")
            .clickable(role = Role.Button, onClick = read).padding(vertical = 12.dp),
            style = type.item(17f), color = ink.ink, maxLines = 1)
    }
}

/** The drink's own words, which give way to what is going into the glass while it pours. */
@Composable internal fun PouringWords(stage: PaintStage, catalog: Catalog, resting: @Composable (Modifier) -> Unit) {
    val rest = animateFloatAsState(if (stage.pouring == null) 1f else 0f, tween(200), label = "pouring")
    Box(contentAlignment = Alignment.BottomStart) {
        resting(Modifier.graphicsLayer { alpha = rest.value })
        PourLabel(stage, catalog)
    }
}
