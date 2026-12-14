package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Read only the index, never the drink-in-progress, when rendering a recipe or the home page. */
@Composable internal fun triedRecipe(recipe: Recipe): Boolean {
    if (recipe.isPersonal) return false
    val context = LocalContext.current.applicationContext
    return produceState(false, context, recipe.cocktailID) {
        value = withContext(Dispatchers.IO) {
            val settings = context.getSharedPreferences("coast_bar", Context.MODE_PRIVATE)
            recipe.cocktailID in settings.getStringSet(BarSession.TRIALS, null).orEmpty()
        }
    }.value
}

@Composable internal fun TrialEntrance(session: BarSession, result: Boolean) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val color = if (result) rust else LocalInk.current.accent
    val earned = session.trial?.earned(session.log.round) == true
    Row(Modifier.fillMaxWidth().testTag("bar.trials").clickable(role = Role.Button) { session.sheet = BarSheet.Trials }
        .heightIn(min = if (result) 35.dp else 45.dp), horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically) {
        Icon(if (earned) Icons.Outlined.Verified else Icons.Outlined.AutoStories,
            if (earned) words.tr("已试调") else null, Modifier.size(23.dp), tint = color)
        Text(words.tr("试调册") + "    " + words.ratio(session.tried.size, session.book.count),
            Modifier.padding(horizontal = 9.dp).weight(1f, fill = !result),
            color = color, style = type.item(if (result) 15f else 17f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(18.dp), tint = color)
    }
}

@Composable internal fun TrialAlbum(session: BarSession) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val marks = session.tried
    val cards = remember(marks, session.book) { marks.mapNotNull(session.book::card).sortedBy { it.nameEn } }
    Row(Modifier.fillMaxWidth().padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(words.tr("完整试调一次，留下一枚印章。"), Modifier.weight(1f).padding(end = 14.dp),
            color = ink.inkSoft, style = type.body(15f))
        Text(words.ratio(cards.size, session.book.count), color = ink.accent, style = type.headline(19f))
    }
    LinearProgressIndicator(progress = { cards.size / session.book.count.coerceAtLeast(1).toFloat() },
        Modifier.fillMaxWidth(), color = ink.accent, trackColor = ink.ink.copy(alpha = .09f))
    if (cards.isEmpty()) {
        val sample = session.book.card("virgin_mojito") ?: session.book.card("mojito") ?: return
        Box(Modifier.fillMaxWidth().padding(top = 12.dp), contentAlignment = Alignment.Center) {
            TrialCard(session, sample, false, Modifier.widthIn(max = 220.dp))
        }
    } else if (cards.size == 1) {
        Box(Modifier.fillMaxWidth().padding(top = 12.dp), contentAlignment = Alignment.Center) {
            TrialCard(session, cards.first(), true, Modifier.widthIn(max = 210.dp))
        }
    } else {
        LazyVerticalGrid(GridCells.Adaptive(130.dp), Modifier.fillMaxWidth().testTag("bar.trial.book"),
            horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(18.dp),
            contentPadding = PaddingValues(vertical = 16.dp)) {
            items(cards, key = { it.cocktailID }) { TrialCard(session, it, true, Modifier) }
        }
    }
}

@Composable private fun TrialCard(session: BarSession, recipe: Recipe, stamped: Boolean, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(modifier.testTag("bar.trial." + recipe.cocktailID).clickable(role = Role.Button, onClickLabel = words.tr("去试调")) {
        session.tryRecipe(recipe)
    }.padding(6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().aspectRatio(1f)) {
            FolioDrink(recipe, Modifier.fillMaxSize(), small = true)
            if (stamped) {
                val manual = recipe.cocktailID in session.byHand
                Icon(if (manual) Icons.Outlined.WorkspacePremium else Icons.Outlined.Verified, words.tr("已试调"),
                    Modifier.align(Alignment.TopEnd).rotate(-11f).size(29.dp),
                    tint = if (manual) Color(0xFFBF8740) else ink.accent)
            }
        }
        Text(words.recipeName(recipe), style = type.headline(18f), color = ink.ink,
            maxLines = 2, textAlign = TextAlign.Center, overflow = TextOverflow.Ellipsis)
        Text(if (stamped) words.label(recipe.method) else words.tr("去试调"), style = type.caption(14f),
            color = ink.accent, maxLines = 2, textAlign = TextAlign.Center, overflow = TextOverflow.Ellipsis)
        HorizontalDivider(Modifier.padding(top = 11.dp), color = ink.ink.copy(alpha = .26f))
    }
}
