package com.ziweiliu.xiaojiudan.ui.art

import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.foundation.Canvas
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.ziweiliu.xiaojiudan.core.Ingredient
import com.ziweiliu.xiaojiudan.core.VesselShape
import kotlin.math.min
import kotlin.random.Random

/** The cabinet's fifteen native vector package silhouettes share the ingredient catalogue. */
@Composable
fun BottleArtwork(ingredient: Ingredient, modifier: Modifier = Modifier) {
    val tint = remember(ingredient.color) { artColor(ingredient.color) }
    val ink = MaterialTheme.colorScheme.onSurface
    val paper = MaterialTheme.colorScheme.surface.mix(Color(0xFFFFF8E9), .75f)
    val labelPaint = remember { Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.create("serif", Typeface.BOLD); textAlign = Paint.Align.CENTER } }
    Canvas(modifier.artCanvasBounds(.6f).clearAndSetSemantics { }) {
        val drawingScale = min(size.width / 60, size.height / 105)
        withTransform({ translate((size.width - 60 * drawingScale) / 2, size.height - 103 * drawingScale); scale(drawingScale, drawingScale, Offset.Zero) }) {
            drawOval(Brush.radialGradient(listOf(ink.copy(alpha = .12f), Color.Transparent), Offset(30f, 98f), 19f), Offset(9f, 94f), Size(42f, 7f))
            paintIngredient(ingredient, tint, ink, paper, labelPaint)
        }
    }
}

/** Shared silhouettes for cabinet cards, the preparation shelf and the moving source. */
internal fun DrawScope.paintIngredient(ingredient: Ingredient, tint: Color, ink: Color, paper: Color, labelPaint: Paint, uncapped: Boolean = false) {
    when (ingredient.vessel.toString()) {
        "fruit" -> paintProduce(ingredient.id, tint, ink, paper)
        "leaf" -> paintHerb(ingredient.id, tint, ink, paper)
        "egg" -> {
            val egg = artPath { m(30, 43); c(17, 43, 10, 67, 12, 80); c(14, 101, 46, 101, 48, 80); c(50, 67, 43, 43, 30, 43); close() }
            paintContainer(egg, Color(0xFFE1C9A5), ink, paper, 12f, 48f)
        }
        "can" -> {
            val body = artPath { m(15, 39); q(30, 35, 45, 39); l(45, 91); q(44, 97, 30, 97); q(16, 97, 15, 91); close() }
            paintContainer(body, tint, ink, paper, 15f, 45f)
            drawOval(Color(0xFFD7D8D0), Offset(15f, 35f), Size(30f, 7f))
            drawOval(ink.copy(alpha = .5f), Offset(15f, 35f), Size(30f, 7f), style = Stroke(.6f))
            drawOval(ink.copy(alpha = .3f), Offset(26f, 37f), Size(8f, 3f), style = Stroke(.6f))
            if (uncapped) drawOval(ink.copy(alpha = .75f), Offset(26.5f, 37f), Size(7f, 3f))
            drawArc(paper.copy(alpha = .6f), 10f, 160f, false, Offset(16f, 89f), Size(28f, 6f), style = Stroke(.6f))
            paintLabel(ingredient.nameEn, tint, paper, ink, 19f, 57f, 22f, 21f, labelPaint)
        }
        "carton" -> {
            val body = artPath { m(14, 39); l(37, 39); l(47, 46); l(47, 94); l(14, 96); close() }
            paintContainer(body, tint, ink, paper, 14f, 47f)
            val roof = artPath { m(14, 39); l(23, 29); l(40, 29); l(47, 46); l(37, 39); close() }
            drawPath(roof, tint.mix(paper, .5f)); drawPath(roof, ink.copy(alpha = .6f), style = Stroke(.6f))
            drawLine(ink.copy(alpha = .35f), Offset(37f, 39f), Offset(37f, 94f), .6f)
            drawOval(if (uncapped) ink.copy(alpha = .65f) else paper, Offset(23f, 29f), Size(8f, 3.5f))
            if (uncapped) drawOval(paper, Offset(23f, 29f), Size(8f, 3.5f), style = Stroke(.55f))
            paintLabel(ingredient.nameEn, tint, paper, ink, 17f, 58f, 18f, 24f, labelPaint)
        }
        "jar" -> {
            val jar = artPath { m(15, 54); q(13, 58, 13, 65); l(13, 91); q(15, 99, 45, 95); q(48, 94, 47, 88); l(47, 65); q(47, 58, 45, 54); close() }
            paintContainer(jar, tint, ink, paper, 13f, 47f)
            if (uncapped) {
                drawOval(tint.mix(ink, .3f), Offset(15f, 52f), Size(30f, 4f))
                drawOval(paper, Offset(15f, 52f), Size(30f, 4f), style = Stroke(.6f))
            } else {
                drawRoundRect(Color(0xFF94886C), Offset(13f, 50f), Size(34f, 7f), CornerRadius(1.5f))
                repeat(10) { i -> drawLine(paper.copy(alpha = .35f), Offset(15 + i * 3f, 51f), Offset(15 + i * 3f, 56f), .5f) }
            }
            paintLabel(ingredient.nameEn, tint, paper, ink, 17f, 67f, 26f, 20f, labelPaint)
        }
        else -> paintBottle(ingredient, tint, ink, paper, labelPaint, uncapped)
    }
}

private data class BottleShape(val top: Float, val neck: Float, val shoulder: Float, val body: Float, val round: Float, val labelTop: Float, val labelHeight: Float)

private fun bottleShape(vessel: String): BottleShape = when (vessel) {
        "roundBottle" -> BottleShape(14f, 4.4f, 42f, 15.5f, 9f, 56f, 24f)
        "squareBottle" -> BottleShape(16f, 4.6f, 36f, 16f, 3f, 50f, 28f)
        "slimBottle" -> BottleShape(6f, 3.6f, 40f, 11f, 7f, 55f, 25f)
        "wineBottle" -> BottleShape(4f, 3.8f, 40f, 12.5f, 10f, 58f, 24f)
        "squatBottle" -> BottleShape(30f, 4.4f, 50f, 18f, 6f, 62f, 20f)
        "syrupBottle" -> BottleShape(34f, 3.6f, 52f, 12f, 6f, 64f, 18f)
        "smallBottle" -> BottleShape(34f, 4.8f, 50f, 11.5f, 5f, 60f, 20f)
        "dasher" -> BottleShape(46f, 3f, 60f, 9f, 5f, 68f, 18f)
        else -> BottleShape(8f, 4.2f, 36f, 13f, 6f, 52f, 26f)
}

/** Keep the moving source's outlet on the same actual opening used by its painter. */
internal fun ingredientOutlet(vessel: VesselShape): Offset = when (vessel) {
    VesselShape.can -> Offset(30f, 38.5f)
    VesselShape.carton -> Offset(27f, 30.75f)
    VesselShape.jar -> Offset(30f, 54f)
    else -> Offset(30f, bottleShape(vessel.name).top)
}

private fun DrawScope.paintBottle(ingredient: Ingredient, tint: Color, ink: Color, paper: Color, labelPaint: Paint, uncapped: Boolean) {
    val vessel = ingredient.vessel.toString()
    val shape = bottleShape(vessel)
    val (top, neck, shoulder, body, round, labelTop, labelHeight) = shape
    val bottle = artPath {
        m(30 - neck, top); l(30 - neck, shoulder - round * 1.4f)
        q(30 - body, shoulder - round * .6f, 30 - body, shoulder + round)
        l(30 - body, 95); q(30, 99, 30 + body, 95); l(30 + body, shoulder + round)
        q(30 + body, shoulder - round * .6f, 30 + neck, shoulder - round * 1.4f)
        l(30 + neck, top); close()
    }
    paintContainer(bottle, tint, ink, paper, 30 - body, 30 + body)
    // Liquid stops under the shoulder; the thin neck stays translucent.
    clipPath(bottle) {
        drawRect(paper.copy(alpha = .35f), Offset(0f, top), Size(60f, shoulder - top))
        drawLine(paper.copy(alpha = .64f), Offset(33 - body, shoulder + 6), Offset(33 - body, 89f), 1.2f, StrokeCap.Round)
        drawLine(paper.copy(alpha = .3f), Offset(27 + body, shoulder + 10), Offset(27 + body, 85f), .7f, StrokeCap.Round)
        drawOval(tint.copy(alpha = .4f), Offset(30 - body, shoulder - 1.5f), Size(body * 2, 3f))
    }
    if (uncapped) {
        drawOval(ink.copy(alpha = .6f), Offset(29.5f - neck, top - 1.8f), Size(neck * 2 + 1, 3.6f))
        drawOval(paper.copy(alpha = .75f), Offset(29.5f - neck, top - 1.8f), Size(neck * 2 + 1, 3.6f), style = Stroke(.55f))
    } else {
        val capColor = if (vessel == "wineBottle") tint.mix(ink, .45f) else Color(0xFF5A5147)
        drawRoundRect(Brush.horizontalGradient(listOf(capColor, capColor.mix(paper, .3f), capColor), 30 - neck, 30 + neck), Offset(29.4f - neck, top - 5), Size(neck * 2 + 1.2f, 7f), CornerRadius(.8f))
        drawLine(paper.copy(alpha = .5f), Offset(30 - neck, top - 4), Offset(30 + neck, top - 4), .5f)
        drawLine(ink.copy(alpha = .3f), Offset(30 - neck, top + 3), Offset(30 + neck, top + 3), .45f)
    }
    paintLabel(ingredient.nameEn, tint, paper, ink, 32.5f - body, labelTop, body * 2 - 5, labelHeight, labelPaint)
}

private fun DrawScope.paintContainer(path: Path, tint: Color, ink: Color, paper: Color, left: Float, right: Float) {
    drawPath(path, Brush.horizontalGradient(listOf(tint.mix(ink, .25f).copy(alpha = .9f), tint.mix(paper, .5f), tint.copy(alpha = .9f), tint.mix(ink, .19f)), left, right))
    clipPath(path) {
        val random = Random(tint.toArgb())
        repeat(55) {
            drawCircle(paper.copy(alpha = .06f + random.nextFloat() * .08f), .1f + random.nextFloat() * .45f, Offset(left + random.nextFloat() * (right - left), 20 + random.nextFloat() * 80))
        }
    }
    drawPath(path, ink.copy(alpha = .65f), style = Stroke(.65f, cap = StrokeCap.Round))
}

private fun DrawScope.paintLabel(name: String, tint: Color, paper: Color, ink: Color, x: Float, y: Float, width: Float, height: Float, labelPaint: Paint) {
    drawRoundRect(paper, Offset(x, y), Size(width, height), CornerRadius(.9f))
    drawRoundRect(ink.copy(alpha = .2f), Offset(x, y), Size(width, height), CornerRadius(.9f), style = Stroke(.35f))
    drawRect(tint.mix(ink, .2f), Offset(x, y + height * .65f), Size(width, height * .13f))
    val words = name.uppercase().split(' ').filter { it.isNotEmpty() }
    val title = words.firstOrNull().orEmpty().take(12)
    labelPaint.color = ink.copy(alpha = .85f).toArgb()
    labelPaint.textSize = min(4.6f, width / maxOf(1, title.length) * 1.5f)
    drawIntoCanvas { it.nativeCanvas.drawText(title, x + width / 2, y + height * .4f, labelPaint) }
    drawLine(ink.copy(alpha = .28f), Offset(x + width * .3f, y + height * .52f), Offset(x + width * .7f, y + height * .52f), .35f)
    drawLine(ink.copy(alpha = .2f), Offset(x + width * .35f, y + height * .88f), Offset(x + width * .65f, y + height * .88f), .3f)
}

private fun DrawScope.paintHerb(id: String, tint: Color, ink: Color, paper: Color) {
    val green = if (tint.green > tint.red) tint else Color(0xFF638B4E)
    for (stem in 0..2) {
        val base = Offset(25 + stem * 4f, 96f)
        val tip = Offset(15 + stem * 14f, 27 + stem % 2 * 8f)
        drawLine(green.mix(ink, .3f), base, tip, 1f, StrokeCap.Round)
        repeat(if (id.contains("rosemary")) 12 else 6) { i ->
            val ratio = (i + 1f) / if (id.contains("rosemary")) 14 else 8
            val start = base + (tip - base) * ratio
            val side = if ((i + stem) % 2 == 0) -1 else 1
            paintLeaf(start, start + Offset(side * (if (id.contains("rosemary")) 6f else 10f), -9f), if (id.contains("rosemary")) 1.5f else 5f, green, ink, paper)
        }
    }
}

internal fun DrawScope.paintProduce(id: String, tint: Color, ink: Color, paper: Color) {
    when {
        id.contains("pineapple") -> {
            val body = artPath { m(30, 42); c(10, 42, 8, 61, 10, 81); c(12, 101, 48, 101, 50, 81); c(52, 61, 50, 42, 30, 42); close() }
            paintContainer(body, Color(0xFFE0B64D), ink, paper, 10f, 50f)
            clipPath(body) {
                for (i in -4..5) {
                    drawLine(Color(0xFF9F8D42).copy(alpha = .7f), Offset(i * 10f, 42f), Offset(i * 10f + 40, 99f), .7f)
                    drawLine(Color(0xFF9F8D42).copy(alpha = .7f), Offset(i * 10f, 99f), Offset(i * 10f + 40, 42f), .7f)
                }
            }
            repeat(5) { i -> paintLeaf(Offset(30f, 47f), Offset(10 + i * 10f, 9f + i % 2 * 10), 3.5f, Color(0xFF5D8953), ink, paper) }
        }
        id.contains("cucumber") || id.contains("celery") -> {
            rotate(-12f, Offset(30f, 70f)) {
                val body = artPath { m(25, 28); c(12, 27, 15, 51, 17, 76); c(17, 103, 35, 102, 37, 83); c(40, 62, 42, 31, 25, 28); close() }
                paintContainer(body, Color(0xFF759452), ink, paper, 15f, 40f)
                drawPath(artPath { m(24, 34); c(21, 51, 23, 75, 26, 91) }, paper.copy(alpha = .45f), style = Stroke(1.3f))
            }
        }
        id.contains("strawberry") -> {
            val berry = artPath { m(11, 56); c(4, 73, 20, 91, 30, 98); c(43, 89, 57, 65, 47, 54); c(39, 45, 20, 47, 11, 56); close() }
            paintContainer(berry, Color(0xFFCC5960), ink, paper, 9f, 51f)
            clipPath(berry) { repeat(32) { i -> drawOval(Color(0xFFF5D395), Offset(12 + i % 6 * 7f, 56 + i / 6 * 7f), Size(1.2f, 2f)) } }
            repeat(5) { i -> paintLeaf(Offset(30f, 54f), Offset(9 + i * 10f, 43f + i % 2 * 7), 4f, Color(0xFF57874C), ink, paper) }
        }
        id.contains("grape") || id.contains("berries") || id.contains("cherry") -> {
            val fruit = if (id.contains("cherry")) Color(0xFFB44450) else tint
            repeat(if (id.contains("cherry")) 2 else 9) { i ->
                val center = if (id.contains("cherry")) Offset(18 + i * 23f, 82 - i * 8f) else Offset(17 + i % 3 * 13f, 61 + i / 3 * 13f)
                drawCircle(Brush.radialGradient(listOf(fruit.mix(paper, .3f), fruit, fruit.mix(ink, .2f)), center - Offset(3f, 3f), 13f), 10f, center)
                drawCircle(paper.copy(alpha = .55f), 1.2f, center - Offset(3f, 4f))
                if (id.contains("cherry")) drawPath(artPath { m(center.x, center.y - 10); q(25, 48, 33, 43) }, Color(0xFF65804A), style = Stroke(1f))
            }
            paintLeaf(Offset(30f, 54f), Offset(45f, 39f), 6f, Color(0xFF60834C), ink, paper)
        }
        else -> {
            val lemon = id.contains("lemon") || id.contains("lime")
            val body = if (lemon) artPath { m(8, 75); c(9, 55, 21, 49, 31, 52); c(44, 47, 54, 61, 52, 76); c(54, 89, 43, 98, 31, 96); c(18, 100, 5, 90, 8, 75); close() } else ellipse(30f, 75f, 23f, 22f)
            paintContainer(body, tint, ink, paper, 7f, 53f)
            val random = Random(id.hashCode())
            clipPath(body) { repeat(70) { drawCircle(ink.copy(alpha = .1f), .25f + random.nextFloat() * .25f, Offset(8 + random.nextFloat() * 44, 52 + random.nextFloat() * 44)) } }
            drawLine(Color(0xFF6B7544), Offset(30f, 54f), Offset(32f, 45f), 1.5f, StrokeCap.Round)
            paintLeaf(Offset(31f, 49f), Offset(47f, 43f), 5f, Color(0xFF638A4B), ink, paper)
            drawArc(paper.copy(alpha = .42f), 202f, 53f, false, Offset(13f, 58f), Size(34f, 31f), style = Stroke(1f, cap = StrokeCap.Round))
        }
    }
}
