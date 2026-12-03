@file:OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.Pause
import androidx.compose.material.icons.outlined.PlayArrow
import androidx.compose.material.icons.outlined.Replay
import androidx.compose.material.icons.outlined.Timer
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.DrinkArtwork
import androidx.compose.ui.platform.testTag
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingFilm
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingPlan
import com.ziweiliu.xiaojiudan.ui.art.MixingTool
import com.ziweiliu.xiaojiudan.ui.art.MixingToolArtwork
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlin.math.roundToInt

/** The authored film for a guide's drink, when it matches what is being made: each step plays its own excerpt. */
class StepFilm internal constructor(internal val plan: MixingPlan, internal val ingredient: (String) -> Ingredient?)

/** The prep list inside the guide: what to gather, the garnish and the tools. */
@Composable internal fun FollowReadinessPage(plan: FollowPlan, onPrepare: (() -> Unit)?, watercolor: Boolean) {
    val words = LocalWords.current
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp)) {
        PrepHeader(plan, watercolor, Modifier.padding(top = 12.dp))
        PrepMeasures(plan, onPrepare, Modifier.padding(top = 30.dp)) { measure ->
            InkMeasureLine(measure.name, Serving.text(measure.item.amount, plan.snapshot.servings, words.ounces, words), measure.status, measure.item.optional,
                listOfNotNull(measure.brand, measure.note), hand = true, nameSize = 19f)
        }
        GarnishAndTools(plan, plan.snapshot.servings)
        Spacer(Modifier.height(24.dp))
    }
}

/** "莫斯科骡子 · 1 杯 · 4 步", "先把这些备齐" and the drink drawn small on the right. */
@Composable internal fun PrepHeader(plan: FollowPlan, watercolor: Boolean, modifier: Modifier = Modifier, below: @Composable () -> Unit = {}) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(words.recipeName(plan.snapshot.recipe) + " · " + words.tr("{0} 杯 · {1} 步", plan.snapshot.servings, plan.steps.size),
                style = type.body(15f), color = ink.inkSoft)
            Text(words.tr("先把这些备齐"), Modifier.semantics { heading() }, style = type.display(34f), color = ink.ink)
            below()
        }
        DrinkArtwork(plan.snapshot.recipe, Modifier.size(64.dp, 92.dp), watercolor = watercolor)
    }
}

/** 材料 with "这次换一下" at its end, each measure, then what the main spirit still needs. */
@Composable internal fun PrepMeasures(plan: FollowPlan, adjust: (() -> Unit)?, modifier: Modifier = Modifier, line: @Composable (FollowMeasure) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    Column(modifier) {
        MenuSectionHeader(words.tr("材料"), "Ingredients", Modifier.padding(bottom = 6.dp), trailing = {
            adjust?.let { InkButton(words.tr("这次换一下"), it, Modifier.offset(x = 12.dp), InkButtonKind.Quiet, Icons.Outlined.Edit) }
        })
        plan.measures.forEach { line(it) }
        plan.missingBase?.let { base ->
            Text(words.tr("这杯的主角{0}还没到，补上再调。", base), Modifier.padding(top = 10.dp), style = LocalInkType.current.body(15f), color = ink.inkSoft)
        }
    }
}

/** 装饰 as dashed lines, then the tools standing on the counter. */
@Composable internal fun GarnishAndTools(plan: FollowPlan, servings: Int) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val garnish = plan.snapshot.recipe.garnish
    if (garnish.isNotEmpty()) {
        MenuSectionHeader(words.tr("装饰"), "Garnish", Modifier.padding(top = 30.dp, bottom = 6.dp))
        garnish.forEach { item ->
            Row(Modifier.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Text("—", style = type.body(15f), color = ink.inkFaint)
                Text(words.label(item), style = type.item(19f), color = ink.ink)
            }
        }
    }
    if (plan.tools.isNotEmpty()) {
        MenuSectionHeader(words.tr("工具"), "Tools", Modifier.padding(top = 30.dp, bottom = 6.dp))
        FollowToolShelf(plan, servings)
    }
}

@Composable internal fun FollowToolShelf(plan: FollowPlan, servings: Int) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    LazyRow(horizontalArrangement = Arrangement.spacedBy(18.dp), contentPadding = PaddingValues(vertical = 12.dp)) {
        items(plan.tools) { tool ->
            Column(Modifier.widthIn(min = 66.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (tool == FollowTool.glass) DrinkArtwork(emptyGlass(plan.snapshot.recipe), Modifier.size(56.dp, 80.dp))
                else FollowToolImage(tool, Modifier.size(56.dp, 80.dp))
                Text(plan.toolName(tool), style = type.caption(13f), color = ink.ink)
                if (tool == FollowTool.glass && servings > 1) Text("× $servings", style = type.hand(18f), color = ink.inkSoft)
            }
        }
    }
}

private fun emptyGlass(recipe: Recipe) = recipe.copy(look = recipe.look.copy(fill = .02, foam = false, bubbles = false), ice = Ice.none, garnish = emptyList())

/**
 * One step, as iOS `StepPage`: its number large in vermilion over "/4", the words big enough to read at arm's length,
 * what goes in, then the step's own excerpt of the mixing film (or the tool and glass when there is none).
 */
@Composable internal fun FollowStepPage(plan: FollowPlan, index: Int, clock: FollowClock?, now: Long, watercolor: Boolean, film: StepFilm?,
    active: Boolean, startTimer: (Int) -> Unit, stopTimer: () -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val step = plan.steps[index]
    val currentClock = clock?.takeIf { it.step == index }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp)) {
        Row(Modifier.padding(top = 8.dp).clearAndSetSemantics { }, verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text("${index + 1}", Modifier.alignByBaseline(), style = type.numeral(76f), color = ink.accent)
            Text("/${plan.steps.size}", Modifier.alignByBaseline(), style = type.hand(24f), color = ink.inkSoft)
        }
        Text(step.text, Modifier.padding(top = 4.dp).semantics { heading(); contentDescription = words.tr("第 {0} 步：{1}", index + 1, step.text) },
            style = type.display(if (step.text.length > 30) 28f else 34f).copy(lineHeight = 1.4.em), color = ink.ink)
        step.note?.let { Text(it, Modifier.padding(top = 12.dp), style = type.body(17f), color = ink.inkSoft) }
        if (step.seconds != null || currentClock != null) StepTimer(step.seconds ?: 20, currentClock, now, startTimer, stopTimer, Modifier.padding(top = 8.dp))
        if (step.measures.isNotEmpty()) {
            HandRule(Modifier.padding(top = 24.dp, bottom = 4.dp), seed = 80L + index, color = ink.ink.copy(alpha = .7f))
            step.measures.forEach { measure ->
                val amount = if (plan.perGlass) words.tr("每杯 {0}，共 {1} 杯", Serving.text(measure.item.amount, ounces = words.ounces, l10n = words), plan.snapshot.servings)
                    else Serving.text(measure.item.amount, plan.snapshot.servings, words.ounces, words)
                // On a step there is nothing to pour from a missing bottle: its line steps back.
                InkMeasureLine(measure.name, amount, null, measure.item.optional,
                    listOfNotNull(words.tr("先确认已备齐").takeIf { measure.status.blocksMaking }, measure.brand, measure.note),
                    hand = !plan.perGlass, nameSize = 25f, nameColor = if (measure.status.blocksMaking) ink.inkSoft else ink.ink)
            }
        }
        Spacer(Modifier.height(16.dp))
        StepScene(plan, index, step, film, watercolor, active)
        Spacer(Modifier.height(16.dp))
    }
}

/** The step's excerpt of the film with its play and sound controls; without one, the tool beside the glass. */
@Composable private fun StepScene(plan: FollowPlan, index: Int, step: FollowStep, film: StepFilm?, watercolor: Boolean, active: Boolean) {
    val interval = remember(film, index) { film?.plan?.storyboard?.interval(index) }
    if (film != null && interval != null) {
        MixingFilm(film.plan, watercolor, film.ingredient, Modifier.fillMaxWidth().testTag("mixing.step.$index"), interval = interval, compact = true, active = active)
        return
    }
    Row(Modifier.fillMaxWidth().heightIn(min = 180.dp), horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.Bottom) {
        if (step.tool != FollowTool.glass) Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
            FollowToolImage(step.tool, Modifier.height(190.dp).fillMaxWidth())
            Text(plan.toolName(step.tool), style = LocalInkType.current.caption(13f), color = LocalInk.current.inkSoft)
        }
        step.glass?.let { glass -> DrinkArtwork(glass, Modifier.weight(1f).height(220.dp), watercolor = watercolor) }
        if (step.tool == FollowTool.glass && step.glass == null) DrinkArtwork(emptyGlass(plan.snapshot.recipe), Modifier.height(190.dp).fillMaxWidth(), watercolor = watercolor)
    }
}

/** "计时 20 秒": a tap starts it, and a pen ring draws itself round the seconds left; a tap on it stops it. */
@Composable private fun StepTimer(seconds: Int, clock: FollowClock?, now: Long, start: (Int) -> Unit, stop: () -> Unit, modifier: Modifier) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Row(modifier.heightIn(min = 64.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        if (clock != null && !clock.rang) {
            Row(Modifier.semantics(mergeDescendants = true) { contentDescription = followText(words, "还剩 {0} 秒", clock.remainingSeconds(now)) }
                .clickable(role = Role.Button, onClick = stop), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Box(Modifier.size(64.dp), contentAlignment = Alignment.Center) {
                    HandCircle(Modifier.matchParentSize(), color = ink.inkFaint, seed = 91)
                    HandCircle(Modifier.matchParentSize(), progress = clock.progress(now), color = ink.ink, seed = 91)
                    Text("${clock.remainingSeconds(now)}", style = type.hand(24f), color = ink.ink)
                }
                Text(words.tr("轻点停下"), style = type.caption(14f), color = ink.inkSoft)
            }
        } else {
            InkButton(words.tr(if (clock == null) "计时 {0} 秒" else "再计时 {0} 秒", seconds), { start(seconds) }, Modifier.offset(x = (-12).dp),
                InkButtonKind.Quiet, Icons.Outlined.Timer)
            if (clock?.rang == true) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                HandCheck(Modifier.size(15.dp))
                Text(words.tr("好了"), style = type.caption(15f), color = ink.ink)
            }
        }
    }
}

/**
 * "尝一口": a dip of a clean spoon before the drink is served. Four words to circle, the remedy written large with its
 * amount in vermilion (never more alcohol), "再尝一口" once it is in; "就是这个味道" confirms it.
 */
@Composable internal fun FollowTastePage(taste: FollowTaste, plan: FollowPlan, additions: List<FollowTasteAddition>, verdict: String?, choose: (TasteFix.Verdict?) -> Unit, apply: (TasteFix.Remedy) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val selected = taste.fixes.firstOrNull { it.verdict.name == verdict }
    fun name(id: String): String = plan.catalog[id]?.let(words::ingredientName) ?: id
    fun total(value: Double): Double = if (taste.vessel == TasteFix.Vessel.glass) value else value * plan.snapshot.servings
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp)) {
        Text(words.tr("尝一口"), Modifier.padding(top = 20.dp).semantics { heading() }, style = type.display(34f), color = ink.ink)
        Text(words.tr("用干净的吧勺或吸管蘸一点尝尝。"), Modifier.padding(top = 8.dp), style = type.body(17f), color = ink.inkSoft)
        FlowRow(Modifier.padding(top = 18.dp).offset(x = (-14).dp)) {
            taste.fixes.forEach { fix ->
                val title = when (fix.verdict) { TasteFix.Verdict.tooSour -> "太酸"; TasteFix.Verdict.tooSweet -> "太甜"; TasteFix.Verdict.tooStrong -> "太冲"; TasteFix.Verdict.justRight -> "刚好" }
                // Read at arm's length like the steps.
                CircleChoice(words.tr(title), verdict == fix.verdict.name, { choose(fix.verdict.takeUnless { verdict == it.name }) }, size = 24f)
            }
        }
        selected?.let { fix ->
            val big = type.display(28f).copy(lineHeight = 1.4.em)
            val text = when (val remedy = fix.remedy) {
                null -> buildAnnotatedString { append(words.tr("就是这个味道。")) }
                is TasteFix.Remedy.MixLonger -> buildAnnotatedString { append(words.tr(if (taste.vessel == TasteFix.Vessel.shaker) "再摇 {0} 秒，让冰多化一点。" else "再搅 {0} 秒，让冰多化一点。", remedy.seconds)) }
                is TasteFix.Remedy.Add -> {
                    val template = words.tr(when (taste.vessel) { TasteFix.Vessel.shaker -> "加 {0} {1}，再摇 3 秒。"; TasteFix.Vessel.mixingGlass -> "加 {0} {1}，再搅几下。"; else -> if (plan.snapshot.servings > 1) "每杯加 {0} {1}，轻轻搅一下。" else "加 {0} {1}，轻轻搅一下。" })
                        .replace("{1}", name(remedy.ingredient))
                    val amount = Serving.text(Amount(total(remedy.perGlass), AmountUnit.ml), ounces = words.ounces, l10n = words)
                    buildAnnotatedString {
                        template.split("{0}").forEachIndexed { i, piece -> if (i > 0) withStyle(SpanStyle(color = ink.accent)) { append(amount) }; append(piece) }
                    }
                }
            }
            Column(Modifier.padding(top = 18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Text(text, style = big, color = ink.ink)
                fix.remedy?.let { remedy -> InkButton(words.tr("再尝一口"), { apply(remedy) }, kind = InkButtonKind.Secondary, enabled = additions.size < 200) }
                    ?: Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                        HandCheck(Modifier.size(15.dp)); Text(words.tr("调好了"), style = type.caption(15f), color = ink.ink)
                    }
            }
        }
        if (additions.isNotEmpty()) {
            val totals = linkedMapOf<String, Double>(); additions.forEach { totals[it.ingredient] = (totals[it.ingredient] ?: 0.0) + total(it.perGlass) }
            Text(words.tr("已经加了：{0}", totals.entries.joinToString(words.listSeparator) { Serving.text(Amount(it.value, AmountUnit.ml), ounces = words.ounces, l10n = words) + " " + name(it.key) }),
                Modifier.padding(top = 16.dp), style = type.caption(14f), color = ink.inkSoft)
        }
        Spacer(Modifier.height(24.dp))
    }
}

/** "调成": the drink large on its wash, its name, how much alcohol it holds, and what was changed this time. */
@Composable internal fun FollowDonePage(snapshot: RecipeSnapshot, catalog: Catalog, watercolor: Boolean) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val known = remember(snapshot, catalog) { snapshot.catalog(catalog) }
    val strength = remember(snapshot, known) { StrengthEstimator(known).estimate(snapshot.recipe) }
    fun ingredientName(id: String): String = (known[id] ?: snapshot.baseline?.ingredients?.firstOrNull { it.id == id })?.let(words::ingredientName) ?: id
    val diff = snapshot.baseline?.let { SpecDiff.diff(it, snapshot) }
    val recipe = snapshot.recipe
    val name = words.recipeName(recipe)
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().height(300.dp).padding(top = 20.dp), contentAlignment = Alignment.Center) {
            if (!watercolor) ColorWash(washColor(recipe.look.colors), InkRandom.hash(recipe.id), Modifier.size(240.dp).offset(x = 16.dp, y = 8.dp))
            DrinkArtwork(recipe, Modifier.fillMaxSize(), watercolor = watercolor)
        }
        Text(words.tr("调成"), Modifier.padding(top = 18.dp), style = type.headline(22f), color = ink.accent)
        Text(name, Modifier.padding(top = 10.dp).semantics { heading() }, style = type.title(32f), color = ink.ink, textAlign = TextAlign.Center)
        if (!name.equals(recipe.nameEn, ignoreCase = true)) Text(recipe.nameEn, style = type.english(20f), color = ink.inkSoft)
        Text(if (strength.alcoholGrams.roundToInt() <= 0) words.tr("慢慢享用。") else words.tr(if (snapshot.servings > 1) "每杯约含 {0} 克酒精。慢慢喝，喝完就别开车了。" else "这杯约含 {0} 克酒精。慢慢喝，喝完就别开车了。", strength.alcoholGrams.roundToInt()),
            Modifier.padding(top = 14.dp), style = type.body(15f), color = ink.inkSoft, textAlign = TextAlign.Center)
        if (diff?.isEmpty == false) Column(Modifier.padding(top = 24.dp).fillMaxWidth().drawBehind {
            rotate(-.6f) { drawRoundRect(ink.paperShade, cornerRadius = androidx.compose.ui.geometry.CornerRadius(3.dp.toPx())) }
        }.padding(18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(words.tr("这次换一下"), style = type.item(17f), color = ink.ink)
            diff.changes.forEach { change -> Text(when (change) {
                is SpecDiff.Change.Measure -> ingredientName(change.ingredient) + " · " + (change.before?.let { Serving.text(it, ounces = words.ounces, l10n = words) } ?: "—") + " → " + (change.after?.let { Serving.text(it, ounces = words.ounces, l10n = words) } ?: "—")
                is SpecDiff.Change.Brand -> ingredientName(change.ingredient) + " · " + (change.before ?: "—") + " → " + (change.after ?: "—")
                is SpecDiff.Change.Preparation -> words.label(change.before) + " → " + words.label(change.after)
                is SpecDiff.Change.ServingIce -> words.label(change.before) + " → " + words.label(change.after)
            }, style = type.body(15f), color = ink.ink.copy(alpha = .85f)) }
        }
        Spacer(Modifier.height(24.dp))
    }
}

@Composable internal fun FollowToolImage(tool: FollowTool, modifier: Modifier = Modifier) {
    val mixing = when (tool) { FollowTool.shaker -> MixingTool.shaker; FollowTool.strainer -> MixingTool.strainer; FollowTool.muddler -> MixingTool.muddler;
        FollowTool.barSpoon -> MixingTool.spoon; FollowTool.blender -> MixingTool.blender; FollowTool.jigger -> MixingTool.jigger; FollowTool.mixingGlass -> MixingTool.mixingGlass; FollowTool.ice -> MixingTool.iceBucket; FollowTool.glass -> MixingTool.mixingGlass }
    MixingToolArtwork(mixing, modifier)
}

internal fun followText(words: L10n, source: String, vararg arguments: Any?): String {
    val translated = words.tr(source)
    if (words.language == "zh-Hans" || translated != source) return words.tr(source, *arguments)
    val fallback = if (words.language == "zh-Hant") when (source) {
        "看制作演示" -> "看製作示範"; "时间到" -> "時間到"; "还剩 {0} 秒" -> "還剩 {0} 秒"
        "先结束这次调酒？" -> "先結束這次調酒？"; "这杯还没写做法。" -> "這杯還沒寫做法。"
        "可用{0}代替" -> "可用{0}代替"; "关闭声音" -> "關閉聲音"; "开启声音" -> "開啟聲音"
        "就按这个调" -> "就按這個調"; "减少" -> "減少"; "增加" -> "增加"
        "未能恢复上次进度，原记录已保留。当前从头开始。" -> "未能還原上次進度，原記錄已保留。目前從頭開始。"
        else -> source
    } else when (source) {
        "看制作演示" -> "Watch the demonstration"; "时间到" -> "Time's up"; "还剩 {0} 秒" -> "{0} seconds left"
        "先结束这次调酒？" -> "End this drink for now?"; "这杯还没写做法。" -> "This recipe has no instructions yet."
        "可用{0}代替" -> "You can substitute {0}"; "关闭声音" -> "Mute sounds"; "开启声音" -> "Enable sounds"
        "就按这个调" -> "Use these measures"; "减少" -> "Decrease"; "增加" -> "Increase"
        "未能恢复上次进度，原记录已保留。当前从头开始。" -> "The previous progress could not be restored. Its record has been kept. This guide starts from the beginning."
        else -> source
    }
    return arguments.withIndex().fold(fallback) { text, (index, value) -> text.replace("{$index}", value.toString()) }
}
@Composable internal fun followTr(source: String): String = followText(LocalWords.current, source)
