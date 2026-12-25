package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.automirrored.outlined.Undo
import androidx.compose.material.icons.automirrored.outlined.ReceiptLong
import androidx.compose.material.icons.automirrored.outlined.VolumeOff
import androidx.compose.material.icons.automirrored.outlined.VolumeUp
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.CatalogBundle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMixingSound
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlin.math.*

internal val pine = Color(0xFF173E36)
internal val cream = Color(0xFFFFF7DF)
internal val brass = Color(0xFFBF8740)
internal val rust = Color(0xFF973918)
internal val guests = listOf("花匠", "船长", "琴手", "画家", "舞者", "旅人")

internal fun L10n.ratio(count: Int, total: Int): String = reading("$count/$total")
internal fun L10n.volume(ml: Double): String = reading(BarMeasure.text(ml, this))

// One isolate around the expression keeps both the plus and slash with their operands in Arabic.
internal fun L10n.volumePair(current: Double, target: Double, adding: Boolean = false, separator: String = " / "): String {
    val sign = if (adding) "+" else ""
    return reading(sign + BarMeasure.text(current, this) + separator + BarMeasure.text(target, this))
}

internal fun L10n.barName(id: String, catalog: Catalog): String = when (id) {
    "mintLeaves" -> tr("薄荷叶")
    "sugarCube" -> tr("方糖")
    "sugarSpoon" -> tr("砂糖")
    "muddle" -> label(Method.muddle)
    "ice" -> tr("加冰")
    "stir" -> tr("搅拌")
    "shake" -> tr("摇和")
    else -> barGarnish.firstOrNull { it.name == id }?.let(::label) ?: catalog[id]?.let(::ingredientName) ?: id
}
internal fun L10n.title(session: BarSession): String = session.log.name.ifBlank {
    val guest = session.order
    val trial = session.trial
    val classic = session.discovery?.takeIf { session.free && it.exact }
    when {
        guest != null && guest.check(session.cup).ready -> tr(guest.name)
        trial?.unchanged(session.cup) == true -> recipeName(trial.recipe)
        trial != null -> recipeName(trial.recipe) + " · " + tr("我的版本")
        classic != null -> recipeName(classic.recipe)
        else -> session.namedBy?.let { tr(it.title) } ?: tr("我的特调")
    }
}
internal fun L10n.remedy(issue: BarIssue?): String = tr(when (issue) {
    BarIssue.Extra -> "杯里多了一味。想保留这杯创作吗？"
    BarIssue.Glass -> "请用另一只杯子。"
    BarIssue.Ice -> "先把冰放进去。"
    BarIssue.Layers -> "替我留住这两层颜色。"
    BarIssue.TooMuch -> "用量有点多，点数字可以调。"
    else -> "这一杯还有点不同。"
})

@Composable
internal fun BarScreen(
    catalog: Catalog, bundle: CatalogBundle, state: AppState, model: MenuletViewModel,
    entry: String?, mode: BarMode?, onEntryHandled: () -> Unit, onBack: () -> Unit,
    onRecipe: (String) -> Unit, onShare: (RecipeSnapshot) -> Unit,
) {
    val orders = bundle.orders
    val letters = bundle.letters
    val context = LocalContext.current.applicationContext
    val prefs = remember(context) { context.getSharedPreferences("coast_bar", Context.MODE_PRIVATE) }
    val loaded by produceState<BarSession?>(null, catalog, bundle) {
        value = withContext(Dispatchers.IO) {
            BarSession(catalog, orders, letters, prefs, BarLog.load(prefs, catalog, orders, letters), bundle.barCollection)
        }
    }
    val session = loaded ?: return Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
    val guest = session.order
    val check = remember(session.guide, session.cup) { session.guide?.check(session.cup) }
    LaunchedEffect(entry, mode, session) {
        if (entry != null || mode != null) {
            when (mode) {
                BarMode.Letter -> letters.firstOrNull { it.id == entry }?.let(session::read)
                BarMode.Free -> if (!session.free) session.swap()
                else -> entry?.let(catalog::recipe)?.let(session::tryRecipe)
            }
            onEntryHandled()
        }
    }
    LaunchedEffect(session.note) { if (session.note != null) { delay(3200); session.note = null } }
    BackHandler { if (session.sheet != null) session.close() else onBack() }
    BarPlayback(session)
    val served = session.log.served
    if (session.free || session.trial != null) {
        PaperCounter(session, state, check, onBack, onRecipe, onShare)
        BarPanels(session, state, model, onRecipe)
        return
    }
    val dusk = guest != null && orders.indexOf(guest) >= 6 || session.letter?.guest?.let { it >= 3 } == true
    val backing by animateFloatAsState(if (served) .79f else 0f, tween(960), label = "paper")
    BoxWithConstraints(Modifier.fillMaxSize().background(cream)) {
        val wide = maxWidth > 530.dp && (maxWidth > maxHeight || maxHeight < 510.dp)
        val short = maxHeight < 650.dp
        val narrow = maxWidth < 365.dp
        val lowLandscape = maxHeight < 445.dp
        val scale = LocalDensity.current.fontScale
        val top = if (maxHeight < 470.dp) 44.dp else 54.dp
        val rack = when {
            maxHeight < 555.dp -> 133.dp
            short -> 155.dp
            else -> 186.dp
        }
        val footer = if (served) maxOf(rack, if (short) 154.dp else 186.dp) else rack
        val rightShelf = if (served) footer else
            (maxHeight - top - 121.dp).coerceIn(104.dp, 158.dp)
        val landscapeName = if (wide) "coast" else if (dusk) "dusk" else "shore"
        CoastImage("$landscapeName.webp", Modifier.matchParentSize(), ContentScale.Crop)
        Box(Modifier.matchParentSize().background(cream.copy(alpha = backing)))
        Column(Modifier.fillMaxSize()) {
            BarHeader(session, onBack, Modifier.fillMaxWidth().height(top))
            if (wide) {
                Row(Modifier.fillMaxWidth().weight(1f), verticalAlignment = Alignment.CenterVertically) {
                    CupAndTools(session, check, small = lowLandscape, Modifier.weight(1f).fillMaxHeight())
                    Column(Modifier.weight(.89f).fillMaxHeight().background(cream.copy(alpha = .82f))
                        .verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
                        GuestLetter(session, check, onRecipe, small = true, cramped = false)
                        Measure(session, check, small = true)
                        StationFooter(session, state, short = true, onRecipe, onShare, Modifier.fillMaxWidth().height(rightShelf))
                    }
                }
            } else {
                GuestLetter(session, check, onRecipe, small = short, cramped = narrow || scale > 1.22f)
                CupAndTools(session, check, small = short, Modifier.fillMaxWidth().weight(1f))
                Measure(session, check, small = short)
                StationFooter(session, state, short, onRecipe, onShare, Modifier.fillMaxWidth().height(footer))
            }
        }
        RimOverlay(session, Modifier.matchParentSize())
        BarPanels(session, state, model, onRecipe)
    }
}

@Composable private fun BarHeader(session: BarSession, back: () -> Unit, modifier: Modifier) {
    val audio = rememberMixingSound()
    val words = LocalWords.current
    val type = LocalInkType.current
    val served = session.log.served
    Row(modifier.padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        HeaderButton(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("离开酒馆"), "back", onClick = back)
        HeaderButton(if (audio.enabled) Icons.AutoMirrored.Outlined.VolumeUp else Icons.AutoMirrored.Outlined.VolumeOff,
            words.tr(if (audio.enabled) "关闭音效" else "开启音效"), "audio", onClick = audio::toggle)
        val label = words.tr("海岸酒馆")
        Row(Modifier.weight(1f).padding(horizontal = 3.dp).heightIn(min = 39.dp)
            .background(pine.copy(alpha = .94f), RoundedCornerShape(18.dp)).border(1.dp, brass, RoundedCornerShape(18.dp))
            .clickable(role = Role.Button, onClickLabel = words.tr("换个玩法")) {
                if (served) session.sheet = BarSheet.Guests else session.open(BarSheet.Guests)
            }.testTag("bar.guests").padding(horizontal = 6.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
            Text(label, style = type.headline(17f), maxLines = 1, overflow = TextOverflow.Ellipsis,
                color = cream, modifier = Modifier.weight(1f, fill = false))
            Icon(Icons.Outlined.KeyboardArrowDown, null, Modifier.size(17.dp), tint = cream)
        }
        HeaderButton(Icons.AutoMirrored.Outlined.Undo, words.tr("撤销"), "undo", enabled = session.canUndo && !served, onClick = session::undo)
        HeaderButton(Icons.AutoMirrored.Outlined.ReceiptLong, words.tr("杯中配方"), "formula") {
            if (served) session.sheet = BarSheet.Recipe else session.open(BarSheet.Recipe)
        }
    }
}
@Composable private fun HeaderButton(icon: ImageVector, text: String, tag: String, enabled: Boolean = true, onClick: () -> Unit) {
    Box(Modifier.size(45.dp).testTag("bar.$tag").clickable(enabled, role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) {
        Box(Modifier.size(35.dp).background(cream.copy(alpha = .96f), CircleShape).border(1.dp, brass, CircleShape),
            contentAlignment = Alignment.Center) {
            Icon(icon, text, Modifier.size(20.dp), tint = pine.copy(alpha = if (enabled) 1f else .38f))
        }
    }
}

@Composable internal fun GuestLetter(session: BarSession, check: BarCheck?, onRecipe: (String) -> Unit, small: Boolean, cramped: Boolean) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val guest = session.order
    val letter = session.letter
    val trial = session.trial
    val served = session.log.served
    val brightness by animateFloatAsState(if (!session.free && trial == null && session.action?.motion == Motion.Pour) .12f else 1f, tween(160), label = "letter")
    val success = served && check?.ready == true
    val invited = session.invitation
    val reply = invited?.takeIf { it.id in session.log.replies } ?: remember(served, letter, session.cup) {
        letter?.takeIf { served && it.id in session.log.answered && it.ready(session.cup, session.catalog) }
    }
    val discovery = session.discovery?.takeIf { invited == null && session.note == null && (!served || it.missing == null) }
    val visitor = session.visitor?.takeIf { discovery == null }
    val inbox = session.free && served && invited == null && discovery == null && visitor == null
    val missing = discovery?.missing
    val finish = discovery?.finish?.takeUnless { served }
    val title = when {
        discovery != null -> words.tr(discovery.label)
        reply != null -> words.tr(guests[reply.guest]) + "   ·   " + words.tr("打开回信")
        invited != null -> words.tr(guests[invited.guest])
        served -> words.title(session)
        trial != null -> words.recipeName(trial.recipe)
        letter != null -> words.tr(guests[letter.guest]) + "   ·   " + words.tr("酒馆来信")
        guest != null -> words.tr(guests[guest.guest]) + "   ·   " + words.tr(guest.name)
        else -> words.tr("随心调")
    }
    val wish = when {
        session.note != null -> words.tr(session.note!!)
        missing != null -> words.barName(missing.id, session.catalog) + "  ·  " + words.volume(missing.ml)
        discovery != null -> words.recipeName(discovery.recipe)
        invited != null -> words.tr(reply?.reply ?: invited.invitation)
        visitor != null -> words.tr(visitor.twist?.line ?: visitor.wish)
        inbox -> words.tr("酒馆来信") + "   ·   " + words.ratio(session.log.answered.size, session.letters.size)
        served && letter != null -> words.tr(reply?.reply ?: "这一杯还有点不同。")
        served && guest != null -> if (success) words.tr(guest.reply) else words.remedy(check?.issue)
        served && trial?.earned(session.log.round) == true -> words.tr("已试调") + "  ·  " + words.label(trial.recipe.method)
        served && trial?.unchanged(session.cup) == true -> words.recipeContent(trial.recipe, trial.recipe.tagline)
        served && trial != null -> words.tr("配方有改动")
        served -> words.tr("你的创作")
        trial?.half == true -> words.tr("半份试调") + " · " + words.recipeContent(trial.recipe, trial.recipe.tagline)
        trial != null -> {
            val progress = if (check != null) words.ratio(check.completed, session.guide?.steps?.size ?: 0) + "  ·  " else ""
            progress + words.recipeContent(trial.recipe, trial.recipe.tagline)
        }
        letter != null -> words.tr(letter.wish)
        guest != null -> words.tr(guest.wish)
        else -> words.tr("调出一杯自己的颜色。")
    }
    val portrait = when {
        success && guest != null -> "seal${guest.guest}.webp"
        invited != null -> "guest${invited.guest}.webp"
        visitor != null -> "guest${visitor.guest}.webp"
        letter != null -> "guest${letter.guest}.webp"
        guest != null -> "guest${guest.guest}.webp"
        trial != null -> "obj2.webp"
        else -> "obj3.webp"
    }
    val size = when { small -> 60.dp; cramped -> 68.dp; else -> 84.dp }
    val panel = if (letter != null || inbox) BarSheet.Letters else if (served && guest != null) BarSheet.Album else BarSheet.Guests
    val link = when {
        reply != null -> "打开回信"
        invited != null -> "请客"
        visitor != null -> "照这杯调"
        missing != null -> "再添一味"
        discovery != null -> "看配方"
        panel == BarSheet.Letters -> "酒馆来信"
        panel == BarSheet.Album -> "杯垫册"
        else -> "换个玩法"
    }
    Row(Modifier.fillMaxWidth().widthIn(max = 500.dp).graphicsLayer {
        val frame = session.frame
        val fading = if (frame.motion == Motion.Shake) smooth((frame.phase - .42f) / .15f) * (1f - smooth((frame.phase - .92f) / .08f)) else 0f
        alpha = brightness * (1f - .92f * fading)
    }.padding(horizontal = if (small) 12.dp else 22.dp, vertical = if (small) 1.dp else 5.dp)
        .orderSlip(size)
        .then(when {
            discovery != null -> Modifier.testTag("bar.discovery")
            invited != null -> Modifier.testTag(if (reply == null) "bar.treat" else "bar.treated")
            visitor != null -> Modifier.testTag("bar.visitor")
            inbox -> Modifier.testTag("bar.inbox")
            else -> Modifier
        })
        .clickable(role = Role.Button, onClickLabel = words.tr(link),
            enabled = discovery == null || session.idle || session.sheet == BarSheet.Recipe) {
            if (session.sheet == BarSheet.Recipe) session.close()
            when {
                reply != null -> session.openReply(reply)
                invited != null -> session.treat(invited)
                visitor != null -> session.copyFor(visitor)
                discovery == null -> if (served) session.sheet = panel else session.open(panel)
                missing != null -> session.accept(discovery)
                else -> onRecipe(discovery.recipe.id)
            }
        }.padding(vertical = if (small) 4.dp else 6.dp, horizontal = 5.dp),
        verticalAlignment = Alignment.CenterVertically) {
        when {
            missing != null -> {
                val icon = remember(missing.id, session.catalog) {
                    session.catalog.lineage(missing.id).firstNotNullOfOrNull(CoastArt::objectArt)
                }
                val slot = Modifier.size(size).padding(3.dp)
                if (icon != null) CoastImage(icon, slot)
                else session.catalog[missing.id]?.let { BottleArtwork(it, slot) }
            }
            reply != null -> ReplyThumbnail(reply, Modifier.size(size))
            discovery != null -> FolioDrink(discovery.recipe, Modifier.size(size), small = true, daylight = true)
            trial != null -> FolioDrink(trial.recipe, Modifier.size(size), small = true, daylight = true)
            else -> CoastImage(portrait, Modifier.size(size))
        }
        Column(Modifier.weight(1f).padding(start = 5.dp, end = 7.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = type.headline(if (served) 22f else if (small) 16f else 18f), color = pine,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                if (!served && trial?.guide != null) {
                    val label = words.tr(if (session.guide != null) "带入成杯" else "去试调")
                    Text(label, style = type.caption(13f), color = rust, maxLines = 1,
                        overflow = TextOverflow.Ellipsis, modifier = Modifier.widthIn(max = 115.dp)
                            .testTag("bar.trial.switch").clickable(role = Role.Button, enabled = session.action == null,
                                onClick = session::switchTrial).padding(horizontal = 5.dp, vertical = 4.dp))
                } else if (!served && guest != null && check != null && !session.blind) {
                    Text(words.ratio(check.completed, guest.steps.size), color = rust, style = type.caption(12f))
                }
            }
            Text(wish, color = if (session.note == null) Color(0xFF533F2A) else rust, style = type.body(if (small) 13.5f else 15f),
                maxLines = if (cramped || small) 2 else 3, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
        }
        if (invited != null && reply == null) {
            Text(words.tr("请客"), Modifier.widthIn(max = if (small) 88.dp else 114.dp)
                .padding(end = 6.dp).background(pine, RoundedCornerShape(18.dp))
                .padding(horizontal = 14.dp, vertical = 8.dp),
                textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis,
                style = type.item(if (small) 13.5f else 15f), color = cream)
        } else if (visitor != null) {
            Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.padding(end = 9.dp).size(19.dp), tint = rust)
        } else if (inbox || invited != null) {
            Icon(Icons.Outlined.MarkEmailRead, null, Modifier.padding(end = 9.dp).size(23.dp), tint = rust)
        } else if (discovery != null) {
            Icon(if (missing != null) Icons.Outlined.AddCircleOutline else Icons.AutoMirrored.Outlined.ArrowForward,
                null, Modifier.padding(end = 9.dp).size(if (small || finish != null) 18.dp else 23.dp), tint = rust)
            if (finish != null) {
                Box(Modifier.size(1.dp, size * .66f).background(brass.copy(alpha = .5f)))
                FinishingMove(session, discovery, finish, small || cramped)
            }
        }
    }
}

@Composable private fun FinishingMove(session: BarSession, match: BarDiscovery, tip: BarFinish, small: Boolean) {
    val words = LocalWords.current
    val label = when (tip.key) {
        "glass" -> words.label(tip.after.glass.glass)
        "ice" -> words.label(tip.after.ice)
        else -> words.barName(tip.key, session.catalog)
    }
    val art = when (tip.key) {
        "glass" -> "CoastBar/${tip.after.glass.name}.webp"
        "ice" -> "Coast/obj0.webp"
        "stir" -> "Coast/obj1.webp"
        else -> CoastArt.objectArt(tip.key)?.let { "Coast/$it" }
    }
    val picture = coastBitmap(art, sample = 2)
    Column(Modifier.width(if (small) 70.dp else 92.dp).testTag("bar.finish")
        .clickable(role = Role.Button, enabled = session.idle || session.sheet == BarSheet.Recipe, onClickLabel = label) {
            if (session.sheet == BarSheet.Recipe) session.close()
            session.finish(match)
        }
        .heightIn(min = 48.dp).padding(horizontal = 4.dp),
        verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
        val icon = Modifier.size(if (small) 29.dp else 38.dp)
        if (picture != null) Image(picture, null, icon) else Icon(Icons.Outlined.AddCircleOutline, null, icon, tint = rust)
        Text(label, style = LocalInkType.current.caption(if (small) 12f else 13f), color = rust,
            maxLines = if (small) 1 else 2, textAlign = TextAlign.Center, overflow = TextOverflow.Ellipsis)
    }
}

@Composable internal fun Measure(session: BarSession, check: BarCheck?, small: Boolean, lesson: Boolean = false) {
    val type = LocalInkType.current
    val words = LocalWords.current
    val action = session.action
    val serving = session.log.served
    val letter = session.letter
    val shakeCue by remember(session, action) {
        derivedStateOf {
            if (action?.motion != Motion.Shake || action.touch?.held != true || session.frame.hand == null) null
            else if (session.frame.laps < .55f) "再摇回来" else "松手滤出"
        }
    }
    if (letter != null && !serving && shakeCue == null) return LetterMeter(session, letter, small)
    val cup = if (lesson) session.cup else session.visible
    val gesture = !lesson && action?.motion == Motion.Pour
    val target = check?.recommended?.takeUnless { session.blind }
    val correction = check?.correctionID?.takeIf {
        !session.blind && (check.issue == BarIssue.TooMuch || check.issue == BarIssue.Extra)
    }
    val glass = session.hints?.glass?.takeIf { check?.issue == BarIssue.Glass }
    val aside = check?.setAside?.takeUnless { session.blind || serving }
    val iceIssue = !session.blind && check?.issue == BarIssue.Ice
    val extraDecoration = check?.extraDecoration?.takeIf {
        !session.blind && check.issue == BarIssue.Extra && check.correctionID == null
    }
    val full = action == null && !serving && cup.full && (check == null || target?.isPour == true)
    val reading = when {
        shakeCue != null -> words.barName("shake", session.catalog)
        gesture -> {
            val dose = if (session.pouring > 0.0) words.volumePair(session.pouring, action.measure, adding = true)
                else words.volume(action.measure)
            words.barName(action.id, session.catalog) + "  ·  " + dose
        }
        serving -> {
            val estimate = cup.strengthText(session.catalog, words)
            val heading = session.log.name.takeIf { session.free && it.isNotBlank() } ?: words.label(cup.glass.glass)
            heading + "  ·  " + words.volume(cup.ml) + "  ·  " + estimate
        }
        full -> words.volume(cup.ml) + "  ·  " + words.tr(cup.fullAction.label)
        session.blind -> words.tr("凭记忆调酒") + "   ·   " + words.volume(cup.ml)
        glass != null -> words.tr("换杯") + "  ·  " + words.label(glass.glass)
        aside != null -> words.tr("先取出") + "  ·  " +
            if (aside == "ice") words.label(cup.ice) else words.barName(aside, session.catalog)
        iceIssue -> words.tr(if (cup.iced) "去冰" else "加冰") + "  ·  " + words.label(session.guide?.ice ?: Ice.none)
        extraDecoration != null -> words.tr("删除") + "  ·  " + words.barName(extraDecoration, session.catalog)
        correction != null -> {
            val amount = cup.amount(correction)
            val dose = session.guide?.measure(correction)?.let { words.volumePair(amount, it) } ?: words.volume(amount)
            words.barName(correction, session.catalog) + "  ·  " + dose
        }
        check?.issue != null && check.issue != BarIssue.Missing -> words.remedy(check.issue)
        target != null -> {
            val measure = target.sugar?.quantity(words) ?: if (target.isPour) {
                val amount = max(0.0, target.ml - cup.amount(target.key))
                val dashes = amount / .8
                if (session.catalog[target.key]?.kind == IngredientKind.bitters && abs(dashes - round(dashes)) < .001)
                    Serving.text(Amount(round(dashes), AmountUnit.dash), l10n = words) + "  ·  " + words.volume(amount)
                else words.volume(amount)
            } else null
            words.barName(target.key, session.catalog) + measure?.let { "  ·  " + it }.orEmpty()
        }
        check != null -> words.tr("可以出杯了")
        else -> words.volumePair(cup.ml, cup.capacity.toDouble(), separator = "  /  ")
    }
    val hint = when {
        serving -> null
        shakeCue != null -> words.tr(shakeCue!!)
        gesture && action.touch?.held == true -> words.tr("松手收瓶")
        gesture -> null
        full -> words.tr(cup.fullNote)
        session.blind -> words.tr("显示提示")
        glass != null -> words.tr("请用另一只杯子。")
        aside != null -> words.tr("轻点这里，稍后再加")
        iceIssue || extraDecoration != null -> words.tr("试试撤销上一步")
        correction != null -> words.remedy(check?.issue)
        target?.key == "muddle" -> words.tr(if (cup.sugar != null) "沿杯身下滑，轻压杯底" else "沿杯身下滑，轻压薄荷")
        target?.isPour == true && cup.sugar != null && session.catalog[target.key]?.kind == IngredientKind.bitters -> words.tr("按住，让苦精滴在糖上")
        session.free && cup.sugar != null && cup.awaitingPress ->
            words.tr(if (cup.hasLiquid) "沿杯身下滑，轻压杯底" else "按住，让苦精滴在糖上")
        target?.key == "mintLeaves" && session.trial?.prepared?.sugar != null -> null
        target?.key == "mintLeaves" -> words.tr("轻压杯底的薄荷叶。")
        target?.key == "stir" -> words.tr("轻点搅拌，或沿杯口画圈")
        target?.key == "shake" -> words.tr("左右划动摇壶，或轻点摇和")
        target?.key == "ice" -> words.tr("先把冰放进去。")
        target?.garnish?.canPlace == true || check == null && session.shelf == GARNISH_SHELF && cup.hasLiquid ->
            words.tr("拖到杯口，试试左右摆放")
        target?.garnish != null -> words.tr("挂上装饰")
        cup.has("pea_tea") && (target?.key == "lemon_juice" || target?.key == "lime_juice") -> words.tr("轻点倒一份，按住慢慢变紫")
        check != null && target == null -> if (check.issue != null) words.tr("试试撤销上一步") else words.tr("恰到好处")
        else -> words.tr("轻点倒一份，按住慢慢倒")
    }
    val perform: () -> Unit = {
        when {
            serving -> session.sheet = BarSheet.Recipe
            full -> session.resolveFullCup()
            session.blind -> session.reveal()
            aside != null -> session.setAside(aside)
            glass != null -> session.open(BarSheet.Glass)
            iceIssue -> session.tap("ice")
            extraDecoration != null -> session.tap(extraDecoration)
            correction != null && action == null -> session.adjust(correction)
            lesson && target != null -> session.tap(target.key)
            lesson && check?.ready == true -> session.serve()
            else -> session.open(BarSheet.Recipe)
        }
    }
    if (lesson) {
        val instruction = when {
            target == null || full -> reading
            target.isPour -> words.tr("倒入{0}", reading)
            target.garnish != null -> words.tr("用{0}装饰。", reading)
            target.key == "ice" && session.guide?.ice == Ice.cubes -> words.tr("杯子装满冰块。")
            target.key == "ice" -> reading + " · " + words.label(session.guide?.ice ?: Ice.none)
            target.key == "stir" && session.log.round.trialID == "negroni" -> words.tr("用吧勺轻轻搅拌约 20 秒，让酒变冷变顺。")
            target.key == "stir" -> words.tr("沿杯壁轻轻搅匀。")
            else -> reading
        }
        Row(Modifier.fillMaxWidth().height(44.dp).testTag("bar.gauge")
            .clickable(enabled = session.idle, role = Role.Button, onClick = perform),
            verticalAlignment = Alignment.CenterVertically) {
            Text(session.note?.let { words.tr(it) } ?: instruction, Modifier.weight(1f), style = type.item(if (small) 16f else 18f),
                color = pine, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(17.dp), tint = rust)
        }
        return
    }
    Column(Modifier.fillMaxWidth().heightIn(min = if (serving) 36.dp else if (small) 51.dp else 62.dp)
        .background(Brush.horizontalGradient(listOf(Color.Transparent, cream.copy(alpha = .88f), cream.copy(alpha = .96f), Color.Transparent)))
        .then(when {
            full -> Modifier.testTag("bar.full")
            aside != null -> Modifier.testTag("bar.setAside")
            else -> Modifier
        })
        .clickable(role = Role.Button, enabled = aside == null || session.idle, onClickLabel = words.tr(when {
            serving -> "杯中配方"
            full -> cup.fullAction.label
            aside != null -> "先取出"
            session.blind -> "显示提示"
            glass != null -> "换杯"
            iceIssue -> if (cup.iced) "去冰" else "加冰"
            extraDecoration != null -> "删除"
            correction != null -> "修改配方"
            else -> "杯中配方"
        }), onClick = perform).padding(horizontal = 15.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Text(reading, style = if (serving) type.body(if (small) 15f else 16f) else type.headline(if (small) 16f else 18f),
            color = pine, maxLines = if (serving || gesture || correction != null || aside != null) 2 else 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
        if (gesture) MeasureLine(session, action)
        hint?.let {
            Text(it, color = rust, style = type.caption(if (small) 13.5f else 15f),
                maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
        }
    }
}
