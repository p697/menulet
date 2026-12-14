package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.*
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.billing.PlusStore
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.random.Random

/** Loading is tied to this route. The home page creates no atlas, bitmaps, preference reads or pagers. */
@Composable internal fun AlbumScreen(
    official: Catalog, state: AppState, plus: PlusStore, onBack: () -> Unit, onRecipe: (String) -> Unit, onVolume: () -> Unit,
) {
    val entitled by plus.state.collectAsStateWithLifecycle()
    val context = LocalContext.current.applicationContext
    val zero = state.settings.showNonAlcoholic
    key(official, zero, entitled.hasPlus) {
        val atlas by produceState<CocktailAtlas?>(null, state.favorites) {
            value = withContext(Dispatchers.IO) {
                val trials = context.getSharedPreferences("coast_bar", Context.MODE_PRIVATE)
                    .getStringSet(BarSession.TRIALS, null).orEmpty()
                CocktailAtlas(official, zero, entitled.hasPlus, trials, state.favoriteRecipeIDs)
            }
        }
        val book = atlas
        if (book == null) Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(Modifier.size(26.dp), color = LocalInk.current.ink, strokeWidth = 1.5.dp)
        } else AlbumBook(book, official, onBack, onRecipe, onVolume)
    }
}

@Composable internal fun AlbumBook(
    book: CocktailAtlas, catalog: Catalog, onBack: () -> Unit, onRecipe: (String) -> Unit, onVolume: () -> Unit,
) {
    val ink = LocalInk.current
    val words = LocalWords.current
    val type = LocalInkType.current
    val motion = rememberMotionAllowed()
    var topicName by rememberSaveable { mutableStateOf(AtlasTopic.all.name) }
    var anchor by rememberSaveable { mutableStateOf("") }
    var index by rememberSaveable { mutableStateOf(false) }
    val topics = remember(book) { book.topics }
    val tabs = rememberLazyListState()
    val context = LocalContext.current.applicationContext
    val chapter = topics.firstOrNull { it.name == topicName } ?: AtlasTopic.all
    val entries = book.plates(chapter)
    if (entries.isEmpty()) {
        TextButton(onClick = onBack) { Text(words.tr("返回")) }
        return
    }
    val variants = chapter == AtlasTopic.variants
    fun open(id: String) { anchor = id; onRecipe(id) }
    fun leave() { if (index) index = false else onBack() }
    BackHandler(index) { index = false }

    BoxWithConstraints(Modifier.fillMaxSize().testTag("album")) {
        val short = maxHeight < 480.dp
        val large = LocalDensity.current.fontScale > 1.32f
        val split = maxWidth >= 650.dp && maxWidth > maxHeight * .94f
        val capacity = when {
            variants -> if (large || short) 2 else 4
            split -> if (large || short) 3 else 5
            large || maxHeight < 545.dp -> 1
            else -> 3
        }
        val sideMargin = when {
            short -> maxOf(8.dp, (maxWidth - maxHeight * 2.4f) / 2f)
            split -> maxOf(26.dp, (maxWidth - maxHeight * 1.84f) / 2f)
            else -> 13.dp
        }
        val pages = remember(book, chapter, capacity) { book.pages(chapter, capacity) }
        val initial = remember(pages, index) {
            pages.indexOfFirst { group -> group.any { it.recipe.id == anchor } }.coerceAtLeast(0)
        }
        key(chapter, capacity, index) {
            val pager = rememberPagerState(initialPage = initial) { pages.size }
            val scope = rememberCoroutineScope()
            val page = pager.settledPage.coerceIn(pages.indices)
            val representative = pages[page].first().recipe
            val accent = remember(representative.id) {
                representative.look.colors.firstOrNull()?.let { artColor(it) } ?: ink.accent
            }
            val glow by animateColorAsState(accent, tween(if (motion) 450 else 0), label = "page light")
            val roll = remember { Animatable(0f) }
            var preparing by remember { mutableStateOf(false) }
            var turning by remember { mutableStateOf<Int?>(null) }
            fun turn(number: Int) {
                if (number !in pages.indices || preparing || pager.isScrollInProgress || number == page && !index) return
                if (index) {
                    index = false
                    anchor = pages[number].first().recipe.id
                } else scope.launch(Dispatchers.Main.immediate) {
                    if (kotlin.math.abs(number - page) == 1) {
                        if (motion) pager.animateScrollToPage(number, animationSpec = tween(410))
                        else pager.requestScrollToPage(number)
                    } else {
                        preparing = true
                        try {
                            val target = pages[number]
                            prepareSpread(context, target, !variants || !split && target.size == 3)
                            roll.snapTo(0f)
                            if (motion) turning = page
                            // Let the UI thread place the page in the next layout pass, never on the image worker.
                            pager.requestScrollToPage(number)
                            if (motion) roll.animateTo(1f, tween(440))
                        } finally { turning = null; preparing = false }
                    }
                }
            }
            LaunchedEffect(pager) {
                if (!index) snapshotFlow { pager.settledPage }.collect { number ->
                    val current = pages[number.coerceIn(pages.indices)]
                    if (current.none { it.recipe.id == anchor }) anchor = current.first().recipe.id
                }
            }
            Column(Modifier.fillMaxSize().drawBehind {
                val color = glow.copy(alpha = if (ink.night) .13f else .098f)
                drawRect(Brush.verticalGradient(listOf(Color.Transparent, color, color, Color.Transparent)))
            }.padding(horizontal = sideMargin), horizontalAlignment = Alignment.CenterHorizontally) {
                Row(Modifier.fillMaxWidth().heightIn(min = if (short) 43.dp else 53.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = ::leave, modifier = Modifier.testTag("album.back")) {
                        Icon(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("返回"), tint = ink.ink)
                    }
                    Text(words.tr("鸡尾酒画册"), Modifier.weight(1f).semantics { heading() },
                        color = ink.ink, style = type.title(if (short || large) 20f else if (split) 32f else 24f),
                        maxLines = 2, textAlign = TextAlign.Center, overflow = TextOverflow.Ellipsis)
                    Column(Modifier.widthIn(min = 48.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(entries.size.toString(), color = ink.accent, style = type.hand(18f))
                        if (!short && !large) Text(words.tr("配方"), style = type.caption(10.5f),
                            color = ink.inkSoft, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.widthIn(max = 70.dp))
                    }
                }
                HandRule(Modifier.height(4.dp), seed = 71)
                AlbumTopics(topics, chapter, tabs, motion, onVolume) {
                    if (it != chapter) {
                        topicName = it.name
                        anchor = ""
                    }
                }
                if (index) {
                    val grid = rememberLazyGridState(initialFirstVisibleItemIndex =
                        entries.indexOfFirst { it.recipe.id == anchor }.coerceAtLeast(0))
                    LaunchedEffect(grid) {
                        snapshotFlow { grid.firstVisibleItemIndex }.collect { i ->
                            if (grid.layoutInfo.visibleItemsInfo.none { it.key == anchor }) {
                                anchor = entries.getOrNull(i)?.recipe?.id.orEmpty()
                            }
                        }
                    }
                    LazyVerticalGrid(GridCells.Adaptive(if (large) 161.dp else 122.dp), Modifier.fillMaxWidth().weight(1f)
                        .testTag("album.grid"), state = grid, contentPadding = PaddingValues(vertical = 5.dp),
                        horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        items(entries, key = { it.recipe.id }) { plate ->
                            AlbumPlate(plate, Modifier.fillMaxWidth().height(if (large) 240.dp else 186.dp), ::open,
                                thumb = true, compact = true, numbered = true)
                        }
                    }
                } else {
                    Box(Modifier.weight(1f).fillMaxWidth().padding(top = if (short) 0.dp else 6.dp, bottom = 6.dp)
                        .bookStack(), contentAlignment = Alignment.Center) {
                        HorizontalPager(state = pager, modifier = Modifier.fillMaxSize().testTag("album.pager"),
                            userScrollEnabled = !preparing, beyondViewportPageCount = 1, key = { pages[it].first().recipe.id }) { number ->
                            AlbumSpread(pages[number], catalog, split, variants, short || large, ::open,
                                Modifier.fillMaxSize().turnPaper(number, motion) {
                                    (pager.currentPage - number) + pager.currentPageOffsetFraction
                                })
                        }
                        turning?.let { old ->
                            AlbumSpread(pages[old], catalog, split, variants, short || large, {},
                                Modifier.fillMaxSize().clearAndSetSemantics { }.turnPaper(old, motion, true) { roll.value })
                        }
                    }
                }
                Row(Modifier.fillMaxWidth().heightIn(min = if (short) 44.dp else 54.dp),
                    horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    AlbumTool(if (index) Icons.AutoMirrored.Outlined.MenuBook else Icons.Outlined.GridView,
                        words.tr(if (index) "看大图" else "看小图"), "index", Modifier.weight(1f), start = true) { index = !index }
                    if (!index) {
                        IconButton(onClick = { turn(page - 1) }, enabled = page > 0,
                            modifier = Modifier.testTag("album.previous")) {
                            Icon(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("上一页"),
                                tint = if (page > 0) ink.ink else ink.inkFaint)
                        }
                        Text(words.ratio(page + 1, pages.size), color = ink.ink, style = type.numeral(if (large) 17f else 20f),
                            modifier = Modifier.testTag("album.number").semantics { liveRegion = LiveRegionMode.Polite })
                        IconButton(onClick = { turn(page + 1) }, enabled = page < pages.lastIndex,
                            modifier = Modifier.testTag("album.next")) {
                            Icon(Icons.AutoMirrored.Outlined.ArrowForward, words.tr("下一页"),
                                tint = if (page < pages.lastIndex) ink.ink else ink.inkFaint)
                        }
                    }
                    AlbumTool(Icons.Outlined.AutoAwesome, words.tr("随手翻"), "shuffle", Modifier.weight(1f),
                        start = false, enabled = pages.size > 1 || index) {
                        turn(if (pages.size == 1) 0 else (page + Random.nextInt(1, pages.size)) % pages.size)
                    }
                }
            }
        }
    }
}

@Composable private fun AlbumTopics(
    topics: List<AtlasTopic>, selected: AtlasTopic, list: LazyListState, motion: Boolean, onVolume: () -> Unit, change: (AtlasTopic) -> Unit,
) {
    val words = LocalWords.current
    LaunchedEffect(selected) {
        val i = topics.indexOf(selected) + (if (selected == AtlasTopic.all) 0 else 1)
        if (i > 1) {
            if (motion) list.animateScrollToItem(i - 1) else list.scrollToItem(i - 1)
        }
    }
    LazyRow(Modifier.fillMaxWidth().testTag("album.topics"), state = list, contentPadding = PaddingValues(horizontal = 3.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterHorizontally)) {
        item("all") {
            CircleChoice(words.tr(AtlasTopic.all.label), selected == AtlasTopic.all, { change(AtlasTopic.all) },
                Modifier.testTag("album.topic.all"), 15f)
        }
        item("personal") {
            Row(Modifier.testTag("album.volume").clickable(role = Role.Button, onClick = onVolume)
                .heightIn(min = 42.dp).padding(horizontal = 7.dp), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Icon(Icons.Outlined.BookmarkBorder, null, tint = LocalInk.current.accent, modifier = Modifier.size(17.dp))
                Text(words.tr("我的酒谱"), style = LocalInkType.current.item(15f), color = LocalInk.current.accent)
            }
        }
        items(topics.drop(1), key = { it.name }) { topic ->
            CircleChoice(words.tr(topic.label), topic == selected, { change(topic) },
                Modifier.testTag("album.topic." + topic.name), 15f)
        }
    }
}

@Composable private fun AlbumTool(
    icon: ImageVector, title: String, tag: String, modifier: Modifier, start: Boolean,
    enabled: Boolean = true, action: () -> Unit,
) {
    val ink = LocalInk.current
    val color = if (enabled) ink.ink else ink.inkFaint
    BoxWithConstraints(modifier.heightIn(min = 46.dp).testTag("album." + tag)
        .clickable(enabled, role = Role.Button, onClick = action)
        .semantics(mergeDescendants = true) { contentDescription = title },
        contentAlignment = if (start) Alignment.CenterStart else Alignment.CenterEnd) {
        val stacked = maxWidth < (49f + title.length * 5.2f * LocalDensity.current.fontScale).dp
        if (stacked) {
            Column(Modifier.padding(vertical = 3.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Icon(icon, null, tint = color, modifier = Modifier.size(19.dp))
                Text(title, color = color, style = LocalInkType.current.item(12f), maxLines = 1,
                    overflow = TextOverflow.Ellipsis)
            }
        } else Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, null, tint = color, modifier = Modifier.size(19.dp))
            Text(title, color = color, style = LocalInkType.current.item(14f), maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
    }
}
