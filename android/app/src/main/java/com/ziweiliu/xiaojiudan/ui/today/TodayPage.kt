package com.ziweiliu.xiaojiudan.ui.today

import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.Day
import com.ziweiliu.xiaojiudan.core.DayMark
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.*

/** What today's page asks the app to do. */
internal class TodayActions(
    /** A glass was filled by hand. */
    val pour: (Recipe) -> Unit = {},
    /** "真喝了一杯". */
    val drink: (Recipe) -> Unit = {},
    /** What was written about today's drink. */
    val open: (Recipe) -> Unit = {},
    /** The picture this month is turning into. */
    val month: (() -> Unit)? = null,
)

/**
 * The first page: today's glass, why it is this one, and the month so far (iOS `TodayPage`). `reason` is already in the
 * reader's words, `marks` holds every day with something in it, and `drunk` the recipes in today's journal.
 *
 * Still a sketch. No control leads here until the page is drawn.
 */
@Composable internal fun TodayPage(day: Day, pick: Recipe?, reason: String?, marks: Map<Day, DayMark>, drunk: Set<String>, actions: TodayActions, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    Column(modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        pick?.let { drink ->
            Text(words.recipeName(drink), style = type.display(34f), color = ink.ink)
            reason?.let { Text(it, style = type.body(16f), color = ink.inkSoft) }
            if (marks[day] == null) InkButton(words.tr("倒入杯中。"), { actions.pour(drink) })
            if (drink.id in drunk) InkButton(words.tr("记录"), { actions.open(drink) }) else InkButton(words.tr("记一杯"), { actions.drink(drink) })
        }
        actions.month?.let { InkButton(words.tr("酒单"), it, kind = InkButtonKind.Quiet) }
    }
}
