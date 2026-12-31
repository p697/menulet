package com.ziweiliu.xiaojiudan.ui.party

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.ink.*

/** Behind the bar: the same drinks together, the light ones first, and what all of them need. */
@Composable internal fun PartyBarPage(night: PartyNight, change: ((PartyNight) -> PartyNight) -> Unit, catalog: Catalog, follow: (PartyNight.Round) -> Unit, turn: (PartyNight.Stage) -> Unit) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    val view = LocalView.current
    val rounds = remember(night.orders, night.menu, catalog, words) { night.rounds(catalog, words) }
    val next = rounds.firstOrNull { it.id !in night.made }
    PartySpread(facing = { Supplies(rounds, catalog, Modifier.align(Alignment.TopStart).verticalScroll(rememberScrollState()).padding(top = 14.dp)) }) { open ->
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).widthIn(max = 682.dp).fillMaxWidth().padding(horizontal = 21.dp).padding(top = 6.dp, bottom = 24.dp)) {
            Text(words.count("{0} 杯", night.orders.size), Modifier.testTag("party.count").semantics { heading() }, style = type.display(29f), color = ink.ink)
            if (rounds.size > 1) Text(words.tr("一样的放一起，淡的先调"), Modifier.padding(top = 6.dp), style = type.body(16f), color = ink.inkSoft)
            Spacer(Modifier.height(10.dp))
            rounds.forEach { round ->
                key(round.id) {
                    val done = round.id in night.made
                    val shown by animateFloatAsState(if (done) .45f else 1f, tween(240), label = "handed over")
                    Row(Modifier.ruled(), verticalAlignment = Alignment.CenterVertically) {
                        PartyRow(round.drink.snapshot.recipe, round.name, round.orders.joinToString(words.listSeparator) { it.guest },
                            Modifier.weight(1f).testTag("party.round.${round.drink.snapshot.recipe.id}").clickable(role = Role.Button) { follow(round) }.semantics(mergeDescendants = true) { }.graphicsLayer { alpha = shown }) {
                            Text(words.reading("×${round.count}"), style = type.hand(26f), color = ink.accent)
                        }
                        Box(Modifier.padding(start = 6.dp).size(48.dp, 60.dp).testTag("party.made.${round.drink.snapshot.recipe.id}")
                            .clickable(remember { MutableInteractionSource() }, null, role = Role.Checkbox) { view.felt(); change { it.toggleMade(round.id) } }
                            .semantics { selected = done; contentDescription = words.tr("调好了") + words.listSeparator + round.name }, contentAlignment = Alignment.Center) { TickCircle(done) }
                    }
                }
            }
            Row(Modifier.padding(top = 8.dp).offset(x = (-10).dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                PartyWord(words.tr("再点一杯"), "party.more", style = type.body(17f)) { turn(PartyNight.Stage.ordering) }
                if (next != null && rounds.isNotEmpty()) PartyWord(words.tr("散场"), "party.close", style = type.body(17f)) { turn(PartyNight.Stage.closing) }
            }
            if (!open) Supplies(rounds, catalog, Modifier.padding(top = 20.dp))
        }
        if (next != null) PartyButton(if (night.made.isEmpty()) words.tr("开调") else words.tr("接着调{0}", next.name), "party.mix") { follow(next) }
        else PartyButton(words.tr("散场"), "party.close", enabled = rounds.isNotEmpty()) { turn(PartyNight.Stage.closing) }
    }
}

/** Everything the rounds need, added up. */
@Composable private fun Supplies(rounds: List<PartyNight.Round>, catalog: Catalog, modifier: Modifier) {
    val words = LocalWords.current
    val supplies = remember(rounds, catalog, words) { PartyNight.supplies(rounds, catalog, words) }
    if (supplies.isEmpty()) return
    Column(modifier.fillMaxWidth()) {
        Text(words.tr("一共要用"), Modifier.padding(bottom = 4.dp).semantics { heading() }, style = LocalInkType.current.body(17f), color = LocalInk.current.inkSoft)
        supplies.forEach { supply ->
            InkMeasureLine(supply.name, Serving.text(supply.amount, ounces = words.ounces, l10n = words), null, false, emptyList(), Modifier.testTag("party.supply.${supply.ingredient}"), hand = true)
        }
    }
}

/** The one time the app asks what is left. */
@Composable internal fun PartyClosingPage(night: PartyNight, catalog: Catalog, shelf: EveningShelf, busy: Boolean, keep: (Set<String>) -> Unit) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    val view = LocalView.current
    var emptied by rememberSaveable { mutableStateOf(emptyList<String>()) }
    val made = remember(night, catalog, words) { night.served(catalog, words).sumOf { it.count } }
    PartySpread(facing = { EveningPicture(night.menu, catalog, shelf.programs, Modifier.fillMaxSize()) }) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).widthIn(max = 682.dp).fillMaxWidth().padding(horizontal = 21.dp).padding(top = 6.dp, bottom = 20.dp)) {
            Text(words.count("今晚调了 {0} 杯", made), Modifier.testTag("party.total").semantics { heading() }, style = type.display(29f), color = ink.ink)
            Text(words.tr(if (shelf.bottles.isEmpty()) "收好，留个纪念。" else "哪瓶见底了，点一下。没有就直接收好。"), Modifier.padding(top = 5.dp, bottom = 20.dp), style = type.body(17f), color = ink.inkSoft)
            Pans(shelf.bottles, emptied) { bottle -> if (!busy) { view.felt(); emptied = if (bottle in emptied) emptied - bottle else emptied + bottle } }
        }
        PartyButton(words.tr("收好"), "party.keep", enabled = !busy) { keep(emptied.intersect(shelf.bottles.map { it.id }.toSet())) }
    }
}

/** The bottles as the shelf shows them. One that ran out dries up and is crossed off. */
@Composable private fun Pans(bottles: List<EveningBottle>, emptied: List<String>, tap: (String) -> Unit) {
    val type = LocalInkType.current
    val ink = LocalInk.current
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val large = LocalDensity.current.fontScale > 1.35f
        val columns = if (large) 1 else ((maxWidth.value + 4) / (if (maxWidth > 560.dp) 104 else 82)).toInt().coerceAtLeast(1)
        Column(verticalArrangement = Arrangement.spacedBy(if (large) 2.dp else 12.dp)) {
            bottles.chunked(columns).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    row.forEach { bottle ->
                        val dry = bottle.id in emptied
                        val struck by animateFloatAsState(if (dry) 1f else 0f, tween(260), label = "crossed off")
                        val tapped = Modifier.weight(1f).testTag("party.bottle.${bottle.id}").semantics(mergeDescendants = true) { selected = dry }
                            .clickable(remember { MutableInteractionSource() }, null, role = Role.Checkbox) { tap(bottle.id) }
                        val name = @Composable { size: Float ->
                            Box {
                                Text(bottle.label, style = type.body(size), color = if (dry) ink.inkSoft else ink.ink, maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = if (large) TextAlign.Start else TextAlign.Center)
                                HandStrike(Modifier.matchParentSize(), struck)
                            }
                        }
                        if (large) Row(tapped.heightIn(min = 60.dp), horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
                            PaintPan(bottle.ingredient, !dry, Modifier.size(56.dp, 52.dp).alpha(if (dry) .36f else 1f)); name(17f)
                        } else Column(tapped.heightIn(min = 78.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            PaintPan(bottle.ingredient, !dry, Modifier.size(60.dp, 56.dp).alpha(if (dry) .36f else 1f)); name(13f)
                        }
                    }
                    repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}
