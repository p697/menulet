package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import com.ziweiliu.xiaojiudan.ui.ink.LocalInkType

/** A served glass remains editable. Publishing is never automatic: the OS share sheet has its own preview. */
@Composable internal fun Served(
    session: BarSession, state: AppState, onRecipe: (String) -> Unit, onShare: (RecipeSnapshot) -> Unit, modifier: Modifier,
) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val cup = session.cup
    val guest = session.order
    val letter = session.letter
    val sketch = session.trial
    val original = sketch?.recipe?.takeIf { sketch.unchanged(cup) }
    val next = remember(sketch, session.tried, cup) {
        sketch?.recipe?.takeUnless { it.isPersonal }?.let { recipe ->
            session.book.after(recipe, session.tried,
                onlyZero = cup.doses.none { session.catalog.containsAlcohol(it.id) })
        }
    }
    val nextLetter = remember(letter, session.letters, session.log.answered) {
        session.letters.nextUnanswered(letter, session.log.answered)
    }
    val marks = session.log.seals
    val current = session.orders.indexOf(guest)
    val after = remember(current, session.orders, marks) {
        val orders = session.orders
        orders.drop(current + 1).firstOrNull { it.id !in marks } ?: orders.firstOrNull { it.id !in marks }
            ?: orders.getOrNull(current + 1)
    }
    val seals = session.log.round.awards(guest)
    val id = session.log.saveID
    val saved = remember(id, state.personalRecipes) { state.personalRecipes.any { it.id == id } }
    val complete = seals > 0
    Column(modifier.background(Brush.verticalGradient(listOf(cream.copy(alpha = .08f), cream.copy(alpha = .85f))))
        .verticalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 5.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        if (letter != null) {
            if (session.log.answered.size == session.letters.size && letter.ready(cup, session.catalog)) {
                LetterPostmark(session, inBook = false)
            } else if (letter.ready(cup, session.catalog)) ReplyInvitation(session, letter)
            else LetterSeals(session, letter, compact = true, readOnly = true)
        }
        if (sketch?.recipe?.isPersonal == false) TrialEntrance(session, result = true)
        if (sketch?.recipe?.isPersonal == true || (session.free && saved && session.discovery == null)) {
            CreationEntrance(session, result = true)
        }
        // A classic and a guest can both recognise a free creation. Keep both destinations.
        val visitor = session.visitor
        val classic = session.discovery?.takeIf { session.free && it.missing == null }
        if (visitor != null) VisitInvitation(session, visitor, withPortrait = classic != null)
        else classic?.let { match ->
            val reference = session.invitation != null
            val action = words.tr(if (reference) "看配方" else "酒馆来信")
            Row(Modifier.fillMaxWidth().heightIn(min = 43.dp)
                .testTag(if (reference) "bar.reference" else "bar.inbox")
                .clickable(role = Role.Button, onClickLabel = action) {
                    if (reference) onRecipe(match.recipe.id) else session.sheet = BarSheet.Letters
                }, horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
                if (reference) FolioDrink(match.recipe, Modifier.size(40.dp), small = true, daylight = true)
                else Icon(Icons.Outlined.MailOutline, null, Modifier.size(19.dp), tint = rust)
                val title = if (reference) words.tr(match.label) + "  ·  " + words.recipeName(match.recipe)
                    else action + "   " + words.ratio(session.log.answered.size, session.letters.size)
                Text(title, Modifier.weight(1f, fill = false).padding(horizontal = 7.dp),
                    maxLines = 2, overflow = TextOverflow.Ellipsis, style = type.item(15f), color = rust)
                Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(16.dp), tint = rust)
            }
        }
        if (guest != null) {
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { session.sheet = if (complete) BarSheet.Album else BarSheet.Guests }
                .padding(vertical = 3.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
                if (complete) Stamps(seals)
                Text(if (complete) words.tr("杯垫册") + "  " + words.ratio(marks.size, session.orders.size) else words.tr("换一位客人"),
                    Modifier.padding(start = 6.dp), style = type.body(14f), color = rust)
                Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.padding(start = 6.dp).size(15.dp), tint = rust)
            }
        }
        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            ResultLink(words.tr("继续调"), "resume", Modifier.weight(1f), onClick = session::resume)
            ResultLink(words.tr(if (original != null || saved) "看配方" else "收进酒谱"), "save", Modifier.weight(1.24f), strong = true) {
                when {
                    original != null -> onRecipe(original.id)
                    saved -> onRecipe(id)
                    else -> session.sheet = BarSheet.Save
                }
            }
            ResultLink(words.tr("分享酒卡"), "share", Modifier.weight(1f)) {
                val recipe = session.cup.recipe(id, words.title(session), session.catalog, words)
                if (recipe != null) onShare(FollowSnapshots.capture(recipe, session.catalog))
            }
        }
        val again = letter == null && (guest == null || !complete || after == null)
        val label = when {
            nextLetter != null -> words.tr("下一封") + "  ·  " + words.tr(guests[nextLetter.guest])
            next != null -> words.tr("下一杯") + "  ·  " + words.recipeName(next)
            guest == null -> words.tr("再来一杯")
            !complete -> words.tr("再试一次")
            after != null -> words.tr("下一位") + "  ·  " + words.tr(guests[after.guest])
            else -> words.tr("随心调")
        }
        Row(Modifier.testTag("bar.next").clickable(role = Role.Button) {
            when {
                next != null -> session.tryRecipe(next)
                nextLetter != null -> session.read(nextLetter)
                guest != null && !complete -> session.receive(guest, session.blind)
                guest != null && after != null -> session.receive(after, session.blind)
                !session.free -> session.swap()
                else -> session.changeOrder(BarRound())
            }
        }.heightIn(min = 42.dp).padding(horizontal = 18.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(label, style = type.item(16f), color = pine, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false))
            Icon(if (again && next == null) Icons.Outlined.Refresh else Icons.AutoMirrored.Outlined.ArrowForward,
                null, Modifier.padding(start = 8.dp).size(19.dp), tint = pine)
        }
    }
}

@Composable internal fun CreationEntrance(session: BarSession, result: Boolean) {
    val words = LocalWords.current
    val color = if (result) rust else LocalInk.current.accent
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("bar.creations")
        .clickable(role = Role.Button) { session.sheet = BarSheet.Creations },
        horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.AutoMirrored.Outlined.MenuBook, null, Modifier.size(if (result) 19.dp else 23.dp), tint = color)
        Text(words.tr("我的创作"), Modifier.weight(1f, fill = !result).padding(horizontal = if (result) 7.dp else 9.dp),
            style = LocalInkType.current.item(if (result) 15f else 17f), color = color,
            maxLines = 2, overflow = TextOverflow.Ellipsis)
        Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(if (result) 16.dp else 18.dp), tint = color)
    }
}

@Composable private fun ResultLink(title: String, tag: String, modifier: Modifier, strong: Boolean = false, onClick: () -> Unit) {
    Box(modifier.heightIn(min = 50.dp).testTag("bar.$tag").background(if (strong) pine else cream.copy(alpha = .7f),
        RoundedCornerShape(7.dp)).clickable(role = Role.Button, onClick = onClick).padding(4.dp),
        contentAlignment = Alignment.Center) {
        Text(title, color = if (strong) cream else pine, style = LocalInkType.current.item(16f),
            maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
    }
}
