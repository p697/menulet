package com.ziweiliu.xiaojiudan.ui.wall

import android.os.Build
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.IosShare
import androidx.compose.material.icons.outlined.SaveAlt
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import androidx.compose.ui.unit.sp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.party.PartySpread
import com.ziweiliu.xiaojiudan.ui.party.ruled
import com.ziweiliu.xiaojiudan.ui.shelf.PaperMenu
import com.ziweiliu.xiaojiudan.ui.shelf.PaperMenuItem
import com.ziweiliu.xiaojiudan.ui.today.monthName
import com.ziweiliu.xiaojiudan.ui.today.short
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle

/** Back, what the page is, and what can be done with it. */
@Composable internal fun WallBar(title: String, onBack: () -> Unit, actions: @Composable () -> Unit = {}) {
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onBack, Modifier.testTag("wall.back")) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, LocalWords.current.tr("返回"), tint = LocalInk.current.ink) }
        Text(title, Modifier.weight(1f).padding(horizontal = 4.dp).semantics { heading() }, style = LocalInkType.current.item(18f).upTo(LARGEST_WORDS), color = LocalInk.current.ink,
            maxLines = 1, overflow = TextOverflow.Ellipsis)
        actions()
    }
}

/**
 * One month as a picture, the ways it can be painted, and the glasses it is painted from, the latest first (iOS
 * `MonthScreen`). `share` sends the picture on, or with `true` keeps it among the photos; `busy` while that is being done.
 * Without Plus (`owned`) the paintings that are part of it are marked.
 */
@Composable internal fun MonthScreen(page: MonthPage, sheet: PreparedMenuPage?, isCurrent: Boolean, busy: Boolean, owned: Boolean, repaint: (MenuPosterStyle) -> Unit, share: (Boolean) -> Unit, open: (Recipe) -> Unit, onBack: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val picture = @Composable { modifier: Modifier -> MonthPicture(page, sheet, modifier.pictureStands(page.cover)) }
    Column(Modifier.fillMaxSize()) {
        WallBar(page.first.monthName(words), onBack) { ShareMonth(sheet != null, busy, share) }
        PartySpread(facing = { picture(Modifier) }) { beside ->
            LazyColumn(Modifier.fillMaxSize().testTag("month.page"), horizontalAlignment = Alignment.CenterHorizontally, contentPadding = PaddingValues(start = 21.dp, end = 21.dp, top = 8.dp, bottom = 40.dp)) {
                val line = Modifier.widthIn(max = 640.dp).fillMaxWidth()
                if (!beside) item("picture") { picture(Modifier.padding(bottom = 20.dp).widthIn(max = 460.dp).fillMaxWidth()) }
                if (sheet != null) item("styles") { StyleTray(page.style, line.padding(bottom = 18.dp), name = { style, on ->
                    Column(horizontalAlignment = Alignment.CenterHorizontally) { StyleName(style, on); PlusMark(style, owned) }
                }, choose = repaint) }
                item("words") {
                    BalancedText(when {
                        page.glasses.isEmpty() -> words.tr(if (isCurrent) "这个月还是空的，倒第一杯就开始画。" else "这个月没有倒过酒。")
                        isCurrent -> words.tr("倒过的、喝过的，都画在这一张上。")
                        else -> page.counted(words)
                    }, type.body(16f).copy(lineBreak = LineBreak.Heading), ink.inkSoft, line.padding(bottom = 8.dp))
                }
                items(page.glasses.asReversed()) { glass -> Glass(glass, line, open) }
            }
        }
    }
}

@Composable private fun Glass(glass: DayMark, modifier: Modifier, open: (Recipe) -> Unit) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    val recipe = glass.recipe
    Row(modifier.testTag("month.${recipe?.id ?: "other"}").clickable(remember { MutableInteractionSource() }, null, enabled = recipe != null, role = Role.Button) { recipe?.let(open) }
        .ruled().padding(vertical = 7.dp), horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(58.dp, 74.dp)) { if (recipe != null) FolioDrink(recipe, Modifier.fillMaxSize(), small = true) }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(recipe?.let(words::recipeName) ?: glass.title, style = type.item(19f), color = ink.ink)
            Text(glass.day.short(words) + if (glass.isDrunk || glass.isServed) "" else words.clauseSeparator + words.tr("只倒了"), style = type.body(14.5f), color = ink.inkSoft)
        }
    }
}

@Composable private fun ShareMonth(ready: Boolean, busy: Boolean, share: (Boolean) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    var asking by remember { mutableStateOf(false) }
    if (busy) Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(Modifier.size(22.dp), color = ink.ink, strokeWidth = 2.dp) }
    else Box {
        IconButton({ if (Build.VERSION.SDK_INT >= 29) asking = true else share(false) }, Modifier.testTag("month.share"), enabled = ready) {
            Icon(Icons.Outlined.IosShare, words.tr("分享"), tint = if (ready) ink.ink else ink.inkFaint)
        }
        PaperMenu(asking, { asking = false }) {
            PaperMenuItem(words.tr("分享高清图片"), "month.send", Icons.Outlined.IosShare) { asking = false; share(false) }
            PaperMenuItem(words.tr("保存到相册"), "month.keep", Icons.Outlined.SaveAlt) { asking = false; share(true) }
        }
    }
}

/** A year at a time. Wide enough and all of it is seen at once. */
internal fun yearColumns(wide: Float, tall: Float, large: Boolean): Int = if (large) 2 else if (wide < 640) 3 else if (wide < tall) 4 else 6

/**
 * The year in the pictures it has so far (iOS `YearScreen`). A month without one is only a name and takes no more room than
 * that. It opens where the latest picture is. `pages` holds the year's months by number, only those with something in them;
 * `years` every year that can be turned to, earliest first.
 */
@Composable internal fun YearScreen(year: Int, years: List<Int>, pages: Map<Int, MonthPage>, today: Day, catalog: Catalog, programs: Map<String, PreparationProgram>,
    turn: (Int) -> Unit, open: (MonthPage) -> Unit, onBack: () -> Unit) {
    val words = LocalWords.current
    val latest = pages.filterValues { it.glasses.isNotEmpty() }.keys.maxOrNull()
    val list = rememberLazyListState()
    /** The year this page has already been opened at its latest picture. Coming back to it, it stays where it was left. */
    var opened by rememberSaveable { mutableStateOf<Int?>(null) }
    Column(Modifier.fillMaxSize()) {
        WallBar("", onBack)
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val columns = yearColumns(maxWidth.value, maxHeight.value, LocalDensity.current.fontScale >= STACKED_TYPE)
            val side = (maxWidth - min(maxWidth - 42.dp, 1080.dp)) / 2
            LaunchedEffect(year) {
                if (opened == year) return@LaunchedEffect
                val row = latest?.let { 1 + (it - 1) / columns }
                if (row == null) list.scrollToItem(0) else {
                    list.scrollToItem(row)
                    val layout = list.layoutInfo
                    layout.visibleItemsInfo.firstOrNull { it.index == row }?.let { list.scrollBy((it.offset + it.size - layout.viewportEndOffset).toFloat()) }
                }
                opened = year
            }
            LazyColumn(Modifier.fillMaxSize().testTag("year.page").graphicsLayer { alpha = if (opened == year) 1f else 0f }, list,
                contentPadding = PaddingValues(start = side, end = side, bottom = 40.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                item("years") {
                    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                        for (other in years) YearName(other, other == year, Modifier.alignByBaseline()) { turn(other) }
                    }
                }
                items((1..12).chunked(columns), { it.first() }) { row ->
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.Bottom) {
                        for (month in row) {
                            val page = pages[month] ?: MonthPage(year, month)
                            // The first sheet of all waits for its paint; no other empty one is laid out.
                            val awaits = latest == null && year == today.year && month == today.month
                            MonthCell(page, awaits, catalog, programs, Modifier.weight(1f)) { open(page) }
                        }
                        repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
            }
        }
    }
}

@Composable private fun YearName(year: Int, on: Boolean, modifier: Modifier, turn: () -> Unit) {
    val words = LocalWords.current
    val name = remember(year, words) { Day(year, 1, 1).date.format(DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(words.locale, "y"), words.locale)) }
    Text(name, modifier.testTag("year.$year").selectable(on, remember { MutableInteractionSource() }, null, enabled = !on, role = Role.Tab, onClick = turn).heightIn(min = 48.dp),
        style = if (on) LocalInkType.current.display(29f) else LocalInkType.current.body(19f), color = if (on) LocalInk.current.ink else LocalInk.current.inkSoft, maxLines = 1)
}

@Composable private fun MonthCell(page: MonthPage, awaits: Boolean, catalog: Catalog, programs: Map<String, PreparationProgram>, modifier: Modifier, open: () -> Unit) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val full = page.glasses.isNotEmpty()
    val tap = if (full) Modifier.pictureButton(open) else Modifier
    Column(modifier.testTag("year.month.${page.month}").then(tap).semantics(mergeDescendants = true) { contentDescription = page.first.monthName(words); if (!full) disabled() },
        horizontalAlignment = Alignment.CenterHorizontally) {
        if (full || awaits) MonthPicture(page, rememberMonthSheet(page, catalog, programs), Modifier.fillMaxWidth().pictureStands(page.cover), small = true)
        val name = type.body(14f)
        BasicText(page.first.date.month.getDisplayName(TextStyle.SHORT_STANDALONE, words.locale), Modifier.padding(top = 5.dp).clearAndSetSemantics { },
            name.copy(color = LocalInk.current.inkSoft.copy(alpha = if (full) 1f else .6f), textAlign = TextAlign.Center), maxLines = 1, autoSize = TextAutoSize.StepBased(name.fontSize * .6f, name.fontSize, .5.sp))
    }
}
