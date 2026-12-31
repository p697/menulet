package com.ziweiliu.xiaojiudan.ui.shelf

import android.view.HapticFeedbackConstants
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.*
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.PaintStroke
import com.ziweiliu.xiaojiudan.ui.upTo
import kotlin.math.max
import kotlinx.coroutines.delay

/** What is at home and what it makes (iOS `ColourPantry`). `ready` is keyed by `Recipe.colourKey`. */
internal data class ShelfSupply(val owned: Set<String>, val ready: Map<String, Recipe>, val next: BottleSuggestion? = null,
    /** Those among `ready` that would come out in another colour. */
    val faded: Set<String> = emptySet())

/** A photo of the shelf at home, from the shutter to the last bottle named. */
internal data class ShelfPhoto(
    val id: String, val stage: Stage, val picture: ImageBitmap? = null,
    /** Bottles this picture would put on the shelf, then those that already stand there. */
    val fresh: List<Ingredient> = emptyList(), val known: List<Ingredient> = emptyList(),
    val question: Question? = null,
    /** Those of `fresh` that were tapped away again. */
    val refused: Set<String> = emptySet(),
) {
    sealed interface Stage {
        /** What is happening to the picture, in words. */
        data class Reading(val words: String) : Stage
        data class Failed(val words: String, val canRetry: Boolean) : Stage
        data object Found : Stage
    }
    /** A bottle the picture did not settle: what its label said, and the best guess there is. */
    data class Question(val id: String, val label: String, val guess: Ingredient?)
}

/** What the shelf asks the app to do. */
internal class ShelfActions(
    /** Puts one on the shelf, or takes it off. */
    val toggle: (Ingredient) -> Unit = {},
    /** Everyday things that go in together. */
    val stock: (List<String>) -> Unit = {},
    /** Takes those off again, but none that has been given a bottle of its own since. */
    val unstock: (List<String>) -> Unit = {},
    /** Null where there is no camera. */
    val takePhoto: (() -> Unit)? = null,
    val choosePhoto: () -> Unit = {},
    /** A list or a screenshot from another app. */
    val bringList: () -> Unit = {},
    /** Something the paintbox has no pan for. */
    val custom: (String) -> Unit = {},
    val retryPhoto: () -> Unit = {},
    val closePhoto: () -> Unit = {},
    /** Lets go of one the photo got wrong, or takes it back in. */
    val refuse: (Ingredient) -> Unit = {},
    /** Everything the photo found that is still lit goes on the shelf. */
    val keepPhoto: () -> Unit = {},
    /** An answer to the photo's question: this one, or null for none of them. */
    val answer: (Ingredient?) -> Unit = {},
    /** Looks the unsettled bottle up by hand. */
    val identify: () -> Unit = {},
)

/** How the shelf is divided, by where each thing stands at home. */
internal enum class ShelfPart(val title: String) {
    Spirit("基酒"), Liqueur("利口酒"), Wine("葡萄酒"), Mixer("果汁气泡"), Kitchen("厨房");

    companion object {
        fun of(kind: IngredientKind) = when (kind) {
            IngredientKind.spirit -> Spirit
            IngredientKind.liqueur, IngredientKind.bitters -> Liqueur
            IngredientKind.wine -> Wine
            IngredientKind.juice, IngredientKind.soda, IngredientKind.tea -> Mixer
            IngredientKind.syrup, IngredientKind.dairy, IngredientKind.fruit, IngredientKind.herb, IngredientKind.pantry -> Kitchen
        }
    }
}

/** Where the reader is on the shelf: kept while a recipe is open over it. */
@Stable internal class ShelfState(part: ShelfPart = ShelfPart.Spirit, searching: Boolean = false, query: String = "", stocked: List<String> = emptyList()) {
    var part by mutableStateOf(part)
    /** Looking one up; the page around makes room for that. */
    var searching by mutableStateOf(searching)
    var query by mutableStateOf(query)
    /** What one tap put here together, until the shelf is closed. */
    var stocked by mutableStateOf(stocked)
    var pointed by mutableStateOf<String?>(null)

    fun leaveSearch() { searching = false; query = "" }

    companion object {
        val saver: Saver<ShelfState, Any> = listSaver({ listOf(it.part.name, it.searching, it.query, ArrayList(it.stocked)) }) { saved ->
            @Suppress("UNCHECKED_CAST")
            ShelfState(ShelfPart.valueOf(saved[0] as String), saved[1] as Boolean, saved[2] as String, saved[3] as List<String>)
        }
    }
}

@Composable internal fun rememberShelfState(): ShelfState = rememberSaveable(saver = ShelfState.saver) { ShelfState() }

/**
 * 酒架: the one place for what is at home (iOS `PaintShelf`). Every ingredient is a pan of paint, wet when it is there
 * and dry when it is not; nothing is counted, dated or rated. Not to be confused with `ui.paint.PaintShelf`, which holds
 * the printed drinks.
 */
@Composable internal fun PaintShelfPage(ingredients: List<Ingredient>, supply: ShelfSupply, suggested: Ingredient?, photo: ShelfPhoto?, actions: ShelfActions,
    close: () -> Unit, modifier: Modifier = Modifier, shelf: ShelfState = rememberShelfState(), slide: ((ShelfSlide) -> Unit)? = null) {
    BackHandler(photo != null || shelf.searching) { if (photo != null) actions.closePhoto() else shelf.leaveSearch() }
    LaunchedEffect(photo?.id) { if (photo != null) shelf.leaveSearch() }
    Box(modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.widthIn(max = 820.dp).fillMaxSize()) {
            ShelfHeader(supply, photo, actions, Modifier.shelfSlide(slide.takeIf { !shelf.searching }), close)
            when (val stage = photo?.stage) {
                null -> {
                    ShelfParts(shelf)
                    Pans(ingredients, supply, shelf, actions, Modifier.weight(1f))
                    Advice(ingredients, supply, suggested, shelf)
                }
                is ShelfPhoto.Stage.Reading -> PhotoReading(photo.picture, stage.words, Modifier.weight(1f))
                is ShelfPhoto.Stage.Failed -> PhotoFailure(stage, actions)
                ShelfPhoto.Stage.Found -> PhotoFound(photo, supply, actions, Modifier.weight(1f))
            }
        }
    }
}

@Composable private fun ShelfHeader(supply: ShelfSupply, photo: ShelfPhoto?, actions: ShelfActions, modifier: Modifier, close: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val motion = rememberMotionAllowed()
    var choosing by remember { mutableStateOf(false) }
    // What the last pan was worth, said for a moment.
    var gained by remember { mutableIntStateOf(0) }
    var last by remember { mutableIntStateOf(0) }
    val before = remember { intArrayOf(supply.ready.size) }
    LaunchedEffect(supply.ready.size) {
        val more = supply.ready.size - before[0]
        before[0] = supply.ready.size
        if (more == 0) return@LaunchedEffect
        gained = more; last = more
        delay(1800)
        gained = 0
    }
    Row(modifier.fillMaxWidth().padding(start = 19.dp, end = 9.dp).heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(9.dp)) {
            Text(words.tr("酒架"), Modifier.alignByBaseline().semantics { heading() }, style = type.display(24f).upTo(1.5f), color = ink.ink, maxLines = 1)
            val said = type.body(16f).upTo(1.5f)
            BasicText(words.count("能调 {0} 杯", supply.ready.size), Modifier.alignByBaseline().weight(1f, fill = false).testTag("shelf.count").semantics { liveRegion = LiveRegionMode.Polite },
                style = said.copy(color = ink.inkSoft), maxLines = 1, overflow = TextOverflow.Ellipsis, autoSize = TextAutoSize.StepBased(said.fontSize * .7f, said.fontSize))
            AnimatedVisibility(gained != 0, Modifier.alignByBaseline(), enter = fadeIn(tween(if (motion) 200 else 0)), exit = fadeOut(tween(if (motion) 300 else 0))) {
                Text(if (last > 0) "+$last" else "−${-last}", Modifier.testTag("shelf.gained").clearAndSetSemantics { }, style = type.item(17f), color = ink.accent, maxLines = 1)
            }
        }
        if (photo == null) Box {
            ShelfGlyph(Icons.Outlined.CameraAlt, words.tr("拍一张，认出有哪些酒"), "shelf.camera") { choosing = true }
            PaperMenu(choosing, { choosing = false }, words.tr("把酒放进来")) {
                actions.takePhoto?.let { take -> PaperMenuItem(words.tr("拍一张"), "shelf.take", Icons.Outlined.CameraAlt) { choosing = false; take() } }
                PaperMenuItem(words.tr("从相册选"), "shelf.choose", Icons.Outlined.Image) { choosing = false; actions.choosePhoto() }
                PaperMenuItem(words.tr("从别的 App 搬过来"), "shelf.import", Icons.Outlined.FileDownload) { choosing = false; actions.bringList() }
            }
        }
        if (photo?.stage is ShelfPhoto.Stage.Reading) ShelfGlyph(Icons.Outlined.Close, words.tr("取消"), "pan.done", act = actions.closePhoto)
        else Choice(words.tr(if (photo == null) "好了" else "看全部"), ink.ink, "pan.done") { if (photo == null) close() else actions.closePhoto() }
    }
}

@Composable internal fun ShelfGlyph(icon: ImageVector, label: String, tag: String, modifier: Modifier = Modifier, act: () -> Unit) {
    Box(modifier.size(48.dp).testTag(tag).clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClick = act), contentAlignment = Alignment.Center) {
        Icon(icon, label, Modifier.size(22.dp), tint = LocalInk.current.ink)
    }
}

@Composable private fun ShelfParts(shelf: ShelfState) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val focus = remember { FocusRequester() }
    val manager = LocalFocusManager.current
    // The keyboard comes up for a hand that asked for it, not for a page that is come back to.
    var asked by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(start = 19.dp, end = 9.dp), verticalAlignment = Alignment.CenterVertically) {
        if (shelf.searching) {
            val style = type.body(17f)
            BasicTextField(shelf.query, { shelf.query = it }, Modifier.weight(1f).heightIn(min = 48.dp).focusRequester(focus).testTag("shelf.query"), singleLine = true,
                textStyle = style.copy(color = ink.ink), cursorBrush = SolidColor(ink.accent), keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions { manager.clearFocus() }) { inner ->
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.CenterStart) {
                    if (shelf.query.isEmpty()) Text(words.tr("找一样材料"), style = style, color = ink.inkFaint, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    inner()
                }
            }
            LaunchedEffect(Unit) { if (asked) { asked = false; focus.requestFocus() } }
        } else Row(Modifier.weight(1f).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
            for (item in ShelfPart.entries) {
                val on = item == shelf.part
                Box(Modifier.semantics { selected = on }.testTag("shelf.part." + item.name).clickable(remember { MutableInteractionSource() }, null, role = Role.Tab) { shelf.pointed = null; shelf.part = item }
                    .width(IntrinsicSize.Max).heightIn(min = 48.dp), contentAlignment = Alignment.Center) {
                    Text(words.tr(item.title), style = type.body(16f), color = if (on) ink.ink else ink.inkSoft, maxLines = 1)
                    if (on) PaintStroke(Pigment.of("#AE4028"), 91, Modifier.align(Alignment.BottomCenter).offset(y = (-5).dp).fillMaxWidth().height(5.dp))
                }
            }
        }
        ShelfGlyph(if (shelf.searching) Icons.Outlined.Close else Icons.Outlined.Search, words.tr(if (shelf.searching) "清空" else "找一样材料"), "shelf.search") {
            if (shelf.searching) { manager.clearFocus(); shelf.leaveSearch() } else { asked = true; shelf.searching = true }
        }
    }
}

@Composable private fun Pans(ingredients: List<Ingredient>, supply: ShelfSupply, shelf: ShelfState, actions: ShelfActions, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val density = LocalDensity.current
    val motion = rememberMotionAllowed()
    val names = remember(ingredients, words) { ingredients.associate { one -> one.id to (listOf(words.ingredientName(one), one.name, one.nameEn) + one.aliases).map(L10n::searchKey) } }
    val sought = if (shelf.searching) shelf.query.trim() else ""
    val shown = remember(ingredients, names, sought, shelf.part) {
        val key = L10n.searchKey(sought)
        if (key.isEmpty()) ingredients.filter { ShelfPart.of(it.kind) == shelf.part } else ingredients.filter { one -> names.getValue(one.id).any { key in it } }
    }
    val grid = rememberLazyGridState()
    // Another part starts at its top; the one that is come back to stays where it was.
    var laid by rememberSaveable { mutableStateOf(shelf.part.name + sought) }
    LaunchedEffect(shelf.part, sought) { (shelf.part.name + sought).let { if (it != laid) { laid = it; if (shelf.pointed == null) grid.scrollToItem(0) } } }
    // How far the keyboard reaches up over a shelf that stays where it is.
    val root = LocalView.current.rootView
    var bottom by remember { mutableFloatStateOf(0f) }
    val covered = max(0f, bottom - (root.height - WindowInsets.ime.getBottom(density)))
    BoxWithConstraints(modifier.fillMaxWidth().onGloballyPositioned { bottom = it.positionInWindow().y + it.size.height }.padding(bottom = with(density) { covered.toDp() })) {
        val layout = PanLayout(maxWidth, density.fontScale)
        val view = with(density) { maxHeight.toPx() }
        val everyday = shelf.part == ShelfPart.Kitchen && !shelf.searching
        LaunchedEffect(shelf.pointed) {
            val index = shown.indexOfFirst { it.id == shelf.pointed }.takeIf { it >= 0 } ?: return@LaunchedEffect
            val at = index + if (everyday) 1 else 0; val back = -(view / 2 - 50 * density.density).toInt()
            if (motion) grid.animateScrollToItem(at, back) else grid.scrollToItem(at, back)
        }
        LazyVerticalGrid(GridCells.Fixed(layout.columns), Modifier.fillMaxSize().fadingFoot().testTag("shelf.pans"), state = grid, contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 6.dp, bottom = 28.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(layout.spacing)) {
            if (everyday) item("everyday", { GridItemSpan(maxLineSpan) }) { Everyday(supply, shelf, actions, ingredients) }
            if (sought.isNotEmpty() && shown.isEmpty()) item("nothing", { GridItemSpan(maxLineSpan) }) {
                Text(words.tr("没找到“{0}”", sought), Modifier.padding(top = 22.dp).testTag("shelf.nothing").semantics { liveRegion = LiveRegionMode.Polite }, style = type.body(17f), color = ink.inkSoft,
                    textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            items(shown, key = { it.id }) { ingredient ->
                PanCell(ingredient, ingredient.id in supply.owned, shelf.pointed == ingredient.id, layout) {
                    shelf.pointed = null
                    shelf.stocked -= ingredient.id
                    actions.toggle(ingredient)
                }
            }
            if (sought.isNotEmpty()) item("custom", { GridItemSpan(maxLineSpan) }) {
                Box(contentAlignment = Alignment.Center) { Choice(words.tr("没有？自己加一样"), ink.accent, "shelf.custom") { actions.custom(sought) } }
            }
        }
    }
}

/** The things most kitchens have, in one tap: named as they are added, and taken back the same way. */
@Composable private fun Everyday(supply: ShelfSupply, shelf: ShelfState, actions: ShelfActions, ingredients: List<Ingredient>) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val known = remember(ingredients) { ingredients.associateBy { it.id } }
    val missing = remember(known, supply.owned) { Kitchen.items().filter { it in known && it !in supply.owned } }
    val added = shelf.stocked.filter { it in supply.owned }
    if (added.isNotEmpty()) Row(Modifier.padding(start = 5.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(words.count("新添 {0} 样", added.size), style = type.body(16f), color = ink.inkSoft)
        Choice(words.tr("撤销"), ink.accent, "shelf.everyday.undo") { actions.unstock(added); shelf.stocked = emptyList() }
    } else if (missing.size > 3) Column(Modifier.fillMaxWidth().testTag("shelf.everyday").clickable(role = Role.Button) { shelf.stocked = missing; actions.stock(missing) }
        .heightIn(min = 48.dp).padding(start = 5.dp, end = 5.dp, bottom = 6.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text("＋ " + words.tr("常见的都放上"), style = type.body(16f), color = ink.accent)
        Text(missing.joinToString(words.listSeparator) { words.panName(known.getValue(it)) }, style = type.body(13f), color = ink.inkSoft)
    }
}

/** The one bottle worth buying next. It only points: owning it takes a tap on its pan. */
@Composable private fun Advice(ingredients: List<Ingredient>, supply: ShelfSupply, suggested: Ingredient?, shelf: ShelfState) {
    val next = supply.next ?: return
    if (suggested == null || next.unlocks.isEmpty() || suggested.id in supply.owned || shelf.searching || ingredients.none { it.id == suggested.id }) return
    val words = LocalWords.current
    Box(Modifier.fillMaxWidth().testTag("pan.next").clickable(role = Role.Button) { shelf.part = ShelfPart.of(suggested.kind); shelf.pointed = suggested.id }
        .heightIn(min = 48.dp).padding(horizontal = 19.dp), contentAlignment = Alignment.CenterStart) {
        Text(words.count("买{1}，能多调 {0} 杯", next.unlocks.size, words.ingredientName(suggested)), style = LocalInkType.current.body(16f).upTo(1.5f), color = LocalInk.current.ink,
            maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

/** The picture while it is being read: light passes over it, down and up again. */
@Composable private fun PhotoReading(picture: ImageBitmap?, line: String, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(modifier.fillMaxWidth()) {
        Box(Modifier.weight(1f).fillMaxWidth().clipToBounds()) {
            if (picture != null) {
                Image(picture, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                if (rememberMotionAllowed()) {
                    val sweep by rememberInfiniteTransition(label = "reading").animateFloat(0f, 1f, infiniteRepeatable(tween(1500, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "light")
                    Spacer(Modifier.fillMaxSize().drawWithContent {
                        val tall = 110.dp.toPx(); val top = -tall + (size.height + tall) * sweep
                        drawRect(Brush.verticalGradient(listOf(Color.Transparent, Color.White.copy(alpha = .5f), Color.Transparent), top, top + tall), Offset(0f, top), Size(size.width, tall))
                    })
                }
            }
        }
        Column(Modifier.fillMaxWidth().padding(horizontal = 19.dp, vertical = 10.dp)) {
            Text(line, Modifier.testTag("shelf.reading").semantics { liveRegion = LiveRegionMode.Polite }, style = type.body(16f), color = ink.ink)
            Text(words.tr("本机识别，保存前请核对。"), style = type.body(14f), color = ink.inkSoft)
        }
    }
}

@Composable private fun PhotoFailure(stage: ShelfPhoto.Stage.Failed, actions: ShelfActions) {
    val words = LocalWords.current
    val ink = LocalInk.current
    Column(Modifier.fillMaxWidth().padding(start = 19.dp, end = 19.dp, top = 12.dp)) {
        Text(stage.words, Modifier.testTag("shelf.failed").semantics { liveRegion = LiveRegionMode.Polite }, style = LocalInkType.current.body(17f), color = ink.ink)
        Row(Modifier.offset(x = (-10).dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (stage.canRetry) Choice(words.tr("重试"), ink.accent, "shelf.retry", actions.retryPhoto)
            Choice(words.tr("自己点"), ink.accent, "shelf.byhand", actions.closePhoto)
        }
    }
}

/** What the photo found, as pans that light up one after another. They go on the shelf when the reader says so. */
@Composable private fun PhotoFound(photo: ShelfPhoto, supply: ShelfSupply, actions: ShelfActions, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val view = LocalView.current
    val density = LocalDensity.current
    val motion = rememberMotionAllowed()
    val all = photo.fresh + photo.known
    val fresh = photo.fresh.map { it.id }
    var lit by rememberSaveable(photo.id) { mutableStateOf(listOf<String>()) }
    LaunchedEffect(photo.id, fresh) {
        // One pan after another, like someone naming them.
        for (id in fresh) if (id !in lit) {
            if (motion) delay(260)
            lit = lit + id
            view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
        }
    }
    val kept = fresh.count { it !in photo.refused }
    Column(modifier.fillMaxWidth()) {
        Text(when {
            all.isEmpty() -> words.tr("没认出酒来，换个亮一点的角度再拍一张")
            photo.fresh.isEmpty() -> words.tr("这些家里都有了")
            else -> words.count("认出了 {0} 样", all.size) + words.listSeparator + words.count("新添 {0} 样", kept)
        }, Modifier.fillMaxWidth().padding(horizontal = 19.dp, vertical = 8.dp).testTag("shelf.found").semantics { liveRegion = LiveRegionMode.Polite }, style = type.body(17f), color = ink.ink)
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val layout = PanLayout(maxWidth, density.fontScale)
            LazyVerticalGrid(GridCells.Fixed(layout.columns), Modifier.fillMaxSize().fadingFoot(), contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 6.dp, bottom = 28.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(layout.spacing)) {
                items(all, key = { it.id }) { one ->
                    val new = one.id in fresh
                    PanCell(one, if (new) one.id in lit && one.id !in photo.refused else one.id in supply.owned, false, layout, tap = if (new) { { actions.refuse(one) } } else null)
                }
                if (photo.fresh.isNotEmpty()) item("wrong", { GridItemSpan(maxLineSpan) }) {
                    Text(words.tr("认错了，点一下去掉"), Modifier.padding(start = 5.dp, top = 6.dp), style = type.body(15f), color = ink.inkSoft)
                }
            }
        }
        photo.question?.let { question ->
            Column(Modifier.fillMaxWidth().padding(start = 19.dp, end = 9.dp, top = 8.dp)) {
                Text(if (question.label.isEmpty()) words.tr("有一瓶没看清，是什么？") else words.tr("「{0}」是什么酒？", question.label), Modifier.testTag("shelf.question"), style = type.body(16f), color = ink.ink,
                    maxLines = 2, overflow = TextOverflow.Ellipsis)
                FlowRow(Modifier.offset(x = (-10).dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    question.guess?.let { guess -> Choice(words.ingredientName(guess), ink.accent, "shelf.guess") { actions.answer(guess) } }
                    Choice(words.tr("找一找"), ink.accent, "shelf.identify", actions.identify)
                    Choice(words.tr("跳过"), ink.inkSoft, "shelf.skip") { actions.answer(null) }
                }
            }
        }
        if (kept > 0) InkButton(words.count("放进酒架 {0} 样", kept), actions.keepPhoto, Modifier.padding(horizontal = 19.dp, vertical = 8.dp).fillMaxWidth().testTag("shelf.keep"))
    }
}
