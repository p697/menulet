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
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Close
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
import kotlinx.coroutines.launch
import java.time.LocalTime

/** A way from the card to the rest of the app. */
internal class ColourDoor(val title: String, val id: String, val go: () -> Unit)

/**
 * "色谱" (iOS `ColourScreen`): every drink as a drop of its own colour, on one sheet. Slide a finger over it to read the
 * names, tap one and its colour runs until it is the first page. The way to everything else is at its foot.
 */
@Composable internal fun ColourPage(menu: HomeMenu, catalog: Catalog, had: Set<String>, doors: List<ColourDoor>, insets: PaddingValues,
    onPicked: () -> Unit, onOpen: (String) -> Unit, onCounter: () -> Unit, onClose: () -> Unit) {
    val context = LocalContext.current
    val density = LocalDensity.current
    val stage = remember { PaintStage.shared(context) }
    val reading = remember { context.getSystemService(AccessibilityManager::class.java)?.isTouchExplorationEnabled == true }
    var mine by rememberSaveable { mutableStateOf(false) }
    if (density.fontScale >= 1.5f || reading) {
        ColourList(menu, catalog, had, mine, { mine = it }, doors, insets, onClose) { recipe ->
            val drink = PaintShelf.of(recipe, catalog)
            if (drink == null) onOpen(recipe.id) else {
                DrinkDeck.picked = menu.drinks.map { it.recipe }.filter(PaintShelf::has)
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
    val dried = animateFloatAsState(if (mine) 1f else 0f, tween(if (motion) 900 else 0), label = "mine")
    val words = animateFloatAsState(if (hand.leaving) 0f else 1f, tween(160), label = "words")
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val d = density.density
        val room = PaintRoom(insets, direction, density, constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat())
        val beside = room.beside
        val count = menu.drinks.size + 1
        val grid = remember(count, constraints, insets, direction, d) {
            if (beside) {
                val words = room.width * .38f
                ColourGrid.fit(count, room.left + if (room.rtl) 14 * d else words, room.top + 8 * d, room.width - words - 14 * d, room.height - 16 * d)
            } else ColourGrid.fit(count, room.left + 14 * d, room.top + HEAD * d, room.width - 28 * d, room.height - (HEAD + FOOT) * d)
        }
        val drops = remember(menu, had, grid.columns) {
            ColourDrop.arranged(menu.drinks.map { ColourDrop(it.id, it.recipe.look.colors, it.recipe.cocktailID in had) }, grid.columns) + ColourDrop.blank
        }
        val chosen = hand.chosen?.let(drops::getOrNull)
        val recipe = chosen?.let { menu.recipe(it.id) }
        LaunchedEffect(hand.chosen) { if (hand.chosen != null) view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }

        fun choose() {
            val drop = hand.chosen?.let(drops::getOrNull) ?: return
            val picked = menu.recipe(drop.id) ?: run { hand.calm(); onCounter(); return }
            val drink = PaintShelf.of(picked, catalog) ?: run { hand.calm(); onOpen(picked.id); return }
            DrinkDeck.picked = drops.mapNotNull { menu.recipe(it.id) }.filter(PaintShelf::has)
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
        ColourCard(drops, grid, hand, { dried.value }, Modifier.fillMaxSize().testTag("colours.card").pointerInput(grid, drops.size) {
            awaitEachGesture {
                val down = awaitFirstDown()
                if (hand.leaving) return@awaitEachGesture
                // A tap on the swollen part of the sheet means the drop drawn there.
                val (x, y) = ColourGrid.flat(down.position.x, down.position.y, hand.touch.x, hand.touch.y, hand.lift.value, grid.cell)
                val first = grid.index(x, y, drops.size) ?: return@awaitEachGesture
                hand.chosen = first
                hand.moveTo(if (hand.lift.value > .1f) Offset(grid.centerX(first), grid.centerY(first)) else down.position)
                hand.swell(1f)
                var way = Offset.Zero; var travelled = false; var ended = false
                while (true) {
                    val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                    way = change.position - down.position
                    if (!change.pressed) { ended = change.uptimeMillis - down.uptimeMillis < 300 && way.getDistance() < 8 * d; break }
                    change.consume()
                    if (way.getDistance() > 6 * d) travelled = true
                    if (travelled) {
                        hand.moveTo(change.position)
                        grid.index(change.position.x, change.position.y, drops.size)?.let { hand.chosen = it }
                    }
                }
                if (ended) choosing()
                // Let go, and the sheet settles around the last one, waiting to be tapped.
                else hand.chosen?.let { hand.settle(Offset(grid.centerX(it), grid.centerY(it))) }
            }
        }.clearAndSetSemantics { })
        // The last ring is empty: a drink nobody has made yet.
        Spacer(Modifier.fillMaxSize().drawBehind {
            val last = drops.size - 1; val arm = grid.cell * .13f; val at = Offset(grid.centerX(last), grid.centerY(last))
            val shown = if (hand.lift.value > .1f) 0f else words.value
            if (shown <= 0) return@drawBehind
            drawLine(ink.inkSoft, at - Offset(arm, 0f), at + Offset(arm, 0f), .9f * d, StrokeCap.Round, alpha = shown)
            drawLine(ink.inkSoft, at - Offset(0f, arm), at + Offset(0f, arm), .9f * d, StrokeCap.Round, alpha = shown)
        })
        val fade = Modifier.graphicsLayer { alpha = words.value }
        Box(Modifier.fillMaxSize().padding(insets)) {
            Column((if (beside) Modifier.fillMaxWidth(.38f) else Modifier.fillMaxWidth()).fillMaxHeight().then(fade)) {
                ColourHeading(recipe, chosen?.id == "", menu, had, mine, onClose, if (beside) 27f else 44f, Modifier.padding(start = 19.dp, end = 9.dp, top = 4.dp))
                Spacer(Modifier.weight(1f))
                ColourFoot(mine, { mine = it; hand.calm() }, doors)
            }
        }
    }
}

private const val HEAD = 104f
private const val FOOT = 118f

/** What a finger is doing to the card. */
private class CardHand(private val scope: CoroutineScope) {
    var motion = true
    var chosen by mutableStateOf<Int?>(null)
    var touch by mutableStateOf(Offset.Zero); private set
    var leaving by mutableStateOf(false)
    val lift = Animatable(0f)
    val bloom = Animatable(0f)
    private val pace = spring<Float>(.86f, 580f)

    fun moveTo(point: Offset) { settling?.cancel(); touch = point }
    fun swell(to: Float) { scope.launch { if (motion) lift.animateTo(to, pace) else lift.snapTo(to) } }
    fun calm() { chosen = null; swell(0f) }

    private var settling: kotlinx.coroutines.Job? = null
    fun settle(point: Offset) {
        swell(.6f)
        val from = touch
        settling?.cancel()
        settling = scope.launch {
            if (!motion) { touch = point; return@launch }
            Animatable(0f).animateTo(1f, pace) { touch = from + (point - from) * value }
        }
    }
}

@Composable private fun ColourCard(drops: List<ColourDrop>, grid: ColourGrid, hand: CardHand, mine: () -> Float, modifier: Modifier) {
    val ink = LocalInk.current
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        val brush = remember(drops) { CardBrush(drops) }
        Spacer(modifier.drawBehind {
            brush.set(size, grid, hand.touch, hand.lift.value, mine(), ink.night, hand.chosen, hand.bloom.value)
            drawRect(brush.paint)
        })
    } else Spacer(modifier.drawBehind { drawDrops(drops, grid, hand.chosen, mine(), ink.inkFaint, ink.ink) })
}

/** The card where the system cannot paint it: the same drops, laid out the same way. */
private fun DrawScope.drawDrops(drops: List<ColourDrop>, grid: ColourGrid, chosen: Int?, mine: Float, line: Color, mark: Color) {
    drops.forEachIndexed { index, drop ->
        val at = Offset(grid.centerX(index), grid.centerY(index)); val radius = grid.cell * .38f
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
    private val a = FloatArray(20)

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

    fun set(size: Size, grid: ColourGrid, touch: Offset, lift: Float, mine: Float, night: Boolean, chosen: Int?, bloom: Float) {
        val sky = PaintLight.daylight(LocalTime.now().hour).sky
        floatArrayOf(size.width, size.height, grid.x, grid.y, grid.cell, grid.columns.toFloat(), drops.size.toFloat(), touch.x, touch.y, lift, mine,
            if (night) 1f else 0f, 1f, (chosen ?: -1).toFloat(), bloom, sky.r.toFloat(), sky.g.toFloat(), sky.b.toFloat(), rows.toFloat(), 0f).copyInto(a)
        shader.setFloatUniform("a", a)
    }
}

@Composable private fun ColourHeading(recipe: Recipe?, blank: Boolean, menu: HomeMenu, had: Set<String>, mine: Boolean, onClose: () -> Unit, size: Float, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val name = recipe?.let(words::recipeName).orEmpty()
    val echo = recipe != null && recipe.nameEn.isNotEmpty() && words.showsEnglishEcho(recipe.nameEn, name)
    val title = when { recipe != null -> if (echo) recipe.nameEn else name; blank -> words.tr("调酒台"); else -> "Colours" }
    val serif = echo || words.language in InkType.latinLanguages || recipe == null && !blank
    val caption = when {
        recipe != null -> if (echo) name else recipe.flavors.take(2).joinToString(" · ", transform = words::label)
        blank -> ""
        mine && had.isEmpty() -> words.tr("喝过一杯，就上一格色")
        else -> words.tr("色谱") + " · " + (if (mine) "${menu.drinks.count { it.recipe.cocktailID in had }} / " else "") + menu.drinks.size
    }
    Row(modifier.fillMaxWidth()) {
        BoxWithConstraints(Modifier.weight(1f)) {
            val across = constraints.maxWidth
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                FitLine(title, across, listOf(1f, .86f, .72f, .6f, .5f).map { size * it }, Modifier.heightIn(min = (size * 1.1f).dp).semantics { heading() }) {
                    if (serif) type.numeral(it).copy(letterSpacing = (-.6).sp, lineHeight = (it * 1.1f).sp) else type.display(it * .77f)
                }
                Text(caption, style = type.body(16f), color = ink.inkSoft, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        IconButton(onClose, Modifier.testTag("colours.close")) { Icon(Icons.Outlined.Close, words.tr("返回"), tint = ink.ink) }
    }
}

@Composable private fun ColourFoot(mine: Boolean, pick: (Boolean) -> Unit, doors: List<ColourDoor>) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(Modifier.padding(bottom = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 19.dp), horizontalArrangement = Arrangement.spacedBy(26.dp)) {
            listOf(false to "全部", true to "我喝过的").forEach { (own, title) ->
                val chosen = own == mine
                Box(Modifier.heightIn(min = 48.dp).clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null, role = Role.Tab) { pick(own) }
                    .semantics { selected = chosen }, contentAlignment = Alignment.Center) {
                    Text(words.tr(title), Modifier.drawBehind {
                        if (chosen) drawRect(ink.accent, Offset(0f, size.height + 1.5.dp.toPx()), Size(size.width, 1.5.dp.toPx()))
                    }, style = type.item(18f), color = if (chosen) ink.ink else ink.inkSoft, maxLines = 1, softWrap = false)
                }
            }
        }
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 19.dp), horizontalArrangement = Arrangement.spacedBy(23.dp)) {
            doors.forEach { door ->
                Box(Modifier.heightIn(min = 48.dp).clickable(role = Role.Button, onClick = door.go).testTag("colours." + door.id), contentAlignment = Alignment.Center) {
                    Text(words.tr(door.title), style = type.body(16f), color = ink.ink.copy(alpha = .82f), maxLines = 1, softWrap = false)
                }
            }
        }
    }
}

/** Drinks by the colour they are called, for TalkBack and for the largest type. */
@Composable private fun ColourList(menu: HomeMenu, catalog: Catalog, had: Set<String>, mine: Boolean, pick: (Boolean) -> Unit, doors: List<ColourDoor>, insets: PaddingValues,
    onClose: () -> Unit, choose: (Recipe) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val groups = remember(menu, had, mine) {
        val sorted = menu.drinks.filter { !mine || it.recipe.cocktailID in had }.groupBy { SearchColor.of(it.recipe.look.colors.lastOrNull() ?: "#EEE9D7") }
        SearchColor.entries.mapNotNull { color -> sorted[color]?.let { color to it } }
    }
    LazyColumn(Modifier.fillMaxSize().padding(insets), contentPadding = PaddingValues(bottom = 40.dp)) {
        item("heading") { ColourHeading(null, false, menu, had, mine, onClose, 44f, Modifier.padding(start = 19.dp, end = 9.dp, top = 4.dp)) }
        item("foot") { ColourFoot(mine, pick, doors) }
        groups.forEach { (color, drinks) ->
            item("color-${color.name}") {
                Text(words.tr(color.sourceName), Modifier.padding(start = 19.dp, end = 19.dp, top = 22.dp, bottom = 6.dp).semantics { heading() }, style = type.item(), color = ink.inkSoft)
            }
            items(drinks, key = { it.id }) { drink ->
                Column(Modifier.padding(horizontal = 19.dp)) {
                    Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { choose(drink.recipe) }.heightIn(min = 60.dp).padding(vertical = 8.dp),
                        horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
                        val colors = drink.recipe.look.colors.map { Pigment.of(it).color }.reversed().ifEmpty { listOf(ink.paperShade) }
                        Spacer(Modifier.size(34.dp).background(Brush.verticalGradient(if (colors.size == 1) colors + colors else colors), CircleShape)
                            .border(.6.dp, ink.inkFaint, CircleShape))
                        Text(words.recipeName(drink.recipe), Modifier.weight(1f), style = type.body(19f), color = ink.ink)
                    }
                    HorizontalDivider(color = ink.inkFaint.copy(alpha = .4f))
                }
            }
        }
    }
}
