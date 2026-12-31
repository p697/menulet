package com.ziweiliu.xiaojiudan.ui

import android.content.Intent
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.background
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.Undo
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.ziweiliu.xiaojiudan.billing.PlusStore
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.wall.StyleTray
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.*

/**
 * Between the paintings a swipe is the choice itself: it settles, then it is kept. For an older style it is only a
 * proof until it is saved. Sending uses exactly the prepared pages on screen, a proof included.
 */
@Composable internal fun MenuGallery(
    menus: List<DrinkMenu>, catalog: Catalog, programs: Map<String, PreparationProgram>,
    selected: String?, onSelect: (String) -> Unit, onWall: () -> Unit, onCreate: () -> Unit, onOpen: (String) -> Unit, onOrder: (String) -> Unit,
    onDrink: (RecipeSnapshot) -> Unit, onPaper: (DrinkMenu.Paper?) -> Unit, plus: PlusStore? = null, onSave: (String, MenuPosterStyle) -> Unit,
) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val theme = LocalInk.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val motion = rememberMotionAllowed()
    val index = menus.indexOfFirst { it.id == selected }.coerceAtLeast(0)
    val menu = menus[index]
    val paper = menu.selectedPaper
    val own = paper.colors.night == theme.night
    val ink = if (own) paper.colors else theme
    val report by rememberUpdatedState(onPaper)
    LaunchedEffect(paper) { report(paper) }
    DisposableEffect(Unit) { onDispose { report(null) } }
    LaunchedEffect(menu.id) { if (selected != menu.id) onSelect(menu.id) }
    var preview by key(menu.id, menu.modifiedAt) { rememberSaveable { mutableStateOf<MenuPosterStyle?>(null) } }
    val style = preview ?: menu.shownPosterStyle
    val painted = menu.shownPosterStyle.isPrint
    val changed = !painted && style != menu.shownPosterStyle
    val rendered = if (style != menu.shownPosterStyle) menu.withPosterStyle(style) else menu
    val pages = rememberMenuPages(rendered, catalog, programs)
    var page by key(menu.id, style) { rememberSaveable { mutableIntStateOf(0) } }
    /** How far down a sheet too long for the screen it has been read. */
    var portion by key(menu.id, style, page) { rememberSaveable { mutableIntStateOf(0) } }
    var overflow by remember { mutableIntStateOf(0) }
    val current = pages.getOrNull(page) ?: pages.firstOrNull() ?: return
    var choosing by key(menu.id) { rememberSaveable { mutableStateOf(false) } }
    var showing by remember { mutableStateOf(false) }
    var sending by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    // 剪影 is no longer in the deck; a menu that was saved in it shows it as long as nobody turns away.
    val range = if (menu.shownPosterStyle in PaintedStyles.deck) PaintedStyles.deck else PaintedStyles.deck + menu.shownPosterStyle
    val keep by rememberUpdatedState { preview?.takeIf { painted && it != menu.shownPosterStyle }?.let { onSave(menu.id, it) } }
    LaunchedEffect(menu.id, preview) { if (preview != null && painted) { delay(700); keep() } }
    DisposableEffect(Unit) { onDispose { keep() } }
    fun paint(next: MenuPosterStyle) { if (next != style) preview = next }
    fun turn(horizontal: Boolean, delta: Int) {
        if (busy || sending) return
        if (horizontal) paint(range[(range.indexOf(style) + delta).mod(range.size)])
        else {
            val next = page + delta
            if (portion + delta in 0..overflow) portion += delta
            else if (next in pages.indices) page = next
            else if (index + delta == menus.size) onCreate()
            else { keep(); onSelect(menus[(index + delta).mod(menus.size)].id) }
        }
    }
    fun send(gallery: Boolean) {
        if (busy) return
        busy = true
        scope.launch {
            try {
                val files = MenuImageExporter.export(context, pages, gallery)
                if (gallery) message = words.tr("酒单已保存到相册")
                else context.startActivity(Intent.createChooser(menuShareIntent(context, files), words.tr("分享酒单")))
                sending = false
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { message = words.tr("导出失败，请重试。") }
            finally { busy = false }
        }
    }
    // Any style can be looked at and kept; Plus is asked for when the picture leaves.
    val handOut = rememberPlusGate<Boolean>(plus, rendered, catalog, programs) { send(it) }
    val owned = ownsPlus(plus)
    BackHandler(sending || changed || choosing) { if (!busy) { if (sending) sending = false else if (choosing) choosing = false else preview = null } }
    val scale by animateFloatAsState(if (sending) .81f else 1f, tween(if (motion) 430 else 0), label = "paper proof")
    // Touching a sample is the choice, like a swipe across the page; the page stays in sight above, or beside in a low window.
    val low = LocalConfiguration.current.screenHeightDp < 480
    val tray = @Composable { place: Modifier ->
        AnimatedVisibility(choosing && !sending, place, enter = if (motion) fadeIn(tween(280)) else EnterTransition.None, exit = ExitTransition.None) {
            StyleTray(style, Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 12.dp), owned, paper = menu::paperFor, choose = ::paint)
        }
    }
    CompositionLocalProvider(LocalInk provides ink) { Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
        val bar = WindowInsets.statusBars.getTop(LocalDensity.current)
        // The sheet reaches the top of the screen, behind the status bar.
        Row(Modifier.weight(1f).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) { BoxWithConstraints(Modifier.weight(1f).fillMaxHeight().layout { measurable, given ->
            val sheet = measurable.measure(given.copy(minHeight = given.minHeight + bar, maxHeight = given.maxHeight + bar))
            layout(sheet.width, sheet.height - bar) { sheet.place(0, -bar) }
        }.testTag("menus.print")) {
            val density = LocalDensity.current.density
            val across = maxWidth.value
            // A sky or a drop starts where the screen does; anything else keeps clear of the clock and of the way back.
            fun runsUp(layout: MenuPageLayout) = own && (layout.template == MenuPosterStyle.dusk || layout.template == MenuPosterStyle.swatch)
            fun top(layout: MenuPageLayout): Float {
                val clock = bar / density
                // On a wide screen the way back stands beside the print.
                val beside = (across - layout.width.toFloat() * min(across / layout.width.toFloat(), (maxHeight.value - clock) / min(layout.height, LONGEST).toFloat())) / 2
                return if (runsUp(layout)) 0f else if (beside >= WAY_BACK) clock else clock + WAY_BACK
            }
            fun room(layout: MenuPageLayout) = maxHeight.value - top(layout)
            // A long sheet keeps its readable top instead of shrinking a hundred names into one miniature.
            fun fit(layout: MenuPageLayout) = min(across / layout.width, room(layout) / min(layout.height, LONGEST)).toFloat()
            // A sky or a drop is drawn out a little to meet the edge of the screen.
            fun wide(layout: MenuPageLayout) = if (layout.template == MenuPosterStyle.dusk || layout.template == MenuPosterStyle.swatch)
                min(across / layout.width.toFloat(), fit(layout) * 1.09f) else fit(layout)
            val step = room(current.layout) * .84f
            fun hidden(layout: MenuPageLayout) = max(0f, layout.height.toFloat() * fit(layout) - room(layout))
            val more = ceil(hidden(current.layout) / step - .001f).toInt().coerceAtLeast(0)
            SideEffect { overflow = more; if (portion > more) portion = more }
            fun edge(layout: MenuPageLayout) = if (sending || !own) PrintEdge.page else PrintEdge.onPaper(max(0.0, (across / (wide(layout) * layout.width) - 1) / 2))
            val edge = edge(current.layout); val setter = rememberTypesetter()
            LaunchedEffect(menu.id, menu.modifiedAt, style, page, edge) {
                delay(350)
                val at = range.indexOf(style)
                if (at >= 0) dryAhead(context.applicationContext, menu, catalog, words, programs, page,
                    listOf(1, -1).map { range[(at + it).mod(range.size)] }, setter) { edge(it) }
            }
            val drop by animateFloatAsState(-min(portion * step, hidden(current.layout)), tween(if (motion) 300 else 0), label = "further down")
            Box(Modifier.fillMaxSize().pointerInput(current, sending, busy, menus, portion, overflow) {
                awaitEachGesture {
                    val start = awaitFirstDown()
                    val end = waitForUpOrCancellation() ?: return@awaitEachGesture
                    val drag = end.position - start.position
                    if (drag.getDistance() > 35.dp.toPx()) {
                        val sideways = abs(drag.x) > abs(drag.y)
                        val forward = if (sideways) (drag.x < 0) != words.isRTL else drag.y < 0
                        turn(sideways, if (forward) 1 else -1)
                    } else if (!busy) {
                        if (sending) sending = false
                        else {
                            val layout = current.layout; val points = fit(layout); val drawn = wide(layout)
                            val hit = layout.drinkAt(((end.position.x / density - (across - layout.width * drawn) / 2) / drawn).toDouble(),
                                ((end.position.y / density - top(layout) - drop) / points).toDouble())
                            val snapshot = menu.drinks.firstOrNull { it.id == hit?.entry?.id }?.snapshot
                            if (snapshot != null) onDrink(snapshot) else showing = true
                        }
                    }
                    end.consume()
                }
            }.semantics {
                contentDescription = menu.displayTitle(words) + ". " + current.layout.entries.joinToString(". ") { it.entry.name }
                customActions = listOf(
                    CustomAccessibilityAction(words.tr("下一张")) { turn(false, 1); true },
                    CustomAccessibilityAction(words.tr("上一张")) { turn(false, -1); true },
                ) + current.layout.entries.mapNotNull { cell ->
                    menu.drinks.firstOrNull { it.id == cell.entry.id }?.let { drink ->
                        CustomAccessibilityAction(cell.entry.name) { onDrink(drink.snapshot); true }
                    }
                }
            }) {
                Crossfade(current, Modifier.fillMaxSize(), animationSpec = tween(if (motion) 320 else 0), label = "wet paper") { proof ->
                    val points = fit(proof.layout)
                    // It gives way to the samples and comes back; its paint is laid for where it is going, not on the way.
                    val seen by animateFloatAsState(points, tween(if (motion) 280 else 0), label = "making room"); val head by animateFloatAsState(top(proof.layout), tween(if (motion) 280 else 0), label = "clear of the clock")
                    Box(Modifier.fillMaxSize().padding(top = head.dp).clipToBounds(), contentAlignment = Alignment.TopCenter) {
                        MenuArtwork(proof, Modifier.wrapContentHeight(Alignment.Top, unbounded = true)
                            .graphicsLayer { transformOrigin = TransformOrigin(.5f, 0f); scaleX = seen / points; scaleY = seen / points }
                            .requiredSize((proof.layout.width * wide(proof.layout)).dp, (proof.layout.height * points).dp)
                            .graphicsLayer { translationY = drop * density; scaleX = scale; scaleY = scale; rotationZ = (scale - 1f) * 8 },
                            onto = ink.takeIf { own && !sending }, edge = edge)
                    }
                }
            }
            if (!sending) IconButton(onWall, Modifier.align(Alignment.TopStart).padding(start = 4.dp, top = (bar / density).dp).size(WAY_BACK.dp)
                .semantics { traversalIndex = -1f }.testTag("menus.back")) {
                // Over a sky or a drop it lies on a scrap of the page, so it can be seen whatever is poured.
                Box(Modifier.size(36.dp).background(if (runsUp(current.layout)) ink.paper.copy(alpha = .86f) else Color.Transparent, CircleShape), contentAlignment = Alignment.Center) {
                    Icon(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("返回"), tint = ink.ink)
                }
            }
        }
        if (low) tray(Modifier.widthIn(max = 420.dp).fillMaxWidth(.5f)) }
        if (!low) tray(Modifier.widthIn(max = 600.dp))
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = 10.dp),
            horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            if (busy) {
                Text(words.tr("正在导出…"), style = type.item(), color = ink.ink)
                CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.dp, color = ink.ink)
            } else if (sending) {
                IconButton({ sending = false }) { Icon(Icons.Outlined.Close, words.tr("取消"), tint = ink.ink) }
                if (Build.VERSION.SDK_INT >= 29) TextButton({ handOut(true) }) { Text(words.tr("保存到相册"), style = type.item(16f).upTo(LARGEST_WORDS), color = ink.ink) }
                TextButton({ handOut(false) }) { Text(words.tr("分享高清图片"), style = type.item(16f).upTo(LARGEST_WORDS), color = ink.ink) }
            } else {
                Box(Modifier.weight(1f)) {
                    TextButton({ choosing = !choosing }, Modifier.testTag("menus.prints").semantics {
                        if (choosing) collapse { choosing = false; true } else expand { choosing = true; true }
                    }) {
                        Text(words.tr(style.sourceName), style = type.item(17f).upTo(LARGEST_WORDS), color = ink.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        PlusMark(style, owned, Modifier.padding(start = 5.dp))
                        val turned by animateFloatAsState(if (choosing) 180f else 0f, tween(if (motion) 280 else 0), label = "tray")
                        Icon(Icons.Outlined.ExpandLess, words.tr("款式"), Modifier.size(17.dp).graphicsLayer { rotationZ = turned }, tint = ink.inkSoft)
                    }
                }
                if (changed) {
                    IconButton({ preview = null }) { Icon(Icons.AutoMirrored.Outlined.Undo, words.tr("撤销"), tint = ink.inkSoft) }
                    IconButton({ onSave(menu.id, style) }) { Icon(Icons.Outlined.Check, words.tr("保存"), tint = ink.accent) }
                } else if (pages.size > 1) TextButton({ turn(false, 1) }) {
                    Text("${current.layout.index + 1} / ${pages.size}", style = type.hand().upTo(LARGEST_WORDS), color = ink.inkSoft)
                }
                IconButton({ choosing = false; sending = true }, Modifier.testTag("menus.share")) { Icon(Icons.Outlined.IosShare, words.tr("分享酒单"), tint = ink.ink) }
                Box {
                    IconButton({ showing = true }, Modifier.testTag("menus.more")) { Icon(Icons.Outlined.MoreHoriz, words.tr("更多"), tint = ink.ink) }
                    DropdownMenu(showing, { showing = false }, containerColor = ink.paper) {
                        DropdownMenuItem({ Text(words.tr("编辑酒单")) }, { showing = false; onOpen(menu.id) })
                        DropdownMenuItem({ Text(words.tr("新建酒单")) }, { showing = false; onCreate() }, Modifier.testTag("menus.new"))
                        DropdownMenuItem({ Text(words.tr("给朋友点酒")) }, { showing = false; onOrder(menu.id) })
                        if (menus.size > 1 || pages.size > 1) {
                            DropdownMenuItem({ Text(words.tr("下一张")) }, { showing = false; turn(false, 1) })
                            DropdownMenuItem({ Text(words.tr("上一张")) }, { showing = false; turn(false, -1) })
                        }
                    }
                }
            }
        }
    }
    }
    message?.let { text ->
        AlertDialog({ message = null }, text = { Text(text) }, confirmButton = { TextButton({ message = null }) { Text(tr("好")) } })
    }
}

/** The room the way back takes under the clock, in dp. */
internal const val WAY_BACK = 48f
/** The tallest part of a sheet that is still shown whole, in the sheet's own units. */
private const val LONGEST = 1060.0

internal fun menuShareIntent(context: android.content.Context, files: List<java.io.File>): Intent {
    val uris = ArrayList(files.map { FileProvider.getUriForFile(context, context.packageName + ".files", it) })
    return Intent(if (uris.size == 1) Intent.ACTION_SEND else Intent.ACTION_SEND_MULTIPLE).apply {
        type = "image/png"; addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        if (uris.size == 1) putExtra(Intent.EXTRA_STREAM, uris.first()) else putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
    }
}
