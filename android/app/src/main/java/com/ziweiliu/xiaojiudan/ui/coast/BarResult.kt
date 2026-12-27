package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import androidx.compose.material.icons.automirrored.outlined.Undo
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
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
    session: BarSession, state: AppState, onRecipe: (String) -> Unit, onShare: (RecipeSnapshot) -> Unit, modifier: Modifier, paper: Boolean = false,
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
    // On the counter's own paper the words stand on the page; over the coast they need a little of it behind them.
    Column((if (paper) modifier else modifier.background(Brush.verticalGradient(listOf(cream.copy(alpha = .08f), cream.copy(alpha = .85f))))
        .verticalScroll(rememberScrollState())).padding(horizontal = 12.dp, vertical = 5.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        if (letter != null) {
            if (session.log.answered.size == session.letters.size && letter.ready(cup, session.catalog)) {
                LetterPostmark(session, inBook = false)
            } else if (letter.ready(cup, session.catalog)) ReplyInvitation(session, letter)
            else LetterSeals(session, letter, compact = true, readOnly = true)
        }
        if (sketch?.recipe?.isPersonal == false) TrialEntrance(session, result = true)
        if (sketch?.recipe?.isPersonal == true) CreationEntrance(session, result = true)
        session.visitor?.let { VisitInvitation(session, it, withPortrait = session.finished != null) }
        // A guest who has already been treated keeps the glass they were given.
        session.completed?.takeIf { !saved && session.canLeaveAsPoured }?.let { Added(session, it) }
        if (guest != null) {
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { session.sheet = if (complete) BarSheet.Album else BarSheet.Guests }
                .padding(vertical = 3.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
                if (complete) Stamps(seals)
                Text(if (complete) words.tr("杯垫册") + "  " + words.ratio(marks.size, session.orders.size) else words.tr("换一位客人"),
                    Modifier.padding(start = 6.dp), style = type.body(14f), color = rust)
                Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.padding(start = 6.dp).size(15.dp), tint = rust)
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
        val onward: () -> Unit = {
            when {
                next != null -> session.tryRecipe(next)
                nextLetter != null -> session.read(nextLetter)
                guest != null && !complete -> session.receive(guest, session.blind)
                guest != null && after != null -> session.receive(after, session.blind)
                !session.free -> session.swap()
                else -> session.changeOrder(BarRound())
            }
        }
        Box(Modifier.padding(top = 6.dp).widthIn(max = 260.dp).fillMaxWidth().heightIn(min = 48.dp).testTag("bar.save")
            .background(pine, RoundedCornerShape(7.dp)).clickable(role = Role.Button) {
                when {
                    original != null -> onRecipe(original.id)
                    saved -> onRecipe(id)
                    else -> session.sheet = BarSheet.Save
                }
            }.padding(horizontal = 14.dp, vertical = 6.dp), contentAlignment = Alignment.Center) {
            Text(words.tr(if (original != null || saved) "看配方" else "收进色谱"), color = cream, style = type.item(17f), textAlign = TextAlign.Center)
        }
        // A guest, a letter or a lesson names what comes next on a line of its own. Freestyle has three plain words.
        if (!session.free) Row(Modifier.testTag("bar.next").clickable(role = Role.Button, onClick = onward)
            .heightIn(min = 48.dp).padding(horizontal = 18.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(label, style = type.item(16f), color = pine, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false))
            Icon(if (again && next == null) Icons.Outlined.Refresh else Icons.AutoMirrored.Outlined.ArrowForward,
                null, Modifier.padding(start = 8.dp).size(19.dp), tint = pine)
        }
        Row(Modifier.widthIn(max = 420.dp).fillMaxWidth()) {
            ResultLink(words.tr("继续调"), "resume", Modifier.weight(1f), session::resume)
            ResultLink(words.tr("分享"), "share", Modifier.weight(1f)) {
                val recipe = session.cup.recipe(id, words.title(session), session.catalog, words)
                if (recipe != null) onShare(FollowSnapshots.capture(recipe, session.catalog))
            }
            if (session.free) ResultLink(label, "next", Modifier.weight(1f), onward)
        }
    }
}

/** The ice and garnish that serving put in, and the way back to the glass as it was poured. */
@Composable private fun Added(session: BarSession, whole: BarOriginal) {
    val words = LocalWords.current
    Row(Modifier.padding(start = 48.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("+ " + words.wanting(whole).joinToString(" · "), Modifier.weight(1f, fill = false), style = LocalInkType.current.item(15f), color = sepia,
            textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis)
        IconButton(session::leaveAsPoured, Modifier.testTag("bar.leaveAsPoured")) {
            Icon(Icons.AutoMirrored.Outlined.Undo, words.tr("撤销"), Modifier.size(19.dp), tint = sepia)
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

@Composable private fun ResultLink(title: String, tag: String, modifier: Modifier, onClick: () -> Unit) {
    Box(modifier.heightIn(min = 48.dp).testTag("bar.$tag").clickable(role = Role.Button, onClick = onClick).padding(4.dp),
        contentAlignment = Alignment.Center) {
        Text(title, color = pine, style = LocalInkType.current.item(16f), maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
    }
}
