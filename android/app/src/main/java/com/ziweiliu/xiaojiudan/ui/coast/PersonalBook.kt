package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.foundation.pager.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.*
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.CatalogBundle
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.data.JournalEntry
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

private enum class Chapter(val title: String, val icon: ImageVector) {
    Creations("我的创作", Icons.Outlined.Brush),
    Notes("记录", Icons.Outlined.AutoStories),
    Practice("已试调", Icons.Outlined.Verified),
    Letters("酒馆来信", Icons.Outlined.MailOutline)
}

/**
 * Private reading room. Its index is built only for the selected chapter. Nothing here feeds the
 * public atlas, random picks, menus or shares. Indices reference existing records, never their pictures.
 */
@Composable internal fun PersonalBook(
    catalog: Catalog, bundle: CatalogBundle, state: AppState, photo: (JournalEntry) -> File?,
    onBack: () -> Unit, onRecipe: (String) -> Unit, onJournal: (JournalEntry) -> Unit,
    onMix: () -> Unit, onTry: (String) -> Unit, onWrite: () -> Unit, onLetter: (BarLetter) -> Unit,
) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    val context = LocalContext.current.applicationContext
    val holder = rememberSaveableStateHolder()
    var chapter by rememberSaveable { mutableStateOf(Chapter.Creations) }
    var opened by rememberSaveable { mutableStateOf<String?>(null) }
    val reading = bundle.letters.firstOrNull { it.id == opened }
    // Read mutable state when the system delivers Back, including after turning a card over.
    val leave: () -> Unit = { if (opened != null) opened = null else onBack() }
    BackHandler(onBack = leave)
    BoxWithConstraints(Modifier.fillMaxSize().testTag("volume"), contentAlignment = Alignment.TopCenter) {
        val short = maxHeight < 462.dp
        val roomy = maxWidth > 660.dp && maxHeight > 430.dp
        val columns = when { maxWidth < 318.dp -> 1; maxWidth < 526.dp -> 2; else -> 3 }
        Column(Modifier.widthIn(max = 990.dp).fillMaxSize().padding(horizontal = if (roomy) 24.dp else 12.dp)) {
            Row(Modifier.fillMaxWidth().heightIn(min = if (short) 43.dp else 54.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = leave, modifier = Modifier.testTag("volume.back")) {
                    Icon(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("返回"), tint = ink.ink)
                }
                Text(words.tr(if (reading == null) "我的酒谱" else "客人的回信"),
                    Modifier.weight(1f).semantics { heading() }, textAlign = TextAlign.Center,
                    style = type.title(if (short) 20f else if (roomy) 32f else 26f), color = ink.ink,
                    maxLines = 2, overflow = TextOverflow.Ellipsis)
                Icon(Icons.Outlined.Bookmark, null, Modifier.padding(horizontal = 13.dp).size(22.dp), tint = ink.accent)
            }
            HandRule(Modifier.height(3.dp), seed = 71)
            if (reading == null) Row(Modifier.fillMaxWidth().padding(vertical = if (short) 0.dp else 5.dp)) {
                for (item in Chapter.entries) {
                    val current = chapter == item
                    Column(Modifier.weight(1f).heightIn(min = 44.dp).testTag("volume." + item.name)
                        .clickable(role = Role.Tab) { chapter = item }
                        .semantics { selected = current }.padding(horizontal = 1.dp, vertical = 3.dp),
                        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                        val tint = if (current) ink.accent else ink.inkSoft
                        if (!short) Icon(item.icon, null, Modifier.size(18.dp), tint = tint)
                        Text(words.tr(item.title), style = type.item(if (roomy) 18f else 14f), color = tint,
                            maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
                        if (current) HandRule(Modifier.width(49.dp).height(3.dp), seed = 32, color = tint)
                        else Spacer(Modifier.height(3.dp))
                    }
                }
            }
            holder.SaveableStateProvider(chapter.name) {
                when (chapter) {
                    Chapter.Creations -> CreationPages(catalog, state, short, onRecipe = onRecipe) {
                        val gift by produceState(false, bundle.letters) {
                            value = withContext(Dispatchers.IO) {
                                val done = BarLog.answered(context.getSharedPreferences("coast_bar", Context.MODE_PRIVATE))
                                bundle.letters.isNotEmpty() && bundle.letters.all { it.id in done }
                            }
                        }
                        PersonalPage(null, true, prompt = chapter,
                            showLetters = if (gift) { { chapter = Chapter.Letters } } else null, onClick = onMix)
                    }
                    Chapter.Notes -> {
                        val notes by produceState<List<JournalEntry>?>(null, state.journal) {
                            value = withContext(Dispatchers.Default) { state.journal.asReversed().sortedByDescending { it.date } }
                        }
                        PrivatePages(notes?.size, short, empty = {
                            PersonalPage(null, true, prompt = chapter, onClick = onWrite)
                        }) { page, active ->
                            notes?.getOrNull(page)?.let { entry ->
                                NotePage(entry, active, catalog, photo) { onJournal(entry) }
                            }
                        }
                    }
                    Chapter.Practice -> {
                        val cards by produceState<List<Recipe>?>(null, bundle) {
                            value = withContext(Dispatchers.IO) {
                                val tried = context.getSharedPreferences("coast_bar", Context.MODE_PRIVATE)
                                    .getStringSet(BarSession.TRIALS, null).orEmpty()
                                val book = bundle.barCollection
                                bundle.catalog.recipes.filter { it.cocktailID in tried && book.card(it.cocktailID) === it }
                            }
                        }
                        PrivatePages(cards?.size, short, empty = {
                            val first = bundle.catalog.recipe("tequila_sunrise")
                            PersonalPage(first, true, prompt = chapter) {
                                if (first != null) onTry(first.id) else onMix()
                            }
                        }) { page, active ->
                            cards?.getOrNull(page)?.let { recipe ->
                                PersonalPage(recipe, active, stamped = true, onClick = { onRecipe(recipe.id) })
                            }
                        }
                    }
                    Chapter.Letters -> {
                        val log by produceState<BarLog?>(null, catalog, bundle) {
                            value = withContext(Dispatchers.IO) {
                                BarLog.load(context.getSharedPreferences("coast_bar", Context.MODE_PRIVATE),
                                    catalog, bundle.orders, bundle.letters)
                            }
                        }
                        val progress = log
                        if (progress == null) LoadingPage()
                        else if (reading != null && reading.id in progress.answered) {
                            Box(Modifier.fillMaxSize().padding(vertical = 8.dp), contentAlignment = Alignment.Center) {
                                Box(Modifier.widthIn(max = 540.dp)) { ReplyCard(reading, progress.replies[reading.id], catalog) }
                            }
                        } else LetterPages(bundle.letters, progress.answered, columns) {
                            if (it.id in progress.answered) opened = it.id else onLetter(it)
                        }
                    }
                }
            }
        }
    }
}

@Composable private fun LoadingPage() {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        CircularProgressIndicator(Modifier.size(24.dp), color = LocalInk.current.inkSoft, strokeWidth = 1.5.dp)
    }
}

/** Read only the requested volume. The bar can open at the recipe just made without loading the journal. */
@Composable internal fun CreationPages(
    catalog: Catalog, state: AppState, short: Boolean, startID: String? = null,
    onRecipe: (String) -> Unit, empty: @Composable () -> Unit,
) {
    val ids by produceState<List<Pair<String, String>>?>(null, catalog, state.personalRecipes) {
        value = withContext(Dispatchers.Default) {
            state.personalRecipes.asReversed().sortedByDescending { it.modifiedAt }
                .mapNotNull { row -> catalog.recipe(row.id)?.takeIf { it.isPersonal }?.let { it.id to row.modifiedAt } }
        }
    }
    val start = remember(ids, startID) {
        if (startID == null) 0 else ids?.indexOfFirst { it.first == startID }?.coerceAtLeast(0) ?: 0
    }
    PrivatePages(ids?.size, short, initial = start, empty = empty) { page, active ->
        ids?.getOrNull(page)?.let { (id, created) ->
            val recipe = catalog.recipe(id)
            if (recipe != null) PersonalPage(recipe, active, modified = created, onClick = { onRecipe(id) })
        }
    }
}

@Composable private fun PrivatePages(
    count: Int?, short: Boolean, initial: Int = 0, empty: @Composable () -> Unit,
    draw: @Composable (index: Int, active: Boolean) -> Unit,
) {
    val ink = LocalInk.current
    val words = LocalWords.current
    val type = LocalInkType.current
    if (count == null) return LoadingPage()
    if (count == 0) return empty()
    val pager = rememberPagerState(initialPage = initial) { count }
    val scope = rememberCoroutineScope()
    val motion = rememberMotionAllowed()
    val page = pager.settledPage.coerceIn(0, count - 1)
    fun turn(target: Int) {
        if (pager.isScrollInProgress || target !in 0 until count) return
        if (motion) scope.launch { pager.animateScrollToPage(target, animationSpec = tween(375)) }
        else pager.requestScrollToPage(target)
    }
    Column(Modifier.fillMaxSize()) {
        HorizontalPager(state = pager, modifier = Modifier.fillMaxWidth().weight(1f)
            .padding(bottom = 5.dp).bookStack().testTag("volume.pages")) { index ->
            Box(Modifier.fillMaxSize().turnPaper(index, motion) {
                pager.currentPage - index + pager.currentPageOffsetFraction
            }.paper(ink)) { draw(index, pager.currentPage == index) }
        }
        Row(Modifier.fillMaxWidth().heightIn(min = if (short) 44.dp else 54.dp),
            horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = { turn(page - 1) }, enabled = page > 0, modifier = Modifier.testTag("volume.previous")) {
                Icon(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("上一页"), tint = if (page > 0) ink.ink else ink.inkFaint)
            }
            Text(words.ratio(page + 1, count), Modifier.padding(horizontal = 18.dp).semantics { liveRegion = LiveRegionMode.Polite },
                style = type.numeral(21f), color = ink.ink)
            IconButton(onClick = { turn(page + 1) }, enabled = page < count - 1, modifier = Modifier.testTag("volume.next")) {
                Icon(Icons.AutoMirrored.Outlined.ArrowForward, words.tr("下一页"), tint = if (page < count - 1) ink.ink else ink.inkFaint)
            }
        }
    }
}

/** Neither a photo URI nor a snapshot is read for a page merely prefetched by the pager. */
@Composable private fun NotePage(
    entry: JournalEntry, active: Boolean, catalog: Catalog, photo: (JournalEntry) -> File?, onClick: () -> Unit,
) {
    val print by produceState<Pair<Recipe?, String?>?>(null, entry, active, catalog) {
        value = if (!active) null else withContext(Dispatchers.IO) {
            val recipe = if (entry.recipeSnapshot == null) entry.recipe?.let(catalog::recipe) else entry.snapshot()?.recipe
            val location = entry.photo?.let { photo(entry) }?.takeIf(File::exists)?.let { Uri.fromFile(it).toString() }
            recipe to location
        }
    }
    PersonalPage(print?.first, active, note = entry, photo = print?.second, onClick = onClick)
}

@Composable private fun PersonalPage(
    recipe: Recipe?, active: Boolean, stamped: Boolean = false,
    note: JournalEntry? = null, photo: String? = null, modified: String? = null,
    prompt: Chapter? = null, showLetters: (() -> Unit)? = null, onClick: () -> Unit,
) {
    val ink = LocalInk.current
    val words = LocalWords.current
    val type = LocalInkType.current
    val empty = prompt != null
    val title = when {
        empty && recipe == null -> words.tr("你调的每一杯，都能在这里留一页。")
        note != null -> note.title
        recipe != null -> words.recipeName(recipe)
        else -> ""
    }
    val date = remember(note?.date, modified, words) {
        (note?.date ?: modified)?.let { runCatching {
            Instant.parse(it).atZone(ZoneId.systemDefault())
                .format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(words.locale))
        }.getOrDefault(it.take(10)) }
    }
    val topic = date ?: when {
        stamped -> words.tr("已试调")
        empty -> "Menulet"
        else -> words.tr("我的创作")
    }
    val caption = if (prompt == Chapter.Practice) words.tr("完整试调一次，留下一枚印章。")
        else note?.note ?: recipe?.let { words.recipeContent(it, it.tagline) }.orEmpty()
    val label = words.tr(when {
        prompt == Chapter.Practice -> "去试调"
        prompt == Chapter.Notes -> "记下第一杯"
        empty -> "调一杯"
        note != null -> "记录"
        else -> "看配方"
    })
    val tag = if (empty) "volume.empty" else if (note != null) "volume.entry." + note.id else "volume.recipe." + recipe?.id
    BoxWithConstraints(Modifier.fillMaxSize().testTag(tag)
        .clickable(role = Role.Button, onClickLabel = label, onClick = onClick).padding(horizontal = 12.dp, vertical = 7.dp)) {
        val split = maxWidth > maxHeight * 1.04f
        val compact = maxHeight < 342.dp || LocalDensity.current.fontScale > 1.35f
        val picture = @Composable { modifier: Modifier ->
            Box(modifier.drawBehind {
                val tint = ink.accent.copy(alpha = .085f)
                val glow = Brush.radialGradient(listOf(tint, tint.copy(alpha = .055f), Color.Transparent),
                    radius = (size.minDimension * .52f).coerceAtLeast(1f))
                drawRect(glow)
            }, contentAlignment = Alignment.Center) {
                if (active) {
                    if (showLetters != null) {
                        Box(Modifier.fillMaxSize(.92f).testTag("volume.presentations")
                            .clickable(role = Role.Button, onClickLabel = words.tr("酒馆来信"), onClick = showLetters),
                            contentAlignment = Alignment.Center) {
                            for ((position, guest) in listOf(1, 3, 0).withIndex()) {
                                Box(Modifier.fillMaxWidth(.75f).aspectRatio(1.5f)
                                    .offset(y = ((position - 1) * 31).dp).rotate(listOf(-11f, 12f, -4f)[position])
                                    .shadow(4.dp).background(cream).padding(5.dp)) {
                                    CoastImage("reply${guest}.webp", Modifier.fillMaxSize(), sample = 2)
                                }
                            }
                        }
                    } else if (recipe != null) {
                        FolioDrink(recipe, Modifier.fillMaxSize())
                        if (!compact) ColorSamples(recipe, Modifier.align(Alignment.TopEnd).padding(top = 8.dp, end = 4.dp))
                    } else if (empty) {
                        CoastImage(if (prompt == Chapter.Notes) "obj2.webp" else "obj3.webp",
                            Modifier.fillMaxSize().padding(18.dp))
                    } else if (photo == null) {
                        Icon(Icons.Outlined.EditNote, null, Modifier.size(65.dp), tint = ink.inkFaint)
                    }
                    if (photo != null) {
                        val badge = if (recipe != null) Modifier.align(Alignment.BottomEnd).fillMaxWidth(.32f)
                            .aspectRatio(.92f).rotate(5f) else Modifier.fillMaxSize(.82f).rotate(-2f)
                        Box(badge.shadow(3.dp).background(cream).padding(5.dp)) {
                            JournalPhoto(photo, Modifier.fillMaxSize(), title, if (recipe != null) 332 else 740)
                        }
                    }
                }
            }
        }
        val detail = @Composable { modifier: Modifier ->
            Column(modifier.verticalScroll(rememberScrollState()).padding(horizontal = 9.dp, vertical = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    if (stamped) Icon(Icons.Outlined.Verified, null, tint = ink.accent, modifier = Modifier.size(22.dp).rotate(-12f))
                    Text(topic, style = if (empty) type.english(24f) else type.caption(15f), color = ink.accent)
                }
                Text(title, style = type.title(if (compact || empty) 21f else 28f), color = ink.ink, textAlign = TextAlign.Center,
                    modifier = Modifier.padding(vertical = 4.dp), maxLines = 3, overflow = TextOverflow.Ellipsis)
                if (note != null && note.rating > 0) {
                    val stars = words.tr("{0} 颗星", note.rating)
                    Box(Modifier.semantics { contentDescription = stars }) { JournalStars(note.rating, 17) }
                }
                if (caption.isNotBlank()) Text(caption.take(240), color = ink.inkSoft,
                    style = type.body(16f), textAlign = TextAlign.Center, maxLines = if (compact) 2 else 4,
                    overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp))
                if (prompt != null) InkButton(label, onClick, Modifier.padding(top = 16.dp), icon = prompt.icon)
                else if (!compact) {
                    HandRule(Modifier.padding(top = 11.dp).width(86.dp).height(4.dp), seed = 41)
                    Text(label, style = type.caption(13.5f), color = ink.inkSoft, modifier = Modifier.padding(top = 4.dp))
                }
            }
        }
        if (split) Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
            picture(Modifier.weight(1f).fillMaxHeight())
            detail(Modifier.weight(1f))
        } else Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
            picture(Modifier.weight(1f).fillMaxWidth())
            detail(Modifier.fillMaxWidth().heightIn(max = this@BoxWithConstraints.maxHeight * if (compact) .55f else .45f))
        }
    }
}

@Composable private fun LetterPages(letters: List<BarLetter>, answered: Set<String>, cols: Int, select: (BarLetter) -> Unit) {
    val ink = LocalInk.current
    val words = LocalWords.current
    val type = LocalInkType.current
    LazyVerticalGrid(GridCells.Fixed(cols), Modifier.fillMaxSize().testTag("volume.letters"),
        contentPadding = PaddingValues(horizontal = 7.dp, vertical = 13.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp), verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically)) {
        items(letters, key = { it.id }) { letter ->
            val received = letter.id in answered
            val label = words.tr(if (received) "打开回信" else "打开来信")
            Column(Modifier.fillMaxWidth().testTag("volume.letter." + letter.id)
                .clickable(role = Role.Button, onClickLabel = label) { select(letter) }.padding(3.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                Box(Modifier.fillMaxWidth().aspectRatio(1.5f).rotate(if (letter.guest % 2 == 1) 1.4f else -1.4f)
                    .shadow(3.dp).background(if (received) cream else ink.paperShade).padding(5.dp),
                    contentAlignment = Alignment.Center) {
                    if (received) CoastImage("reply${letter.guest}.webp", Modifier.fillMaxSize(), sample = 2)
                    else CoastImage("guest${letter.guest}.webp", Modifier.fillMaxSize(), sample = 2)
                    if (!received) Icon(Icons.Outlined.MailOutline, null, Modifier.align(Alignment.BottomEnd).size(19.dp), tint = ink.accent)
                }
                Text(words.tr(guests[letter.guest]), style = type.item(17f), color = ink.ink,
                    maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 7.dp))
                Text(label, style = type.caption(13f), color = ink.accent, maxLines = 2,
                    textAlign = TextAlign.Center, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}
