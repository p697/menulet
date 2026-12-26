package com.ziweiliu.xiaojiudan.ui

import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.text.drawText
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.*
import com.ziweiliu.xiaojiudan.ui.coast.fitPrint
import com.ziweiliu.xiaojiudan.ui.ink.PaperGrain
import com.ziweiliu.xiaojiudan.ui.paint.PaintShelf
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import kotlin.math.*

internal fun MenuPageLayout.paperMasks(): List<String> = when (template) {
    MenuPosterStyle.dusk -> listOf("menu-wash-0", "menu-wash-1", "menu-ridge-0", "menu-ridge-1", "menu-ripples")
    MenuPosterStyle.swatch -> listOf("menu-bloom-0", "menu-bloom-1")
    MenuPosterStyle.group -> listOf("menu-wash-0", "menu-bloom-0")
    MenuPosterStyle.poem -> listOf("menu-bloom-0")
    MenuPosterStyle.light -> listOf("menu-ray")
    else -> emptyList()
}

private val paper = Color(0xFFFAF6EB)
private val forest = Color(0xFF173A34)

private fun DrawScope.stamp(image: ImageBitmap?, tint: Color, x: Float, y: Float, w: Float, h: Float, opacity: Float = 1f, mode: BlendMode = BlendMode.SrcOver) {
    if (image == null || w <= 0f || h <= 0f) return
    drawImage(image, srcOffset = IntOffset.Zero, srcSize = IntSize(image.width, image.height),
        dstOffset = IntOffset(x.roundToInt(), y.roundToInt()), dstSize = IntSize(w.roundToInt(), h.roundToInt()),
        colorFilter = ColorFilter.tint(tint), alpha = opacity, blendMode = mode, filterQuality = FilterQuality.Medium)
}

private fun MenuEntryLayout.paint(): Color {
    val colors = entry.recipe.look.colors
    val base = artColor(colors.firstOrNull() ?: "#ADBFCB")
    val color = if (colors.size > 1) base.mix(artColor(colors.last()), .24f) else base
    return expandedInk(color)
}

private fun expandedInk(color: Color): Color {
    val high = maxOf(color.red, color.green, color.blue)
    val low = minOf(color.red, color.green, color.blue)
    val gain = when {
        color.luminance() < .56f -> 1.05f
        high - low > .09f -> 2.12f
        else -> return color.mix(if (color.green > color.red) Color(0xFF82ADC9) else Color(0xFFCEA14D), .67f)
    }
    fun stain(value: Float) = (1 - (1 - value) * gain).coerceIn(0f, 1f)
    return Color(stain(color.red), stain(color.green), stain(color.blue))
}

/** Rotate only the wet edge. The actual liquid layers keep the drink's vertical order.
 * A bounded layer is needed because SrcIn must not see the opaque paper under the mask. */
private fun DrawScope.wetStamp(
    mask: ImageBitmap?, layers: List<Color>, cx: Float, cy: Float, w: Float, h: Float, angle: Float,
    alpha: Float, blend: BlendMode,
) {
    if (mask == null || w <= 0f || h <= 0f) return
    val center = Offset(cx, cy)
    val x = cx - w * .5f; val y = cy - h * .5f
    if (layers.size == 1) {
        rotate(angle, center) { stamp(mask, layers.first(), x, y, w, h, alpha, blend) }
        return
    }
    val box = if (angle == 0f) Rect(x - 1, y - 1, x + w + 1, y + h + 1) else Rect(center, hypot(w, h) * .5f + 1)
    val brush = Brush.verticalGradient(layers, cy - h * .38f, cy + h * .38f)
    clipRect(box.left, box.top, box.right, box.bottom) {
        drawContext.canvas.withSaveLayer(box, Paint().apply { this.alpha = alpha; blendMode = blend }) {
            rotate(angle, center) { stamp(mask, Color.White, x, y, w, h) }
            drawRect(brush, box.topLeft, box.size, blendMode = BlendMode.SrcIn)
        }
    }
}

private fun Color.lettering() = if (luminance() > .25f) Color(0xFF152E2A) else Color(0xFFFFFCF0)

internal fun DrawScope.paintPrint(page: PreparedMenuPage, plates: Map<String, ImageBitmap>) {
    val layout = page.layout
    val w = layout.width.toFloat(); val h = layout.height.toFloat()
    val style = layout.template
    val cells = layout.entries
    val detailed = layout.detailedPrint
    val pageColor = artColor(layout.palette.paper)
    val ink = if (layout.palette.dark) paper else forest
    val inks = mutableMapOf<MenuTextLayout, Color>()
    drawRect(pageColor, size = Size(w, h))
    clipRect(0f, 0f, w, h) {
        if (style == MenuPosterStyle.group && !detailed) {
            val wall = cells.minBy { it.paint().luminance() }.paint().mix(Color(0xFF805B3C), .71f)
            val top = layout.contentBounds.y.toFloat()
            translate(top = top) {
                stamp(plates["menu-wash-0"], wall, -115f, -214f, 670f, 534f, .97f)
                drawRect(Brush.verticalGradient(listOf(wall.copy(alpha = .31f), Color(0x24FAC275), Color.Transparent), 176f, 609f),
                    size = Size(w, 609f))
                repeat(3) { index ->
                    val x = 41f + 177 * index
                    val window = artPath { m(x, 0); l(x + 81, 0); l(x - 380, 305); l(x - 465, 305); close() }
                    drawPath(window, Color(0x28FFDC99))
                }
            }
        }
        if (style == MenuPosterStyle.group) {
            // All shadows lie on the table, under every glass. Leave room for the names below.
            cells.forEach { cell ->
                val art = cell.illustration
                val width = art.width.toFloat()
                val base = art.bottom.toFloat()
                val cx = art.x.toFloat() + width / 2
                val length = min(258f, width * 1.58f)
                rotate(8f, Offset(cx, base)) {
                    stamp(plates["menu-bloom-0"], cell.paint().mix(forest, .35f), cx - length * .25f,
                        base - 18, length, 36f, .45f)
                }
            }
        }
        cells.forEachIndexed { i, cell ->
            val b = cell.bounds; val art = cell.illustration
            val x = art.x.toFloat(); val y = art.y.toFloat()
            val width = art.width.toFloat(); val height = art.height.toFloat()
            val cx = x + width / 2; val cy = y + height / 2
            val tone = cell.paint()
            val even = i % 2
            var renderPlate = false
            when (style) {
                MenuPosterStyle.dusk -> {
                    val fieldWidth = if (detailed) width + 12 else w + 62
                    val fieldHeight = b.height.toFloat() * 1.52f
                    stamp(plates["menu-wash-$even"], tone, if (detailed) 0f else -31f, b.y.toFloat() - fieldHeight * .26f,
                        fieldWidth, fieldHeight, if (detailed) .6f else 1f)
                    if (!detailed) {
                        val seam = min(282f, 1100f / cells.size)
                        val start = b.y.toFloat()
                        val multiply = if (layout.palette.dark) BlendMode.SrcOver else BlendMode.Multiply
                        scale(-1f, 1f, Offset(w / 2, start)) {
                            stamp(plates["menu-wash-${1-even}"], tone, -24f, start - fieldHeight * .25f,
                                w + 48, fieldHeight, .42f, multiply)
                        }
                        if (i > 0) stamp(plates["menu-ridge-$even"], tone, 0f, start - .43f * seam,
                            w, seam, .47f, multiply)
                        if (i == cells.lastIndex) {
                            val line = if (i == 0) start + 529f else start
                            stamp(plates["menu-ripples"], paper, 0f, line - 21, w, 126f, .78f)
                            stamp(plates["menu-wash-1"], paper, 268f, line - 22, 205f, 35f, .44f)
                        }
                        cell.texts.forEach { inks[it] = tone.lettering() }
                    }
                    renderPlate = detailed
                }
                MenuPosterStyle.swatch -> {
                    val d = min(width, height)
                    val seed = cell.entry.recipe.id.hashCode().mod(317)
                    val layers = cell.entry.recipe.look.colors.asReversed()
                        .map { expandedInk(artColor(it)) }.ifEmpty { listOf(tone) }
                    val blend = if (layout.palette.dark) BlendMode.SrcOver else BlendMode.Multiply
                    wetStamp(plates["menu-bloom-$even"], layers, cx, cy, d * 1.05f, d * .97f,
                        (seed % 180).toFloat(), .99f, blend)
                    wetStamp(plates["menu-bloom-${1 - even}"], layers, cx + d * .055f, cy + d * .13f,
                        d * .83f, d * .64f, 0f, .47f, blend)
                    repeat(4) { k ->
                        val a = (seed + 13 * k) * .1f
                        val r = d * (.46f + k * .024f)
                        val side = if (k == 1) 6f else k + 2f
                        stamp(plates["menu-bloom-1"], tone, cx + r * cos(a), cy + r * sin(a), side, side)
                    }
                }
                MenuPosterStyle.cut -> {
                    val backing = listOf(Color(0xFF0F494D), Color(0xFF557C96), Color(0xFFBD3A2C),
                        Color(0xFFDAA446), Color(0xFF1F343D), Color(0xFF728566))[i % 6].mix(tone, .09f)
                    if (!detailed) {
                        drawRect(backing, Offset(b.x.toFloat() + 1, b.y.toFloat() + 1), Size(b.width.toFloat() - 2, b.height.toFloat() - 2))
                        cell.texts.forEach { inks[it] = backing.lettering() }
                    }
                    plates[cell.entry.id]?.let { plate ->
                        clipRect(x, y, x + width, y + height) {
                            scale(if (detailed) 1f else if (i == 0) 1.34f else 1.21f, Offset(cx, y)) {
                                translate(x, y) { fitPrint(plate, Size(width, height)) }
                            }
                        }
                    }
                }
                MenuPosterStyle.poem -> {
                    if (width > 0) {
                        stamp(plates["menu-bloom-0"], tone, x + width * .71f, y + height * .81f, 32f, 32f)
                        renderPlate = true
                    }
                }
                MenuPosterStyle.group, MenuPosterStyle.light -> {
                    val base = y + height
                    if (style == MenuPosterStyle.light) {
                        val ray = cell.ray ?: MenuRay(-4.0, 38.0)
                        val length = ray.length.toFloat()
                        val span = min(122f, width * 1.19f)
                        val layers = cell.entry.recipe.look.colors.asReversed()
                            .map { expandedInk(artColor(it)) }.ifEmpty { listOf(tone) }
                        rotate(ray.angle.toFloat(), Offset(cx, base)) {
                            wetStamp(plates["menu-ray"], layers, cx, base - 4 + length * .5f, span, length,
                                0f, if (layout.palette.dark) .29f else .86f, BlendMode.SrcOver)
                            // Pigment pools on the far edge of the stroke, leaving the name readable.
                            stamp(plates["menu-ray"], tone.mix(forest, .18f), cx + span * .16f, base - 2,
                                span * .28f, length - 3, if (layout.palette.dark) .16f else .42f,
                                if (layout.palette.dark) BlendMode.SrcOver else BlendMode.Multiply)
                        }
                    }
                    renderPlate = true
                }
                else -> Unit
            }
            if (renderPlate) plates[cell.entry.id]?.let { plate ->
                val recipe = cell.entry.recipe
                val cut = if (!detailed && CoastArt.original(recipe) != null) PaintShelf.silhouette(recipe.id) else null
                if (cut != null) {
                    val side = min(100 * width / (cut.right - cut.left), 100 * height / (cut.foot - cut.top)).toFloat()
                    val center = ((cut.left + cut.right) / 200).toFloat()
                    translate(cx - side * center, y + height - side * (cut.foot / 100).toFloat()) {
                        fitPrint(plate, Size(side, side))
                    }
                } else translate(x, y) { fitPrint(plate, Size(width, height)) }
            }
        }
        drawRect(PaperGrain.brush(layout.palette.dark, 1f), size = Size(w, h),
            alpha = .19f, blendMode = if (layout.palette.dark) BlendMode.Screen else BlendMode.Multiply)
        page.text.forEach { (text, measured) ->
            val color = inks[text] ?: if (text.ink == MenuInk.soft) artColor(layout.palette.soft) else ink
            if (text.rotation == 0.0) {
                drawText(measured, color = color, topLeft = Offset(text.bounds.x.toFloat(), text.bounds.y.toFloat()))
            } else {
                val center = Offset((text.bounds.x + text.bounds.width / 2).toFloat(),
                    (text.bounds.y + text.bounds.height / 2).toFloat())
                rotate(text.rotation.toFloat(), center) {
                    drawText(measured, color = color, topLeft = center - Offset(measured.size.width / 2f, measured.size.height / 2f))
                }
            }
        }
        paintMenuDecorations(layout, MenuDecorationLayer.Foreground, plates)
    }
}
