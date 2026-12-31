package com.ziweiliu.xiaojiudan.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.billing.PlusStore
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import com.ziweiliu.xiaojiudan.ui.ink.LocalInkType
import kotlinx.coroutines.delay
import kotlin.math.hypot

/** One small painting of `menu` in each of `styles`, hung close together from the middle outwards (iOS `PlusPaintings`). */
@Composable internal fun PlusPaintings(menu: DrinkMenu, styles: List<MenuPosterStyle>, catalog: Catalog, programs: Map<String, PreparationProgram>, room: Dp, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    val motion = rememberMotionAllowed()
    // The one it was asked for first, in the middle.
    val order = remember(styles, menu.selectedPosterStyle) { styles.sortedBy { it != menu.selectedPosterStyle } }
    val rows = remember(order.size) { paintingRows(order.size) }
    var hung by remember(order) { mutableIntStateOf(0) }
    LaunchedEffect(order) { while (hung < order.size) { delay(if (motion) 90 else 16); hung++ } }
    val names = styles.joinToString(words.listSeparator) { words.tr(it.sourceName) }
    BoxWithConstraints(modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = names; testTag = "plus.paintings" }, contentAlignment = Alignment.Center) {
        val widest = rows.maxOf { it.size }
        val tallest = when (rows.size) { 1 -> 236.dp; 2 -> 188.dp; else -> 132.dp }
        val height = min(min((room - GAP * (rows.size - 1)) / rows.size, (maxWidth - GAP * (widest - 1)) / widest / SHAPE), tallest)
        Column(verticalArrangement = Arrangement.spacedBy(GAP), horizontalAlignment = Alignment.CenterHorizontally) {
            rows.forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(GAP)) {
                    row.forEach { place ->
                        Box(Modifier.size(height * SHAPE, height), contentAlignment = Alignment.Center) {
                            if (place < hung) key(order[place]) { Hung(menu, order[place], catalog, programs, height, motion) }
                        }
                    }
                }
            }
        }
    }
}

@Composable private fun Hung(menu: DrinkMenu, style: MenuPosterStyle, catalog: Catalog, programs: Map<String, PreparationProgram>, height: Dp, motion: Boolean) {
    val words = LocalWords.current
    val cover = remember(menu, style, catalog, words) { coverMenu(menu.withPosterStyle(style), catalog, words) }
    val page = rememberMenuPages(cover, catalog, programs).firstOrNull() ?: return
    val shown = remember { Animatable(if (motion) 0f else 1f) }
    LaunchedEffect(Unit) { shown.animateTo(1f, tween(350)) }
    val ratio = (page.layout.width / page.layout.height).toFloat()
    val width = min(height * ratio, height * SHAPE)
    MenuArtwork(page, Modifier.graphicsLayer { alpha = shown.value; scaleX = .94f + .06f * shown.value; scaleY = scaleX }
        .size(width, width / ratio).shadow(3.dp, RectangleShape).background(artColor(page.layout.palette.paper))
        .border(.5.dp, LocalInk.current.ink.copy(alpha = .16f)), width = 480)
}

/** Places in rows, numbered from the middle of the wall outwards: one row for up to three, two for up to eight, then three. */
internal fun paintingRows(count: Int): List<List<Int>> {
    if (count <= 0) return listOf(emptyList())
    val lines = if (count <= 3) 1 else if (count <= 8) 2 else 3
    val short = count / lines
    val sizes = when {
        lines == 1 -> listOf(count)
        lines == 2 -> listOf(short, count - short)
        count % 3 == 1 -> listOf(short, short + 1, short)
        count % 3 == 2 -> listOf(short + 1, short, short + 1)
        else -> listOf(short, short, short)
    }
    val spots = sizes.flatMapIndexed { row, size -> List(size) { column -> hypot(column - (size - 1) / 2.0, (row - (lines - 1) / 2.0) * 1.3) } }
    val number = IntArray(count)
    spots.indices.sortedBy { spots[it] }.forEachIndexed { place, spot -> number[spot] = place }
    var next = 0
    return sizes.map { size -> List(size) { number[next++] } }
}

/** The small word beside a painting that is part of Plus, until it is bought. */
@Composable internal fun PlusMark(style: MenuPosterStyle, owned: Boolean, modifier: Modifier = Modifier) {
    if (!owned && style in PlusAccess.paintings) Text("Plus", modifier.testTag("plus.mark"), style = LocalInkType.current.caption(11f).upTo(LARGEST_WORDS), color = LocalInk.current.accent, maxLines = 1)
}

private val GAP = 9.dp
/** Pages are about three quarters as wide as they are high. */
private const val SHAPE = .75f

/** For the marks only: until Play has answered once nothing is marked, so an owner never sees the word flash by. */
@Composable internal fun ownsPlus(plus: PlusStore?): Boolean {
    val state = plus?.state?.collectAsStateWithLifecycle()?.value ?: return true
    return state.hasPlus || !state.checkedEntitlements
}
