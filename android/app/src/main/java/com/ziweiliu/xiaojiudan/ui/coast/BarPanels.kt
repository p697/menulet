@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.withContext
import kotlin.math.*

@Composable internal fun BarPanels(session: BarSession, state: AppState, model: MenuletViewModel, onRecipe: (String) -> Unit) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    val id = session.log.saveID
    val saveKey = "coast-$id"
    val saves by model.saves.collectAsStateWithLifecycle()
    val busy = saves[saveKey] == SaveStatus.SAVING
    val catalog = session.catalog
    fun saveRecipe() {
        val creation = session.cup.recipe(id, words.title(session), catalog, words) ?: return
        val recipe = session.trial?.recipe?.let { original ->
            creation.copy(cocktailID = original.cocktailID, sourceRecipeID = original.sourceRecipeID ?: original.id)
        } ?: creation
        model.save(saveKey) {
            update { current ->
                if (current.personalRecipes.any { it.id == recipe.id }) current
                else current.withPersonalRecipe(PersonalRecipeRecord(id, recipe = RecipeEditorDraft.encodedRecipe(recipe, null)),
                    preferredFor = recipe.cocktailID)
            }
        }
    }
    LaunchedEffect(saves[saveKey]) {
        if (saves[saveKey] == SaveStatus.SAVED) { model.consumeSave(saveKey); session.close(); onRecipe(id) }
    }
    val sheet = session.sheet
    if (sheet != null) {
        val title = when (sheet) {
            BarSheet.Lessons -> "教程"
            BarSheet.Guests -> "海岸酒馆"
            BarSheet.Album -> "杯垫册"
            BarSheet.Letters -> "酒馆来信"
            BarSheet.Reply -> "客人的回信"
            BarSheet.Recipe -> "杯中配方"
            BarSheet.Glass -> "换杯"
            BarSheet.Search -> "找原料"
            BarSheet.Save -> "收进色谱"
            BarSheet.Amount -> "修改配方"
            BarSheet.Tools -> "做法"
            BarSheet.Trials -> "试调册"
            BarSheet.Creations -> "我的创作"
        }
        // A Back gesture fully hides the platform sheet before it calls onDismissRequest.
        // Start a fresh sheet when returning from an open postcard to its list.
        key(sheet == BarSheet.Reply) {
            ModalBottomSheet(onDismissRequest = { if (!busy) session.close() }, containerColor = ink.paper,
                sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
                Column(Modifier.fillMaxWidth().imePadding().padding(horizontal = 22.dp).padding(bottom = 24.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(words.tr(title), style = type.title(27f), color = ink.ink, modifier = Modifier.weight(1f))
                        IconButton(onClick = { if (!busy) session.close() }, modifier = Modifier.testTag("bar.close")) {
                            Icon(Icons.Outlined.Close, words.tr("取消"), tint = ink.ink)
                        }
                    }
                    HandRule(Modifier.padding(bottom = 12.dp), seed = 54)
                    when (sheet) {
                        BarSheet.Lessons -> PaperLessons(session)
                        BarSheet.Guests, BarSheet.Album -> GuestBook(session, showCreations = state.personalRecipes.isNotEmpty())
                        BarSheet.Letters -> LetterBox(session)
                        BarSheet.Reply -> session.reading?.let { ReplyCard(it, session.log.replies[it.id], session.catalog) }
                        BarSheet.Recipe -> Formula(session, onRecipe)
                        BarSheet.Glass -> GlassPicker(session)
                        BarSheet.Search -> BarSearch(session)
                        BarSheet.Amount -> AmountEditor(session)
                        BarSheet.Tools -> ToolPicker(session)
                        BarSheet.Trials -> TrialAlbum(session)
                        BarSheet.Creations -> BoxWithConstraints(Modifier.fillMaxWidth().heightIn(max = 640.dp)) {
                            val start = if (catalog.recipe(id)?.isPersonal == true) id else session.trial?.recipe?.id
                            CreationPages(catalog, state, short = maxHeight < 510.dp, startID = start,
                                onRecipe = { session.close(); onRecipe(it) }) {
                                Text(words.tr("你调的每一杯，都能在这里留一页。"), style = type.body(18f), color = ink.ink)
                            }
                        }
                        BarSheet.Save -> NameCup(session, busy) { chosen ->
                            session.rename(chosen)
                            saveRecipe()
                        }
                    }
                }
            }
        }
    }
    PlusSaveGate(model, saveKey, catalog, creation = {
        CupBookplate(session.cup, catalog, words.title(session), session.finished)
    }, retry = ::saveRecipe)
}

@Composable internal fun NameCup(session: BarSession, busy: Boolean, onSave: (String) -> Unit) {
    val words = LocalWords.current
    val classic = session.free && session.discovery?.exact == true
    val suggestion = words.title(session).let { title ->
        if (classic && session.log.name.isBlank()) title + " · " + words.tr("我的版本") else title
    }
    val prompt = words.tr("这一杯叫什么？")
    val focus = LocalFocusManager.current
    // Keep the proposed title outside the editor. The very first keystroke must replace the whole suggestion.
    var name by rememberSaveable(session.log.saveID) { mutableStateOf("") }
    Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        CupPreview(session.cup, session.catalog, session.finished)
        InkTextField(name, { name = it.take(80).trimStart() }, suggestion,
            Modifier.testTag("bar.name").semantics { contentDescription = prompt },
            style = LocalInkType.current.headline(23f), enabled = !busy, singleLine = true,
            placeholderColor = LocalInk.current.inkSoft)
        InkButton(words.tr(if (classic) "存为我的版本" else "保存"), { focus.clearFocus(); onSave(name.trim().ifBlank { suggestion }) },
            Modifier.fillMaxWidth().testTag("bar.save.confirm"), enabled = !busy)
    }
}

/** Paint directly from the draft. The picture needs no library record, file or network fetch. */
@Composable private fun rememberCup(cup: BarCup, catalog: Catalog, small: Boolean, original: Recipe? = null): androidx.compose.ui.graphics.ImageBitmap? {
    if (original != null && CoastArt.original(original) != null) return rememberPrint(original, small)
    val context = LocalContext.current.applicationContext
    val portrait by produceState<androidx.compose.ui.graphics.ImageBitmap?>(null, cup, catalog, small) {
        value = withContext(CoastArt.worker) {
            CoastPrint.cupArt(context, cup, BarPigment.of(cup, catalog), small)
        }
    }
    return portrait
}

@Composable internal fun CupBookplate(cup: BarCup, catalog: Catalog, title: String, original: Recipe? = null) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val portrait = rememberCup(cup, catalog, small = false, original)
    val compact = with(LocalDensity.current) { LocalWindowInfo.current.containerSize.height.toDp() < 655.dp || fontScale > 1.25f }
    val long = title.length > 27
    val handwriting = if (title.any { it.isLetter() && it.code > 0x24f }) type.title(if (long) 19f else 24f)
        else type.hand(if (long) 24f else 30f)
    Column(Modifier.fillMaxWidth().padding(bottom = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.size(if (compact) 116.dp else if (long) 142.dp else 178.dp).drawBehind {
            if (ink.night) drawCircle(Brush.radialGradient(
                listOf(cream.copy(alpha = .8f), cream.copy(alpha = .38f), Color.Transparent)))
        }) {
            portrait?.let { Image(it, null, Modifier.fillMaxSize().scale(1.16f).testTag("plus.cup")) }
        }
        Text(title, Modifier.fillMaxWidth().testTag("plus.cup.title"),
            style = handwriting, color = ink.accent, textAlign = TextAlign.Center)
        HandRule(Modifier.padding(top = 6.dp).width(48.dp), color = ink.inkFaint, seed = 22)
    }
}

@Composable internal fun CupPreview(cup: BarCup, catalog: Catalog, original: Recipe? = null) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val portrait = rememberCup(cup, catalog, small = true, original)
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(99.dp), contentAlignment = Alignment.Center) {
            portrait?.let { Image(it, null, Modifier.fillMaxSize().testTag("bar.save.preview")) }
        }
        Column(Modifier.weight(1f).padding(start = 10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(words.label(cup.glass.glass) + " · " + words.volume(cup.ml) + " · " + cup.strengthText(catalog, words),
                style = type.item(16f), color = ink.accent)
            Text(cup.doses.joinToString(words.listSeparator) { words.barName(it.id, catalog) },
                style = type.body(15f), color = ink.inkSoft)
        }
    }
}

@Composable internal fun GuestBook(session: BarSession, showCreations: Boolean = false) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    var album by rememberSaveable { mutableStateOf(session.sheet == BarSheet.Album) }
    val marks = session.log.seals
    val narrow = with(LocalDensity.current) { LocalWindowInfo.current.containerSize.width.toDp() < 365.dp || fontScale > 1.2f }
    var blind by rememberSaveable { mutableStateOf(session.blind) }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        InkButton(words.tr(if (session.free) "接待客人" else "随心调"), session::swap, Modifier.weight(1f).testTag("bar.free"),
            kind = InkButtonKind.Secondary)
        InkButton(words.tr(if (album) "换一位客人" else "杯垫册") + if (album || narrow) "" else "  " + words.ratio(marks.size, session.orders.size),
            { album = !album }, Modifier.weight(1f).testTag("bar.album"))
    }
    if (session.letters.isNotEmpty()) LetterInvitation(session)
    if (!album) TrialEntrance(session, result = false)
    if (album) {
        Keepsakes(session, blind)
        return
    }
    val paused = session.pausedTrial
    val recipe = paused?.round?.trialID?.let(session.catalog::recipe)
    LazyColumn(Modifier.fillMaxWidth()) {
        if (showCreations) item {
            CreationEntrance(session, result = false)
            HandRule(seed = 37)
        }
        item { Spacer(Modifier.height(10.dp)) }
        if (paused != null && recipe != null) item {
            Row(Modifier.fillMaxWidth().testTag("bar.trial.resume")
                .clickable(role = Role.Button, onClick = session::resumeTrial).padding(vertical = 5.dp),
                verticalAlignment = Alignment.CenterVertically) {
                FolioDrink(recipe, Modifier.size(52.dp), small = true)
                Column(Modifier.weight(1f).padding(horizontal = 9.dp)) {
                    Text(words.tr("继续调") + " · " + words.volume(paused.round.cup.ml), style = type.caption(), color = ink.accent)
                    Text(words.recipeName(recipe), style = type.item(16f), color = ink.ink, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
                Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, Modifier.size(19.dp), tint = ink.accent)
            }
            HandRule(seed = 74)
        }
        item {
            Row(Modifier.fillMaxWidth().clickable(role = Role.Switch) { blind = !blind },
                verticalAlignment = Alignment.CenterVertically) {
                Text(words.tr("凭记忆调酒"), Modifier.weight(1f), style = type.item(17f), color = ink.ink)
                Switch(blind, { blind = it }, modifier = Modifier.testTag("bar.blind"))
            }
        }
        items(session.orders, key = { it.id }) { order ->
            val seals = marks[order.id] ?: 0
            val artwork = "guest${order.guest}.webp"
            val guest = words.tr(guests[order.guest])
            val returning = session.orders.indexOf(order) >= 6
            val on = session.order?.id == order.id
            val pending = session.log.guest(order.id)?.takeIf { it.cup != order.opening() }
            Column(Modifier.fillMaxWidth().testTag("bar.order.${order.id}").clickable(role = Role.Button) {
                session.receive(order, blind)
            }) {
                Row(Modifier.fillMaxWidth().padding(vertical = 11.dp), verticalAlignment = Alignment.CenterVertically) {
                    CoastImage(artwork, Modifier.size(69.dp))
                    Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(guest + "  ·  " + words.tr(if (returning) "再次来访" else "本次来访"),
                                style = type.caption(13f), color = if (on) ink.accent else ink.inkSoft, modifier = Modifier.weight(1f))
                            Stamps(seals)
                        }
                        Text(words.tr(order.name), style = type.headline(19f), color = ink.ink)
                        Text(words.tr(order.wish), style = type.body(14f), color = ink.inkSoft)
                        if (pending != null) Text(words.tr("继续调") + " · " + words.volume(pending.cup.ml) +
                            if (pending.blind) " · " + words.tr("凭记忆调酒") else "", style = type.caption(), color = ink.accent)
                    }
                    if (pending != null) {
                        TextButton(onClick = { session.changeOrder(BarRound.start(order, blind)) },
                            modifier = Modifier.widthIn(max = 92.dp).testTag("bar.restart." + order.id)) {
                            Text(words.tr("重调这杯"), maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                    } else Icon(if (on) Icons.Outlined.Check else Icons.AutoMirrored.Outlined.ArrowForward,
                        words.tr("重调这杯"), Modifier.size(20.dp), tint = if (on) ink.accent else ink.inkSoft)
                }
                HandRule(seed = order.guest.toLong() + 5)
            }
        }
    }
}

@Composable private fun GlassPicker(session: BarSession) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val cup = session.cup
    val guide = session.hints
    Column(Modifier.verticalScroll(rememberScrollState())) {
        if (guide != null) GoalGlass(guide)
        BarGlass.entries.chunked(2).forEach { pair ->
            Row(Modifier.fillMaxWidth()) {
                pair.forEach { glass ->
                    val next = cup.changeGlass(glass, guide)
                    Column(Modifier.weight(1f).testTag("bar.glass.${glass.name}")
                        .clickable(enabled = next != null, role = Role.Button) { if (next != null) { session.replace(next); session.close() } }
                        .padding(vertical = 10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        val art = coastBitmap("CoastBar/${glass.name}.webp")
                        Box(Modifier.size(112.dp), contentAlignment = Alignment.Center) {
                            if (art != null) Image(art, null, Modifier.fillMaxSize().alpha(if (next == null) .4f else 1f))
                            if (glass == cup.glass) HandCircle(Modifier.matchParentSize(), color = ink.accent)
                            if (glass == guide?.glass) Icon(Icons.Outlined.AutoAwesome, words.label(glass.glass),
                                Modifier.align(Alignment.TopEnd).size(24.dp).testTag("bar.recommended.glass"), tint = ink.accent)
                        }
                        Text(words.label(glass.glass), style = type.item(), color = ink.ink)
                        val description = if (next == null) words.tr("这只杯子装不下了")
                            else words.volume(next.capacity.toDouble()) + " · " + words.label(next.ice)
                        Text(description, style = type.caption(), color = if (next == null) ink.accent else ink.inkSoft,
                            textAlign = TextAlign.Center)
                    }
                }
            }
        }
    }
}

@Composable private fun GoalGlass(goal: BarOrder) {
    val words = LocalWords.current
    val ink = LocalInk.current
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp).testTag("bar.goal.glass"),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Outlined.AutoAwesome, null, Modifier.size(19.dp), tint = ink.accent)
        Text(words.label(goal.glass.glass) + "  ·  " + words.label(goal.ice),
            Modifier.padding(start = 9.dp), style = LocalInkType.current.item(16f), color = ink.accent)
    }
}

@Composable private fun GoalRecipe(session: BarSession, goal: BarOrder) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val steps = goal.steps
    HandRule(Modifier.padding(top = 12.dp))
    val title = session.trial?.let { words.recipeName(it.recipe) } ?: words.tr(goal.name)
    Text(title, Modifier.padding(top = 14.dp), style = type.headline(20f), color = ink.ink)
    GoalGlass(goal)
    goal.start?.let { open ->
        Text(words.barName(open.key, session.catalog) + "  ·  " + words.volume(open.ml),
            Modifier.testTag("bar.goal.opening").padding(bottom = 8.dp), style = type.body(16f), color = ink.accent)
    }
    val next = goal.check(session.cup).recommended
    steps.forEachIndexed { i, step ->
        val summary = step.sugar?.quantity(words) ?: if (step.isPour) words.volume(step.ml) else ""
        Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text((i + 1).toString(), Modifier.widthIn(min = 23.dp), style = type.caption(14f), color = ink.accent)
            Text(words.barName(step.key, session.catalog), Modifier.weight(1f), style = type.body(16f),
                color = if (step == next) ink.accent else ink.ink)
            if (summary.isNotBlank()) Text(summary, Modifier.padding(start = 4.dp), style = type.body(15f), color = ink.ink)
        }
    }
}

@Composable private fun Formula(session: BarSession, onRecipe: (String) -> Unit) {
    val type = LocalInkType.current
    val words = LocalWords.current
    val ink = LocalInk.current
    val cup = session.cup
    val catalog = session.catalog
    val estimate = if (cup.hasLiquid) "   ·   " + cup.strengthText(catalog, words) else ""
    Column(Modifier.verticalScroll(rememberScrollState())) {
        if (session.record == null && session.free && !session.log.served && session.discovery != null) {
            GuestLetter(session, null, onRecipe, small = true, cramped = false)
        }
        session.trial?.let { sketch ->
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { session.close(); onRecipe(sketch.recipe.id) }
                .padding(bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                FolioDrink(sketch.recipe, Modifier.size(74.dp), small = true)
                Text(words.recipeName(sketch.recipe), Modifier.weight(1f), color = ink.ink, style = type.headline(17f))
                Text(words.tr("看配方"), color = ink.accent, style = type.body(15f))
            }
        }
        Text(words.label(cup.glass.glass) + "   ·   " + words.label(cup.ice) + "   ·   " +
            words.volumePair(cup.ml, cup.capacity.toDouble()) + estimate, style = type.body(), color = ink.ink)
        if (cup.mint) Text(words.tr("薄荷叶") + " × " + cup.mintLeaves, style = type.body(), color = ink.ink)
        cup.sugar?.let { Text(words.tr(it.label) + " · " + it.quantity(words), style = type.body(), color = ink.ink) }
        cup.doses.forEach { dose ->
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { session.adjust(dose.id) }
                .heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(words.barName(dose.id, catalog), style = type.item(), color = ink.ink, modifier = Modifier.weight(1f))
                Text(words.volume(dose.ml), style = type.body(), color = ink.ink)
                Icon(Icons.Outlined.Edit, words.tr("编辑"), Modifier.padding(start = 10.dp).size(17.dp), tint = ink.inkSoft)
            }
            HandRule()
        }
        if (cup.garnish.isNotEmpty()) Text(words.tr("装饰：{0}", cup.garnish.joinToString(words.listSeparator, transform = words::label)),
            Modifier.padding(top = 12.dp), color = ink.inkSoft, style = type.body(15f))
        if (!cup.hasLiquid) Text(words.tr("先加点原料吧"), Modifier.padding(top = 14.dp), style = type.body(), color = ink.inkSoft)
        session.hints?.let { GoalRecipe(session, it) }
        Text(words.tr("成杯酒精度为估算值，颜色与分层仅为示意。"), Modifier.padding(vertical = 16.dp), color = ink.inkSoft, style = type.caption())
        if (session.log.served) {
            InkButton(words.tr("继续调"), { session.resume(); session.close() }, Modifier.fillMaxWidth())
        } else {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(9.dp)) {
                InkButton(words.tr("清空酒杯"), { session.replace(BarCup(cup.glass)); session.close() }, Modifier.weight(1f), InkButtonKind.Secondary)
                InkButton(words.tr("做法"), { session.sheet = BarSheet.Tools }, Modifier.weight(1f), enabled = cup.hasLiquid)
            }
        }
    }
}

@Composable private fun ToolPicker(session: BarSession) {
    val words = LocalWords.current
    Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(13.dp)) {
        InkButton(words.tr("搅拌"), { session.close(); session.tap("stir") }, Modifier.fillMaxWidth().testTag("bar.stir"))
        InkButton(words.tr("摇和"), { session.close(); session.tap("shake") }, Modifier.fillMaxWidth().testTag("bar.shake"),
            kind = InkButtonKind.Secondary)
    }
}

@Composable internal fun AmountEditor(session: BarSession) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val cup = session.cup
    val id = session.measureID
    val divisor = if (words.ounces) Serving.millilitresPerOunce else 1.0
    val original = cup.amount(id)
    val initial = Serving.number(original / divisor, words)
    var quantity by rememberSaveable(id, initial) { mutableStateOf(initial) }
    val valid = (if (quantity == initial) original else L10n.decimal(quantity)?.let { round(it * divisor * 10) / 10 })
        ?.takeIf { it > 0 && it <= cup.capacity }?.let { cup.set(id, it) }
    fun commit(value: BarCup) {
        if (session.log.served) session.resume()
        session.replace(value)
        session.sheet = BarSheet.Recipe
    }
    Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(13.dp)) {
        Text(words.barName(id, session.catalog), style = type.title(22f), color = ink.ink)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) {
                InkTextField(quantity, { quantity = it.take(10) }, words.tr("材料"), Modifier.testTag("bar.amount"),
                    style = type.headline(24f), singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
            }
            Text(if (words.ounces) "oz" else "ml", style = type.item(), color = ink.inkSoft)
        }
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState())) {
            val suggested = session.hints?.measure(id)
            (listOfNotNull(suggested) + listOf(5.0, 10.0, 15.0, 30.0, 45.0, 60.0)).distinct().forEach { ml ->
                Text(words.volume(ml), style = type.body(15f), color = if (ml == suggested) ink.accent else ink.ink,
                    modifier = Modifier.clickable(role = Role.Button) { quantity = Serving.number(ml / divisor, words) }.padding(11.dp))
            }
        }
        if (valid == null) Text(words.tr(if ((L10n.decimal(quantity) ?: 0.0) > 0) "这只杯子装不下了" else "用量要写成大于 0 的数字"),
            style = type.caption(), color = ink.accent)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(9.dp)) {
            InkButton(words.tr("删除"), { cup.set(id, 0.0)?.let(::commit) }, Modifier.weight(1f), InkButtonKind.Secondary)
            InkButton(words.tr("完成"), { valid?.let(::commit) }, Modifier.weight(1f).testTag("bar.amount.confirm"), enabled = valid != null)
        }
    }
}

@Composable private fun BarSearch(session: BarSession) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val catalog = session.catalog
    var query by rememberSaveable { mutableStateOf("") }
    val results = ingredientChoices(catalog, words, query, forBar = true)
    InkTextField(query, { query = it.take(120) }, words.tr("搜索材料"), Modifier.testTag("bar.query").padding(bottom = 11.dp),
        singleLine = true)
    LazyColumn(Modifier.fillMaxWidth()) {
        items(results.orEmpty(), key = { it.id }) { item ->
            val target = session.log.round.target(item, session.guide)
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { session.close(); session.tap(item.id) }
                .padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                val icon = CoastArt.objectArt(item.id)
                if (icon != null) CoastImage(icon, Modifier.size(45.dp), sample = 2)
                else BottleArtwork(item, Modifier.size(45.dp))
                Text(words.ingredientName(item), style = type.item(17f), color = ink.ink,
                    modifier = Modifier.weight(1f).padding(horizontal = 12.dp))
                Text(words.volume(target), style = type.caption(), color = ink.inkSoft)
            }
            HandRule()
        }
        if (results?.isEmpty() == true) item { Text(words.tr("换个词试试"), style = type.body(), color = ink.inkSoft) }
    }
}
