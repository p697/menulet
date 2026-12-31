package com.ziweiliu.xiaojiudan.ui.today

import android.icu.text.BreakIterator
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.util.lerp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.JournalEntry
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.*
import com.ziweiliu.xiaojiudan.ui.tr
import com.ziweiliu.xiaojiudan.ui.upTo
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlin.math.max
import kotlin.math.sqrt

/** What today's page asks the app to do. A glass filled by hand is kept by [PourKeeper], whatever page it stands on. */
internal class TodayActions(
    /** "真喝了一杯". Answers with the entry it wrote, if it wrote one. */
    val drink: (Recipe, (JournalEntry?) -> Unit) -> Unit = { _, _ -> },
    val takeBack: (JournalEntry) -> Unit = {},
    /** What was written about today's drink. */
    val open: (Recipe) -> Unit = {},
    /** The picture this month is turning into. */
    val month: (() -> Unit)? = null,
    val recipe: (String) -> Unit = {},
    /** One's own mixing, always, whatever was on the counter last. */
    val counter: () -> Unit = {},
    /** Whether a day has just taken its colour for the first time ever. Answers true once. */
    val isFirstColour: () -> Boolean = { false },
)

/**
 * The first page (iOS `MenuScreen`, `DrinkFront` and `TodayPage`): one drink a day, empty until a hand fills it, why it is
 * this one, and the month so far. Swipe for another; pushed up, or by its button, it becomes its recipe. `reason` is already
 * in the reader's words, `marks` holds every day with something in it, `drunk` the recipes in today's journal and `front` the
 * drinks a swipe goes on to.
 */
@Composable internal fun TodayPage(day: Day, pick: Recipe?, reason: String?, marks: Map<Day, DayMark>, drunk: Set<String>, actions: TodayActions,
    front: List<Recipe>, catalog: Catalog, insets: PaddingValues, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val density = LocalDensity.current
    val direction = LocalLayoutDirection.current
    val words = LocalWords.current
    val stage = remember { PaintStage.shared(context) }
    val motion = rememberMotionAllowed()
    val scope = rememberCoroutineScope()
    val large = density.fontScale >= 1.5f
    val viewing = DrinkDeck.viewing
    val isOpen = marks[day] == null
    /** What was poured, for the rest of the day; until then what the day asks for. */
    val todays = marks[day]?.recipe?.takeIf(PaintShelf::has) ?: pick ?: front.firstOrNull()
    // Set as the page opens, so pouring another drink does not shuffle the ones around it.
    val daily = remember(day, pick?.id, front) { (listOfNotNull(todays, pick) + front).distinctBy { it.id }.filter(PaintShelf::has) }
    val deck = DrinkDeck.picked.ifEmpty { daily }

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
    fun entrance(of: Recipe) = if (isOpen && (of.id == pick?.id || of.id == todays?.id)) PaintMotion.Entrance.Waiting else PaintMotion.Entrance.Wet
    LaunchedEffect(day, todays?.id) {
        val before = DrinkDeck.opened
        if (before == day) return@LaunchedEffect
        DrinkDeck.opened = day
        // A colour chosen before this page was ever seen is what it opens on.
        if (before == null && stage.drink != null) return@LaunchedEffect
        val drink = todays?.let { PaintShelf.of(it, catalog) } ?: return@LaunchedEffect
        // Last night's glass goes back on the shelf.
        DrinkDeck.picked = emptyList()
        stage.show(drink, if (isOpen) PaintMotion.Entrance.Waiting else PaintMotion.Entrance.Painted)
        if (daily.size > 1) stage.warm(listOf(daily.last().id, daily[1].id))
    }

    fun step(by: Int) {
        if (deck.size < 2) return
        DrinkDeck.viewing = null
        val from = deck.indexOfFirst { it.id == stage.heading?.id }.let { if (it < 0) (if (by > 0) -1 else 0) else it }
        val next = Math.floorMod(from + by, deck.size)
        val drink = PaintShelf.of(deck[next], catalog) ?: return
        stage.turn(drink, by.toDouble(), entrance(deck[next]))
        stage.warm(listOf(deck[Math.floorMod(next + by, deck.size)].id))
    }
    /** A day's glass slides in from its side of the month. */
    fun bring(drink: PaintDrink, entrance: PaintMotion.Entrance, later: Boolean) {
        if (stage.heading?.id == drink.id) stage.show(drink, entrance)
        else stage.turn(drink, if (later == (direction == LayoutDirection.Ltr)) 1.0 else -1.0, entrance = entrance)
    }
    fun goBack() {
        if (DrinkDeck.viewing == null && stage.heading?.id == todays?.id) return
        val drink = todays?.let { PaintShelf.of(it, catalog) } ?: return
        DrinkDeck.picked = emptyList()
        bring(drink, if (isOpen) PaintMotion.Entrance.Waiting else PaintMotion.Entrance.Painted, later = true)
    }
    fun look(mark: DayMark) {
        val recipe = mark.recipe ?: return
        // A drink of the reader's own has no print to stand here; its page has it.
        val drink = PaintShelf.of(recipe, catalog) ?: run { if (catalog.recipe(recipe.id) != null) actions.recipe(recipe.id); return }
        val later = DrinkDeck.viewing?.let { mark.day > it } == true
        DrinkDeck.viewing = mark.day
        bring(drink, PaintMotion.Entrance.Painted, later)
    }
    val placed = remember { arrayOfNulls<PaintStand>(1) }
    /** The glass goes first. Just before it is there the recipe takes it over, so its words are up as it lands. */
    fun enter(recipe: Recipe) {
        if (leaving) return
        if (!motion || stage.isTurning || stage.drink?.id != recipe.id) { actions.recipe(recipe.id); return }
        leaving = true
        scope.launch {
            val way = launch { pushed.animateTo(1f, tween(300)) }
            snapshotFlow { pushed.value }.first { it > .88f }
            way.cancel()
            RecipeStand.handed = recipe.id; RecipeStand.from = placed[0]
            actions.recipe(recipe.id)
        }
    }
    /** Pushed far or fast enough the page goes on to the recipe; let go sooner, it comes back down. */
    fun push(lift: PaintLift, recipe: Recipe) {
        if (leaving) return
        val up = lift.up / density.density; val speed = lift.speed?.div(density.density)
        if (speed == null) { if (motion) scope.launch { pushed.snapTo((up / 260).coerceIn(0f, 1f)) } }
        else if (up > 91 || speed > 600) enter(recipe)
        else scope.launch { pushed.animateTo(0f, spring(.86f, 220f)) }
    }

    // The colour on its way from the glass to its day. The day is written down with the last drop; its place in the row
    // only takes the colour once it gets there.
    val flight = remember { Animatable(0f) }
    var bead by remember { mutableStateOf<Pigment?>(null) }
    var held by remember { mutableStateOf<HeldMark?>(null) }
    var landed by remember { mutableStateOf(false) }
    // What the last tap wrote, for as long as it can be taken back from here.
    var made by remember { mutableStateOf<Pair<String, JournalEntry>?>(null) }
    val patience = LocalAccessibilityManager.current
    LaunchedEffect(made) {
        if (made == null) return@LaunchedEffect
        delay(patience?.calculateRecommendedTimeoutMillis(8_000, containsText = true, containsControls = true) ?: 8_000)
        made = null
    }
    var isTelling by remember { mutableStateOf(false) }
    val seen = remember { intArrayOf(stage.fills) }
    val mark = marks[day]
    // The day as it was until the last drop; by the time this page hears of it, the new one may be written down.
    val before = remember { arrayOf(mark) }
    if (stage.fills == seen[0]) before[0] = mark
    LaunchedEffect(stage.fills) {
        if (stage.fills == seen[0]) return@LaunchedEffect
        seen[0] = stage.fills
        DrinkDeck.viewing = null
        val drink = stage.drink?.let { catalog.recipe(it.id) } ?: return@LaunchedEffect
        // A day whose drink was really had keeps that one, and the same glass again changes nothing.
        val old = before[0]
        if (old != null && (old.isDrunk || old.recipe?.id == drink.id)) return@LaunchedEffect
        val isFirst = actions.isFirstColour()
        try {
            // Settled while the fruit still falls and the line is hidden, so it never comes up through another.
            isTelling = isFirst
            if (motion) {
                held = HeldMark(old)
                flight.snapTo(0f)
                bead = drink.look.colors.firstOrNull()?.let(Pigment::of)
                flight.animateTo(1f, tween(700, easing = LinearEasing))
                bead = null; held = null; landed = true
                stage.land()
                delay(260)
                landed = false
            }
            if (isFirst) {
                // Counted from when it can be read.
                snapshotFlow { stage.isBusy }.first { !it }
                delay(4_000)
            }
        } finally { bead = null; held = null; landed = false; isTelling = false }
    }
    val shownMarks = held?.let { before -> if (before.mark == null) marks - day else marks + (day to before.mark) } ?: marks

    val recipe = deck.firstOrNull { it.id == stage.drink?.id } ?: stage.drink?.let { catalog.recipe(it.id) } ?: deck.firstOrNull() ?: return
    val corner = remember { arrayOf(Offset.Zero) }
    val spot = remember { arrayOf(Offset.Zero) }
    val sheet = remember { SheetRoom() }
    BoxWithConstraints(modifier.fillMaxSize().onGloballyPositioned { corner[0] = it.positionInRoot() }) {
        val room = PaintRoom(insets, direction, density, constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat())
        val d = density.density; val beside = room.beside
        val names = DrinkNames.of(recipe, upright = !large && !beside)
        // The recipe has no primary navigation. Account for the strip it will gain.
        val recipeRoom = PaintRoom(PaddingValues(top = insets.calculateTopPadding(), bottom = with(density) {
            WindowInsets.navigationBars.getBottom(density).toDp()
        }, start = insets.calculateStartPadding(direction), end = insets.calculateEndPadding(direction)),
            direction, density, constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat())
        val there = RecipeStand.area(recipeRoom, d)
        // Between the words, wherever they end: the glass gives way to them and never lies under them.
        fun here(): Rect = if (beside) room.aside(.5f, room.top + 8 * d, room.top + room.height - 22 * d) else {
            val top = room.top + sheet.head + 6 * d
            Rect(room.left, top, room.left + room.width, max(top + 120 * d, room.top + room.height - sheet.foot - 8 * d))
        }
        PaintCanvas(stage, remember(recipe, catalog) { PaintShelf.of(recipe, catalog) }, Modifier.fillMaxSize()) { drink, _ ->
            val way = pushed.value; val from = here()
            val area = Rect(lerp(from.left, there.left, way), lerp(from.top, there.top, way), lerp(from.right, there.right, way), lerp(from.bottom, there.bottom, way))
            PaintStand.of(drink, area, lerp(area.bottom + room.height, RecipeStand.fade(there, recipeRoom, d), way), if (names.upright && sheet.name > sheet.head) 40 * d * (1 - way) else 0f, density).also { placed[0] = it }
        }
        // The sheet itself, for a finger or for TalkBack.
        val fill = words.tr("倒满这杯"); val another = words.tr("换一杯"); val waits = words.tr("今天还没倒")
        val isWaiting = isOpen && recipe.id == todays?.id && viewing == null
        // A day that is written down while the finger is still on its glass must not take the finger off it.
        val turning by rememberUpdatedState<(Double) -> Unit> { step(it.toInt()) }
        val lifting by rememberUpdatedState<(PaintLift) -> Unit> { push(it, recipe) }
        Box(Modifier.fillMaxSize().padding(insets).testTag("home.glass")
            .paintTouches(stage, if (deck.size > 1) { way -> turning(way) } else null, { lifting(it) })
            .semantics {
                contentDescription = words.recipeName(recipe)
                if (isWaiting) stateDescription = waits
                onClick(fill) { stage.finish(); true }
                if (deck.size > 1) customActions = listOf(CustomAccessibilityAction(another) { step(1); true })
            })
        val hidden = leaving || stage.isTurning
        val shown = animateFloatAsState(if (hidden) 0f else 1f, tween(if (motion) 240 else 0), label = "words")
        val name = animateFloatAsState(if (stage.isBusy) .12f else 1f, tween(if (motion) 300 else 0), label = "name")
        val tools = animateFloatAsState(if (leaving) 0f else 1f, tween(if (motion) 240 else 0), label = "actions")
        fun clear() = (1 - pushed.value * 2.2f).coerceIn(0f, 1f)

        val head: @Composable () -> Unit = {
            // The pour falls through the name, which steps back for it.
            Column(Modifier.fillMaxWidth()) {
                DayLine(day, viewing?.let(shownMarks::get), viewing != null || recipe.id != todays?.id, recipe.id == todays?.id, ::goBack,
                    Modifier.graphicsLayer { alpha = tools.value * name.value * clear() })
                key(recipe.id) {
                    Row(Modifier.graphicsLayer { alpha = shown.value * name.value * clear(); compositingStrategy = CompositingStrategy.ModulateAlpha }, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            PosterTitle(names.poster, names.serif)
                            if (names.own != null && !names.upright) Text(names.own, style = LocalInkType.current.body(19f).upTo(1.5f), color = LocalInk.current.ink)
                        }
                        // It may run on down beside the glass, which moves over for it.
                        if (names.upright) UprightName(names.own!!, Modifier.hanging { sheet.name = it + 24 * d }.padding(top = 14.dp))
                    }
                }
            }
        }
        val tale: @Composable () -> Unit = {
            key(recipe.id) {
                Tale(stage, recipe, reason.takeIf { recipe.id == pick?.id && viewing == null && isOpen }, isTelling, day, large, beside,
                    Modifier.graphicsLayer { alpha = shown.value * clear() })
            }
        }
        val foot: @Composable () -> Unit = {
            Column(Modifier.fillMaxWidth()) {
                val had = recipe.id in drunk
                val isPoured by remember(stage) { derivedStateOf { stage.poured >= .999 } }
                val asks = isPoured && !stage.isBusy && !stage.isTurning && viewing == null && held == null && (had || mark?.recipe?.id == recipe.id)
                val middle: @Composable (Modifier) -> Unit = { Middle(stage, catalog, asks, had, { if (had) actions.open(recipe) else actions.drink(recipe) { entry -> made = entry?.let { recipe.id to it } } },
                    made?.takeIf { it.first == recipe.id }?.let { (_, entry) -> { actions.takeBack(entry); made = null } }, it) }
                if (large) middle(Modifier.fillMaxWidth().graphicsLayer { alpha = shown.value * clear() })
                remember(recipe, catalog) { PaintShelf.of(recipe, catalog) }?.let { PaintBar(stage, it, Modifier.graphicsLayer { alpha = shown.value * clear() }) }
                Row(Modifier.fillMaxWidth().heightIn(min = 50.dp).graphicsLayer { alpha = tools.value * clear() },
                    horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Word(tr("自己调"), null, "home.counter", actions.counter)
                    Box(Modifier.weight(1f), contentAlignment = Alignment.Center) { if (!large) middle(Modifier) }
                    Word(tr("配方") + " ↑", tr("配方") + words.listSeparator + words.recipeName(recipe), "home.recipe") { enter(recipe) }
                }
                MonthStrip(day, shownMarks, viewing, landed, actions.month, ::look, ::goBack, { spot[0] = it }, Modifier.graphicsLayer { alpha = tools.value * clear() })
            }
        }
        Box(Modifier.fillMaxSize().padding(insets), contentAlignment = Alignment.TopCenter) {
            if (beside) Column(Modifier.align(Alignment.TopStart).fillMaxWidth(.5f).fillMaxHeight().padding(start = 19.dp, end = 8.dp).verticalScroll(rememberScrollState())) {
                val tall = with(density) { room.height.toDp() }
                Column(Modifier.heightIn(min = tall).padding(top = 4.dp), verticalArrangement = Arrangement.SpaceBetween) { head(); Column { tale(); foot() } }
            } else DaySheet(sheet, scrolls = large || room.height < 500 * d, head, tale, foot, Modifier.widthIn(max = 900.dp).fillMaxSize().padding(horizontal = 19.dp).padding(top = 6.dp))
        }
        bead?.let { color ->
            Spacer(Modifier.fillMaxSize().drawBehind {
                // Thrown up out of the glass so high, it falls the rest of the way in the time that is left.
                val t = flight.value; val to = spot[0] - corner[0]
                val from = PaintShelf.of(recipe, catalog)?.let {
                    val glass = PaintStand.of(it, here(), size.height, if (names.upright && sheet.name > sheet.head) 40 * d else 0f, density)
                    Offset(glass.center.x, glass.center.y - glass.side / 2 + it.level(1.0).toFloat() * glass.side)
                } ?: here().center
                val up = 44 * d; val start = 2 * up + 2 * sqrt(up * up + up * max(1f, to.y - from.y))
                drawCircle(color.color, 11 * d * (1 - .66f * t), Offset(lerp(from.x, to.x, t), from.y - start * t + (start + to.y - from.y) * t * t))
            })
        }
    }
}

/** What stood in today's place before the colour now on its way. */
private class HeldMark(val mark: DayMark?)

/** How much of the page the words above and below the glass take, in pixels from the top and bottom of its room. */
private class SheetRoom {
    var head by mutableFloatStateOf(0f)
    var foot by mutableFloatStateOf(0f)
    /** How far down a name set upright reaches, from where the head begins. */
    var name by mutableFloatStateOf(0f)
}

/** Takes no height of its own and tells how much it has: what hangs here runs on down over the page. */
private fun Modifier.hanging(tall: (Float) -> Unit) = layout { measurable, constraints ->
    val hung = measurable.measure(constraints.copy(minHeight = 0, maxHeight = Constraints.Infinity))
    tall(hung.height.toFloat())
    layout(hung.width, 0) { hung.place(0, 0) }
}

/** The words around the glass. The tale is as long as it is: the glass gives way first, and only a page with no room left scrolls it. */
@Composable private fun DaySheet(sheet: SheetRoom, scrolls: Boolean, head: @Composable () -> Unit, tale: @Composable () -> Unit, foot: @Composable () -> Unit, modifier: Modifier) {
    Layout({ Box { head() }; Box(if (scrolls) Modifier.verticalScroll(rememberScrollState()) else Modifier) { tale() }; Box { foot() } }, modifier) { (top, middle, bottom), constraints ->
        val loose = Constraints(minWidth = constraints.maxWidth, maxWidth = constraints.maxWidth)
        val first = top.measure(loose); val last = bottom.measure(loose)
        val room = constraints.maxHeight - first.height - last.height
        val told = middle.measure(if (scrolls) loose.copy(maxHeight = max(44.dp.roundToPx(), room - 130.dp.roundToPx())) else loose)
        val inset = 6.dp.toPx()
        sheet.head = first.height + inset
        sheet.foot = (last.height + told.height).toFloat()
        layout(constraints.maxWidth, constraints.maxHeight) {
            first.place(0, 0)
            last.place(0, constraints.maxHeight - last.height)
            told.place(0, constraints.maxHeight - last.height - told.height)
        }
    }
}

/** Which day this glass belongs to, and the way back to today's. "今天" is what the tab underneath says already. */
@Composable private fun DayLine(day: Day, viewed: DayMark?, isAway: Boolean, isTodays: Boolean, back: () -> Unit, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val style = LocalInkType.current.body(15f).upTo(1.6f)
    // The way back is a full finger tall without pushing the name down.
    Row(modifier.heightIn(min = 24.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
        val said = if (viewed != null) viewed.day.short(words) + words.clauseSeparator + words.tr(if (viewed.isDrunk) "喝过" else "倒过") else if (isTodays) day.short(words) else null
        said?.let { Text(it, style = style, color = ink.inkSoft, maxLines = 1) }
        if (isAway) Text(words.tr("回到今天"), Modifier.reach(48.dp).clickable(role = Role.Button, onClick = back).testTag("home.today").wrapContentHeight(), style = style, color = ink.accent, maxLines = 1)
    }
}

/** As tall as a finger needs, in the room its words take. */
private fun Modifier.reach(tall: Dp) = layout { measurable, constraints ->
    val own = measurable.maxIntrinsicHeight(constraints.maxWidth); val least = max(own, tall.roundToPx())
    val whole = measurable.measure(constraints.copy(minHeight = least, maxHeight = least))
    layout(whole.width, own) { whole.place(0, (own - least) / 2) }
}

/** Why it is today's while the glass is empty, and something about the drink once it is full. Always whole, in one size. */
@Composable private fun Tale(stage: PaintStage, recipe: Recipe, reason: String?, isTelling: Boolean, day: Day, large: Boolean, beside: Boolean, modifier: Modifier) {
    val words = LocalWords.current
    val motion = rememberMotionAllowed()
    val full by remember(stage) { derivedStateOf { stage.poured >= .999 } }
    val empty by remember(stage) { derivedStateOf { stage.poured <= .001 } }
    val tagline = words.recipeContent(recipe, recipe.tagline)
    val rest = reason ?: tagline
    val story = remember(recipe, words, large) { if (large) tagline else brief(recipe, words) }
    val told = if (isTelling) words.tr("今天的颜色，留在{0}里了", day.monthName(words)) else if (full) story else rest
    val shown = animateFloatAsState(if (stage.isBusy || !(full || empty)) 0f else 1f, tween(if (motion) 350 else 0), label = "tale")
    val style = LocalInkType.current.body(15.5f).copy(textAlign = if (beside) TextAlign.Start else TextAlign.Center)
    val color = LocalInk.current.ink
    val align = if (beside) Alignment.CenterStart else Alignment.Center
    val lines = with(LocalDensity.current) { (15.5f * 1.45f).sp.toDp() * if (large) 1 else 2 }
    Box(modifier.fillMaxWidth().padding(bottom = 8.dp).heightIn(min = lines).graphicsLayer { alpha = shown.value }.testTag("home.tale"), contentAlignment = align) {
        // Room for whatever this glass will say, so that it does not move as the words change.
        for (other in setOf(rest, story)) if (other != told) BalancedText(other, style, color, Modifier.graphicsLayer { alpha = 0f }.clearAndSetSemantics { })
        Crossfade(told, animationSpec = tween(if (motion) 350 else 0), label = "words") { text ->
            Box(Modifier.fillMaxWidth(), contentAlignment = align) { BalancedText(text, style, color) }
        }
    }
}

/** As much of a drink's story as two lines hold, in whole sentences. */
internal fun brief(recipe: Recipe, words: L10n): String {
    val story = recipe.story?.let { words.recipeContent(recipe, it) }.orEmpty()
    val limit = if (words.isChinese || words.language in setOf("ja", "ko")) 46 else 96
    val sentences = BreakIterator.getSentenceInstance(words.locale).apply { setText(story) }
    var end = 0
    while (true) {
        val next = sentences.next()
        if (next == BreakIterator.DONE || story.substring(0, next).trim().length > limit) break
        end = next
    }
    return story.substring(0, end).trim().ifEmpty { words.recipeContent(recipe, recipe.tagline) }
}

/** What to do with the glass, or what is going into it. Both take the same place, so no word lies on the glass. */
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun Middle(stage: PaintStage, catalog: Catalog, asks: Boolean, had: Boolean, act: () -> Unit, undo: (() -> Unit)?, modifier: Modifier) {
    val type = LocalInkType.current
    val ink = LocalInk.current
    val partial by remember(stage) { derivedStateOf { stage.poured > .001 && stage.poured < .999 } }
    Box(modifier.heightIn(min = 48.dp), contentAlignment = Alignment.Center) {
        when {
            asks -> FlowRow(horizontalArrangement = Arrangement.Center) {
                Box(Modifier.heightIn(min = 48.dp).clickable(role = Role.Button, onClick = act).testTag(if (had) "home.had" else "home.sip").padding(horizontal = 8.dp), contentAlignment = Alignment.Center) {
                    Text(tr(if (had) "喝过了" else "真喝了一杯？"), style = type.item(17f), color = ink.accent, textAlign = TextAlign.Center)
                }
                if (had && undo != null) Box(Modifier.heightIn(min = 48.dp).clickable(role = Role.Button, onClick = undo).testTag("home.undo").padding(horizontal = 8.dp), contentAlignment = Alignment.Center) {
                    Text(tr("撤销"), style = type.body(16f), color = ink.inkSoft)
                }
            }
            stage.isBusy -> PourLabel(stage, catalog)
            else -> Text(tr(if (partial) "按住，接着倒" else "按住，倒酒"), style = type.body(16f), color = ink.lamplit, textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable private fun Word(text: String, label: String?, tag: String, onClick: () -> Unit) = Box(Modifier.widthIn(min = 48.dp).heightIn(min = 48.dp).testTag(tag)
    .clickable(role = Role.Button, onClick = onClick), contentAlignment = Alignment.CenterStart) {
    Text(text, if (label == null) Modifier else Modifier.clearAndSetSemantics { contentDescription = label }, style = LocalInkType.current.item(17f), color = LocalInk.current.ink, maxLines = 1, softWrap = false)
}
