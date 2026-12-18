package com.ziweiliu.xiaojiudan.ui.art

import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.drawscope.translate
import com.ziweiliu.xiaojiudan.ui.coast.fitPrint
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.ziweiliu.xiaojiudan.core.MenuDecoration
import com.ziweiliu.xiaojiudan.core.MenuDecorationKind
import com.ziweiliu.xiaojiudan.core.MenuPageLayout
import kotlin.math.min
import kotlin.random.Random

enum class MenuDecorationLayer { Background, Foreground }

/** Call within the page's existing coordinate transform when rendering a Bitmap or PDF canvas. */
internal fun DrawScope.paintMenuDecorations(page: MenuPageLayout, layer: MenuDecorationLayer, plates: Map<String, ImageBitmap>) {
    val ink = artColor(page.palette.ink); val gold = artColor(page.palette.gold)
    val background = setOf(MenuDecorationKind.print, MenuDecorationKind.goldFlecks, MenuDecorationKind.rule)
    clipRect(0f, 0f, page.width.toFloat(), page.height.toFloat()) {
        if (layer != MenuDecorationLayer.Foreground) page.allDecorations.filter { it.kind in background }.forEach { decoration ->
            val box = decoration.bounds
            if (box.width <= 0 || box.height <= 0) return@forEach
            val point = Offset(box.x.toFloat(), box.y.toFloat()); val bounds = Size(box.width.toFloat(), box.height.toFloat())
            when (decoration.kind) {
                MenuDecorationKind.print -> paintMenuObject(decoration, plates)
                MenuDecorationKind.goldFlecks -> {
                    val random = Random(decoration.seed.hashCode() xor 0x601D)
                    val side = if (decoration.seed.hashCode() and 1 == 0) 1 else -1
                    val center = point + Offset(bounds.width * (.5f + side * .36f), bounds.height * (.3f + random.nextFloat() * .32f))
                    val tint = page.entries.firstOrNull { it.entry.recipe.id == decoration.seed }?.entry?.recipe?.look?.colors?.firstOrNull()?.let { artColor(it) } ?: gold
                    repeat(9) { i -> drawCircle(if (i < 7) gold.copy(alpha = .75f) else tint.copy(alpha = .45f), .5f + random.nextFloat() * 1.4f, center + Offset(-12 + random.nextFloat() * 24, -18 + random.nextFloat() * 36)) }
                }
                MenuDecorationKind.rule -> {
                    val random = Random(decoration.seed.hashCode())
                    val flourish = decoration.seed.startsWith("flourish")
                    val line = artPath { m(point.x, point.y + bounds.height / 2); q(point.x + bounds.width * .5f, point.y + bounds.height / 2 + (random.nextFloat() - .5f) * if (flourish) .5f else 1.2f, point.x + bounds.width, point.y + bounds.height / 2) }
                    drawPath(line, (if (flourish) gold else ink.copy(alpha = .55f)), style = Stroke(if (flourish) .8f else .85f, cap = StrokeCap.Round))
                }
                else -> Unit
            }
        }
        if (layer != MenuDecorationLayer.Background) {
            page.allDecorations.filter { it.kind !in background && it.kind != MenuDecorationKind.sticker }.forEach { paintMenuObject(it, plates) }
            page.frames.forEach { frame ->
                val b = frame.bounds
                drawPath(notchedFrame(Rect(b.x.toFloat(), b.y.toFloat(), b.right.toFloat(), b.bottom.toFloat()), frame.notch.toFloat()), gold.copy(alpha = frame.opacity.toFloat().coerceIn(0f, 1f)), style = Stroke(frame.stroke.toFloat()))
            }
            page.allDecorations.filter { it.kind == MenuDecorationKind.sticker }.forEach { paintMenuObject(it, plates) }
        }
    }
}

internal fun MenuDecoration.plateKey() = if (kind == MenuDecorationKind.print) "print/$asset" else ingredient?.let { "bottle/" + it.shelfArt() } ?: asset?.let { "prop/$it" }

private fun DrawScope.paintMenuObject(decoration: MenuDecoration, plates: Map<String, ImageBitmap>) {
    val image = plates[decoration.plateKey()] ?: return
    val b = decoration.bounds
    if (listOf(b.x, b.y, b.width, b.height, decoration.rotation).any { !it.isFinite() } || b.width <= 0 || b.height <= 0) return
    val center = Offset((b.x + b.width / 2).toFloat(), (b.y + b.height / 2).toFloat())
    rotate(decoration.rotation.toFloat(), center) {
        translate(b.x.toFloat(), b.y.toFloat()) { fitPrint(image, Size(b.width.toFloat(), b.height.toFloat())) }
    }
}

private fun notchedFrame(rect: Rect, notch: Float): Path = artPath {
    val c = notch.coerceIn(0f, min(rect.width, rect.height) / 2)
    m(rect.left + c, rect.top); l(rect.right - c, rect.top)
    arcTo(Rect(rect.right - c, rect.top - c, rect.right + c, rect.top + c), 180f, -90f, false)
    l(rect.right, rect.bottom - c)
    arcTo(Rect(rect.right - c, rect.bottom - c, rect.right + c, rect.bottom + c), 270f, -90f, false)
    l(rect.left + c, rect.bottom)
    arcTo(Rect(rect.left - c, rect.bottom - c, rect.left + c, rect.bottom + c), 0f, -90f, false)
    l(rect.left, rect.top + c)
    arcTo(Rect(rect.left - c, rect.top - c, rect.left + c, rect.top + c), 90f, -90f, false); close()
}
