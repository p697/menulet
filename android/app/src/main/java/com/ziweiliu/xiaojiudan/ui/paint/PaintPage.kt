package com.ziweiliu.xiaojiudan.ui.paint

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.Amount
import com.ziweiliu.xiaojiudan.core.AmountUnit
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.Day
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.core.Serving
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import com.ziweiliu.xiaojiudan.ui.ink.LocalInkType
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** The drinks a swipe goes through on the first page: the day's own, or the colours either side of one picked on the card. */
internal object DrinkDeck {
    /** Empty until a drink was picked on the card; then the card's own order. */
    var picked: List<Recipe>
        get() = found
        set(value) { found = value; viewing = null }
    private var found by mutableStateOf<List<Recipe>>(emptyList())
    /** A day looked back at from the month's row; its glass is not today's. */
    var viewing by mutableStateOf<Day?>(null)
    /** The day the first page was last set for. */
    var opened: Day? = null
    /** A drop has just run over the page; the words come in once the first page is there. */
    var isArriving = false
}

/** The page inside the system bars, in the pixels of the canvas that runs under them. Coordinates run from the left in every language. */
internal class PaintRoom(insets: PaddingValues, direction: LayoutDirection, density: Density, width: Float, height: Float) {
    val rtl = direction == LayoutDirection.Rtl
    private val start = with(density) { insets.calculateStartPadding(direction).toPx() }
    private val end = with(density) { insets.calculateEndPadding(direction).toPx() }
    val left = if (rtl) end else start
    val top = with(density) { insets.calculateTopPadding().toPx() }
    val width = max(1f, width - start - end)
    val height = max(1f, height - top - with(density) { insets.calculateBottomPadding().toPx() })
    /** A phone lying on its side: the glass stands beside the words rather than between them. */
    val beside = height < 530 * density.density && width > height

    /** The half of the page at the end of the line, where the glass stands then; `share` is how much of the width the words keep. */
    fun aside(share: Float, from: Float, to: Float): Rect =
        if (rtl) Rect(left, from, left + width * (1 - share), to) else Rect(left + width * share, from, left + width, to)
}

/**
 * How a recipe page frames its glass. The first page works out the same frame before it hands the glass over, so the drink
 * moves once and the page turns around it.
 */
internal object RecipeStand {
    /** The bar over a recipe, in dp. */
    const val BAR = 48f
    /** Below the glass the paint gives way to paper over this much. */
    const val FADE = 96f
    /** The recipe the first page handed its glass to. */
    var handed: String? = null
    /** Where that glass was when it was handed over, which is shortly before it lands. The recipe takes it the rest of the way. */
    var from: PaintStand? = null
    /** The glass is in sight, so the page it came from can take it back. */
    var isInSight = true

    /** Where the paint has given way to paper. Beside its words the glass has the whole height of the page. */
    fun fade(area: Rect, room: PaintRoom, density: Float) = if (room.beside) (room.top + room.height) * 2 else area.bottom + FADE * density

    private fun height(page: Float) = min(300f, max(170f, page * .42f))

    /** How much of the width a recipe keeps when its glass stands beside it. */
    const val WORDS = .6f

    fun area(room: PaintRoom, density: Float): Rect {
        if (room.beside) return room.aside(WORDS, room.top + BAR * density, room.top + room.height - 22 * density)
        val top = room.top + (BAR + 2) * density
        val height = (height(room.height / density - BAR) - 30) * density
        return Rect(room.left + 24 * density, top, room.left + room.width - 24 * density, top + height)
    }
}

/** What is going into the glass, counted as it falls: the ice first, then each bottle, and the fruit last. */
@Composable internal fun PourLabel(stage: PaintStage, catalog: Catalog, modifier: Modifier = Modifier) {
    val drink = stage.drink ?: return
    val index = stage.pouring ?: run {
        val words = LocalWords.current
        val name = if (stage.isIcing) words.label(drink.iceKind) else if (stage.isGarnishing) drink.garnish.joinToString(words.listSeparator, transform = words::label) else return
        Text(name, modifier, style = LocalInkType.current.item(18f), color = LocalInk.current.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
        return
    }
    val item = drink.paints.getOrNull(index)?.item ?: return
    val words = LocalWords.current
    val type = LocalInkType.current
    val whole = item.amount.unit != AmountUnit.ml
    // Counted in whole millilitres, so the words change far less often than the paint.
    val value by remember(drink, index) {
        derivedStateOf { if (whole) item.amount.value else max(1, (item.amount.value * drink.share(index, stage.poured)).roundToInt()).toDouble() }
    }
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(catalog[item.ingredient]?.let(words::ingredientName) ?: item.ingredient, Modifier.alignByBaseline().weight(1f, false),
            style = type.item(18f), color = LocalInk.current.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(Serving.text(Amount(value, item.amount.unit), 1, words.ounces, words), Modifier.alignByBaseline(),
            style = type.body(17f).copy(fontFeatureSettings = "tnum"), color = LocalInk.current.lamplit, maxLines = 1, softWrap = false)
    }
}

/** One line at the largest of `sizes` that fits `width` pixels; the last of them is cut short if even that does not. */
@Composable internal fun FitLine(text: String, width: Int, sizes: List<Float>, modifier: Modifier = Modifier, style: (Float) -> TextStyle) {
    val measurer = rememberTextMeasurer()
    val fitting = remember(text, width, sizes, style(sizes.first())) {
        sizes.firstOrNull { measurer.measure(text, style(it), softWrap = false, maxLines = 1, constraints = Constraints()).size.width <= width } ?: sizes.last()
    }
    Text(text, modifier, style = style(fitting), color = LocalInk.current.ink, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
}

/** The drink's own words, which give way to what is going into the glass while it pours. */
@Composable internal fun PouringWords(stage: PaintStage, catalog: Catalog, resting: @Composable (Modifier) -> Unit) {
    val rest = animateFloatAsState(if (stage.isBusy) 0f else 1f, tween(200), label = "pouring")
    Box(contentAlignment = Alignment.BottomStart) {
        resting(Modifier.graphicsLayer { alpha = rest.value })
        PourLabel(stage, catalog)
    }
}
