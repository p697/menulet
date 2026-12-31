package com.ziweiliu.xiaojiudan.ui.party

import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.DeleteOutline
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlin.math.min

/** What an evening asks the app to do. Everything else is a step of `PartyNight` handed to `change`. */
internal class EveningActions(
    /** The menu is ready for the first friend. */
    val invite: () -> Unit = {},
    /** Other drinks from the shelf. */
    val shuffle: () -> Unit = {},
    /** Every drink there is, to pick from. */
    val browse: () -> Unit = {},
    val follow: (PartyNight.Round) -> Unit = {},
    /** Puts the evening away. The bottles that ran out go with it, by `EveningBottle.id`. */
    val keep: (Set<String>) -> Unit = {},
    /** Calls the evening off; nothing of it is kept. */
    val discard: () -> Unit = {},
)

/** What the evening's pages read beside the evening itself. */
internal class EveningShelf(
    /** The bottles tonight's drinks were poured from. */
    val bottles: List<EveningBottle> = emptyList(),
    val programs: Map<String, PreparationProgram> = emptyMap(),
    val hasPlus: Boolean = false,
)

/**
 * 请客: one road from choosing the drinks to putting the evening away; the same phone goes round the table for the
 * orders (iOS `PartyScreen`). `catalog` already holds the menu's own ingredients, `lacking` is what the menu asks for that
 * is not at home, and `busy` is true while the evening is being put away.
 */
@Composable internal fun EveningScreen(night: PartyNight, change: ((PartyNight) -> PartyNight) -> Unit, candidates: List<PartyPick.Candidate>, lacking: List<Ingredient>,
    catalog: Catalog, busy: Boolean, actions: EveningActions, onBack: () -> Unit, shelf: EveningShelf = EveningShelf()) {
    val words = LocalWords.current
    val slip = rememberOrderSlip()
    var calling by rememberSaveable { mutableStateOf(false) }
    // A clean slip is laid out on the way in, so the page being left does not turn a second time.
    fun turn(stage: PartyNight.Stage) { if (!busy) { if (stage == PartyNight.Stage.ordering) slip.next(); change { it.copy(stage = stage) } } }
    // Back is the step before, never the way out from the middle of an order.
    val before: (() -> Unit)? = when (night.stage) {
        PartyNight.Stage.menu -> if (night.orders.isEmpty()) null else ({ turn(PartyNight.Stage.bar) })
        PartyNight.Stage.ordering -> if (slip.taken != null) ({ slip.takeBack(night, change) }) else ({ turn(if (night.orders.isEmpty()) PartyNight.Stage.menu else PartyNight.Stage.bar) })
        PartyNight.Stage.bar -> null
        PartyNight.Stage.closing -> ({ turn(PartyNight.Stage.bar) })
    }
    BackHandler(before != null || busy) { if (!busy) before?.invoke() }
    Column(Modifier.fillMaxSize()) {
        PartyBar(back = { if (!busy) (before ?: onBack)() }) {
            when (night.stage) {
                PartyNight.Stage.menu -> IconButton({ calling = true }, Modifier.testTag("party.discard")) { Icon(Icons.Outlined.DeleteOutline, words.tr("不请了"), tint = LocalInk.current.ink) }
                // A friend is holding this page. Nothing on it changes the menu.
                PartyNight.Stage.ordering -> if (night.orders.isNotEmpty() && slip.taken == null) PartyWord(words.tr("都点好了"), "party.done", LocalInk.current.ink) { turn(PartyNight.Stage.bar) }
                PartyNight.Stage.bar -> PartyWord(words.tr("编辑酒单"), "party.edit", LocalInk.current.ink) { turn(PartyNight.Stage.menu) }
                PartyNight.Stage.closing -> PartyWord(words.tr("再点一杯"), "party.again", LocalInk.current.ink, !busy) { turn(PartyNight.Stage.ordering) }
            }
        }
        PartyTurn(night.stage, { it.ordinal }) { stage ->
            when (stage) {
                PartyNight.Stage.menu -> PartyMenuPage(night, change, candidates, lacking, catalog, shelf, actions)
                PartyNight.Stage.ordering -> PartyOrderPage(night, change, slip, catalog, shelf) { turn(PartyNight.Stage.bar) }
                PartyNight.Stage.bar -> PartyBarPage(night, change, catalog, actions.follow, ::turn)
                PartyNight.Stage.closing -> PartyClosingPage(night, catalog, shelf, busy, actions.keep)
            }
        }
    }
    if (calling) AlertDialog(onDismissRequest = { calling = false }, title = { Text(words.tr("不留这张酒单？")) },
        confirmButton = { TextButton({ calling = false; actions.discard() }, Modifier.testTag("party.discard.confirm")) { Text(words.tr("不请了"), color = LocalInk.current.accent) } },
        dismissButton = { TextButton({ calling = false }) { Text(words.tr("算了")) } })
}

/** Too little at home to write a menu from. */
@Composable internal fun EveningBare(onShelf: () -> Unit, onPick: () -> Unit, onBack: () -> Unit) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    Column(Modifier.fillMaxSize()) {
        PartyBar(onBack)
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(30.dp).widthIn(max = 420.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(words.tr("手边的材料还少"), Modifier.semantics { heading() }, style = type.display(27f), color = ink.ink, textAlign = TextAlign.Center)
                Text(words.tr("至少能调三杯，才好配一张酒单。先去酒架上点几瓶。"), style = type.body(17f), color = ink.ink, textAlign = TextAlign.Center)
                InkButton(words.tr("去酒架"), onShelf, Modifier.padding(top = 14.dp).widthIn(max = 280.dp).fillMaxWidth().testTag("party.shelf"))
                InkButton(words.tr("自己挑"), onPick, Modifier.heightIn(min = 48.dp).testTag("party.byhand"), InkButtonKind.Quiet)
            }
        }
    }
}

// MARK: What the pages share

/** Back at the leading edge, the page's one word at the other. */
@Composable internal fun PartyBar(back: () -> Unit, word: @Composable () -> Unit = {}) {
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(back, Modifier.testTag("party.back")) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, LocalWords.current.tr("返回"), tint = LocalInk.current.ink) }
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) { word() }
    }
}

/** An action that is only its word. */
@Composable internal fun PartyWord(text: String, id: String, color: Color = LocalInk.current.accent, enabled: Boolean = true, style: TextStyle = LocalInkType.current.item(17f), onClick: () -> Unit) {
    Box(Modifier.testTag(id).clickable(enabled = enabled, role = Role.Button, onClick = onClick).heightIn(min = 48.dp).padding(horizontal = 10.dp), contentAlignment = Alignment.Center) {
        Text(text, style = style.upTo(LARGEST_WORDS), color = if (enabled) color else color.copy(alpha = .35f), textAlign = TextAlign.Center)
    }
}

/** The page's one button, at its foot. */
@Composable internal fun PartyButton(text: String, id: String, modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    Box(modifier.fillMaxWidth().padding(horizontal = 21.dp).padding(top = 8.dp, bottom = 12.dp), contentAlignment = Alignment.Center) {
        InkButton(text, onClick, Modifier.widthIn(max = 420.dp).fillMaxWidth().testTag(id), enabled = enabled)
    }
}

/** A row of one drink: its glass, its name, a line under it, and whatever stands at the end. */
@Composable internal fun PartyRow(recipe: Recipe, name: String, line: String, modifier: Modifier = Modifier, under: @Composable () -> Unit = {}, mark: @Composable () -> Unit) {
    val type = LocalInkType.current
    val ink = LocalInk.current
    Row(modifier.heightIn(min = 94.dp).padding(vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
        FolioDrink(recipe, Modifier.size(60.dp, 78.dp), small = true)
        Column(Modifier.weight(1f)) {
            Box { Text(name, style = type.item(20f), color = ink.ink); Box(Modifier.matchParentSize(), contentAlignment = Alignment.BottomStart) { under() } }
            if (line.isNotEmpty()) Text(line, Modifier.padding(top = 3.dp), style = type.body(14.5f), color = ink.inkSoft)
        }
        mark()
    }
}

/** The faint line rows stand on. */
@Composable internal fun Modifier.ruled(): Modifier {
    val color = LocalInk.current.ink.copy(alpha = .1f)
    return drawBehind { drawLine(color, Offset(0f, size.height), Offset(size.width, size.height), .7f * density) }
}

/**
 * An open page: `page` alone, or with `facing` beside it where the window is wide and low enough for two (iOS
 * `PaperSpread`). `page` is told which.
 */
@Composable internal fun PartySpread(facing: @Composable BoxScope.() -> Unit, page: @Composable ColumnScope.(Boolean) -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val open = maxWidth >= 600.dp && maxWidth > maxHeight
        Row(Modifier.fillMaxSize()) {
            Column(Modifier.weight(1f).fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally) { page(open) }
            if (open) Box(Modifier.weight(1f).fillMaxHeight().padding(start = 12.dp, end = 28.dp, top = 4.dp, bottom = 24.dp), contentAlignment = Alignment.Center, content = facing)
        }
    }
}

/** The next step comes in from the side it lies on, a little way; the paper under it stays. */
@Composable internal fun <T> PartyTurn(step: T, place: (T) -> Int, page: @Composable (T) -> Unit) {
    val motion = rememberMotionAllowed()
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    AnimatedContent(step, Modifier.fillMaxSize(), transitionSpec = {
        if (!motion) EnterTransition.None togetherWith ExitTransition.None
        else {
            val way = if ((place(targetState) >= place(initialState)) != rtl) 1 else -1
            val slide = tween<androidx.compose.ui.unit.IntOffset>(360, easing = FastOutSlowInEasing)
            (slideInHorizontally(slide) { it / 5 * way } + fadeIn(tween(260, 60))) togetherWith (slideOutHorizontally(slide) { -it / 5 * way } + fadeOut(tween(180))) using null
        }
    }, label = "evening") { page(it) }
}

/** What a page shows while it is `live`. As it turns away it stays as it was, whatever happens to the evening. */
@Composable internal fun <T> held(live: Boolean, value: T): T {
    val last = remember { mutableListOf(value) }
    if (live) last[0] = value
    return last[0]
}

/** Tonight's menu as it is printed, as large as it fits. It is told by the drinks around it, so TalkBack passes it by. */
@Composable internal fun EveningPicture(menu: DrinkMenu, catalog: Catalog, programs: Map<String, PreparationProgram>, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    val page = rememberMenuPages(menu, catalog, programs).firstOrNull()?.takeIf { menu.drinks.isNotEmpty() }
    BoxWithConstraints(modifier.clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
        val wide = page?.layout?.width ?: 440.0; val high = page?.layout?.height ?: 634.0
        val scale = min(maxWidth.value / wide, maxHeight.value / high)
        if (scale <= 0) return@BoxWithConstraints
        Box(Modifier.size((wide * scale).dp, (high * scale).dp).then(
            // Until something is on it, it is a sheet nobody has painted on.
            if (page == null) Modifier.handFrame(7, ink.inkFaint)
            else Modifier.shadow(6.dp, RectangleShape).background(artColor(page.layout.palette.paper)).clipToBounds())) {
            // A sheet of another shape starts blank: the last picture would only be pulled out of proportion on it.
            if (page != null) key(menu.selectedPosterStyle, page.layout.width, page.layout.height) { MenuArtwork(page, Modifier.fillMaxSize()) }
        }
    }
}

/** What a drink is like, in its own words. */
internal fun DrinkMenu.Drink.line(words: L10n): String = words.recipeContent(snapshot.recipe, snapshot.recipe.tagline)

/** A tick under the finger, or something put down for good. */
internal fun View.felt(kept: Boolean = false) {
    performHapticFeedback(if (!kept) HapticFeedbackConstants.CLOCK_TICK else if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.LONG_PRESS)
}
