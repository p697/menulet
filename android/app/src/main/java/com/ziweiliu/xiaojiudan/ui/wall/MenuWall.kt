package com.ziweiliu.xiaojiudan.ui.wall

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.party.PartyButton
import com.ziweiliu.xiaojiudan.ui.party.PartySpread
import com.ziweiliu.xiaojiudan.ui.today.monthName
import com.ziweiliu.xiaojiudan.ui.today.short

/** What the wall asks the app to do. */
internal class WallActions(
    val month: () -> Unit = {},
    val year: () -> Unit = {},
    /** Has friends over, or goes back to the evening under way. */
    val party: () -> Unit = {},
    val open: (DrinkMenu) -> Unit = {},
    val create: () -> Unit = {},
    /** The menus put away. */
    val archive: () -> Unit = {},
)

/** Type set so large that things stand under each other instead of side by side. */
internal const val STACKED_TYPE = 1.6f

/**
 * 酒单: this month's picture, the evening, and every menu kept (iOS `MenuWall`). `menus` are as they are shown, archived
 * ones among them; `evening` is how many drinks have been ordered in one not put away yet, and null without one.
 */
@Composable internal fun MenuWall(month: MonthPage, menus: List<DrinkMenu>, catalog: Catalog, programs: Map<String, PreparationProgram>, evening: Int?, actions: WallActions) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val kept = remember(menus) { DrinkMenu.sorted(menus) }
    val archived = remember(menus) { menus.count { it.isArchived } }
    val sheet = rememberMonthSheet(month, catalog, programs)
    val large = LocalDensity.current.fontScale >= STACKED_TYPE
    val scroll = rememberLazyGridState()
    PartySpread(facing = { Facing(month, sheet, actions) }) { open ->
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val across = min(maxWidth - 42.dp, 820.dp)
            val columns = coverColumns(across.value, large)
            val cell = (across - 18.dp * (columns - 1)) / columns
            val picture = if (large) min(across, 260.dp) else monthWidth(min(300.dp, maxWidth / 2).value, maxHeight.value, sheet.tall, firstRow(kept.take(columns), cell)).dp
            LazyVerticalGrid(GridCells.Fixed(columns), Modifier.fillMaxSize().testTag("menus.wall"), scroll,
                contentPadding = PaddingValues(start = (maxWidth - across) / 2, end = (maxWidth - across) / 2, top = 14.dp), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                val whole: LazyGridItemSpanScope.() -> GridItemSpan = { GridItemSpan(maxLineSpan) }
                if (!open) item("month", whole, "month") {
                    val print = @Composable { MonthDoor(month, sheet, actions.month, Modifier.width(picture), small = true) }
                    if (large) Column(Modifier.padding(bottom = 34.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) { print(); MonthCaption(month, actions.year) }
                    else Row(Modifier.padding(bottom = 34.dp), horizontalArrangement = Arrangement.spacedBy(20.dp), verticalAlignment = Alignment.Bottom) { print(); MonthCaption(month, actions.year) }
                }
                item("heading", whole, "heading") {
                    FlowRow(Modifier.fillMaxWidth().padding(bottom = 14.dp), horizontalArrangement = Arrangement.SpaceBetween, itemVerticalAlignment = Alignment.CenterVertically) {
                        Text(if (kept.isEmpty()) "" else words.tr(if (kept.all { it.isUneditedStarter }) "几张现成的" else "以前的酒单"),
                            if (kept.isEmpty()) Modifier else Modifier.semantics { heading() }, style = type.body(17f), color = ink.inkSoft)
                        PageWord(words.tr("新建酒单"), "menus.create", type.body(16f), actions.create)
                    }
                }
                items(kept, { it.id }, contentType = { "menu" }) { menu -> KeptMenu(menu, catalog, programs) { actions.open(menu) } }
                if (archived > 0) item("archive", whole, "archive") {
                    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).testTag("menus.archive").clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClick = actions.archive),
                        contentAlignment = Alignment.Center) { Text(words.tr("已归档") + " · " + archived, style = type.body(15f), color = ink.inkSoft) }
                }
            }
        }
        // It stays on the page, so at the largest sizes it gives way to what is behind it.
        val density = LocalDensity.current
        CompositionLocalProvider(LocalDensity provides Density(density.density, density.fontScale.coerceAtMost(LARGEST_WORDS))) {
            PartyButton(words.tr(if (evening == null) "请朋友来" else "接着今晚的酒单"), "menus.party", onClick = actions.party)
        }
    }
}

/** How many covers stand side by side. */
internal fun coverColumns(across: Float, large: Boolean): Int = ((across + 18) / ((if (large) 260 else 148) + 18)).toInt().coerceAtLeast(if (large) 1 else 2)

/** The month a little smaller, when that is all it takes for the first menus to stand above the button with their names whole. */
internal fun monthWidth(width: Float, room: Float, tall: Float, row: Float): Float {
    val left = (room - 14 - 34 - HEADING - 14 - row - 10) / tall
    return if (row > 0 && left < width && left > width * .7f) left else width
}
private const val HEADING = 48

/** How tall the tallest of these stands with everything under its cover, in dp. */
@Composable private fun firstRow(menus: List<DrinkMenu>, cell: Dp): Float {
    val words = LocalWords.current
    val type = LocalInkType.current
    val density = LocalDensity.current
    val measurer = rememberTextMeasurer()
    return remember(menus, cell, words, type, density) {
        val room = with(density) { Constraints(maxWidth = cell.roundToPx().coerceAtLeast(1)) }
        fun height(text: String, style: TextStyle) = with(density) { measurer.measure(text, style, TextOverflow.Ellipsis, maxLines = 2, constraints = room).size.height.toDp().value }
        menus.maxOfOrNull { menu -> cell.value * COVER_TALL + 8 + height(menu.displayTitle(words), type.item(17f)) + (menu.occasion(words) { it.short(words) }?.let { 2 + height(it, type.caption(13f)) } ?: 0f) } ?: 0f
    }
}

@Composable private fun MonthDoor(month: MonthPage, sheet: PreparedMenuPage?, open: () -> Unit, modifier: Modifier, small: Boolean = false) {
    val words = LocalWords.current
    Box(modifier.testTag("menus.month").pictureButton(open).semantics { contentDescription = month.first.monthName(words); stateDescription = month.soFar(words) }) {
        MonthPicture(month, sheet, Modifier.pictureStands(month.cover), small)
    }
}

private fun MonthPage.soFar(words: L10n) = if (glasses.isEmpty()) words.tr("倒第一杯，就开始画") else counted(words)

@Composable private fun MonthCaption(month: MonthPage, year: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(Modifier.fillMaxWidth()) {
        val name = type.display(27f)
        BasicText(month.first.monthName(words), Modifier.semantics { heading() }, name.copy(color = ink.ink), maxLines = 1, autoSize = TextAutoSize.StepBased(name.fontSize * .6f, name.fontSize, .5.sp))
        // Beside the month there is little room: no line is left with a single word on it.
        BalancedText(month.soFar(words), type.body(16f).copy(lineBreak = LineBreak.Heading), ink.inkSoft, Modifier.padding(top = 4.dp))
        PageWord(words.tr("看这一年"), "menus.year", type.body(17f), year, Modifier.padding(top = 8.dp))
    }
}

/** A word that leads somewhere, a finger tall. */
@Composable private fun PageWord(text: String, tag: String, style: TextStyle, go: () -> Unit, modifier: Modifier = Modifier) {
    Box(modifier.testTag(tag).clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClick = go).heightIn(min = 48.dp), contentAlignment = Alignment.CenterStart) {
        Text(text, style = style.copy(lineBreak = LineBreak.Heading), color = LocalInk.current.accent)
    }
}

/** An open page has the month to itself on the other half, its name under it, or beside it where the page is low. */
@Composable private fun Facing(month: MonthPage, sheet: PreparedMenuPage?, actions: WallActions) {
    BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        val low = maxHeight < 420.dp
        val scale = LocalDensity.current.fontScale
        val width = min(if (low) maxWidth * .55f else min(maxWidth, 420.dp), (maxHeight - (if (low) 12.dp else 150.dp * scale)) / sheet.tall).coerceAtLeast(96.dp)
        val print = @Composable { MonthDoor(month, sheet, actions.month, Modifier.width(width)) }
        if (low) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(20.dp), verticalAlignment = Alignment.CenterVertically) { print(); MonthCaption(month, actions.year) }
        else Column(Modifier.width(width.coerceAtLeast(220.dp)), verticalArrangement = Arrangement.spacedBy(18.dp)) { print(); MonthCaption(month, actions.year) }
    }
}

/** A cover, its name, and the evening it belongs to. */
@Composable private fun KeptMenu(menu: DrinkMenu, catalog: Catalog, programs: Map<String, PreparationProgram>, open: () -> Unit) {
    val words = LocalWords.current
    Column(Modifier.fillMaxWidth().padding(bottom = 26.dp).testTag("menus.cover.${menu.id}").pictureButton(open)) {
        MenuCover(menu, catalog, programs, Modifier.fillMaxWidth().pictureStands(menu.cover))
        Text(menu.displayTitle(words), Modifier.padding(top = 8.dp), style = LocalInkType.current.item(17f), color = LocalInk.current.ink, maxLines = 2, overflow = TextOverflow.Ellipsis)
        menu.occasion(words) { it.short(words) }?.let {
            Text(it, Modifier.padding(top = 2.dp), style = LocalInkType.current.caption(13f), color = LocalInk.current.inkSoft, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
    }
}
