package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.*

internal fun List<BarLetter>.nextUnanswered(current: BarLetter?, answered: Set<String>): BarLetter? {
    if (current == null || isEmpty()) return null
    val i = indexOf(current)
    for (offset in 1 until size) {
        val letter = this[(i + offset).mod(size)]
        if (letter.id !in answered) return letter
    }
    return this[(i + 1).mod(size)]
}

/** If the classic retains the top illustration, the visitor introduces herself on this row. */
@Composable internal fun VisitInvitation(session: BarSession, visitor: BarLetter, withPortrait: Boolean) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val action = words.tr("照这杯调")
    Row(Modifier.fillMaxWidth().testTag("bar.copy")
        .clickable(role = Role.Button, onClickLabel = action) { session.copyFor(visitor) }
        .heightIn(min = 46.dp).padding(horizontal = 5.dp),
        horizontalArrangement = Arrangement.spacedBy(7.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically) {
        if (withPortrait) CoastImage("guest${visitor.guest}.webp", Modifier.size(45.dp))
        else Icon(Icons.Outlined.MailOutline, null, Modifier.size(19.dp), tint = rust)
        Column(Modifier.weight(1f, fill = withPortrait)) {
            Text(words.tr(guests[visitor.guest]) + "   ·   " + action, color = rust, style = type.item(16f),
                maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (withPortrait) Text(words.tr(visitor.twist?.line ?: visitor.wish), color = pine,
                style = type.caption(14f), maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(17.dp), tint = rust)
    }
}

@Composable internal fun LetterInvitation(session: BarSession) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Row(Modifier.fillMaxWidth().testTag("bar.letters").clickable(role = Role.Button) { session.sheet = BarSheet.Letters }
        .heightIn(min = 52.dp).padding(horizontal = 4.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Outlined.MailOutline, null, tint = ink.accent)
        Text(words.tr("酒馆来信"), style = type.item(18f), color = ink.ink,
            modifier = Modifier.weight(1f).padding(horizontal = 10.dp))
        Text(words.ratio(session.log.answered.size, session.letters.size), color = ink.accent, style = type.caption(14f))
        Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.padding(start = 7.dp).size(19.dp), tint = ink.accent)
    }
    HandRule(seed = 89)
}

@Composable internal fun LetterBox(session: BarSession) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val answered = session.log.answered
    if (answered.size == session.letters.size) LetterPostmark(session, inBook = true)
    else Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(words.tr("自己选料，满足三个心愿"), Modifier.weight(1f), color = ink.ink, style = type.item(17f))
        Text(words.ratio(answered.size, session.letters.size), color = ink.accent, style = type.caption(14f))
    }
    LazyColumn(Modifier.fillMaxWidth().padding(top = 9.dp)) {
        items(session.letters, key = { it.id }) { letter ->
            val met = letter.id in answered
            val saved = session.log.letter(letter.id)?.takeIf { it.cup != letter.start().cup }
            Column(Modifier.fillMaxWidth().testTag("bar.letter.${letter.id}").clickable(role = Role.Button) {
                session.read(letter)
            }) {
                Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    CoastImage("guest${letter.guest}.webp", Modifier.size(72.dp))
                    Column(Modifier.weight(1f).padding(horizontal = 10.dp)) {
                        Text(words.tr(guests[letter.guest]), color = ink.ink, style = type.headline(18f))
                        Text(words.tr(letter.wish), color = ink.inkSoft, style = type.body(14f))
                        val details = letter.needs.joinToString("  ·  ") { words.tr(it.label) }
                        val caption = if (saved != null) words.tr("继续调") + "  ·  " + words.volume(saved.cup.ml) else details
                        Text(caption, Modifier.padding(top = 4.dp), style = type.caption(), color = ink.accent)
                    }
                    if (met) {
                        Box(Modifier.size(56.dp).testTag("bar.reply.${letter.id}")
                            .clickable(role = Role.Button, onClickLabel = words.tr("打开回信")) { session.openReply(letter) }
                            .semantics { contentDescription = words.tr("打开回信") + " · " + words.tr(guests[letter.guest]) },
                            contentAlignment = Alignment.Center) {
                            CoastImage("seal${letter.guest}.webp", Modifier.size(48.dp).rotate(-8f))
                        }
                    } else Icon(Icons.Outlined.MailOutline, null, Modifier.size(22.dp), tint = ink.inkSoft)
                }
                HandRule(seed = 127L + letter.guest)
            }
        }
        item {
            InkButton(words.tr("接待客人"), { session.sheet = BarSheet.Guests },
                Modifier.fillMaxWidth().padding(top = 12.dp), kind = InkButtonKind.Secondary)
        }
    }
}

@Composable internal fun ReplyThumbnail(letter: BarLetter, modifier: Modifier) {
    Box(modifier, contentAlignment = Alignment.Center) {
        CoastImage("reply${letter.guest}.webp", Modifier.fillMaxWidth().aspectRatio(1.45f).rotate(-6f)
            .shadow(2.dp).background(cream).padding(3.dp), sample = 2)
    }
}

@Composable internal fun ReplyInvitation(session: BarSession, letter: BarLetter) {
    val words = LocalWords.current
    val type = LocalInkType.current
    Row(Modifier.testTag("bar.reply.open").clickable(role = Role.Button) { session.openReply(letter) }
        .heightIn(min = 48.dp).padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Icon(Icons.Outlined.MarkEmailRead, null, Modifier.size(22.dp), tint = rust)
        Text(words.tr("打开回信"), style = type.item(17f), color = pine, maxLines = 2,
            modifier = Modifier.weight(1f, fill = false), overflow = TextOverflow.Ellipsis)
        Text(words.ratio(session.log.answered.size, session.letters.size), style = type.caption(), color = rust)
        Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(18.dp), tint = rust)
    }
}

/** A miniature group portrait for the last reply. The six regulars sign the same piece of paper. */
@Composable internal fun LetterPostmark(session: BarSession, inBook: Boolean) {
    val words = LocalWords.current
    val type = LocalInkType.current
    var signed by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { signed = true }
    val arrival by animateFloatAsState(if (signed) 1f else 0f, tween(950), label = "signatures")
    val count = session.letters.size
    val link = if (inBook) Modifier else Modifier.clickable(role = Role.Button, onClickLabel = words.tr("打开回信")) {
        session.letter?.let(session::openReply)
    }
    Row(Modifier.fillMaxWidth().testTag("bar.letter.keepsake").then(link)
        .heightIn(min = 50.dp).orderSlip(0.dp).padding(horizontal = 7.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
        Row(horizontalArrangement = Arrangement.spacedBy((-10).dp)) {
            session.letters.take(6).forEachIndexed { index, letter ->
                CoastImage("guest${letter.guest}.webp", Modifier.size(35.dp).graphicsLayer {
                    val shown = smooth((arrival - .117f * index) / .415f)
                    alpha = shown
                    rotationZ = (index - 2.5f) * (2f + 3f * (1f - shown))
                    translationY = (1 - shown) * 8.dp.toPx()
                    scaleX = .72f + .28f * shown
                    scaleY = scaleX
                })
            }
        }
        Column(Modifier.weight(1f).padding(horizontal = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(words.tr(if (inBook) "酒馆来信" else "打开回信"), style = type.item(14f), color = pine, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text("✳   $count / $count   ✳", style = type.caption(12f), color = rust)
        }
        Icon(Icons.Outlined.MarkEmailRead, null, Modifier.size(24.dp), tint = rust)
    }
}

private fun BarNeed.needsRoom(): Boolean = when (this) {
    BarNeed.tea, BarNeed.bubbles, BarNeed.fruit, BarNeed.layers, BarNeed.coffee, BarNeed.purple, BarNeed.cream, BarNeed.ice -> true
    else -> false
}

private fun BarSession.hint(need: BarNeed, words: L10n) {
    if (cup.full && need.needsRoom() && !need.met(cup, catalog)) {
        resolveFullCup()
        return
    }
    val connector = when (need) {
        BarNeed.layers, BarNeed.shake, BarNeed.stir -> "  →  "
        else -> "  ·  "
    }
    note = need.examples.joinToString(connector) { words.barName(it, catalog) }
}

/** Each wish is recomputed from the actual glass. Undo, adding alcohol, or stirring a layer can un-ink it. */
@Composable internal fun LetterSeals(session: BarSession, letter: BarLetter, compact: Boolean, readOnly: Boolean = false) {
    val type = LocalInkType.current
    val words = LocalWords.current
    val cup = session.cup
    Row(Modifier.fillMaxWidth().heightIn(min = if (compact) 34.dp else 43.dp),
        horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.CenterVertically) {
        for (need in letter.needs) key(need) {
            val satisfied = remember(cup, session.catalog) { need.met(cup, session.catalog) }
            val ink by animateFloatAsState(if (satisfied) 1f else 0f, tween(360), label = "postmark")
            val label = words.tr(need.label)
            val tap = if (readOnly) Modifier else Modifier.clickable(role = Role.Button, onClickLabel = words.tr("显示提示")) {
                session.hint(need, words)
            }
            Row(Modifier.weight(1f).testTag("bar.need.${need.name}").semantics(mergeDescendants = true) {
                selected = satisfied
            }.then(tap).heightIn(min = if (compact) 34.dp else 43.dp).padding(horizontal = 2.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
                Box(Modifier.size(if (compact) 17.dp else 21.dp).drawBehind {
                    drawCircle(rust, radius = size.minDimension * .49f * ink)
                }, contentAlignment = Alignment.Center) {
                    HandCircle(Modifier.matchParentSize(), color = if (satisfied) rust else pine.copy(alpha = .45f),
                        seed = 54L + need.ordinal)
                    if (ink > 0f) Icon(Icons.Outlined.Check, null, Modifier.fillMaxSize(.81f), tint = cream.copy(alpha = ink))
                }
                Text(label, Modifier.padding(start = 4.dp), color = if (satisfied) rust else pine,
                    style = type.item(if (compact) 13f else 15f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable internal fun LetterMeter(session: BarSession, letter: BarLetter, small: Boolean) {
    val type = LocalInkType.current
    val words = LocalWords.current
    val action = session.action?.takeIf { it.motion == Motion.Pour }
    val cup = session.cup
    val missing = remember(letter, cup, session.catalog) { letter.needs.firstOrNull { !it.met(cup, session.catalog) } }
    val full = missing?.needsRoom() == true && cup.full
    val info = when {
        action != null -> words.barName(action.id, session.catalog) + "   ·   " +
            words.volumePair(session.pouring, action.measure, adding = true)
        missing == null && cup.ml >= BarLetter.MIN_ML -> words.tr("可以出杯了")
        full -> words.tr(cup.fullAction.label) + "  ·  " + words.tr(cup.fullNote)
        !cup.hasLiquid -> words.tr("自己选料，满足三个心愿")
        cup.ml < BarLetter.MIN_ML -> words.tr("至少倒入 45 ml")
        else -> words.tr("显示提示")
    }
    val amount = if (action != null || !cup.hasLiquid) "" else words.volume(cup.ml) + "   ·   "
    Column(Modifier.fillMaxWidth().heightIn(min = if (small) 51.dp else 66.dp)
        .background(Brush.horizontalGradient(listOf(cream.copy(alpha = .66f), cream, cream.copy(alpha = .78f))))
        .padding(horizontal = 9.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        LetterSeals(session, letter, small)
        val interaction = if (action != null) Modifier else Modifier
            .testTag("bar.letter.hint").clickable(role = Role.Button) {
                if (missing != null) session.hint(missing, words)
                else if (cup.ml >= BarLetter.MIN_ML) session.serve() else session.open(BarSheet.Recipe)
            }
        Text(amount + info, interaction.padding(horizontal = 4.dp), style = type.caption(if (small) 13f else 15f),
            color = rust, maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
        if (action != null) MeasureLine(session, action, compact = true) else Spacer(Modifier.height(5.dp))
    }
}
