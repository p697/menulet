package com.ziweiliu.xiaojiudan.ui.today

import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.showsEnglishEcho
import com.ziweiliu.xiaojiudan.ui.upTo

/** What a drink is called on its first page: the poster name, and the reader's own beside or under it. */
internal class DrinkNames(val poster: String, val serif: Boolean, val own: String?, val upright: Boolean) {
    companion object {
        /** `upright` where a short Chinese or Japanese name may run down the edge of the page. */
        @Composable fun of(recipe: Recipe, upright: Boolean): DrinkNames {
            val words = LocalWords.current
            val name = words.recipeName(recipe)
            val echo = recipe.nameEn.isNotEmpty() && words.showsEnglishEcho(recipe.nameEn, name)
            return DrinkNames(if (echo) recipe.nameEn else name, echo || words.language in InkType.latinLanguages, name.takeIf { echo },
                echo && upright && (words.isChinese || words.language == "ja") && name.length <= 9)
        }
    }
}

@Composable internal fun UprightName(name: String, modifier: Modifier = Modifier) {
    val style = LocalInkType.current.body(18f).copy(lineHeight = 21.sp)
    Column(modifier.clearAndSetSemantics { contentDescription = name }, verticalArrangement = Arrangement.spacedBy(3.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        name.forEach { Text("$it", style = style, color = LocalInk.current.ink) }
    }
}

/** A drink's name, set large: on one line while it fits, else on two that sit close together, as on a poster. */
@Composable internal fun PosterTitle(name: String, serif: Boolean) {
    val type = LocalInkType.current
    val density = LocalDensity.current
    val measurer = rememberTextMeasurer()
    // It is large already: past this it would only push the glass off the page.
    @Composable fun style(size: Float): TextStyle = (if (serif) type.numeral(size).copy(letterSpacing = (-.8).sp) else type.display(size * .7f)).upTo(1.25f)
    val styles = SIZES.associateWith { style(it) }
    BoxWithConstraints(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = name; heading() }) {
        val width = constraints.maxWidth
        val (lines, size) = remember(name, serif, width, type, density) {
            fun fits(text: String, size: Float) = measurer.measure(text, styles.getValue(size), softWrap = false, maxLines = 1, constraints = Constraints()).size.width <= width
            // Broken at the space nearest the middle.
            val parts = name.split(" ").filter(String::isNotEmpty)
            val halves = (1 until parts.size).map { listOf(parts.take(it).joinToString(" "), parts.drop(it).joinToString(" ")) }
                .minByOrNull { half -> half.maxOf(String::length) }
            listOf(54f, 46f).firstOrNull { fits(name, it) }?.let { listOf(name) to it }
                ?: halves?.let { half -> listOf(50f, 38f, 32f).firstOrNull { size -> half.all { fits(it, size) } }?.let { half to it } }
                ?: (listOf(name) to (listOf(38f, 32f, 27f, 23f).firstOrNull { fits(name, it) } ?: 23f))
        }
        Column { lines.forEach { Text(it, style = styles.getValue(size), color = LocalInk.current.ink, maxLines = if (lines.size == 1) 2 else 1, overflow = TextOverflow.Ellipsis) } }
    }
}

private val SIZES = listOf(54f, 50f, 46f, 38f, 32f, 27f, 23f)
