package com.ziweiliu.xiaojiudan.ui.wall

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.DrinkMenu
import com.ziweiliu.xiaojiudan.core.MonthPage
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.*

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

/**
 * 酒单: this month's picture, the evening, and every menu kept (iOS `MenuWall`). `menus` are as they are shown, archived
 * ones among them; `evening` is how many drinks have been ordered in one not put away yet, and null without one.
 *
 * Still a sketch. No control leads here until the page is drawn.
 */
@Composable internal fun MenuWall(month: MonthPage, menus: List<DrinkMenu>, catalog: Catalog, evening: Int?, actions: WallActions, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    LazyColumn(modifier.fillMaxSize(), contentPadding = PaddingValues(24.dp)) {
        item {
            Text(month.painting(catalog, words).displayTitle(words), style = LocalInkType.current.display(34f), color = LocalInk.current.ink)
            InkButton(words.tr("打开"), actions.month)
            InkButton(words.tr("看这一年"), actions.year, kind = InkButtonKind.Quiet)
            InkButton(words.tr(if (evening == null) "请朋友来" else "接着今晚的酒单"), actions.party)
            InkButton(words.tr("新建酒单"), actions.create, kind = InkButtonKind.Quiet)
        }
        items(DrinkMenu.sorted(menus), key = { it.id }) { menu -> InkButton(menu.displayTitle(words), { actions.open(menu) }, kind = InkButtonKind.Quiet) }
        if (menus.any { it.isArchived }) item { InkButton(words.tr("已归档"), actions.archive, kind = InkButtonKind.Quiet) }
    }
}
