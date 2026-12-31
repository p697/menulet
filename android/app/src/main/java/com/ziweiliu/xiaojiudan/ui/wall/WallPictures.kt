package com.ziweiliu.xiaojiudan.ui.wall

import android.util.LruCache
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.PigmentPress
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withTimeoutOrNull

/** What a picture is called on its way between two pages. */
internal val MonthPage.cover: String get() = "month.$id"
internal val DrinkMenu.cover: String get() = "menu.$id"

/** The month's picture laid out, or null until there is something to paint. */
@Composable internal fun rememberMonthSheet(page: MonthPage, catalog: Catalog, programs: Map<String, PreparationProgram>): PreparedMenuPage? {
    val words = LocalWords.current
    val menu = remember(page, catalog, words) { page.takeIf { it.painted.isNotEmpty() }?.painting(catalog, words) }
    return if (menu == null) null else rememberLaidOut(menu, catalog, programs)
}

private data class LaidOut(val menu: DrinkMenu, val catalog: Catalog, val words: L10n, val programs: Int)
/** Setting a sheet's words takes longer than a frame has. The latest ones stay for the way back and for a picture in flight. */
private val laidOut = LruCache<LaidOut, PreparedMenuPage>(48)

@Composable private fun rememberLaidOut(menu: DrinkMenu, catalog: Catalog, programs: Map<String, PreparationProgram>): PreparedMenuPage? {
    val key = LaidOut(menu, catalog, LocalWords.current, programs.size)
    val known = remember(key) { laidOut[key] }
    return known ?: rememberMenuPages(menu, catalog, programs).firstOrNull()?.also { page -> SideEffect { laidOut.put(key, page) } }
}

/** How tall a picture is for its width. An unpainted sheet has the shape most of them have. */
internal val PreparedMenuPage?.tall: Float get() = if (this == null) 634f / 440f else (layout.height / layout.width).toFloat()

/**
 * A month, whole, at any width (iOS `MonthPicture`). Until something is poured it is a sheet nobody has painted on. Among
 * others it is `small`, and has its colours from the first frame; alone, the picture before stays up until the next is dry.
 */
@Composable internal fun MonthPicture(page: MonthPage, sheet: PreparedMenuPage?, modifier: Modifier = Modifier, small: Boolean = false) {
    val ink = LocalInk.current
    val quiet = modifier.clearAndSetSemantics { }
    if (sheet == null) {
        Box(quiet.aspectRatio(440f / 634f).background(ink.ink.copy(alpha = .025f)).handFrame(page.id.toLong(), ink.inkFaint))
        return
    }
    val motion = rememberMotionAllowed()
    var shown by remember { mutableStateOf(sheet) }
    val style = sheet.layout.template
    val latest by rememberUpdatedState(sheet)
    val repainted = !small && shown.layout.template != style
    if (!repainted && shown !== sheet) shown = sheet
    var dry by remember(style) { mutableStateOf(false) }
    val over = remember { Animatable(1f) }
    LaunchedEffect(style) {
        over.snapTo(1f)
        if (shown.layout.template == latest.layout.template) return@LaunchedEffect
        // Paint that never comes must not hold the page for ever.
        withTimeoutOrNull(8_000) { snapshotFlow { dry }.first { it } }
        if (motion) over.animateTo(0f, tween(350))
        shown = latest
    }
    val tall by animateFloatAsState((if (repainted) shown else sheet).tall, tween(if (motion && !small) 300 else 0), label = "sheet")
    Box(quiet.aspectRatio(1f / tall).shadow(if (small) 3.dp else 8.dp, RectangleShape).background(InkColors.day.paperShade).clipToBounds()) {
        for (one in if (repainted) listOf(sheet, shown) else listOf(sheet)) key(one.layout.template) {
            MenuArtwork(one, Modifier.fillMaxWidth().wrapContentHeight(Alignment.Top, unbounded = true).aspectRatio(1f / one.tall)
                .graphicsLayer { alpha = if (one === shown && one !== sheet) over.value else 1f },
                width = if (small) PigmentPress.COVER else MenuPigments.WIDTH, ground = false, onDry = { if (one === sheet) dry = true })
        }
    }
}

internal const val COVER_DRINKS = 6
internal const val COVER_TALL = 1.3f

/** The first page as printed, or its first drinks on a single page when that page is long, so a cover costs the same for any menu. */
internal fun coverMenu(menu: DrinkMenu, catalog: Catalog, words: L10n): DrinkMenu {
    val first = MenuArtworkPlanning.pages(menu, catalog, words).firstOrNull() ?: return menu
    val cut = first.size > COVER_DRINKS
    val stickers = menu.designOptions.stickers?.let { if (cut) emptyList() else MenuArtworkPlanning.stickers(menu, catalog, words).filter { it.page == 0 } }
    return menu.copy(drinks = first.take(COVER_DRINKS), design = menu.designOptions.copy(longImage = false, pageCount = 1, stickers = stickers))
}

/** The top of a menu's first page, drawn by the same planner and painter as the editor and export. */
@Composable internal fun MenuCover(menu: DrinkMenu, catalog: Catalog, programs: Map<String, PreparationProgram>, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val cover = remember(menu, catalog, words) { coverMenu(menu, catalog, words) }
    val page = rememberLaidOut(cover, catalog, programs)
    val card = if (menu.selectedPaper == DrinkMenu.Paper.chalkboard) InkColors.night else InkColors.day
    // A painted table is plain paper until its glasses stand on it; the bare ground alone would look like a hole.
    val paper = page?.takeUnless { it.layout.template.isPrint }?.let { artColor(it.layout.palette.paper) } ?: if (page == null) card.paper else InkColors.day.paperShade
    Box(modifier.clearAndSetSemantics { }.aspectRatio(1f / COVER_TALL).shadow(3.dp, RectangleShape).background(paper).clipToBounds()
        .border(.5.dp, ink.ink.copy(alpha = .18f))) {
        if (page != null) MenuArtwork(page, Modifier.fillMaxWidth().wrapContentHeight(Alignment.Top, unbounded = true).aspectRatio(1f / page.tall),
            width = PigmentPress.COVER, ground = false)
        else Column(Modifier.fillMaxSize().padding(14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            // A draft has no page yet: its name on the sheet it will be printed on.
            Text(menu.displayTitle(words), Modifier.padding(top = 18.dp), style = LocalInkType.current.title(17f), color = card.ink, textAlign = TextAlign.Center, maxLines = 3)
            HandRule(Modifier.width(40.dp).padding(top = 10.dp), seed = 87, color = card.inkFaint)
        }
    }
}

/** A picture to tap. It gives a little under the finger and is never covered by a ripple. */
@Composable internal fun Modifier.pictureButton(onClick: () -> Unit): Modifier {
    val touch = remember { MutableInteractionSource() }
    val pressed by touch.collectIsPressedAsState()
    val give by animateFloatAsState(if (pressed) .985f else 1f, tween(160), label = "press")
    return graphicsLayer { scaleX = give; scaleY = give }.clickable(touch, null, role = Role.Button, onClick = onClick)
}

/** When it was poured, and for whom. An untouched sample belongs to no evening. */
internal fun DrinkMenu.occasion(words: L10n, day: (Day) -> String): String? {
    if (isUneditedStarter) return null
    val poured = day(Day.of(DrinkMenu.instant(date ?: modifiedAt)))
    val friends = guests.orEmpty().take(3).ifEmpty { return poured }
    return poured + words.clauseSeparator + words.tr("和{0}", friends.joinToString(words.listSeparator))
}
