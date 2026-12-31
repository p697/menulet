package com.ziweiliu.xiaojiudan.ui.party

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.PaintStroke
import kotlin.math.abs

/** What the friend holding the phone has touched and written, and the order that was just put down. */
@Stable internal class OrderSlip(choice: String? = null, name: String = "", taken: String? = null, private var wrote: String = "", private var wasMade: Boolean = false, turns: Int = 0) {
    /** The drink touched, by its id on the menu. */
    var choice by mutableStateOf(choice)
    var name by mutableStateOf(name)
    /** The order that was just put down, while it can still be taken back. */
    var taken by mutableStateOf(taken); private set
    /** Counts on as the phone goes round, back when an order is taken back. */
    var turns by mutableIntStateOf(turns); private set

    fun put(night: PartyNight, words: L10n, change: ((PartyNight) -> PartyNight) -> Unit) {
        val drink = night.menu.drinks.firstOrNull { it.id == choice } ?: return
        val after = night.order(drink.id, name, words)
        wasMade = drink.id in night.made; wrote = name; taken = after.orders.last().id
        turns++; name = ""; choice = null
        change { after }
    }

    /** The menu as it was a moment ago, with the drink still ticked and the name still written. */
    fun takeBack(night: PartyNight, change: ((PartyNight) -> PartyNight) -> Unit) {
        val order = night.orders.firstOrNull { it.id == taken } ?: return next()
        val again = wasMade
        change { now -> now.cancel(order).let { if (again) it.copy(made = it.made + order.drink) else it } }
        name = wrote; choice = order.drink; taken = null; turns--
    }

    /** A clean slip for whoever comes next. */
    fun next() { if (taken != null) turns++; taken = null; name = ""; choice = null }

    companion object {
        val saver = listSaver<OrderSlip, Any?>({ listOf(it.choice, it.name, it.taken, it.wrote, it.wasMade, it.turns) }) {
            OrderSlip(it[0] as String?, it[1] as String, it[2] as String?, it[3] as String, it[4] as Boolean, it[5] as Int)
        }
    }
}
@Composable internal fun rememberOrderSlip(): OrderSlip = rememberSaveable(saver = OrderSlip.saver) { OrderSlip() }

/** What a friend holds: the drinks, and a place for a name. Nothing here changes the menu. */
@Composable internal fun PartyOrderPage(night: PartyNight, change: ((PartyNight) -> PartyNight) -> Unit, slip: OrderSlip, catalog: Catalog, shelf: EveningShelf, onAll: () -> Unit) {
    val words = LocalWords.current
    val view = LocalView.current
    val focus = LocalFocusManager.current
    // Each friend turns the page on; only taking an order back turns it the other way.
    PartyTurn(slip.turns to slip.taken, { it.first }) { page ->
        val live = page == slip.turns to slip.taken
        val order = held(live, night.orders.firstOrNull { it.id == page.second })
        val drink = night.menu.drinks.firstOrNull { it.id == order?.drink }
        if (order != null && drink != null) Thanks(order, drink, night.menu, onChange = { if (live) { view.felt(); slip.takeBack(night, change) } }, onAll, onNext = { if (live) slip.next() })
        else PartySpread(facing = { EveningPicture(night.menu, catalog, shelf.programs, Modifier.fillMaxSize()) }) { _ ->
            BoxWithConstraints(Modifier.weight(1f).fillMaxWidth().windowInsetsPadding(WindowInsets.ime.exclude(WindowInsets.navigationBars))) {
                // On its side the keyboard leaves room for the name alone; the button is back when the keyboard goes.
                val tight = maxHeight < 170.dp
                Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
                    val choice = held(live, slip.choice)
                    OrderChoices(night.menu, first = held(live, night.orders.isEmpty()), choice, Modifier.weight(1f)) { id ->
                        // Touched again, a drink is let go.
                        if (live) { view.felt(); focus.clearFocus(); slip.choice = if (slip.choice == id) null else id }
                    }
                    // Beside the button, where the keyboard never covers it.
                    InkTextField(held(live, slip.name), { slip.name = it }, words.tr("怎么称呼你"), Modifier.widthIn(max = 462.dp).padding(horizontal = 21.dp).padding(top = 8.dp, bottom = 8.dp).testTag("party.name").semantics { contentDescription = words.tr("怎么称呼你") },
                        style = LocalInkType.current.body(19f), singleLine = true, placeholderColor = LocalInk.current.inkSoft,
                        keyboardOptions = KeyboardOptions(KeyboardCapitalization.Words, autoCorrectEnabled = false, imeAction = ImeAction.Done))
                    if (!tight) PartyButton(words.tr("就要这杯"), "party.confirm", enabled = night.menu.drinks.any { it.id == choice }) { if (live) { view.felt(kept = true); focus.clearFocus(); slip.put(night, words, change) } }
                }
            }
        }
    }
}

/**
 * Where a friend picks a drink. This is the one place the painted menu takes over, its glasses touched instead of these
 * rows: it only has to show `choice` and call `choose` with a drink's id. `first` is true until somebody has ordered, while
 * the host still has to be told to hand the phone on.
 */
@Composable private fun OrderChoices(menu: DrinkMenu, first: Boolean, choice: String?, modifier: Modifier, choose: (String) -> Unit) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    val chosenRow = remember { BringIntoViewRequester() }
    var height by remember { mutableIntStateOf(0) }
    // What was wanted stays in sight above the keyboard.
    LaunchedEffect(choice, height) { if (choice != null) chosenRow.bringIntoView() }
    Column(modifier.onSizeChanged { height = it.height }.verticalScroll(rememberScrollState()).widthIn(max = 682.dp).fillMaxWidth().padding(horizontal = 21.dp).padding(top = 6.dp, bottom = 20.dp)) {
        BalancedText(menu.displayTitle(words), type.display(29f), ink.ink, Modifier.testTag("party.menu").semantics { heading() })
        if (first) Text(words.tr("把手机传给朋友，每人点一杯"), Modifier.padding(top = 6.dp).testTag("party.hand"), style = type.body(16f), color = ink.inkSoft)
        Spacer(Modifier.height(10.dp))
        menu.drinks.forEach { drink ->
            val chosen = choice == drink.id
            PartyRow(drink.snapshot.recipe, menu.drinkName(drink, words), drink.line(words), (if (chosen) Modifier.bringIntoViewRequester(chosenRow) else Modifier).ruled().testTag("party.want.${drink.snapshot.recipe.id}")
                .semantics(mergeDescendants = true) { selected = chosen }.clickable(remember { MutableInteractionSource() }, null, role = Role.RadioButton) { choose(drink.id) },
                under = { OwnPaint(drink.snapshot.recipe, chosen) }) { Tick(chosen) }
        }
    }
}

@Composable private fun Tick(chosen: Boolean) {
    val drawn by animateFloatAsState(if (chosen) 1f else 0f, tween(if (rememberMotionAllowed()) 260 else 0), label = "tick")
    HandCheck(Modifier.size(26.dp), LocalInk.current.accent, drawn)
}

/** The name of a drink that is wanted gets a stroke of its own colour. */
@Composable private fun OwnPaint(recipe: Recipe, chosen: Boolean) {
    val run by animateFloatAsState(if (chosen) 1f else 0f, tween(if (rememberMotionAllowed()) 340 else 0), label = "own paint")
    if (run <= 0f) return
    val color = remember(recipe.id) { recipe.look.colors.map(Pigment::of).minByOrNull { abs(it.low - .3) } ?: Pigment.of("#AE4028") }
    PaintStroke(color, recipe.id.length, Modifier.fillMaxWidth().offset(y = 4.dp).height(7.dp).drawWithContent {
        val rtl = layoutDirection == LayoutDirection.Rtl
        clipRect(left = if (rtl) size.width * (1 - run) else 0f, right = if (rtl) size.width else size.width * run) { this@drawWithContent.drawContent() }
    })
}

/** It is written down; the phone goes on to someone else. */
@Composable private fun Thanks(order: PartyNight.Order, drink: DrinkMenu.Drink, menu: DrinkMenu, onChange: () -> Unit, onAll: () -> Unit, onNext: () -> Unit) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    PartySpread(facing = { FolioDrink(drink.snapshot.recipe, Modifier.fillMaxSize().padding(24.dp)) }) { open ->
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).heightIn(min = maxHeight).padding(horizontal = 24.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically)) {
                if (!open) FolioDrink(drink.snapshot.recipe, Modifier.size(240.dp))
                Text(words.tr("{0}的{1}", order.guest, menu.drinkName(drink, words)), Modifier.testTag("party.thanks").semantics { heading(); liveRegion = LiveRegionMode.Polite }, style = type.display(27f), color = ink.ink, textAlign = TextAlign.Center)
                Text(words.tr("记下了，把手机给下一位"), style = type.body(17f), color = ink.inkSoft, textAlign = TextAlign.Center)
            }
        }
        @OptIn(ExperimentalLayoutApi::class)
        FlowRow(Modifier.padding(horizontal = 21.dp), horizontalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterHorizontally)) {
            PartyWord(words.tr("换一杯"), "party.change", onClick = onChange)
            PartyWord(words.tr("都点好了"), "party.all", onClick = onAll)
        }
        PartyButton(words.tr("下一位"), "party.next", onClick = onNext)
    }
}
