package com.ziweiliu.xiaojiudan.ui.art

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.dp
import kotlin.math.min
import kotlin.math.roundToInt

/** Honour exact parent rectangles. aspectRatio can fall back to requiredSize and escape a weight. */
internal fun Modifier.artCanvasBounds(ratio: Float): Modifier = layout { measurable, constraints ->
    val exactWidth = constraints.hasBoundedWidth && constraints.minWidth == constraints.maxWidth
    val exactHeight = constraints.hasBoundedHeight && constraints.minHeight == constraints.maxHeight
    val width: Int
    val height: Int
    when {
        exactWidth && exactHeight -> { width = constraints.maxWidth; height = constraints.maxHeight }
        exactWidth -> { width = constraints.maxWidth; height = constraints.constrainHeight((width / ratio).roundToInt()) }
        exactHeight -> { height = constraints.maxHeight; width = constraints.constrainWidth((height * ratio).roundToInt()) }
        else -> {
            val availableWidth = if (constraints.hasBoundedWidth) constraints.maxWidth else 100.dp.roundToPx()
            val idealHeight = (availableWidth / ratio).roundToInt()
            height = constraints.constrainHeight(if (constraints.hasBoundedHeight) min(idealHeight, constraints.maxHeight) else idealHeight)
            width = constraints.constrainWidth(min(availableWidth, (height * ratio).roundToInt()))
        }
    }
    val placeable = measurable.measure(Constraints.fixed(width, height))
    layout(width, height) { placeable.place(0, 0) }
}.clipToBounds()
