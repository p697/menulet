package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.*

@Composable internal fun Stamps(bits: Int) {
    val words = LocalWords.current
    if (bits and BarRound.SERVED != 0)
        Icon(Icons.Outlined.Verified, words.tr("已完成"), tint = pine, modifier = Modifier.size(19.dp))
    if (bits and BarRound.MEASURED != 0)
        Icon(Icons.Outlined.TouchApp, words.tr("手法"), tint = brass, modifier = Modifier.size(19.dp))
    if (bits and BarRound.MEMORY != 0)
        Icon(Icons.Outlined.Star, words.tr("记忆"), tint = rust, modifier = Modifier.size(19.dp))
}

/** Each coaster belongs to a guest. Its reverse carries their drink, under the same completion rules as the counter. */
@Composable internal fun Keepsakes(session: BarSession, blind: Boolean) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val seals = session.log.seals
    val customers = remember(session.orders) { session.orders.groupBy { it.guest } }
    var focus by rememberSaveable { mutableIntStateOf(session.order?.guest ?: 0) }
    var revisit by rememberSaveable { mutableStateOf(session.orders.indexOf(session.order) >= guests.size) }
    val orders = customers[focus].orEmpty()
    val current = orders.getOrNull(if (revisit) 1 else 0) ?: orders.firstOrNull() ?: return
    val collected = current.id in seals
    var faceDown by rememberSaveable(current.id) { mutableStateOf(false) }
    val flip by animateFloatAsState(if (faceDown) 180f else 0f, tween(420), label = "coaster")
    Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(top = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally) {
        Row(Modifier.fillMaxWidth().padding(vertical = 7.dp)) {
            for ((index, pair) in customers) {
                val wins = pair.count { it.id in seals }
                val label = words.tr(guests[index])
                Box(Modifier.weight(1f).aspectRatio(1f).testTag("bar.seal.$index").clickable(role = Role.Button) {
                    focus = index
                    revisit = pair.size > 1 && pair.last().id in seals
                }.semantics { contentDescription = "$label $wins / ${pair.size}"; selected = index == focus }) {
                    CoastImage("seal$index.webp", Modifier.matchParentSize().padding(3.dp), sample = 2, alpha = if (wins > 0) 1f else .28f)
                    if (focus == index) HandCircle(Modifier.matchParentSize(), color = ink.accent)
                    if (wins == pair.size) Icon(Icons.Outlined.Star, null, tint = brass,
                        modifier = Modifier.align(Alignment.BottomEnd).size(17.dp).background(pine, CircleShape))
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
            orders.forEachIndexed { index, order ->
                val label = words.tr(if (index == 0) "本次来访" else "再次来访")
                InkButton(label, { revisit = index == 1 }, kind = if (order == current) InkButtonKind.Secondary else InkButtonKind.Quiet)
            }
        }
        Box(Modifier.padding(vertical = 7.dp).size(188.dp).testTag("bar.flip")
            .clickable(enabled = collected, role = Role.Button, onClickLabel = words.tr("把杯垫翻过来")) { faceDown = !faceDown }
            .graphicsLayer { rotationY = if (flip < 90) flip else flip - 180f; cameraDistance = 14 * density },
            contentAlignment = Alignment.Center) {
            if (flip < 90f) CoastImage("seal$focus.webp", Modifier.fillMaxSize(), alpha = if (collected) 1f else .22f)
            else {
                Box(Modifier.matchParentSize().background(ink.paperShade, CircleShape).border(1.dp, brass, CircleShape))
                HandCircle(Modifier.size(177.dp), color = brass)
                Column(Modifier.padding(horizontal = 19.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    (listOfNotNull(current.start) + current.steps).filter { it.isPour }.forEach { dose ->
                        Text(words.barName(dose.key, session.catalog) + "  " + words.volume(dose.ml), style = type.caption(13f),
                            color = ink.ink, textAlign = TextAlign.Center, maxLines = 2)
                    }
                }
            }
        }
        if (collected) Text(words.tr("把杯垫翻过来"), color = ink.inkSoft, style = type.caption())
        Row(Modifier.padding(top = 7.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(words.tr(current.name) + "   ", style = type.title(25f), color = ink.ink)
            Stamps(seals[current.id] ?: 0)
        }
        Text(words.tr(if (collected) current.reply else current.wish), Modifier.padding(vertical = 9.dp),
            style = type.body(16f), color = ink.ink, textAlign = TextAlign.Center)
        Text("— " + words.tr(guests[focus]), style = type.body(15f), color = ink.inkSoft)
        InkButton(words.tr(if (collected) "重调这杯" else "接待客人"), {
            session.changeOrder(BarRound.start(current, blind))
        }, Modifier.fillMaxWidth().padding(top = 13.dp).testTag("bar.replay"))
    }
}
