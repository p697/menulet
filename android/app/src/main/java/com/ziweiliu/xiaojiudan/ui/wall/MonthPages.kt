package com.ziweiliu.xiaojiudan.ui.wall

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.MenuPosterStyle
import com.ziweiliu.xiaojiudan.core.MonthPage
import com.ziweiliu.xiaojiudan.core.PaintedStyles
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.PageBar
import com.ziweiliu.xiaojiudan.ui.ink.*

/**
 * One month as a picture, with the glasses it is painted from under it, the latest first (iOS `MonthScreen`).
 *
 * Still a sketch. No control leads here until the page is drawn.
 */
@Composable internal fun MonthScreen(page: MonthPage, catalog: Catalog, isCurrent: Boolean, repaint: (MenuPosterStyle) -> Unit, open: (Recipe) -> Unit, onBack: () -> Unit) {
    val words = LocalWords.current
    Column(Modifier.fillMaxSize()) {
        PageBar(page.painting(catalog, words).displayTitle(words), onBack)
        LazyColumn(contentPadding = PaddingValues(24.dp)) {
            if (page.glasses.isEmpty()) item {
                Text(words.tr(if (isCurrent) "这个月还是空的，倒第一杯就开始画。" else "这个月没有倒过酒。"), style = LocalInkType.current.body(16f), color = LocalInk.current.inkSoft)
            } else items(PaintedStyles.choices.filter { it.isPainting }) { style ->
                InkButton(words.tr(style.sourceName), { repaint(style) }, kind = if (style == page.style) InkButtonKind.Primary else InkButtonKind.Quiet)
            }
            items(page.glasses.reversed()) { glass -> InkButton(glass.recipe?.let(words::recipeName) ?: glass.title, { glass.recipe?.let(open) }, kind = InkButtonKind.Quiet) }
        }
    }
}

/**
 * Twelve months on one page (iOS `YearScreen`). `pages` holds the year's months by number, only those with something in
 * them; `years` every year that can be turned to, earliest first.
 *
 * Still a sketch. No control leads here until the page is drawn.
 */
@Composable internal fun YearScreen(year: Int, years: List<Int>, pages: Map<Int, MonthPage>, catalog: Catalog, turn: (Int) -> Unit, open: (MonthPage) -> Unit, onBack: () -> Unit) {
    val words = LocalWords.current
    Column(Modifier.fillMaxSize()) {
        PageBar(year.toString(), onBack)
        LazyColumn(contentPadding = PaddingValues(24.dp)) {
            items((1..12).map { pages[it] ?: MonthPage(year, it) }) { page ->
                InkButton(page.painting(catalog, words).displayTitle(words), { open(page) }, kind = if (page.glasses.isEmpty()) InkButtonKind.Quiet else InkButtonKind.Secondary)
            }
            items(years.filter { it != year }) { other -> InkButton(other.toString(), { turn(other) }, kind = InkButtonKind.Quiet) }
        }
    }
}
