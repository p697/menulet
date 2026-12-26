package com.ziweiliu.xiaojiudan.ui.ink

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import com.ziweiliu.xiaojiudan.core.ChineseLineBreaks
import com.ziweiliu.xiaojiudan.ui.LocalWords

/**
 * A Chinese title whose lines end at punctuation where they can (iOS `BalancedText`): the first setting whose widest
 * unbreakable piece fits the width it is given. Other languages break where the system breaks them.
 */
@Composable
fun BalancedText(string: String, style: TextStyle, color: Color, modifier: Modifier = Modifier) {
    if (!LocalWords.current.isChinese) {
        Text(string, modifier, style = style, color = color)
        return
    }
    val settings = remember(string) { ChineseLineBreaks.settings(string) }
    val measurer = rememberTextMeasurer()
    BoxWithConstraints(modifier) {
        val limit = constraints.maxWidth
        val setting = settings.firstOrNull { setting -> setting.widest.all { measurer.measure(it, style, softWrap = false).size.width <= limit } }
        // The word joiners stay out of what TalkBack reads and tests match.
        Text(setting?.text ?: string, Modifier.clearAndSetSemantics { text = AnnotatedString(string) }, style = style, color = color)
    }
}
