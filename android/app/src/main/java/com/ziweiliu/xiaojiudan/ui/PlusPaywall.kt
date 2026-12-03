@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.ProductAnalytics
import com.ziweiliu.xiaojiudan.ProductEvent

import android.content.Intent
import androidx.activity.compose.LocalActivity
import androidx.core.net.toUri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.EditNote
import androidx.compose.material.icons.outlined.LocalBar
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.billing.PlusStore
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.ui.art.DrinkStack
import com.ziweiliu.xiaojiudan.ui.ink.*

enum class PlusReason { General, AlcoholFree, Recipes }

/**
 * iOS `PlusPaywallScreen`: a small extra page of the menu with one purchase and two concrete benefits, no countdown
 * or invented discount. The checkout stays at the bottom; Google Play shows the price for the reader's own store.
 */
@Composable fun PlusPaywall(reason: PlusReason, plus: PlusStore, catalog: Catalog, modifier: Modifier = Modifier, onDone: () -> Unit) {
    val state by plus.state.collectAsStateWithLifecycle()
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val context = LocalContext.current
    val large = LocalDensity.current.fontScale >= 1.5f
    LaunchedEffect(Unit) {
        ProductAnalytics.capture(ProductEvent.PAYWALL)
        plus.loadProduct()
    }
    DisposableEffect(Unit) { onDispose { plus.clearMessage() } }
    val introduction = when {
        state.hasPlus -> "已解锁无酒精专题和不限量个人配方。"
        reason == PlusReason.AlcoholFree -> "把不含酒精的好滋味，也写进今晚。"
        reason == PlusReason.Recipes -> "前两款个人配方免费，买断后继续收藏自己的创作。"
        else -> "为喜欢调一杯的你，留更多可能。"
    }
    fun open(path: String) {
        val url = "https://menulet.app/$path" + if (words.isChinese) "?lang=zh-Hans" else ""
        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, url.toUri())) }
    }
    Column(modifier.fillMaxSize()) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 28.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Row(Modifier.padding(top = 14.dp).semantics(mergeDescendants = true) { contentDescription = "Menulet Plus" }, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("MENULET", Modifier.clearAndSetSemantics { }, style = type.caption(12f).copy(letterSpacing = 3.sp), color = ink.ink)
                Text("PLUS", Modifier.clearAndSetSemantics { }, style = type.caption(12f).copy(letterSpacing = 1.sp), color = ink.accent)
            }
            if (!large) PlusIllustration(catalog, Modifier.padding(top = 6.dp))
            Text(tr(if (state.hasPlus) "谢谢你，添上这一页。" else "好时光，再添几页。"), Modifier.padding(top = if (large) 24.dp else 0.dp).semantics { heading() },
                style = type.title(32f), color = ink.ink, textAlign = TextAlign.Center)
            Text(tr(introduction), Modifier.padding(top = 12.dp), style = type.body(15f), color = ink.inkSoft, textAlign = TextAlign.Center)
            Column(Modifier.fillMaxWidth().padding(top = 28.dp, bottom = 22.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                PlusBenefit(Icons.Outlined.LocalBar, tr("无酒精专题"), tr("没有酒精，也值得认真调一杯。"))
                PlusBenefit(Icons.Outlined.EditNote, tr("不限量的个人配方"), tr("自己的创作、喜欢的改法，都留在酒单里。"))
            }
        }
        Column(Modifier.fillMaxWidth().paperFade(ink).navigationBarsPadding().padding(start = 24.dp, end = 24.dp, top = 8.dp, bottom = 4.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            HandRule(Modifier.padding(bottom = 12.dp), seed = 819, color = ink.inkFaint)
            state.message?.let { Text(words.tr(it), Modifier.padding(bottom = 8.dp).testTag("plus.message"), style = type.body(14f), color = ink.ink, textAlign = TextAlign.Center) }
            when {
                state.hasPlus -> InkButton(tr("已买断"), onDone, Modifier.testTag("plus.owned"), kind = InkButtonKind.Secondary)
                state.productUnavailable -> {
                    Text(tr(if (state.playUnavailable) PlusStore.PLAY_UNAVAILABLE else PlusStore.PRICE_UNAVAILABLE), style = type.body(14f), color = ink.inkSoft, textAlign = TextAlign.Center)
                    InkButton(tr("重试"), plus::loadProduct, Modifier.testTag("plus.retry"), kind = InkButtonKind.Secondary, enabled = !state.loadingProduct && !state.busy)
                }
                else -> InkButton(when {
                    state.busy -> tr("正在处理…")
                    state.price != null -> words.tr("一次买断 · {0}", state.price)
                    else -> tr("正在读取价格…")
                }, plus::purchase, Modifier.fillMaxWidth().testTag("plus.purchase"), enabled = state.price != null && !state.busy && !state.loadingProduct)
            }
            Text(tr("一次付款，不用订阅。"), Modifier.padding(top = 5.dp), style = type.caption(13f), color = ink.inkSoft)
            FlowRow(horizontalArrangement = Arrangement.Center, verticalArrangement = Arrangement.Center, itemVerticalAlignment = Alignment.CenterVertically) {
                InkButton(tr("恢复购买"), plus::restore, Modifier.testTag("plus.restore"), kind = InkButtonKind.Quiet, enabled = !state.busy)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    PlusLink(tr("隐私政策")) { open("privacy") }
                    Text("·", Modifier.clearAndSetSemantics { }, style = type.caption(12f), color = ink.inkSoft)
                    PlusLink(tr("用户条款")) { open("terms") }
                }
            }
        }
    }
}

/** Menulet Plus as a sheet over the page that asked for it; a purchase made here closes it. */
@Composable fun PlusPaywallSheet(reason: PlusReason, plus: PlusStore, catalog: Catalog, onDismiss: () -> Unit) {
    val state by plus.state.collectAsStateWithLifecycle()
    val ownedAtOpen = remember { state.hasPlus }
    LaunchedEffect(state.hasPlus) { if (state.hasPlus && !ownedAtOpen) onDismiss() }
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = LocalInk.current.paper) {
        PlusPaywall(reason, plus, catalog, Modifier.fillMaxHeight(.92f), onDone = onDismiss)
    }
}

/** Settings' Menulet Plus page. */
@Composable fun PlusScreen(plus: PlusStore, catalog: Catalog, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        IconButton(onClick = onBack, Modifier.padding(start = 4.dp, top = 4.dp)) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = LocalInk.current.ink) }
        PlusPaywall(PlusReason.General, plus, catalog, Modifier.weight(1f), onDone = onBack)
    }
}

/**
 * A personal recipe save the free tier refused: the screen keeps its draft, this offers Menulet Plus, and a purchase
 * made from it saves the same draft again. Leaving the screen any other way (back, a deep link) drops the request, so
 * reopening the editor does not greet the reader with the paywall; a rotation keeps it.
 */
@Composable fun PlusSaveGate(model: MenuletViewModel, saveKey: String, catalog: Catalog, retry: () -> Unit) {
    val saves by model.saves.collectAsStateWithLifecycle()
    val activity = LocalActivity.current
    DisposableEffect(saveKey) { onDispose { if (activity?.isChangingConfigurations != true) model.consumePlusRequest(saveKey) } }
    if (saves[saveKey] == SaveStatus.NEEDS_PLUS) PlusPaywallSheet(PlusReason.Recipes, model.plus, catalog) {
        model.consumePlusRequest(saveKey)
        if (model.plus.hasPlus) retry()
    }
}

@Composable private fun PlusBenefit(icon: ImageVector, title: String, note: String) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) { }, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
        Icon(icon, null, Modifier.padding(top = 2.dp).size(28.dp), tint = ink.ink)
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, style = type.headline(19f), color = ink.ink)
            Text(note, style = type.body(14f), color = ink.inkSoft)
        }
    }
}

@Composable private fun PlusLink(title: String, onClick: () -> Unit) {
    Box(Modifier.heightIn(min = 44.dp).clickable(role = Role.Button, onClick = onClick).padding(horizontal = 6.dp), contentAlignment = Alignment.Center) {
        Text(title, style = LocalInkType.current.caption(12f), color = LocalInk.current.inkSoft)
    }
}

/** The menu's living drinks beside a loose recipe card, on a warm wash, with a "+" written in the margin. */
@Composable private fun PlusIllustration(catalog: Catalog, modifier: Modifier) {
    val ink = LocalInk.current
    val drinks = remember(catalog) { listOf("virgin_mojito", "shirley_temple").mapNotNull(catalog::recipe) }
    Box(modifier.fillMaxWidth().height(186.dp).clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
        ColorWash("#D1BC86", 721, Modifier.offset(y = 24.dp).size(242.dp, 120.dp))
        Box(Modifier.offset(x = 69.dp, y = 11.dp).rotate(9f).size(86.dp, 114.dp).background(ink.paper).handFrame(73, ink.inkFaint).padding(15.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                HandRule(seed = 51, color = ink.inkFaint)
                HandRule(Modifier.padding(end = 16.dp), seed = 52, color = ink.inkFaint)
                HandRule(Modifier.padding(end = 7.dp), seed = 53, color = ink.inkFaint)
            }
        }
        DrinkStack(drinks, Modifier.offset(x = (-23).dp, y = 2.dp).size(214.dp, 164.dp))
        Text("+", Modifier.offset(x = 114.dp, y = (-50).dp).rotate(-8f), style = LocalInkType.current.hand(36f), color = ink.accent)
    }
}
