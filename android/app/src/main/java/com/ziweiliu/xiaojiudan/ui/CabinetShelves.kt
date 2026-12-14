package com.ziweiliu.xiaojiudan.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.AddShoppingCart
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.ExpandMore
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.CabinetItem
import com.ziweiliu.xiaojiudan.data.ShoppingItemRecord
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork
import com.ziweiliu.xiaojiudan.ui.art.ProductBottleArtwork
import com.ziweiliu.xiaojiudan.ui.coast.CoastImage
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import com.ziweiliu.xiaojiudan.ui.coast.LocalWatercolor
import com.ziweiliu.xiaojiudan.ui.art.product
import com.ziweiliu.xiaojiudan.ui.ink.*

/** The four shelves of the home bar, in the order a bartender would lay them out (iOS `ShelfTier`). */
internal enum class ShelfTier(val title: String, val english: String) {
    Spirits("基酒", "Spirits"), LiqueursAndWine("利口酒、葡萄酒与苦精", "Liqueurs, wine & bitters"),
    Mixers("汽水、果汁与糖浆", "Mixers"), FridgeAndPantry("冰箱与橱柜", "Fridge & pantry");

    companion object {
        fun of(kind: IngredientKind) = when (kind) {
            IngredientKind.spirit -> Spirits
            IngredientKind.liqueur, IngredientKind.wine, IngredientKind.bitters -> LiqueursAndWine
            IngredientKind.soda, IngredientKind.juice, IngredientKind.tea, IngredientKind.syrup -> Mixers
            IngredientKind.dairy, IngredientKind.fruit, IngredientKind.herb, IngredientKind.pantry -> FridgeAndPantry
        }

        /** Like things stand together within a shelf: sodas next to sodas, juices next to juices. */
        val kindOrder = listOf(IngredientKind.spirit, IngredientKind.liqueur, IngredientKind.wine, IngredientKind.bitters, IngredientKind.soda,
            IngredientKind.juice, IngredientKind.tea, IngredientKind.syrup, IngredientKind.dairy, IngredientKind.fruit, IngredientKind.herb, IngredientKind.pantry)
    }
}

/** One bottle on the shelf: an ingredient, or one brand of it when the cabinet keeps several. */
internal data class ShelfBottle(val ingredient: Ingredient, val brand: String?, val product: Product?, val isRunningLow: Boolean, val name: String) {
    val id: String get() = ingredient.id + "|" + brand.orEmpty().lowercase()
}

/** Every bottle at home, each brand standing on its own (iOS `CabinetEntry.shelfEntries`). */
internal fun shelfBottles(catalog: Catalog, cabinet: List<CabinetItem>, words: L10n): List<ShelfBottle> =
    cabinet.groupBy { it.ingredient }.mapNotNull { (id, items) ->
        val ingredient = catalog[id] ?: return@mapNotNull null
        cabinetBrands(items).map { brand ->
            val named = brand.name.ifBlank { null }
            val product = catalog.product(named, id, words)
            ShelfBottle(ingredient, named, product, brand.stock == CabinetStock.LOW, product?.let { words.tr(it.brand) } ?: named ?: words.ingredientName(ingredient))
        }
    }.flatten()

/** One line of the shelf wall: a shelf's small label, or a row of bottles on a plank. */
internal sealed interface ShelfLine {
    val key: String
    data class Label(val tier: ShelfTier, val count: Int) : ShelfLine { override val key get() = "label-${tier.name}" }
    data class Row(val tier: ShelfTier, val index: Int, val bottles: List<ShelfBottle>) : ShelfLine { override val key get() = "row-${tier.name}-$index" }

    companion object {
        /** Bottles grouped onto the four shelves, like things side by side, `columns` to a plank. */
        fun layout(bottles: List<ShelfBottle>, columns: Int): List<ShelfLine> {
            val byTier = bottles.withIndex().groupBy { ShelfTier.of(it.value.ingredient.kind) }
            return ShelfTier.entries.flatMap { tier ->
                val sorted = byTier[tier]?.sortedWith(compareBy({ ShelfTier.kindOrder.indexOf(it.value.ingredient.kind) }, { it.index }))?.map { it.value }
                    ?: return@flatMap emptyList()
                listOf(Label(tier, sorted.size)) + sorted.chunked(columns).mapIndexed { index, row -> Row(tier, index, row) }
            }
        }
    }
}

@Composable internal fun ShelfLabel(tier: ShelfTier, count: Int, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val title = words.tr(tier.title)
    Row(modifier.semantics(mergeDescendants = true) { heading(); contentDescription = words.tr("{0}，{1} 样", title, count) },
        verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, Modifier.alignByBaseline(), style = type.item(15f), color = ink.inkSoft)
        if (words.showsEnglishEcho(tier.english, title)) Text(tier.english, Modifier.alignByBaseline(), style = type.english(14f), color = ink.inkSoft.copy(alpha = .75f))
    }
}

const val SHELF_BOTTLE_HEIGHT = 96

/** Bottles standing on one hand-drawn plank, names written underneath; empty places keep the columns even. */
@Composable internal fun ShelfRow(bottles: List<ShelfBottle>, columns: Int, seed: Long, selection: Set<String>?,
    tap: (ShelfBottle) -> Unit, hold: (ShelfBottle) -> Unit, modifier: Modifier = Modifier) {
    Box(modifier) {
        ShelfPlank(Modifier.padding(top = (SHELF_BOTTLE_HEIGHT - PLANK_SURFACE - 1).dp), seed)
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            bottles.forEach { bottle ->
                ShelfBottleView(bottle, selection?.let { bottle.ingredient.id in it }, { tap(bottle) }, { hold(bottle) }, Modifier.weight(1f))
            }
            repeat(columns - bottles.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

/**
 * A bottle on the shelf with its name below. Running low is a small vermilion dot on the shelf edge, so every name keeps
 * the same two lines and every plank the same pitch. Picked in selection mode, it is circled in vermilion.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable private fun ShelfBottleView(bottle: ShelfBottle, isSelected: Boolean?, tap: () -> Unit, hold: () -> Unit, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val haptics = LocalHapticFeedback.current
    val circle by animateFloatAsState(if (isSelected == true) 1f else 0f, tween(350), label = "picked")
    Column(modifier
        .semantics(mergeDescendants = true) {
            contentDescription = bottle.name + if (bottle.isRunningLow) words.tr("，快用完了") else ""
            if (isSelected != null) selected = isSelected
        }
        .combinedClickable(role = Role.Button, onClickLabel = if (isSelected == null) words.tr("查看详情") else null,
            onLongClick = { haptics.performHapticFeedback(HapticFeedbackType.LongPress); hold() }, onClick = tap),
        horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().height(SHELF_BOTTLE_HEIGHT.dp), contentAlignment = Alignment.BottomCenter) {
            if (isSelected != null) HandCircle(Modifier.matchParentSize().padding(horizontal = 2.dp).offset(y = 2.dp), circle, ink.accent,
                InkRandom.hash(bottle.ingredient.id))
            val motif = CoastArt.objectArt(bottle.ingredient.id)
            if (bottle.product == null && motif != null && !LocalWatercolor.current) {
                CoastImage(motif, Modifier.fillMaxHeight().width(103.dp))
            } else ProductBottleArtwork(bottle.ingredient, bottle.product, Modifier.fillMaxHeight())
            if (bottle.isRunningLow) Box(Modifier.offset(y = 6.dp).size(6.dp).background(ink.accent, CircleShape))
        }
        // Two lines are always reserved, so every plank on the wall has the same pitch.
        Box(Modifier.padding(top = (PLANK_HEIGHT + 5).dp)) {
            Text("酒\n酒", Modifier.clearAndSetSemantics { }, style = type.body(13f), color = Color.Transparent)
            Text(bottle.name, Modifier.fillMaxWidth(), style = type.body(13f), color = ink.ink, textAlign = TextAlign.Center, maxLines = 2,
                overflow = TextOverflow.Ellipsis)
        }
    }
}

/** An empty state in the cabinet's voice: faint ghosts of bottles on a bare plank, one sentence and one action. */
@Composable internal fun EmptyShelf(add: () -> Unit, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.widthIn(max = 368.dp).fillMaxWidth().height(204.dp).clearAndSetSemantics { },
            contentAlignment = Alignment.BottomCenter) {
            ColorWash("#EAB458", 615, Modifier.size(184.dp).offset(y = 4.dp))
            CoastImage("i0.webp", Modifier.size(181.dp).offset(x = (-52).dp, y = 8.dp))
            CoastImage("i10.webp", Modifier.size(194.dp).offset(x = 11.dp, y = 9.dp))
            CoastImage("tool-tonic.webp", Modifier.size(144.dp).offset(x = 64.dp, y = 4.dp))
            CoastImage("i12.webp", Modifier.size(78.dp).offset(x = (-99).dp, y = 4.dp))
            CoastImage("tool-mintLeaves.webp", Modifier.size(57.dp).offset(x = 96.dp, y = 1.dp))
        }
        ShelfPlank(Modifier.offset(y = (-PLANK_SURFACE - 1).dp), seed = 64)
        Text(words.tr("酒柜还空着"), Modifier.padding(top = 30.dp), style = type.headline(20f), color = ink.ink, textAlign = TextAlign.Center)
        Text(words.tr("把家里的酒、汽水和果汁摆上来，小酒单就知道你今晚能调什么。"), Modifier.padding(top = 10.dp).widthIn(max = 232.dp),
            style = type.body(15f), color = ink.inkSoft, textAlign = TextAlign.Center)
        InkButton(words.tr("摆上第一瓶"), add, Modifier.padding(top = 22.dp), icon = Icons.Outlined.Add)
    }
}

/** A drawn vessel that stands for no particular ingredient. */
@Composable private fun NoteVessel(vessel: VesselShape, color: String, modifier: Modifier) {
    BottleArtwork(remember(vessel, color) { Ingredient("note-$vessel", "", kind = IngredientKind.pantry, vessel = vessel, color = color) }, modifier)
}

/**
 * A line under the page title: a small drawing, a sentence, where tapping it goes, and one round action (iOS `ShelfNote`).
 * The drawing, sentence and "→" line are one button; the round action is the only other one.
 */
@Composable internal fun ShelfNote(title: String, destination: String, open: () -> Unit, modifier: Modifier = Modifier,
    drawing: @Composable () -> Unit, action: @Composable () -> Unit = {}) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f).clickable(role = Role.Button, onClick = open).heightIn(min = 44.dp)
            .semantics(mergeDescendants = true) { contentDescription = "$title, $destination" },
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            if (LocalDensity.current.fontScale < 1.5f) Box(Modifier.height(54.dp).clearAndSetSemantics { }) { drawing() }
            Column(Modifier.weight(1f).clearAndSetSemantics { }, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, style = type.item(17f), color = ink.ink)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    Text(destination, style = type.caption(13.5f), color = ink.inkSoft)
                    Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(13.dp), tint = ink.inkSoft)
                }
            }
        }
        Box(Modifier.offset(x = 4.dp)) { action() }
    }
}

/**
 * The one purchase that opens up the most drinks: "添上甜味美思，就能调尼格罗尼". Something from the kitchen list is no
 * bottle: it is picked up at the grocery store, "去超市带点青柠，就能调莫吉托".
 */
@Composable internal fun NextBottleNote(suggestion: BottleSuggestion, ingredient: Ingredient, add: () -> Unit, more: () -> Unit, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    val name = words.ingredientName(ingredient)
    val first = suggestion.unlocks.firstOrNull()?.let(words::recipeName).orEmpty()
    val count = suggestion.unlocks.size
    val kitchen = Kitchen.items().any { it == ingredient.id }
    val title = when {
        kitchen && count > 1 -> words.tr("去超市带点{0}，就能调{1}等 {2} 款酒", name, first, count)
        kitchen -> words.tr("去超市带点{0}，就能调{1}", name, first)
        count > 1 -> words.tr("添上{0}，就能调{1}等 {2} 款酒", name, first, count)
        else -> words.tr("添上{0}，就能调{1}", name, first)
    }
    ShelfNote(title, words.tr("看看还能买什么"), more, modifier, drawing = { BottleArtwork(ingredient, Modifier.fillMaxHeight()) }) {
        ShoppingListButton(name, false, add)
    }
}

/** Bottles at home but nothing makeable, and no single purchase would change that: mixers are what is missing. */
@Composable internal fun StarterNote(add: () -> Unit, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    ShelfNote(words.tr("先把家里常备的也摆上来"), words.tr("汽水、果汁、糖浆都算"), add, modifier,
        drawing = { NoteVessel(VesselShape.smallBottle, "#F2C14E", Modifier.fillMaxHeight()) }) {
        RingIconButton(words.tr("添加材料"), Icons.Outlined.Add, add)
    }
}

/** 翻翻冰箱's way in: an open fridge and "先别买，翻翻冰箱"; the round × puts the note away. */
@Composable internal fun FridgeNote(open: () -> Unit, dismiss: () -> Unit, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    ShelfNote(words.tr("先别买，翻翻冰箱"), words.tr("看看厨房里有什么"), open, modifier, drawing = { Fridge(Modifier.size(34.dp, 54.dp)) }) {
        RingIconButton(words.tr("收起这条"), Icons.Outlined.Close, dismiss)
    }
}

/** An open fridge with a lemon, a carton and a small bottle inside, in the 60 × 100 design space of iOS `FridgeIllustration`. */
@Composable private fun Fridge(modifier: Modifier) {
    val ink = LocalInk.current
    Canvas(modifier.clearAndSetSemantics { }) {
        val s = minOf(size.width / 60, size.height / 100)
        val o = Offset((size.width - 60 * s) / 2, size.height - 100 * s)
        fun p(x: Float, y: Float) = Offset(o.x + x * s, o.y + y * s)
        fun mix(hex: Long, t: Float) = ink.paper.mixWith(Color(hex), t)
        val line = Stroke(1.1f * density, cap = androidx.compose.ui.graphics.StrokeCap.Round)
        drawRoundRect(mix(0xFFE8EEF0, .9f), p(5f, 4f), Size(36 * s, 94 * s), CornerRadius(4 * s))
        drawRect(mix(0xFFC4D3D8, .75f), p(8f, 37f), Size(30 * s, 58 * s))
        val door = androidx.compose.ui.graphics.Path().apply { moveTo(p(41f, 36f).x, p(41f, 36f).y); listOf(p(56f, 40f), p(56f, 95f), p(41f, 98f)).forEach { lineTo(it.x, it.y) }; close() }
        drawPath(door, mix(0xFFE8EEF0, .9f))
        drawOval(mix(0xFFF2D44E, .95f), p(12f, 50.5f), Size(10 * s, 7 * s))
        drawRect(mix(0xFFF2A65A, .9f), p(25f, 66f), Size(7 * s, 11 * s))
        drawRoundRect(mix(0xFF9BC27A, .9f), p(12f, 85f), Size(6 * s, 10 * s), CornerRadius(1.5f * s))
        val pen = ink.ink.copy(alpha = .8f)
        drawRoundRect(pen, p(5f, 4f), Size(36 * s, 94 * s), CornerRadius(4 * s), style = line)
        drawPath(door, pen, style = line)
        drawLine(pen, p(5f, 34f), p(41f, 34f), line.width)
        drawLine(pen.copy(alpha = .5f), p(8f, 58f), p(38f, 58f), line.width * .7f)
        drawLine(pen.copy(alpha = .5f), p(8f, 78f), p(38f, 78f), line.width * .7f)
        drawLine(pen, p(35f, 14f), p(35f, 26f), line.width * 1.4f)
    }
}

/**
 * A hand-written list near the top of the cabinet, so it is at hand in the shop (iOS `ShoppingList`). Ticking a row
 * crosses it off and moves it under "买到了"; tapping it again puts it back. Crossed-off things move into the cabinet
 * together a few seconds after the last tick, at once with "放进酒柜", or when the page goes away.
 */
@Composable internal fun ShoppingList(items: List<ShoppingItemRecord>, runningLow: List<Ingredient>, catalog: Catalog, pounds: Boolean,
    markBought: (Set<String>) -> Unit, remove: (String) -> Unit, addRunningLow: () -> Unit, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val haptics = LocalHapticFeedback.current
    var bought by remember { mutableStateOf(listOf<String>()) }
    var expanded by remember { mutableStateOf(false) }
    val currentMarkBought by rememberUpdatedState(markBought)
    fun handOver() {
        if (bought.isEmpty()) return
        val ids = bought.toSet(); bought = emptyList()
        haptics.performHapticFeedback(HapticFeedbackType.Confirm)
        currentMarkBought(ids)
    }
    // Taken off the list some other way while crossed off: it must not land in the cabinet.
    LaunchedEffect(items) { bought = bought.filter { id -> items.any { it.ingredient == id } } }
    // Every tick restarts the wait, so a run of ticks in the shop moves in together.
    LaunchedEffect(bought) { if (bought.isNotEmpty()) { kotlinx.coroutines.delay(4_000); handOver() } }
    DisposableEffect(Unit) { onDispose { if (bought.isNotEmpty()) currentMarkBought(bought.toSet()) } }
    fun name(item: ShoppingItemRecord) = item.name ?: catalog[item.ingredient]?.let(words::ingredientName) ?: item.ingredient
    fun toggle(id: String) {
        haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
        bought = if (id in bought) bought - id else bought + id
    }
    val toBuy = items.filter { it.ingredient !in bought }
    val folds = !expanded && toBuy.size > FOLDED + 1
    Column(modifier) {
        MenuSectionHeader(words.tr("购物清单"), "Shopping list", Modifier.padding(bottom = 4.dp), count = toBuy.size.takeIf { it > 0 })
        (if (folds) toBuy.take(FOLDED) else toBuy).forEach { item ->
            ShoppingRow(name(item), (item.storedReason ?: item.reason)?.let { ShoppingReason.decode(it).text(words, catalog, pounds) }, false,
                { toggle(item.ingredient) }, { remove(item.ingredient) })
        }
        if (folds) Row(Modifier.clickable(role = Role.Button) { expanded = true }.heightIn(min = 44.dp).padding(start = 36.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(words.tr("还有 {0} 样", toBuy.size - FOLDED), style = type.body(15f), color = ink.inkSoft)
            Icon(Icons.Outlined.ExpandMore, null, Modifier.size(15.dp), tint = ink.inkSoft)
        }
        if (bought.isNotEmpty()) {
            Row(Modifier.padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(words.tr("买到了"), Modifier.weight(1f).semantics { heading() }, style = type.caption(13f), color = ink.inkSoft)
                InkButton(words.tr("放进酒柜"), ::handOver, Modifier.offset(x = 12.dp), InkButtonKind.Quiet)
            }
            bought.mapNotNull { id -> items.firstOrNull { it.ingredient == id } }.forEach { item ->
                ShoppingRow(name(item), null, true, { toggle(item.ingredient) }, null)
            }
        }
        if (runningLow.isNotEmpty()) {
            val names = runningLow.joinToString(words.listSeparator) { words.ingredientName(it) }
            Row(Modifier.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(words.tr(if (toBuy.isEmpty()) "{0}快用完了" else "{0}也快用完了", names), Modifier.weight(1f), style = type.body(15f), color = ink.inkSoft)
                InkButton(words.tr("加到清单"), addRunningLow, Modifier.offset(x = 12.dp), InkButtonKind.Quiet, Icons.Outlined.AddShoppingCart)
            }
        }
        if (toBuy.isNotEmpty()) Text(words.tr("买到了就勾掉，它会自己搬进酒柜。"), Modifier.padding(top = 12.dp), style = type.caption(13f), color = ink.inkSoft)
    }
}

/** Rows shown before "还有 N 样", so a long list does not push the shelves away. */
private const val FOLDED = 3

@Composable private fun ShoppingRow(name: String, reason: String?, isBought: Boolean, toggle: () -> Unit, remove: (() -> Unit)?) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(Modifier.padding(vertical = 2.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).clickable(role = Role.Checkbox, onClick = toggle).heightIn(min = 44.dp).semantics(mergeDescendants = true) {
                contentDescription = name + (reason?.let { "，$it" } ?: ""); stateDescription = words.tr(if (isBought) "已买到" else "未买到")
            }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                TickCircle(isBought)
                Box(Modifier.width(IntrinsicSize.Max)) {
                    Text(name, style = type.item(18f), color = if (isBought) ink.inkSoft else ink.ink, maxLines = if (isBought) 1 else Int.MAX_VALUE,
                        overflow = TextOverflow.Ellipsis)
                    if (isBought) HandStrike(Modifier.matchParentSize())
                }
            }
            remove?.let {
                Box(Modifier.size(44.dp).offset(x = 14.dp).clickable(role = Role.Button, onClickLabel = words.tr("把{0}移出清单", name), onClick = it),
                    contentAlignment = Alignment.Center) {
                    Icon(Icons.Outlined.Close, words.tr("把{0}移出清单", name), Modifier.size(16.dp), tint = ink.ink.copy(alpha = .6f))
                }
            }
        }
        if (!isBought && reason != null) Text(reason, Modifier.padding(start = 36.dp, bottom = 6.dp).offset(y = (-6).dp).clearAndSetSemantics { },
            style = type.caption(13f), color = ink.inkSoft)
    }
}
