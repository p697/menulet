package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.DrinkArtwork
import com.ziweiliu.xiaojiudan.ui.ink.*
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.core.graphics.toColorInt
import kotlin.math.abs

private val editorCitrus = setOf(Garnish.lemonWheel, Garnish.lemonWedge, Garnish.lemonTwist, Garnish.limeWheel, Garnish.limeWedge, Garnish.limeTwist,
    Garnish.orangeWheel, Garnish.orangeSlice, Garnish.orangeTwist, Garnish.grapefruitSlice, Garnish.grapefruitTwist)
private val editorPaints = listOf("#F1EED2" to "浅黄", "#E6E8BC" to "浅绿", "#F1D88A" to "香槟", "#E3B85C" to "金黄", "#C27A2E" to "琥珀", "#7A3E1A" to "棕", "#3A2414" to "咖啡", "#F3E9CC" to "奶白", "#F7A21B" to "橙", "#F2602B" to "橘红", "#C2302B" to "红", "#8E1B2B" to "酒红", "#E06A84" to "粉", "#B9A6D8" to "淡紫", "#2A9AD4" to "蓝", "#3EAEA1" to "青绿", "#8DB83E" to "绿")

@Composable internal fun RecipeEditorAppearance(draft: RecipeEditorDraft, preview: Recipe, onChange: (RecipeEditorDraft) -> Unit, watercolor: Boolean) {
    val words = LocalWords.current
    var tab by rememberSaveable { mutableStateOf("杯子") }
    var customColors by rememberSaveable { mutableStateOf(false) }
    AppearanceTabs(listOf("杯子", "颜色", "冰", "果片", "点缀"), tab) { tab = it }
    when (tab) {
        "杯子" -> LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { items(Glassware.entries, key = { it.name }) { glass ->
            RecipeEditorArtChoice(words.label(glass), glass == draft.glass, { onChange(draft.copy(glass = glass)) }) { DrinkArtwork(preview.copy(glass = glass, ice = Ice.none, garnish = emptyList()), Modifier.fillMaxSize(), watercolor = watercolor) }
        } }
        "冰" -> LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { items(Ice.entries, key = { it.name }) { ice ->
            RecipeEditorArtChoice(words.label(ice), ice == draft.ice, { onChange(draft.copy(ice = ice)) }) { DrinkArtwork(preview.copy(glass = Glassware.rocks, ice = ice, garnish = emptyList()), Modifier.fillMaxSize(), watercolor = watercolor) }
        } }
        "果片", "点缀" -> LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { items(Garnish.entries.filter { if (tab == "果片") it in editorCitrus else it !in editorCitrus }, key = { it.name }) { garnish ->
            RecipeEditorArtChoice(words.label(garnish), garnish in draft.garnish, { onChange(draft.toggleGarnish(garnish)) }) { DrinkArtwork(preview.copy(glass = Glassware.rocks, ice = Ice.none, garnish = listOf(garnish)), Modifier.fillMaxSize(), watercolor = watercolor) }
        } }
        "颜色" -> Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                item { RecipeEditorArtChoice(words.tr("跟随材料"), draft.look.colors == null, { onChange(draft.copy(look = RecipeLookChoice())) }) { RecipeEditorSwatch(listOf("#F1D88A", "#C2302B", "#2A9AD4")) } }
                draft.original?.look?.let { original -> item { RecipeEditorArtChoice(words.tr("原来的"), draft.look.colors == original.colors, { onChange(draft.copy(look = draft.look.copy(colors = original.colors, layered = original.layered, layerWeights = original.layerWeights))) }) { RecipeEditorSwatch(original.colors) } } }
                items(editorPaints) { (color, name) -> RecipeEditorArtChoice(words.tr(name), draft.look.colors == listOf(color), { onChange(draft.copy(look = draft.look.copy(colors = listOf(color), layered = false, layerWeights = null))) }) { RecipeEditorSwatch(listOf(color)) } }
            }
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                val clarity = listOf(.4 to "清透", .7 to "微浊", .95 to "浓郁")
                items(clarity) { (value, title) -> CircleChoice(words.tr(title), clarity.minBy { abs(it.first - preview.look.opacity) }.first == value, { onChange(draft.copy(look = draft.look.copy(opacity = value))) }) }
                item { CircleChoice(tr("气泡"), preview.look.bubbles, { onChange(draft.copy(look = draft.look.copy(bubbles = !preview.look.bubbles))) }) }
                item { CircleChoice(tr("泡沫"), preview.look.foam, { onChange(draft.copy(look = draft.look.copy(foam = !preview.look.foam))) }) }
            }
            InkButton(tr("更多"), { customColors = !customColors }, Modifier.offset(x = (-12).dp), InkButtonKind.Quiet)
            if (customColors) {
                var text by rememberSaveable { mutableStateOf(preview.look.colors.joinToString("\n")) }
                val colors = text.split(Regex("""[\s,，]+""")).filter(String::isNotBlank)
                val valid = colors.size in 1..8 && colors.all { it.matches(Regex("#[0-9a-fA-F]{6}")) }
                InkTextField(text, { text = it.take(100); val changed = text.split(Regex("""[\s,，]+""")).filter(String::isNotBlank); onChange(draft.copy(look = draft.look.copy(colors = changed, layerWeights = null))) },
                    tr("颜色") + " #RRGGBB")
                if (!valid) Text("#RRGGBB", style = LocalInkType.current.caption(13f), color = LocalInk.current.accent)
                Row(verticalAlignment = Alignment.CenterVertically) { Text(tr("分层"), Modifier.weight(1f), style = LocalInkType.current.item(17f)); Switch(preview.look.layered, { onChange(draft.copy(look = draft.look.copy(layered = it))) }, colors = inkSwitchColors()) }
                Row(verticalAlignment = Alignment.CenterVertically) { Text(tr("插入吸管"), Modifier.weight(1f), style = LocalInkType.current.item(17f)); Switch(preview.look.straw, { onChange(draft.copy(look = draft.look.copy(straw = it))) }, colors = inkSwitchColors()) }
            }
        }
    }
}

/** The appearance's five words, the chosen one underlined in vermilion. */
@Composable private fun AppearanceTabs(tabs: List<String>, selected: String, pick: (String) -> Unit) {
    val words = LocalWords.current
    val ink = LocalInk.current
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(22.dp)) {
        tabs.forEach { tab ->
            Column(Modifier.clickable(role = Role.Tab) { pick(tab) }.semantics { this.selected = tab == selected }.heightIn(min = 44.dp), verticalArrangement = Arrangement.Center) {
                Text(words.tr(tab), style = LocalInkType.current.item(18f), color = if (tab == selected) ink.ink else ink.inkSoft)
                Box(Modifier.padding(top = 2.dp).width(36.dp).height(6.dp)) { if (tab == selected) HandRule(seed = 33, color = ink.accent) }
            }
        }
    }
}

/** A choice drawn on a round paper disc, circled in vermilion when picked, its name under it. */
@Composable private fun RecipeEditorArtChoice(title: String, selected: Boolean, onClick: () -> Unit, artwork: @Composable () -> Unit) {
    val ink = LocalInk.current
    val circle by androidx.compose.animation.core.animateFloatAsState(if (selected) 1f else 0f, label = "choice")
    Column(Modifier.width(86.dp).clickable(role = Role.Button, onClick = onClick).semantics { this.selected = selected }.padding(vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(Modifier.size(74.dp), contentAlignment = Alignment.Center) {
            Box(Modifier.size(64.dp).background(ink.paperShade.copy(alpha = .8f), CircleShape))
            HandCircle(Modifier.matchParentSize(), circle, ink.accent, InkRandom.hash(title))
            Box(Modifier.size(48.dp, 60.dp), contentAlignment = Alignment.Center) { artwork() }
        }
        Text(title, textAlign = TextAlign.Center, style = LocalInkType.current.caption(14f), color = if (selected) ink.ink else ink.inkSoft, maxLines = 2)
    }
}
@Composable private fun RecipeEditorSwatch(colors: List<String>) {
    Column(Modifier.size(40.dp).clip(CircleShape)) { colors.reversed().forEach { hex -> Box(Modifier.fillMaxWidth().weight(1f).background(runCatching { Color(hex.toColorInt()) }.getOrDefault(Color.Gray))) } }
}
