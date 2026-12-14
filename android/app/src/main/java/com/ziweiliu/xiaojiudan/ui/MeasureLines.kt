package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AddShoppingCart
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.ink.*

// Pieces of an ingredient line, shared by the recipe page, 备料 and the 跟着调 steps so all say the same thing the same way.

/** Have, stand-in, missing or skippable, as a tick or a ring. */
@Composable internal fun LineStatusMark(status: LineStatus, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    when (status) {
        is LineStatus.Have -> HandCheck(modifier, ink.ink)
        is LineStatus.Substitute -> HandCheck(modifier, ink.inkSoft)
        is LineStatus.Uncertain, LineStatus.Missing -> HandRing(modifier, ink.accent)
        LineStatus.OptionalMissing -> HandRing(modifier, ink.inkFaint)
    }
}

/** The note under an ingredient line: the stand-in and its trade-off, what to confirm, then the recipe's own note. */
internal fun LineMatch.detailNote(recipe: Recipe, catalog: Catalog, words: L10n): String? {
    fun name(id: String) = catalog[id]?.let(words::ingredientName) ?: id
    val parts = buildList {
        when (val s = status) {
            is LineStatus.Substitute -> add(words.tr("用{0}代替", name(s.owned)) + (s.note?.let { ": " + words.content(it) } ?: ""))
            is LineStatus.Uncertain -> add(words.tr("酒柜只记了{0}，请确认具体品类", name(s.owned)))
            else -> {}
        }
        item.note?.let { add(words.recipeContent(recipe, it)) }
    }
    return parts.takeIf { it.isNotEmpty() }?.joinToString(if (words.isChinese) "。" else " · ")
}

/** The amount column scales with the number of drinks. Notes belong to the original single serving. */
@Composable internal fun PerDrinkNote(servings: Int, hasNotes: () -> Boolean) {
    if (servings > 1 && hasNotes()) {
        Text(LocalWords.current.tr("表中是总量，备注按一杯计算。"), Modifier.padding(bottom = 8.dp),
            style = LocalInkType.current.caption(14f), color = LocalInk.current.inkSoft)
    }
}

/** A cart in a pen ring, then "✓ 已在清单" once it is there. */
@Composable fun ShoppingListButton(name: String, isOnList: Boolean, add: () -> Unit, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    if (isOnList) OnListMark(words.tr("已在清单"), modifier)
    else RingIconButton(words.tr("把{0}加入购物清单", name), Icons.Outlined.AddShoppingCart, add, modifier)
}

/**
 * One measure: an optional status mark, the name (in vermilion when it is missing), a dotted leader and the amount, then
 * any notes tucked under it. `hand` writes the amount's figures by hand, as on 备料 and the steps; `trailing` sits at the
 * end of the line (a cart, for instance).
 */
@Composable internal fun InkMeasureLine(name: String, amount: String, status: LineStatus?, optional: Boolean, notes: List<String>,
    modifier: Modifier = Modifier, hand: Boolean = false, nameSize: Float = 17f, nameColor: androidx.compose.ui.graphics.Color? = null,
    pulse: Float = 1f, trailing: @Composable () -> Unit = {}) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val missing = status == LineStatus.Missing
    Column(modifier) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            LeaderLine(Modifier.weight(1f).heightIn(min = 44.dp).padding(vertical = 7.dp).semantics(mergeDescendants = true) {
                contentDescription = listOfNotNull(name, amount, words.tr("可省略").takeIf { optional },
                    words.tr("家里没有").takeIf { missing }).joinToString(words.listSeparator)
            }, leading = {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    status?.let { LineStatusMark(it, Modifier.padding(top = (nameSize * .18f).dp).size(18.dp).scale(pulse)) }
                    Text(name, Modifier.alignByBaseline().weight(1f, fill = false), style = type.item(nameSize),
                        color = nameColor ?: if (missing) ink.accent else ink.ink)
                    if (optional) Text(words.tr("可省略"), Modifier.alignByBaseline(), style = type.caption(12f), color = ink.inkSoft)
                }
            }) { if (hand) HandAmount(amount, if (nameSize > 20) 30f else 24f) else Text(amount, style = type.body(16f), color = ink.ink, maxLines = 1, softWrap = false) }
            trailing()
        }
        notes.forEach {
            Text(it, Modifier.padding(start = if (status != null) 28.dp else 0.dp, bottom = 7.dp).offset(y = (-6).dp), style = type.caption(13f), color = ink.inkSoft)
        }
    }
}

private val handFigures = Regex("^\u2066?[0-9][0-9.,/½⅓⅔¼¾⅛ ]*")

/** "45 ml" with the figures written by hand and the unit set small, as iOS `Text(amounts:)`. Other scripts stay as they are. */
@Composable internal fun HandAmount(text: String, size: Float, modifier: Modifier = Modifier) {
    val ink = LocalInk.current
    val type = LocalInkType.current
    val figures = handFigures.find(text)?.value?.trimEnd()
    if (figures == null) { Text(text, modifier, style = type.body(size * .7f), color = ink.ink, maxLines = 1, softWrap = false); return }
    Text(buildAnnotatedString {
        withStyle(type.hand(size).toSpanStyle()) { append(figures) }
        withStyle(SpanStyle(fontFamily = type.bodyFamily, fontSize = type.caption(size * .55f).fontSize)) { append(text.removePrefix(figures)) }
    }, modifier, color = ink.ink, maxLines = 1, softWrap = false)
}
