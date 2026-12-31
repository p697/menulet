@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.ProductAnalytics
import com.ziweiliu.xiaojiudan.ProductEvent

import android.content.Intent
import androidx.core.net.toUri
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.coerceAtLeast
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.billing.PlusState
import com.ziweiliu.xiaojiudan.billing.PlusStore
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

/**
 * iOS `PlusPaywallScreen`: a small extra page of the menu, one purchase and every way of painting, no countdown or invented
 * discount. Google Play gives the price for the reader's own store.
 *
 * Only `sold`, the styles of Plus this app can really paint, are shown and named. While there are none the page has no
 * price and nothing to buy: it says that every painting here is free, and still restores what was bought before.
 */
@Composable internal fun PlusPaywall(plus: PlusStore, catalog: Catalog, modifier: Modifier = Modifier, menu: DrinkMenu? = null,
    programs: Map<String, PreparationProgram> = emptyMap(), sold: List<MenuPosterStyle> = PlusAccess.paintings, onClose: (() -> Unit)? = null, onDone: () -> Unit) {
    val state by plus.state.collectAsStateWithLifecycle()
    val words = LocalWords.current
    val large = LocalDensity.current.fontScale >= 1.5f
    val offered = sold.isNotEmpty()
    LaunchedEffect(offered) {
        if (offered) {
            ProductAnalytics.capture(ProductEvent.PAYWALL)
            plus.loadProduct()
        }
    }
    DisposableEffect(Unit) { onDispose { plus.clearMessage() } }
    val shown = remember(menu, catalog, words) { menu?.takeIf { it.drinks.isNotEmpty() } ?: sampleMenu(catalog, words) }
    val styles = remember(sold) { sold.ifEmpty { PaintedStyles.deck } }
    BoxWithConstraints(modifier.fillMaxSize()) {
        if (maxWidth > maxHeight && maxHeight < 560.dp) {
            // On its side a phone has no height to give: the pictures hang beside the words.
            val room = maxHeight - 32.dp
            Row(Modifier.fillMaxSize().padding(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(24.dp), verticalAlignment = Alignment.CenterVertically) {
                if (!large) PlusPaintings(shown, styles, catalog, programs, room, Modifier.weight(1f))
                Column(Modifier.weight(1f).fillMaxHeight().verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
                    PlusBrand(onClose)
                    PlusWords(state.hasPlus, styles, offered, large, Modifier.padding(top = 10.dp, bottom = 14.dp))
                    PlusCheckout(state, plus, offered, onDone, Modifier.navigationBarsPadding())
                }
            }
        } else Column(Modifier.widthIn(max = 560.dp).fillMaxSize().align(Alignment.TopCenter)) {
            PlusBrand(onClose, Modifier.padding(start = 24.dp, end = 24.dp, bottom = 8.dp))
            BoxWithConstraints(Modifier.weight(1f)) {
                val tall = maxHeight
                val density = LocalDensity.current
                /** The words under the pictures; the pictures take what is left. */
                var written by remember { mutableStateOf(0.dp) }
                val room = (if (written > 0.dp) tall - written - 8.dp else 270.dp).coerceAtLeast(190.dp)
                Column(Modifier.verticalScroll(rememberScrollState()).heightIn(min = tall).fillMaxWidth().padding(horizontal = 24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                    if (!large) PlusPaintings(shown, styles, catalog, programs, room)
                    PlusWords(state.hasPlus, styles, offered, large, Modifier.onSizeChanged { written = with(density) { it.height.toDp() } }.padding(top = 22.dp, bottom = 20.dp))
                }
            }
            PlusCheckout(state, plus, offered, onDone, Modifier.paperFade(LocalInk.current).navigationBarsPadding().padding(horizontal = 24.dp))
        }
    }
}

@Composable private fun PlusBrand(onClose: (() -> Unit)?, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    Box(modifier.fillMaxWidth().heightIn(min = if (onClose == null) 24.dp else 48.dp), contentAlignment = Alignment.Center) {
        // A name reads the same way in every language.
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            Row(Modifier.clearAndSetSemantics { contentDescription = "Menulet Plus" }, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("MENULET", style = type.caption(12f).copy(letterSpacing = 3.sp), color = ink.ink)
                Text("PLUS", style = type.caption(12f).copy(letterSpacing = 1.sp), color = ink.accent)
            }
        }
        if (onClose != null) IconButton(onClose, Modifier.align(Alignment.CenterEnd).offset(x = 12.dp).testTag("plus.close")) {
            Icon(Icons.Outlined.Close, tr("关闭"), tint = ink.inkSoft)
        }
    }
}

@Composable private fun PlusWords(owned: Boolean, styles: List<MenuPosterStyle>, offered: Boolean, large: Boolean, modifier: Modifier) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        BalancedText(tr(if (owned) "谢谢你，添上这一页。" else if (offered) "再添几种画法" else "现在的画法都免费。"),
            type.title(32f).copy(textAlign = TextAlign.Center), ink.ink, Modifier.semantics { heading() })
        // In large type there is no room for pictures that could still be made out.
        if (large) BalancedText(styles.joinToString(words.listSeparator) { words.tr(it.sourceName) }, type.body(17f).copy(textAlign = TextAlign.Center), ink.inkSoft)
        val note = if (owned) "全部画法都能用了。" else "你的酒单，换一种画法就是另一张画。配方、酒架、请客一直免费。"
        if (owned || offered) BalancedText(tr(note), type.body(16f).copy(textAlign = TextAlign.Center), ink.inkSoft,
            // In Chinese each of its two sentences keeps a line of its own, as long as a sentence fits on one.
            Modifier.widthIn(max = if (words.isChinese && !large) 300.dp else 360.dp))
    }
}

@Composable private fun PlusCheckout(state: PlusState, plus: PlusStore, offered: Boolean, onDone: () -> Unit, modifier: Modifier) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    val context = LocalContext.current
    fun open(path: String) {
        val url = "https://menulet.app/$path" + if (words.isChinese) "?lang=zh-Hans" else ""
        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, url.toUri())) }
    }
    Column(modifier.fillMaxWidth().padding(top = 8.dp, bottom = 4.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        HandRule(Modifier.padding(bottom = 12.dp), seed = 819, color = ink.inkFaint)
        state.message?.let {
            Text(words.tr(it), Modifier.padding(bottom = 8.dp).semantics { liveRegion = LiveRegionMode.Polite }.testTag("plus.message"),
                style = type.body(14f), color = ink.ink, textAlign = TextAlign.Center)
        }
        when {
            state.hasPlus -> InkButton(tr("已买断"), onDone, Modifier.testTag("plus.owned"), kind = InkButtonKind.Secondary)
            !offered -> Unit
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
        if (offered && !state.hasPlus) Text(tr("一次付款，不用订阅。"), Modifier.padding(top = 5.dp), style = type.caption(13f), color = ink.inkSoft, textAlign = TextAlign.Center)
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

/** Menulet Plus over the page that asked for it. It closes itself as soon as Plus is owned, however that came about. */
@Composable internal fun PlusPaywallSheet(plus: PlusStore, catalog: Catalog, menu: DrinkMenu? = null, programs: Map<String, PreparationProgram> = emptyMap(),
    sold: List<MenuPosterStyle> = PlusAccess.paintings, onDismiss: () -> Unit) {
    val state by plus.state.collectAsStateWithLifecycle()
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val close by rememberUpdatedState(onDismiss)
    LaunchedEffect(state.hasPlus) {
        if (!state.hasPlus) return@LaunchedEffect
        // A finger on the sheet may interrupt its way down; what was waiting must go on all the same.
        try { sheet.hide() } catch (_: CancellationException) { currentCoroutineContext().ensureActive() }
        close()
    }
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = sheet, containerColor = LocalInk.current.paper) {
        PlusPaywall(plus, catalog, Modifier.fillMaxHeight(.92f), menu, programs, sold, onClose = onDismiss, onDone = onDismiss)
    }
}

/** Settings' Menulet Plus page. */
@Composable internal fun PlusScreen(plus: PlusStore, catalog: Catalog, programs: Map<String, PreparationProgram> = emptyMap(), onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        IconButton(onClick = onBack, Modifier.padding(start = 4.dp, top = 4.dp)) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回"), tint = LocalInk.current.ink) }
        PlusPaywall(plus, catalog, Modifier.weight(1f), programs = programs, onDone = onBack)
    }
}

/** For whoever comes without a menu of their own. */
private fun sampleMenu(catalog: Catalog, words: L10n): DrinkMenu =
    listOf("negroni", "mojito", "espresso_martini", "tequila_sunrise", "blue_lagoon").mapNotNull(catalog::recipe)
        .fold(DrinkMenu.create(words.tr("今晚"))) { menu, recipe -> menu.adding(recipe, catalog) }

@Composable private fun PlusLink(title: String, onClick: () -> Unit) {
    Box(Modifier.heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onClick).padding(horizontal = 6.dp), contentAlignment = Alignment.Center) {
        Text(title, style = LocalInkType.current.caption(12f), color = LocalInk.current.inkSoft)
    }
}
