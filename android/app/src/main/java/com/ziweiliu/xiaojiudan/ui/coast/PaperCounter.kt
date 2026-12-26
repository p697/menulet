package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.automirrored.outlined.Undo
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.*
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMixingSound
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlin.math.*

private val pageColor = Color(0xFFFAF7EE)
private val washes = listOf("素纸" to pageColor, "雾蓝" to Color(0xFFA6C9D3), "晚霞" to Color(0xFFEFAC85),
    "青苔" to Color(0xFFA6BB8C), "紫藤" to Color(0xFFBDA6CD))

@Composable internal fun PaperLessons(session: BarSession) {
    val words = LocalWords.current
    val type = LocalInkType.current
    Column(Modifier.verticalScroll(rememberScrollState())) {
        if (session.trial != null) {
            if (session.trial?.guide != null) {
                val guided = session.guide != null
                TextButton({ session.setGuidance(!guided) }, Modifier.testTag("bar.guide.toggle")) {
                    Text(words.tr(if (guided) "关闭教程，保留这杯" else "继续教程"), style = type.item())
                }
                if (guided) TextButton(session::switchTrial) { Text(words.tr("带入成杯"), style = type.item()) }
            }
            TextButton(session::swap) { Text(words.tr("回到随心调"), style = type.item()) }
            HandRule()
        }
        for (id in listOf("negroni", "tequila_sunrise", "gin_tonic")) {
            val recipe = session.catalog.recipe(id) ?: continue
            Row(Modifier.fillMaxWidth().testTag("bar.lesson.$id")
                .clickable(role = Role.Button) { session.tryRecipe(recipe) }.padding(vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically) {
                FolioDrink(recipe, Modifier.size(92.dp, 106.dp), small = true)
                Text(words.recipeName(recipe), Modifier.weight(1f).padding(horizontal = 16.dp), style = type.headline(21f))
                Icon(Icons.AutoMirrored.Outlined.ArrowForward, null)
            }
            HandRule()
        }
    }
}

@Composable internal fun PaperCounter(
    session: BarSession, state: AppState, check: BarCheck?, back: () -> Unit,
    onRecipe: (String) -> Unit, onShare: (RecipeSnapshot) -> Unit,
) {
    val wash = session.paperWash.takeIf { it in washes.indices } ?: 0
    BoxWithConstraints(Modifier.fillMaxSize().background(pageColor).drawWithCache {
        val grain = PaperGrain.brush(false, density)
        onDrawBehind { drawRect(grain, alpha = .09f, blendMode = BlendMode.Multiply) }
    }) {
        val wide = maxWidth > maxHeight && maxWidth > 510.dp
        val short = maxHeight < 680.dp
        val served = session.log.served
        val header: @Composable () -> Unit = {
            if (served) GuestLetter(session, check, onRecipe, small = true, cramped = short)
            else PaperGuide(session, check, short)
        }
        val footer: @Composable () -> Unit = {
            if (served) {
                Measure(session, check, short)
                Served(session, state, onRecipe, onShare, Modifier.fillMaxWidth().height(if (short) 154.dp else 186.dp))
            } else PaperFooter(session, state, check, short, onRecipe, onShare)
        }
        val stage: @Composable (Modifier) -> Unit = { space ->
            Box(space.clipToBounds().drawBehind {
                if (wash != 0) {
                    val ink = washes[wash].second
                    val radius = size.minDimension * .4f
                    drawCircle(Brush.radialGradient(listOf(ink.copy(alpha = .24f), ink.copy(alpha = .45f),
                        Color.Transparent), center, radius.coerceAtLeast(1f)), radius)
                }
            }) {
                CupAndTools(session, check, short, Modifier.matchParentSize(), paper = true)
                if (!wide) header()
                if (session.free && !served) {
                    val match = session.discovery?.takeIf { it.exact && session.idle }
                    val words = LocalWords.current
                    val reveal by animateFloatAsState(if (match == null) 0f else 1f, tween(530), label = "painted")
                    if (match != null) {
                        Box(Modifier.align(Alignment.Center).fillMaxSize().graphicsLayer { alpha = reveal }.background(pageColor),
                            contentAlignment = Alignment.Center) {
                            FolioDrink(match.recipe, Modifier.fillMaxSize(.92f), daylight = true)
                        }
                    }
                    Column(Modifier.align(Alignment.CenterEnd).padding(end = 10.dp)
                        .widthIn(max = 82.dp).clickable { session.open(BarSheet.Recipe) }) {
                        if (match != null) Text(words.recipeName(match.recipe), style = LocalInkType.current.item(17f), color = pine)
                        session.cup.doses.takeLast(5).forEach { dose ->
                            Text(words.volume(dose.ml), style = LocalInkType.current.hand(20f), color = pine)
                            Text(words.barName(dose.id, session.catalog), style = LocalInkType.current.caption(12f),
                                maxLines = 1, overflow = TextOverflow.Ellipsis, color = sepia)
                        }
                    }
                }
            }
        }
        Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
            PaperHeader(session, back, session::chooseWash)
            if (wide) Row(Modifier.fillMaxSize()) {
                stage(Modifier.weight(1f).fillMaxHeight())
                Column(Modifier.weight(.94f).verticalScroll(rememberScrollState())) { header(); footer() }
            } else {
                stage(Modifier.fillMaxWidth().weight(1f))
                Box(Modifier.widthIn(max = 620.dp)) { Column { footer() } }
            }
        }
        RimOverlay(session, Modifier.matchParentSize())
    }
}

@Composable private fun PaperHeader(session: BarSession, back: () -> Unit, onWash: (Int) -> Unit) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val audio = rememberMixingSound()
    var menu by remember { mutableIntStateOf(0) }
    val served = session.log.served
    Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(back, Modifier.testTag("bar.back")) {
            Icon(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("离开酒馆"), tint = pine)
        }
        Spacer(Modifier.weight(1f))
        if (!served) {
            val color = if (session.guide != null) rust else pine
            if (session.record == null) TextButton({ session.open(BarSheet.Lessons) }, Modifier.testTag("bar.lessons")) {
                Icon(Icons.Outlined.MenuBook, null, Modifier.size(19.dp), tint = color)
                Spacer(Modifier.width(6.dp))
                Text(words.tr(if (session.guide != null) "教程中" else "教程"), style = type.item(15f), color = color)
            }
            else Text(words.tr("写配方"), style = type.item(17f), color = pine)
            IconButton(session::undo, Modifier.testTag("bar.undo"), enabled = session.canUndo) {
                Icon(Icons.AutoMirrored.Outlined.Undo, words.tr("撤销"), tint = pine.copy(alpha = if (session.canUndo) 1f else .28f))
            }
        }
        Box {
            IconButton({ menu = 1 }, Modifier.testTag("bar.modes")) {
                Icon(Icons.Outlined.MoreHoriz, words.tr("更多"), tint = pine)
            }
            DropdownMenu(menu != 0, { menu = 0 }) {
                if (menu == 2) {
                    washes.forEachIndexed { index, pair ->
                        DropdownMenuItem({ Text(words.tr(pair.first)) }, { onWash(index); menu = 0 })
                    }
                } else {
                    DropdownMenuItem({ Text(words.tr("更换背景")) }, { menu = 2 })
                    DropdownMenuItem({ Text(words.tr(if (audio.enabled) "关闭音效" else "开启音效")) }, { audio.toggle(); menu = 0 })
                    if (session.record == null) DropdownMenuItem({ Text(words.tr("海岸酒馆")) }, {
                        if (served) session.sheet = BarSheet.Guests else session.open(BarSheet.Guests)
                        menu = 0
                    })
                    if (session.record == null) DropdownMenuItem({ Text(words.tr("试调册")) }, {
                        if (served) session.sheet = BarSheet.Trials else session.open(BarSheet.Trials)
                        menu = 0
                    })
                    if (!served) DropdownMenuItem({ Text(words.tr("清空酒杯")) }, {
                        session.replace(BarCup(session.cup.glass)); menu = 0
                    }, enabled = session.idle)
                }
            }
        }
    }
}

@Composable private fun PaperGuide(session: BarSession, check: BarCheck?, short: Boolean) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val trial = session.trial
    if (check == null || trial == null) {
        session.note?.let { Text(words.tr(it), Modifier.fillMaxWidth().padding(horizontal = 24.dp), color = rust, style = type.item()) }
        return
    }
    val count = session.guide?.steps?.size ?: return
    Column(Modifier.fillMaxWidth().background(pageColor).padding(horizontal = 22.dp)) {
        Row(Modifier.fillMaxWidth().height(32.dp).clickable { session.open(BarSheet.Recipe) },
            verticalAlignment = Alignment.CenterVertically) {
            Text(words.recipeName(trial.recipe), Modifier.weight(1f), style = type.item(15f), color = sepia,
                maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(words.ratio(min(count, check.completed + 1), count), style = type.hand(21f), color = rust)
        }
        Measure(session, check, short, lesson = true)
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            repeat(count) { i ->
                Spacer(Modifier.weight(1f).height(2.dp).background(when {
                    i < check.completed -> pine
                    i == check.completed -> rust
                    else -> pine.copy(alpha = .14f)
                }))
            }
        }
    }
}

@Composable internal fun PaperLevel(session: BarSession, profile: GlassProfile, before: Float, after: Float, modifier: Modifier) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val cup = session.cup
    val addition = if (session.action?.motion == Motion.Pour) session.pouring else 0.0
    val ml = cup.ml + addition
    if (ml <= 0) return
    val blend = if (session.action != null) session.frame.blend.coerceIn(0f, 1f) else 1f
    BoxWithConstraints(modifier) {
        val scale = profile.zoom(androidx.compose.ui.geometry.Size(maxWidth.value, maxHeight.value))
        val y = profile.level(before.mixTo(after, blend))
        val left = min(maxWidth.value - 72f, maxWidth.value / 2 + scale * (profile.width(y) + 9))
        Column(Modifier.absoluteOffset(x = left.dp, y = maxHeight + ((y - 481f) * scale - 69f).dp)
            .size(72.dp, 74.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Bottom) {
            if (addition > 0) Text("+" + words.volume(addition), color = sepia, style = type.hand(16f), maxLines = 1)
            Text(words.volume(ml), color = rust, style = type.hand(22f), maxLines = 1, modifier = Modifier.testTag("bar.total"))
            Canvas(Modifier.size(52.dp, 20.dp)) {
                val d = density
                drawPath(Path().apply {
                    moveTo(42*d, d); quadraticTo(36*d, 14*d, 2*d, 15*d)
                    moveTo(9*d, 10*d); lineTo(2*d, 15*d); lineTo(10*d, 19*d)
                }, rust, style = Stroke(d))
            }
        }
    }
}

@Composable private fun PaperContents(session: BarSession) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val cup = session.cup
    val pour = session.action?.takeIf { it.motion == Motion.Pour }
    val addition = if (pour != null) session.pouring else 0.0
    val text = buildAnnotatedString {
        fun item(label: String, quantity: String = "") {
            if (length > 0) append("   ")
            append(label)
            if (quantity.isNotBlank()) withStyle(SpanStyle(color = rust)) { append(" $quantity") }
        }
        if (cup.iced) item(words.label(cup.ice))
        if (cup.mint) item(words.tr("薄荷叶"), "×" + cup.mintLeaves)
        cup.sugar?.let { item(words.tr(it.label), it.quantity(words)) }
        for (dose in cup.doses) item(words.barName(dose.id, session.catalog),
            words.volume(dose.ml + if (pour?.id == dose.id) addition else 0.0))
        if (pour != null && !cup.has(pour.id) && addition > 0) item(words.barName(pour.id, session.catalog), words.volume(addition))
        for (garnish in cup.garnish) item(words.label(garnish))
        if (length == 0) append(words.tr("轻点自动倒入，按住控制分量"))
    }
    HorizontalDivider(color = pine.copy(alpha = .18f))
    Row(Modifier.fillMaxWidth().height(60.dp).testTag("bar.contents")
        .clickable(role = Role.Button) { session.open(BarSheet.Recipe) },
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(words.tr("杯中"), color = sepia, style = type.item(14f))
        Text(text, Modifier.weight(1f), style = type.body(14f), color = pine, maxLines = 2, overflow = TextOverflow.Ellipsis)
        Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(15.dp), tint = pine)
    }
    HorizontalDivider(color = pine.copy(alpha = .18f))
}

@Composable private fun PaperFooter(
    session: BarSession, state: AppState, check: BarCheck?, short: Boolean,
    onRecipe: (String) -> Unit, onShare: (RecipeSnapshot) -> Unit,
) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val cup = session.cup
    val next = check?.recommended?.key
    val mix = when {
        cup.awaitingPress -> "muddle"
        next == "shake" -> "shake"
        else -> "stir"
    }
    var tools by remember(session.guide) { mutableStateOf(false) }
    var select by remember { mutableStateOf(false) }
    var early by remember { mutableStateOf(false) }
    val ice = if (cup.iced) "去冰" else "加冰"
    Column(Modifier.fillMaxWidth().padding(horizontal = if (short) 12.dp else 20.dp)) {
        if (session.free && !tools) Row(Modifier.fillMaxWidth().height(52.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceEvenly) {
            IconButton({ session.tap("ice") }, Modifier.testTag("bar.ice").semantics { contentDescription = words.tr(ice) },
                enabled = cup.glass.takesIce) {
                CoastImage("tool-ice.webp", Modifier.size(39.dp).graphicsLayer { rotationZ = -14f })
            }
            for ((index, id) in listOf("lemonWheel", "limeWedge", "orangeSlice", "mint").withIndex()) {
                val item = barGarnish.firstOrNull { it.name == id } ?: continue
                val name = words.barName(id, session.catalog)
                CoastArt.objectArt(id)?.let { art ->
                    Box(Modifier.size(48.dp).placeGesture(session, item, name), contentAlignment = Alignment.Center) {
                        CoastImage(art, Modifier.offset(y = if (index % 2 == 0) 4.dp else (-5).dp)
                            .size(40.dp).graphicsLayer { rotationZ = (index - 2) * 11f })
                    }
                }
            }
            PaperLink(words.barName(mix, session.catalog), "mix", next == mix, cup.hasLiquid || cup.awaitingPress) { session.tap(mix) }
        } else Row(Modifier.fillMaxWidth().height(48.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center) {
            PaperLink(words.label(cup.glass.glass) + " ﹀", "glass") { session.open(BarSheet.Glass) }
            VerticalDivider(Modifier.height(14.dp), color = pine.copy(alpha = .2f))
            PaperLink(words.tr(ice), "ice", next == "ice", cup.glass.takesIce) { session.tap("ice") }
            VerticalDivider(Modifier.height(14.dp), color = pine.copy(alpha = .2f))
            PaperLink(words.barName(mix, session.catalog), "mix", next == mix, cup.hasLiquid || cup.awaitingPress) { session.tap(mix) }
        }
        if (!session.free) PaperContents(session)
        val rack = Modifier.fillMaxWidth().height(if (session.free) (if (short) 138.dp else 164.dp) else if (short) 102.dp else 137.dp).padding(vertical = 6.dp)
        if (tools) Row(rack) {
            PaperTool("obj3.webp", "换杯") { session.open(BarSheet.Glass) }
            PaperTool("obj0.webp", ice) { session.tap("ice") }
            PaperTool("tool-shaker.webp", "摇和") { session.tap("shake") }
            PaperTool("tool-orangeWheel.webp", "装饰") { tools = false; session.select(GARNISH_SHELF) }
        } else StationFooter(session, state, short, onRecipe, onShare, rack, paper = true)
        Row(Modifier.fillMaxWidth().padding(bottom = 6.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween) {
            Box(Modifier.weight(1.3f)) {
                Row(Modifier.height(48.dp).clickable(role = Role.Button) {
                    if (tools) tools = false else select = true
                }.testTag("bar.ingredients"), verticalAlignment = Alignment.CenterVertically) {
                    Text(words.tr(if (session.shelf == 0) "原料" else shelves[session.shelf]), Modifier.weight(1f, fill = false),
                        color = pine, style = type.item(15f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Icon(Icons.Outlined.ExpandMore, null, Modifier.size(17.dp), tint = pine)
                }
                DropdownMenu(select, { select = false }) {
                    DropdownMenuItem({ Text(words.tr("找原料")) }, {
                        select = false; session.open(BarSheet.Search)
                    }, Modifier.testTag("bar.search"))
                    shelves.forEachIndexed { index, key ->
                        if (index != 6 || state.cabinet.isNotEmpty()) DropdownMenuItem({ Text(words.tr(key)) },
                            { select = false; session.select(index) }, Modifier.testTag("bar.shelf.$index"))
                    }
                }
            }
            Box(Modifier.weight(1f)) { PaperLink(words.tr("器具"), "tools", tools) { tools = !tools } }
            Box(Modifier.weight(1f)) { PaperLink(words.tr("配方"), "formula") { session.open(BarSheet.Recipe) } }
            Button({
                if (session.record != null) session.record.invoke(cup)
                else if (check != null && !check.ready) early = true else session.serve()
            }, Modifier.weight(1.5f).height(46.dp).testTag(if (session.record == null) "bar.serve" else "recipe.record"), enabled = if (session.record != null) session.idle else cup.hasLiquid && (check == null || session.idle),
                shape = RoundedCornerShape(7.dp), colors = ButtonDefaults.buttonColors(containerColor = pine, contentColor = pageColor),
                contentPadding = PaddingValues(horizontal = 5.dp)) {
                Text(words.tr(if (session.record == null) "出杯" else "下一步"), style = type.item(16f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.padding(start = 6.dp).size(17.dp))
            }
        }
    }
    if (early) AlertDialog(onDismissRequest = { early = false }, title = { Text(words.tr("关闭教程，保留这杯")) },
        confirmButton = { TextButton({ early = false; session.setGuidance(false); session.serve() }) { Text(words.tr("出杯")) } },
        dismissButton = { TextButton({ early = false }) { Text(words.tr("继续调")) } })
}

@Composable private fun PaperLink(text: String, id: String, cue: Boolean = false, enabled: Boolean = true, onClick: () -> Unit) {
    Box(Modifier.height(48.dp).widthIn(min = 44.dp).testTag("bar.$id")
        .clickable(enabled = enabled, role = Role.Button, onClick = onClick).padding(horizontal = 6.dp),
        contentAlignment = Alignment.Center) {
        Text(text, color = if (!enabled) pine.copy(alpha = .28f) else if (cue) rust else pine,
            style = LocalInkType.current.item(15f), maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

@Composable private fun RowScope.PaperTool(art: String, name: String, action: () -> Unit) {
    Column(Modifier.weight(1f).clickable(role = Role.Button, onClick = action), horizontalAlignment = Alignment.CenterHorizontally) {
        CoastImage(art, Modifier.weight(1f).fillMaxWidth().padding(4.dp))
        Text(LocalWords.current.tr(name), style = LocalInkType.current.item(14f), color = pine)
    }
}

@Composable internal fun PaperShelf(session: BarSession, page: Int, pages: Int, items: @Composable RowScope.() -> Unit) {
    val words = LocalWords.current
    val rtl = androidx.compose.ui.platform.LocalLayoutDirection.current == LayoutDirection.Rtl
    val swipe = Modifier.pointerInput(page, pages, rtl) {
        if (pages < 2) return@pointerInput
        awaitEachGesture {
            val start = awaitFirstDown(pass = PointerEventPass.Initial)
            while (true) {
                val finger = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == start.id } ?: break
                val delta = finger.position - start.position
                if (finger.uptimeMillis - start.uptimeMillis >= SHELF_DECISION_MS || abs(delta.y) > viewConfiguration.touchSlop) break
                if (abs(delta.x) > viewConfiguration.touchSlop) {
                    finger.consume()
                    val next = (delta.x < 0) != rtl
                    session.shelfPage = (page + if (next) 1 else -1).mod(pages)
                    break
                }
                if (!finger.pressed) break
            }
        }
    }
    Row(Modifier.fillMaxSize().then(swipe), verticalAlignment = Alignment.CenterVertically) {
        if (pages > 1) Icon(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("上一页"),
            Modifier.width(18.dp).fillMaxHeight().clickable { session.shelfPage = (page - 1).mod(pages) }, tint = pine)
        items()
        if (pages > 1) Icon(Icons.AutoMirrored.Outlined.ArrowForward, words.tr("下一页"),
            Modifier.width(18.dp).fillMaxHeight().clickable { session.shelfPage = (page + 1).mod(pages) }, tint = pine)
    }
}

internal const val SHELF_DECISION_MS = 180L
