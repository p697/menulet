package com.ziweiliu.xiaojiudan.ui.party

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.PageBar
import com.ziweiliu.xiaojiudan.ui.ink.*

/** What an evening asks the app to do. Everything else is a step of `PartyNight` handed to `change`. */
internal class EveningActions(
    /** The menu is ready for the first friend. */
    val invite: () -> Unit = {},
    /** Other drinks from the shelf. */
    val shuffle: () -> Unit = {},
    /** Every drink there is, to pick from. */
    val browse: () -> Unit = {},
    val follow: (PartyNight.Round) -> Unit = {},
    /** Puts the evening away. The bottles that ran out go with it. */
    val keep: (Set<String>) -> Unit = {},
    /** Calls the evening off; nothing of it is kept. */
    val discard: () -> Unit = {},
)

/**
 * 请客: one road from choosing the drinks to putting the evening away; the same phone goes round the table for the
 * orders (iOS `PartyScreen`). `catalog` already holds the menu's own ingredients, `lacking` is what the menu asks for that
 * is not at home, and `busy` is true while the evening is being put away.
 *
 * Still a sketch. No control leads here until the pages are drawn.
 */
@Composable internal fun EveningScreen(night: PartyNight, change: ((PartyNight) -> PartyNight) -> Unit, candidates: List<PartyPick.Candidate>, lacking: List<Ingredient>,
    catalog: Catalog, busy: Boolean, actions: EveningActions, onBack: () -> Unit) {
    val words = LocalWords.current
    Column(Modifier.fillMaxSize()) {
        PageBar(night.menu.displayTitle(words), onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(24.dp)) {
            when (night.stage) {
                PartyNight.Stage.menu -> {
                    night.menu.drinks.forEach { Text(night.menu.drinkName(it, words), style = LocalInkType.current.item(20f), color = LocalInk.current.ink) }
                    InkButton(words.tr("换一组"), actions.shuffle, kind = InkButtonKind.Quiet)
                    InkButton(words.tr("自己挑"), actions.browse, kind = InkButtonKind.Quiet)
                    InkButton(words.tr("让朋友点"), actions.invite, enabled = night.menu.drinks.isNotEmpty())
                    InkButton(words.tr("不请了"), actions.discard, kind = InkButtonKind.Quiet)
                }
                PartyNight.Stage.ordering -> {
                    night.menu.drinks.forEach { drink -> InkButton(night.menu.drinkName(drink, words), { change { it.order(drink.id, "", words) } }, kind = InkButtonKind.Secondary) }
                    InkButton(words.tr("都点好了"), { change { it.copy(stage = PartyNight.Stage.bar) } }, enabled = night.orders.isNotEmpty())
                }
                PartyNight.Stage.bar -> {
                    night.rounds(catalog, words).forEach { round -> InkButton(round.name + " × " + round.count, { actions.follow(round) }, kind = InkButtonKind.Secondary) }
                    InkButton(words.tr("散场"), { change { it.copy(stage = PartyNight.Stage.closing) } })
                }
                PartyNight.Stage.closing -> InkButton(words.tr("收好"), { actions.keep(emptySet()) }, enabled = !busy)
            }
        }
    }
}

/** Too little at home to write a menu from. */
@Composable internal fun EveningBare(onShelf: () -> Unit, onPick: () -> Unit, onBack: () -> Unit) {
    val words = LocalWords.current
    Column(Modifier.fillMaxSize()) {
        PageBar(words.tr("手边的材料还少"), onBack)
        Column(Modifier.padding(24.dp)) {
            Text(words.tr("至少能调三杯，才好配一张酒单。先去酒架上点几瓶。"), style = LocalInkType.current.body(17f), color = LocalInk.current.ink)
            InkButton(words.tr("去酒架"), onShelf)
            InkButton(words.tr("自己挑"), onPick, kind = InkButtonKind.Quiet)
        }
    }
}
