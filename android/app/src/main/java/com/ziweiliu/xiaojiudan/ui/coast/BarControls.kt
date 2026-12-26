package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlin.math.*

/** Tap, sustained pour, and actual drag-to-steer all go through the same dose. TalkBack invokes the tap. */
private fun Modifier.pourGesture(session: BarSession, id: String, text: String, paper: Boolean): Modifier =
    clearAndSetSemantics {
        role = Role.Button
        contentDescription = text
        testTag = "bar.add.$id"
        onClick { session.tap(id); true }
    }.pointerInput(id, session) {
        awaitEachGesture {
            val down = awaitFirstDown()
            down.consume()
            // Give the shelf its short swipe window before starting any irreversible dose.
            if (paper) {
                val up = withTimeoutOrNull(SHELF_DECISION_MS) {
                    var finger = down
                    while (finger.pressed && (finger === down || !finger.isConsumed)) {
                        finger = awaitPointerEvent().changes.first { it.id == down.id }
                    }
                    finger
                }
                if (up != null) {
                    if (!up.isConsumed) { up.consume(); session.tap(id) }
                    return@awaitEachGesture
                }
            }
            val gesture = BarTouch(down.uptimeMillis)
            session.tap(id, gesture)
            try {
                while (true) {
                    val input = awaitPointerEvent()
                    val change = input.changes.firstOrNull { it.id == down.id } ?: break
                    if (change.isConsumed) break
                    if (!change.pressed) {
                        change.consume()
                        gesture.finish(change.uptimeMillis)
                        break
                    }
                    gesture.aim = ((change.position.x - down.position.x) / 61.dp.toPx()).coerceIn(-1f, 1f)
                    change.consume()
                }
            } finally { if (gesture.held) session.cancel(gesture) }
        }
    }

/** Direct the tin by position. Travel distance only counts toward the hand-mixed stamp. */
private fun Modifier.mixGesture(session: BarSession, tool: String, text: String): Modifier =
    semantics {
        contentDescription = text
        role = Role.Button
        onClick { session.tap(tool); true }
    }.pointerInput(session, tool) {
        awaitEachGesture {
            val down = awaitFirstDown()
            val gesture = BarTouch(down.uptimeMillis)
            val pivot = Offset(size.width * .5f, size.height * .55f)
            var last = down.position
            var distance = 0f
            var started = false
            try {
                while (true) {
                    val event = awaitPointerEvent()
                    val change = event.changes.firstOrNull { it.id == down.id } ?: break
                    if (change.isConsumed) break
                    if (!change.pressed) {
                        if (!started && distance < viewConfiguration.touchSlop) session.tap(tool)
                        gesture.finish(change.uptimeMillis)
                        change.consume()
                        break
                    }
                    val delta = change.position - last
                    distance += delta.getDistance()
                    if (distance >= viewConfiguration.touchSlop && !started) {
                        started = true
                        session.tap(tool, gesture)
                    }
                    if (started) {
                        if (tool == "muddle") gesture.aim = ((change.position.y - down.position.y) / 92.dp.toPx()).coerceIn(0f, 1f)
                        else if (tool == "shake") {
                            val reach = change.position - down.position
                            gesture.grip = Offset((reach.x / 94.dp.toPx()).coerceIn(-1f, 1f),
                                (reach.y / 137.dp.toPx()).coerceIn(-1f, 1f))
                            gesture.turns += delta.getDistance() / 136.dp.toPx()
                        } else {
                            val from = last - pivot
                            val to = change.position - pivot
                            val angle = atan2(from.x * to.y - from.y * to.x, from.x * to.x + from.y * to.y)
                            gesture.turns += (angle / 6.283f).coerceIn(-.2f, .2f)
                        }
                        change.consume()
                    }
                    last = change.position
                }
            } finally { if (gesture.held) session.cancel(gesture) }
        }
    }

@Composable internal fun CupAndTools(session: BarSession, check: BarCheck?, small: Boolean, modifier: Modifier, paper: Boolean = false) {
    val words = LocalWords.current
    val active = session.action
    val cup = session.visible
    val next = check?.recommended?.key?.takeUnless { session.blind }
    val aside = check?.setAside?.takeUnless { session.blind }
    val tin = session.hints?.steps?.any { it.key == "shake" } == true || session.letter?.needs?.contains(BarNeed.shake) == true
    val shake = active?.motion == Motion.Shake || aside == null && (next == "shake" || tin && !cup.shaken) &&
        !BarNeed.bubbles.met(cup, session.catalog)
    val served = session.log.served
    val press = active?.motion == Motion.Muddle || (session.cup.awaitingPress && !shake)
    val tool = when { press -> "muddle"; shake -> "shake"; else -> "stir" }
    val instruction = words.tr(when {
        press && cup.sugar != null -> "沿杯身下滑，轻压杯底"
        press -> "沿杯身下滑，轻压薄荷"
        shake -> "左右划动摇壶，或轻点摇和"
        else -> "轻点搅拌，或沿杯口画圈"
    })
    BoxWithConstraints(modifier, contentAlignment = Alignment.Center) {
        val compact = small || maxHeight < 285.dp
        val margin = if (maxWidth > 500.dp) 36.dp else if (maxWidth > 350.dp) 14.dp else 5.dp
        val command = if (served || aside != null) Modifier else Modifier.mixGesture(session, tool, instruction)
        val inShaker = !served && shake && !session.cup.shaken
        BarStage(session.catalog, active?.before ?: cup, cup, active?.id, inShaker, Modifier.matchParentSize().then(command), session.rim,
            level = { profile, before, after ->
                if (paper && !served && !inShaker) PaperLevel(session, profile, before, after, Modifier.matchParentSize())
            }) { session.frame }
        if (!served && !paper) {
            Row(Modifier.matchParentSize().offset(y = if (compact) (-6).dp else (-18).dp).padding(horizontal = margin), horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(if (compact) 5.dp else 15.dp)) {
                    Tool(words.tr("换杯"), "glass", compact, !session.blind && check?.issue == BarIssue.Glass, { session.open(BarSheet.Glass) }) {
                        CoastImage("obj3.webp", Modifier.fillMaxSize().padding(6.dp))
                    }
                    if (cup.glass.takesIce && !inShaker) Tool(words.tr(if (cup.iced) "去冰" else "加冰"), "ice", compact, next == "ice" || aside == "ice" || (!session.blind && check?.issue == BarIssue.Ice), { session.tap("ice") }) {
                        CoastImage("obj0.webp", Modifier.fillMaxSize().padding(6.dp))
                    }
                }
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(if (compact) 5.dp else 15.dp)) {
                    if (aside != null && aside != "ice") {
                        Tool(words.tr("先取出"), "hold", compact, true, { session.setAside(aside) }) {
                            val item = CoastArt.objectArt(aside)
                            if (item != null) CoastImage(item, Modifier.fillMaxSize().padding(4.dp))
                            else Icon(Icons.Outlined.RemoveCircleOutline, null, tint = pine)
                        }
                    } else if (aside == null) Tool(words.barName(tool, session.catalog), "mix", compact, next == tool,
                        { session.tap(tool) }) {
                        if (press) CoastImage("tool-muddler.webp", Modifier.fillMaxSize().padding(3.dp))
                        else if (shake) CoastImage("tool-shaker.webp", Modifier.fillMaxSize().padding(3.dp))
                        else CoastImage("obj1.webp", Modifier.fillMaxSize().padding(5.dp))
                    }
                    val ready = session.letter?.ready(session.cup, session.catalog)
                        ?: ((check == null || (!session.blind && check.ready)) && cup.hasLiquid)
                    Tool(words.tr("出杯"), "serve", compact, ready, session::serve, dark = true) {
                        val pending = session.nextCount
                        if (pending > 0) Text("+$pending", style = LocalInkType.current.headline(20f), color = cream)
                        else Icon(Icons.Outlined.AutoAwesome, null, tint = Color(0xFFFFD876), modifier = Modifier.size(if (compact) 22.dp else 27.dp))
                    }
                }
            }
        }
    }
}

@Composable private fun Tool(
    title: String, tag: String, compact: Boolean, cue: Boolean,
    onClick: () -> Unit, dark: Boolean = false, glyph: @Composable () -> Unit,
) {
    val ink = if (dark) pine else cream
    val type = LocalInkType.current
    val diameter = if (compact) 43.dp else 54.dp
    val emphasis by animateFloatAsState(if (cue) 1f else 0f, tween(250), label = "cue")
    Column(Modifier.width(if (compact) 62.dp else 71.dp).testTag("bar.$tag")
        .clickable(role = Role.Button, onClick = onClick), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.size(diameter).drawBehind {
            if (emphasis > 0) drawCircle(Color(0xFFFFC538).copy(alpha = .32f * emphasis), size.width / 2 + 5.dp.toPx())
        }.background(ink.copy(alpha = .96f), CircleShape)
            .border(if (cue) 1.6.dp else 1.dp, if (cue) rust else brass, CircleShape)
            .padding(3.dp).border(.6.dp, brass, CircleShape), contentAlignment = Alignment.Center) {
            glyph()
        }
        Text(title, style = type.caption(if (compact) 12f else 13.5f), color = if (cue) rust else pine,
            maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center, modifier = Modifier
                .background(cream.copy(alpha = .87f), RoundedCornerShape(5.dp)).padding(horizontal = 4.dp))
    }
}

internal const val GARNISH_SHELF = 5
internal val shelves = listOf("常用", "基酒", "果汁", "调味", "饮品", "装饰", "酒柜")
private val popular = listOf(
    "gin", "tonic_water", "lime_juice", "orange_juice", "grenadine", "soda_water", "lemon_juice", "pea_tea", "mint", "simple_syrup",
    "white_rum", "espresso", "tequila", "campari", "sweet_vermouth", "vodka", "cream", "coffee_liqueur", "prosecco", "aperol",
)
private val freeShelf = (listOf(
    "lime_juice", "lemon_juice", "simple_syrup", "gin", "pea_tea", "campari",
    "soda_water", "sweet_vermouth", "angostura_bitters", "orange_juice", "triple_sec", "vodka",
) + popular).distinct()
private val arranged = listOf(
    emptyList(),
    listOf("gin", "whiskey", "vodka", "white_rum", "tequila", "sweet_vermouth", "campari", "aperol", "prosecco", "brandy"),
    listOf("orange_juice", "lemon_juice", "lime_juice", "grapefruit_juice", "pineapple_juice", "cranberry_juice", "apple_juice"),
    listOf("sugarCube", "angostura_bitters", "sugarSpoon", "simple_syrup", "grenadine", "honey_syrup", "triple_sec", "orange_bitters", "blue_curacao", "cream", "milk"),
    listOf("soda_water", "tonic_water", "cola", "pea_tea", "green_tea", "jasmine_tea", "espresso", "ginger_beer"),
    listOf("mintLeaves") + barGarnish.map { it.name },
)

@Composable internal fun StationFooter(
    session: BarSession, state: AppState, short: Boolean, onRecipe: (String) -> Unit,
    onShare: (RecipeSnapshot) -> Unit, modifier: Modifier, paper: Boolean = false,
) {
    if (session.log.served) {
        Served(session, state, onRecipe, onShare, modifier)
        return
    }
    val words = LocalWords.current
    val type = LocalInkType.current
    val selected = session.shelf
    val order = session.guide
    val letter = session.letter
    val list = remember(selected, order, letter, session.blind, session.trial, session.free, state.cabinet, session.catalog) {
        if (selected == 0 && session.free) return@remember freeShelf
        when (selected) {
            0 -> {
                val target = order?.steps.orEmpty().filter { it.isPour || it.key == "mintLeaves" || it.sugar != null || it.garnish != null }.map { it.key }
                val remix = session.trial?.prepared?.let {
                    listOfNotNull("mintLeaves".takeIf { _ -> it.mint }, it.sugar?.key) + it.doses.map(Dose::id) + it.garnish.map(Garnish::name)
                }.orEmpty()
                val required = (letter?.tray.orEmpty() + target + remix + listOfNotNull(order?.start?.key)).distinct()
                val motifs = required.mapNotNull(CoastArt::objectArt).toSet()
                val rest = popular.filterNot { CoastArt.objectArt(it) in motifs }
                if (session.blind) (required + rest.take(7)).distinct().sorted()
                else (required + rest.distinctBy { CoastArt.objectArt(it) ?: it }).distinct()
            }
            6 -> state.cabinet.mapNotNull { item -> session.catalog[item.ingredient]?.takeIf(BarCup::accepts)?.id }.distinct()
            else -> arranged[selected]
        }
    }
    BoxWithConstraints(modifier) {
        val largeType = LocalDensity.current.fontScale > 1.3f
        val paintRows = paper && session.free && !largeType && maxHeight >= 124.dp
        val perPage = when {
            paintRows -> 2 * ((maxWidth.value - 36) / 55).toInt().coerceIn(3, 8)
            largeType && maxWidth < 365.dp -> 3
            paper || maxWidth < 365.dp || largeType -> 4
            maxWidth < 620.dp -> 5
            else -> 7
        }
        val allowWrap = maxHeight > 120.dp && (!largeType || maxHeight > 159.dp)
        val pages = ceil(list.size / perPage.toDouble()).toInt().coerceAtLeast(1)
        val page = session.shelfPage.mod(pages)
        // Keep a full final shelf even if it overlaps the preceding page. No lone, oversized bottle.
        val first = minOf(page * perPage, (list.size - perPage).coerceAtLeast(0))
        val shown = list.subList(first, minOf(first + perPage, list.size))
        val check = remember(order, session.cup) { order?.check(session.cup) }
        val next = check?.recommended?.takeUnless { session.blind || it.isPour && session.cup.full }?.key
        LaunchedEffect(next, perPage, selected) {
            if (next != null && selected == 0 && next in list) session.shelfPage = list.indexOf(next) / perPage
        }
        if (paper) {
            PaperShelf(session, page, pages) {
                Column(Modifier.weight(1f)) {
                    val rows = if (paintRows) 2 else 1
                    val columns = perPage / rows
                    repeat(rows) { line ->
                        Row(Modifier.weight(1f).fillMaxWidth()) {
                            repeat(columns) { column ->
                                val id = shown.getOrNull(column * rows + line)
                                if (id == null) Spacer(Modifier.weight(1f))
                                else key(id) { ShelfItem(session, id, id == next, short, !paintRows, Modifier.weight(1f), paper = true) }
                            }
                        }
                    }
                }
            }
            return@BoxWithConstraints
        }
        Column(Modifier.fillMaxSize()) {
            Row(Modifier.fillMaxWidth().weight(1f).background(Brush.verticalGradient(listOf(
                Color.Transparent, cream.copy(alpha = .23f), Color(0xFFE8BC86).copy(alpha = .62f)))),
                verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.Center) {
                val indicator = if (pages > 1) 30.dp else 5.dp
                if (pages > 1) Icon(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("上一页"),
                    Modifier.width(indicator).fillMaxHeight().clickable { session.shelfPage = (page - 1).mod(pages) }.padding(4.dp), tint = pine)
                if (shown.isEmpty()) Box(Modifier.weight(1f).fillMaxHeight().clickable { session.open(BarSheet.Search) },
                    contentAlignment = Alignment.Center) {
                    Text(words.tr("找原料"), color = pine, style = type.headline(18f))
                }
                for (id in shown) key(id) {
                    ShelfItem(session, id, id == next, short, allowWrap, Modifier.weight(1f))
                }
                if (pages > 1) Icon(Icons.AutoMirrored.Outlined.ArrowForward, words.tr("下一页"),
                    Modifier.width(indicator).fillMaxHeight().clickable { session.shelfPage = (page + 1).mod(pages) }.padding(4.dp), tint = pine)
            }
            Box(Modifier.fillMaxWidth().height(if (short) 5.dp else 9.dp).background(
                Brush.verticalGradient(listOf(Color(0xFFDDA65A), Color(0xFF985D32), Color(0xFF482713)))))
            Row(Modifier.fillMaxWidth().height(if (short) 43.dp else 50.dp).background(pine), verticalAlignment = Alignment.CenterVertically) {
                Row(Modifier.weight(1f).horizontalScroll(rememberScrollState()).padding(horizontal = 4.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    shelves.forEachIndexed { index, label ->
                        val on = selected == index
                        Column(Modifier.widthIn(min = 45.dp).fillMaxHeight().clickable(role = Role.Tab) { session.select(index) }
                            .testTag("bar.shelf.$index").semantics { this.selected = on }.padding(horizontal = 7.dp),
                            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                            Text(words.tr(label), color = if (on) Color(0xFFFFD37B) else cream, style = type.caption(14f), maxLines = 1)
                            Box(Modifier.padding(top = 3.dp).size(16.dp, 2.dp).background(if (on) brass else Color.Transparent))
                        }
                    }
                }
                Box(Modifier.width(48.dp).fillMaxHeight().clickable(role = Role.Button) { session.open(BarSheet.Search) }
                    .testTag("bar.search"), contentAlignment = Alignment.Center) {
                    Icon(Icons.Outlined.Search, words.tr("找原料"), tint = cream)
                }
            }
        }
    }
}

@Composable private fun ShelfItem(session: BarSession, id: String, recommended: Boolean, short: Boolean, allowWrap: Boolean, modifier: Modifier, paper: Boolean = false) {
    val catalog = session.catalog
    val ingredient = catalog[id]
    val words = LocalWords.current
    val name = words.barName(id, catalog)
    val objectArt = remember(id, catalog) { catalog.lineage(id).firstNotNullOfOrNull(CoastArt::objectArt) }
    val target = ingredient?.takeIf { !session.cup.full && BarCup.accepts(it) }?.let { session.log.round.target(it, session.guide) } ?: 0.0
    val label = if (target == 0.0) name else name + " " + words.volume(target)
    val lifted by animateFloatAsState(if (session.action?.id == id) 8f else 0f, tween(160), label = "lift")
    val type = LocalInkType.current
    val item = remember(id) { barGarnish.firstOrNull { it.name == id && it.canPlace } }
    val gesture = if (item != null) Modifier.placeGesture(session, item, label) else Modifier.pourGesture(session, id, label, paper)
    Column(modifier.fillMaxHeight().then(gesture), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.weight(1f).fillMaxWidth().graphicsLayer {
            translationY = -lifted.dp.toPx()
            alpha = if (session.rim.item?.name == id) .28f else 1f
        }
            .drawBehind {
                val r = min(size.width, size.height)
                if (!paper && recommended) drawCircle(Brush.radialGradient(listOf(Color(0xFFFFDF8B), Color.Transparent), center, r * .63f),
                    r * .63f, center)
                if (!paper) drawOval(Color(0x44351D0C), Offset(.19f * size.width, size.height - 5.dp.toPx()),
                    androidx.compose.ui.geometry.Size(.62f * size.width, 5.dp.toPx()))
            }.padding(horizontal = 3.dp, vertical = 3.dp), contentAlignment = Alignment.BottomCenter) {
            if (paper && ingredient != null && item == null) {
                PaintPan(ingredient, wet = true, Modifier.fillMaxSize())
            } else if (objectArt != null) CoastImage(objectArt, Modifier.fillMaxSize(), sample = if (short) 2 else 1)
            else if (ingredient != null) BottleArtwork(ingredient, Modifier.fillMaxSize())
            if (!paper && recommended) Icon(Icons.Outlined.AutoAwesome, null, tint = rust, modifier = Modifier.size(17.dp).align(Alignment.TopEnd))
        }
        Text(name, color = if (recommended) rust else pine,
            style = type.caption(if (short) 12f else 13f).copy(lineBreak = LineBreak.Heading, hyphens = Hyphens.Auto),
            maxLines = if (allowWrap) 2 else 1, textAlign = TextAlign.Center, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(horizontal = 1.dp, vertical = 2.dp))
    }
}
