package com.ziweiliu.xiaojiudan.ui.art

import androidx.compose.foundation.Canvas
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.ui.coast.LocalWatercolor
import com.ziweiliu.xiaojiudan.ui.coast.CoastPrint
import com.ziweiliu.xiaojiudan.ui.coast.fitPrint
import com.ziweiliu.xiaojiudan.ui.coast.rememberPrint

/** Front, back-left, back-right: centre as a share of the width, height and lift as shares of the height. */
private class StackSlot(val x: Float, val height: Float, val lift: Float)
private val slots = listOf(StackSlot(.5f, .94f, 0f), StackSlot(.29f, .76f, .07f), StackSlot(.71f, .76f, .07f))

/**
 * Up to three drinks standing together like a little still life, as iOS `MenuDrinkStack`: the first in front, two behind.
 * Lines the front glass hides are knocked out, so the group reads as one drawing. `flushLeading` moves the group left
 * until the outermost glass outline touches the leading edge, so it starts on the same line as the text under it.
 */
@Composable
fun DrinkStack(recipes: List<Recipe>, modifier: Modifier = Modifier, flushLeading: Boolean = false, watercolor: Boolean = LocalWatercolor.current) {
    val drinks = remember(recipes) {
        recipes.take(slots.size).map { recipe ->
            StackDrink(recipe, glassGeometry(recipe.glass.toString()), recipe.look.colors.map { artColor(it) }.ifEmpty { listOf(Color(0xFFE5C689)) },
                artGrain(recipe.id.hashCode()))
        }
    }
    val plates = drinks.associateWith { drink ->
        if (!watercolor && CoastPrint.supports(drink.recipe)) rememberPrint(drink.recipe, small = true) else null
    }
    val ink = MaterialTheme.colorScheme.onSurface
    val night = MaterialTheme.colorScheme.surface.luminance() < .2f
    Canvas(modifier.graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen).clearAndSetSemantics { }) {
        var placed = drinks.zip(slots) { drink, slot ->
            val height = size.height * slot.height
            val width = height * 100 / 140
            drink to Rect(Offset(size.width * slot.x - width / 2, size.height * (1 - slot.lift) - height), Size(width, height))
        }
        if (flushLeading) placed.mapNotNull { (drink, frame) -> drink.outlineLeft(frame) }.minOrNull()?.let { left ->
            val shift = density - left
            placed = placed.map { (drink, frame) -> drink to frame.translate(shift, 0f) }
        }
        val (front, frontFrame) = placed.firstOrNull() ?: return@Canvas
        placed.drop(1).forEach { (drink, frame) -> drink.draw(this, frame, ink, night, watercolor, plates[drink]) }
        if (plates[front] == null) front.knockOut(this, frontFrame)
        front.draw(this, frontFrame, ink, night, watercolor, plates[front])
    }
}

private class StackDrink(val recipe: Recipe, val glass: GlassGeometry, val colors: List<Color>, val grain: List<Grain>) {
    fun draw(scope: DrawScope, frame: Rect, ink: Color, night: Boolean, watercolor: Boolean, plate: ImageBitmap?) = with(scope) {
        translate(frame.left, frame.top) {
            if (plate != null) fitPrint(plate, frame.size, enlarged = true)
            else paintDrink(recipe, glass, colors, grain, 1f, watercolor, ink, night, canvasSize = frame.size)
        }
    }

    /** The left edge of the glass's ink outline. */
    fun outlineLeft(frame: Rect): Float? {
        val (origin, scale) = drinkPlacement(recipe, glass, frame.size) ?: return null
        return frame.left + origin.x + glass.outline.getBounds().left * scale
    }

    /** Erases everything already drawn where this glass stands: its outline, bowl and rim. */
    fun knockOut(scope: DrawScope, frame: Rect) = with(scope) {
        val (origin, scale) = drinkPlacement(recipe, glass, frame.size) ?: return@with
        withTransform({ translate(frame.left + origin.x, frame.top + origin.y); scale(scale, scale, Offset.Zero) }) {
            drawPath(glass.bowl, Color.Black, blendMode = BlendMode.DstOut)
            drawPath(glass.rimPath, Color.Black, blendMode = BlendMode.DstOut)
            val edge = Stroke(width = 5f, cap = StrokeCap.Round, join = StrokeJoin.Round)
            (listOf(glass.outline, glass.rimPath) + glass.stem + listOfNotNull(glass.handle)).forEach {
                drawPath(it, Color.Black, style = edge, blendMode = BlendMode.DstOut)
            }
        }
    }
}
