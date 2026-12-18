package com.ziweiliu.xiaojiudan.ui.art

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.ui.coast.fitPrint
import com.ziweiliu.xiaojiudan.ui.coast.rememberPrint

/** Front, back-left, back-right: centre as a share of the width, height and lift as shares of the height. */
private class StackSlot(val x: Float, val height: Float, val lift: Float)
private val slots = listOf(StackSlot(.5f, .94f, 0f), StackSlot(.29f, .76f, .07f), StackSlot(.71f, .76f, .07f))

@Composable
fun DrinkStack(recipes: List<Recipe>, modifier: Modifier = Modifier, flushLeading: Boolean = false) {
    val plates = recipes.take(slots.size).map { rememberPrint(it, small = true) }
    Canvas(modifier.clearAndSetSemantics { }) {
        val frames = slots.take(plates.size).map { slot ->
            val h = size.height * slot.height
            Rect(Offset(size.width * slot.x - h * .36f, size.height * (1 - slot.lift) - h), Size(h * .72f, h))
        }
        val shift = if (flushLeading) frames.minOfOrNull { it.left } ?: 0f else 0f
        for (i in frames.indices.reversed()) {
            val frame = frames[i]
            val plate = plates[i] ?: continue
            translate(frame.left - shift, frame.top) { fitPrint(plate, frame.size) }
        }
    }
}
