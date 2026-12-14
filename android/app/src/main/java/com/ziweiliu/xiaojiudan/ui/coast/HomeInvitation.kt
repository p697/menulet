package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import androidx.compose.material.icons.outlined.MailOutline
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.BarLetter
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** The cover is safe to leave on the kitchen counter. A private recipe, photo or note never appears here. */
@Composable internal fun HomeInvitation(
    letters: List<BarLetter>, onVolume: () -> Unit, onLetter: (BarLetter) -> Unit,
) {
    if (letters.isEmpty()) return
    val context = LocalContext.current.applicationContext
    val stamps by produceState<Set<String>?>(null, context) {
        value = withContext(Dispatchers.IO) {
            BarLog.answered(context.getSharedPreferences("coast_bar", Context.MODE_PRIVATE))
        }
    }
    val answers = stamps
    if (answers == null) {
        Spacer(Modifier.height(96.dp))
        return
    }
    Invitation(letters.firstOrNull { it.id !in answers }, onVolume, onLetter)
}

@Composable internal fun Invitation(
    letter: BarLetter?, onVolume: () -> Unit, onLetter: (BarLetter) -> Unit,
) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    val title = if (letter == null) words.tr("我的酒谱") else words.tr("酒馆来信") + "  ·  " + words.tr(guests[letter.guest])
    val action = words.tr(if (letter == null) "翻开我的酒谱" else "打开来信")
    Row(Modifier.fillMaxWidth().padding(top = 14.dp).testTag("home.invitation")
        .background(Brush.horizontalGradient(listOf(ink.paperShade.copy(alpha = .28f),
            ink.paperShade.copy(alpha = .86f), ink.paperShade.copy(alpha = .32f))))
        .clickable(role = Role.Button, onClickLabel = action) { if (letter == null) onVolume() else onLetter(letter) }
        .padding(vertical = 7.dp), verticalAlignment = Alignment.CenterVertically) {
        if (letter == null) Box(Modifier.width(74.dp).height(58.dp), contentAlignment = Alignment.Center) {
            for (guest in listOf(3, 0)) {
                Box(Modifier.rotate(if (guest == 0) -7f else 9f).shadow(2.dp).background(cream).padding(3.dp)) {
                    CoastImage("reply$guest.webp", Modifier.width(59.dp).aspectRatio(1.5f), sample = 4)
                }
            }
        } else CoastImage("guest${letter.guest}.webp", Modifier.size(68.dp), sample = 2)
        Column(Modifier.weight(1f).padding(horizontal = 9.dp)) {
            Text(title, style = type.item(16f), color = ink.accent, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(words.tr(letter?.wish ?: "你调的每一杯，都能在这里留一页。"), style = type.body(15f),
                color = ink.ink, maxLines = 3, overflow = TextOverflow.Ellipsis)
        }
        Icon(if (letter == null) Icons.AutoMirrored.Outlined.MenuBook else Icons.Outlined.MailOutline,
            null, tint = ink.accent, modifier = Modifier.padding(end = 9.dp).size(22.dp).rotate(-9f))
    }
}
