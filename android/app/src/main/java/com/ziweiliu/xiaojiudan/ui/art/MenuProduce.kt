package com.ziweiliu.xiaojiudan.ui.art

import androidx.compose.foundation.Canvas
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.semantics.clearAndSetSemantics
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/** Same saved asset names and 100-square table coordinates as ProduceIllustration on iOS. */
@Composable
fun MenuStickerArtwork(asset: String, modifier: Modifier = Modifier, seed: String = asset) {
    val ink = MaterialTheme.colorScheme.onSurface; val paper = MaterialTheme.colorScheme.surface
    Canvas(modifier.artCanvasBounds(1f).clearAndSetSemantics { }) {
        val fit = min(size.width, size.height) / 100
        withTransform({ translate((size.width - fit * 100) / 2, (size.height - fit * 100) / 2); scale(fit, fit, Offset.Zero) }) {
            paintMenuProduce(asset, seed.hashCode(), ink, paper)
        }
    }
}

internal fun DrawScope.paintMenuProduce(asset: String, seed: Int, ink: Color, paper: Color) {
    val white = Color(0xFFFFFCF3); val green = Color(0xFF528648)
    val random = Random(seed)
    fun shadow(width: Float = 64f) = drawOval(ink.copy(alpha = .09f), Offset(50 - width / 2, 85.6f), Size(width, 4.8f))
    fun fill(path: Path, color: Color) {
        val bounds = path.getBounds()
        drawPath(path, Brush.linearGradient(listOf(color.mix(white, .18f), color, color.mix(ink, .15f)), bounds.topLeft, bounds.bottomRight))
        drawPath(path, ink.copy(alpha = .52f), style = Stroke(.65f, cap = StrokeCap.Round))
    }
    fun leaf(from: Offset, to: Offset, width: Float = 4f) = paintLeaf(from, to, width, green, ink, white)
    fun blossom(center: Offset, radius: Float) {
        repeat(5) { i ->
            val a = i * PI * 2 / 5
            val point = center + Offset(cos(a).toFloat(), sin(a).toFloat()) * radius * .5f
            rotate(i * 72f, point) { fill(ellipse(point.x, point.y, radius * .5f, radius * .4f), Color(0xFFF4BFCB)) }
        }
        drawCircle(Color(0xFFD9667F), radius * .25f, center)
        repeat(6) { i -> val a = i * PI / 3; drawCircle(Color(0xFFE9C45A), .65f, center + Offset(cos(a).toFloat(), sin(a).toFloat()) * radius * .35f) }
    }
    fun cube(x: Float, y: Float, size: Float, ice: Boolean) {
        if (ice) {
            rotate((x.toInt() % 19 - 9).toFloat(), Offset(x, y)) {
                drawRoundRect(Color(0xFFCFE6EE).copy(alpha = .7f), Offset(x - size / 2, y - size), Size(size, size), CornerRadius(size * .2f))
                drawRoundRect(ink.copy(alpha = .4f), Offset(x - size / 2, y - size), Size(size, size), CornerRadius(size * .2f), style = Stroke(.6f))
                drawRoundRect(white.copy(alpha = .6f), Offset(x - size * .38f, y - size * .86f), Size(size * .62f, size * .6f), CornerRadius(size * .15f))
            }
        } else {
            val w = size * .62f; val h = size * .34f
            fill(artPath { m(x, y); l(x - w, y - h); l(x - w, y - h - size); l(x, y - size); close() }, Color(0xFFF2EEE4))
            fill(artPath { m(x, y); l(x + w, y - h); l(x + w, y - h - size); l(x, y - size); close() }, Color(0xFFDDD7CA))
            fill(artPath { m(x, y - size); l(x - w, y - h - size); l(x, y - 2 * h - size); l(x + w, y - h - size); close() }, white)
        }
    }
    when (asset) {
        "lime", "lemon", "orange", "grapefruit" -> {
            shadow(76f)
            val rind = artColor(when (asset) { "lime" -> "#5F9A2E"; "lemon" -> "#E9B92F"; "orange" -> "#E07B12"; else -> "#E8955A" })
            val flesh = artColor(when (asset) { "lime" -> "#B8D46A"; "lemon" -> "#F6DD72"; "orange" -> "#F6AE45"; else -> "#F49A84" })
            if (asset != "grapefruit") leaf(Offset(37f, 51f), Offset(49f, 39f), 5f)
            val whole = if (asset == "lemon") artPath { m(10, 70); c(22, 46, 49, 46, 62, 70); c(49, 94, 22, 94, 10, 70); close() } else ellipse(36f, 68.5f, 20f, 19.5f)
            fill(whole, rind)
            clipPath(whole) { repeat(18) { drawCircle(ink.copy(alpha = .17f), .4f, Offset(17 + random.nextFloat() * 39, 50 + random.nextFloat() * 36)) } }
            drawOval(white.copy(alpha = .55f), Offset(25f, 57f), Size(7f, 3f))
            rotate(-6f, Offset(64f, 72.5f)) {
                fill(ellipse(65.6f, 75.9f, 17f, 14.3f), rind.mix(ink, .12f))
                fill(ellipse(64f, 72.5f, 17f, 14.3f), rind)
                drawOval(white, Offset(48.5f, 59.5f), Size(31f, 26f))
                drawOval(flesh, Offset(50f, 61f), Size(28f, 23f))
                repeat(10) { i -> val a = i * PI / 5; drawLine(white.copy(alpha = .85f), Offset(64f, 72.5f), Offset(64 + cos(a).toFloat() * 14, 72.5f + sin(a).toFloat() * 11.5f), .7f) }
                drawCircle(white, 1.3f, Offset(64f, 72.5f))
            }
        }
        "pineapple", "cherry", "strawberry", "berries", "cucumber" -> {
            shadow()
            val tint = artColor(when (asset) { "pineapple" -> "#E0B64D"; "cherry", "strawberry" -> "#D23A3A"; "berries" -> "#4C5288"; else -> "#759452" })
            withTransform({ translate(23f, 0f); scale(.9f, .9f, Offset.Zero) }) { paintProduce(asset, tint, ink, paper) }
        }
        "olive" -> {
            shadow(76f)
            listOf(Offset(28f, 77f), Offset(49f, 70f), Offset(70f, 79f)).forEachIndexed { i, point ->
                rotate(-20 + i * 28f, point) {
                    fill(ellipse(point.x, point.y, 12f, 8f), Color(0xFF8C9849))
                    drawOval(Color(0xFFB25943), point + Offset(6f, -2f), Size(4f, 4f))
                    drawOval(white.copy(alpha = .5f), point + Offset(-5f, -4f), Size(6f, 2f))
                }
            }
            leaf(Offset(23f, 65f), Offset(43f, 47f), 4f)
        }
        "mint", "basil", "rosemary" -> {
            shadow(74f)
            val base = Offset(16f, 80f); val tip = Offset(87f, 41f)
            drawLine(Color(0xFF6B5A3A), base, tip, 1f, StrokeCap.Round)
            val count = if (asset == "rosemary") 16 else if (asset == "basil") 4 else 6
            repeat(count) { i ->
                val t = (i + 1f) / (count + 1); val node = base + (tip - base) * t
                for (side in listOf(-1, 1)) {
                    val reach = if (asset == "rosemary") 8f else if (asset == "basil") 20f else 15f
                    leaf(node, node + Offset(reach * .7f + side * reach * .4f, -reach * .4f + side * reach * .7f), if (asset == "rosemary") 1f else reach * .3f)
                }
            }
            leaf(tip - Offset(4f, -2f), tip + Offset(8f, -8f), if (asset == "rosemary") 1f else 3f)
        }
        "sugar", "ice" -> {
            shadow(); val ice = asset == "ice"
            cube(63f, 87f, 21f, ice); cube(37f, 88f, 22f, ice)
            if (ice) cube(52f, 68f, 19f, true) else repeat(8) { drawRect(white, Offset(19 + random.nextFloat() * 62, 85 + random.nextFloat() * 3), Size(1.2f, 1.2f)) }
        }
        "salt" -> {
            shadow(66f)
            fill(artPath { m(28, 74); c(38, 58, 60, 57, 72, 74); close() }, white)
            fill(artPath { m(24, 73); q(50, 82, 76, 73); c(75, 82, 68, 87, 60, 87.5); l(40, 87.5); c(32, 87, 25, 82, 24, 73); close() }, Color(0xFFF3F0E8))
            repeat(14) { drawCircle(ink.copy(alpha = .25f), .35f, Offset(38 + random.nextFloat() * 25, 65 + random.nextFloat() * 6)) }
        }
        "egg" -> {
            shadow(60f)
            rotate(-20f, Offset(40f, 67f)) { fill(artPath { m(40, 43); c(50, 43, 57, 55, 57, 69); c(57, 94, 23, 94, 23, 69); c(23, 55, 30, 43, 40, 43); close() }, Color(0xFFF3E6D0)) }
            fill(artPath { m(58, 79); l(62, 75); l(65, 79); l(69, 74); l(72, 79); l(76, 76); l(82, 78); c(82, 91, 58, 91, 58, 79); close() }, Color(0xFFF3E6D0))
        }
        "coffee" -> {
            shadow()
            listOf(Offset(38f, 74f), Offset(54f, 73f), Offset(68f, 74f), Offset(28f, 83f), Offset(44f, 84.5f), Offset(60f, 83f), Offset(75f, 84f)).forEach { p ->
                rotate(random.nextFloat() * 100 - 50, p) {
                    fill(ellipse(p.x, p.y, 7f, 4.8f), Color(0xFF5A3420))
                    drawPath(artPath { m(p.x - 5.4, p.y + .6); c(p.x - 2, p.y - 2.2, p.x + 2, p.y + 2.2, p.x + 5.4, p.y - .6) }, Color(0xFFC79A6B), style = Stroke(.6f))
                }
            }
        }
        "cinnamon" -> {
            shadow(72f)
            for (angle in listOf(13f, -19f)) rotate(angle, Offset(50f, 72f)) {
                drawRoundRect(Brush.verticalGradient(listOf(Color(0xFFB97A45), Color(0xFF9A5B2E), Color(0xFF6E3D1C)), 68f, 77f), Offset(14f, 68f), Size(72f, 9f), CornerRadius(2.5f))
                drawLine(Color(0xFF6E3D1C).copy(alpha = .6f), Offset(19f, 72f), Offset(78f, 72.4f), .6f)
                fill(ellipse(86f, 72.5f, 2.7f, 4.5f), Color(0xFFB97A45))
                drawArc(Color(0xFF6E3D1C), 15f, 285f, false, Offset(84.8f, 70f), Size(2.4f, 5f), style = Stroke(.55f))
            }
        }
        "flower" -> {
            shadow(72f)
            drawPath(artPath { m(12, 82); q(46, 78, 88, 36); m(40, 72); l(36, 60); m(62, 62); l(62, 48) }, Color(0xFF6B4A35), style = Stroke(1.5f, cap = StrokeCap.Round))
            leaf(Offset(28f, 78f), Offset(39f, 66f)); leaf(Offset(72f, 54f), Offset(63f, 44f))
            fill(ellipse(50f, 70f, 2.8f, 3.6f), Color(0xFFEFA7B7)); fill(ellipse(86f, 32f, 3f, 3.9f), Color(0xFFEFA7B7))
            blossom(Offset(36f, 58f), 9f); blossom(Offset(62f, 46f), 10f); blossom(Offset(78f, 40f), 7.5f)
        }
        "candle" -> {
            shadow(48f)
            drawCircle(Brush.radialGradient(listOf(Color(0xFFF9D86B).copy(alpha = .3f), Color.Transparent), Offset(50f, 22f), 20f), 20f, Offset(50f, 22f))
            fill(ellipse(50f, 83f, 22f, 5f), Color(0xFFC9A45C))
            fill(artPath { m(38, 36); l(38, 80); q(50, 84, 62, 80); l(62, 36); close() }, Color(0xFFF1E6CF))
            fill(ellipse(50f, 36f, 12f, 3f), Color(0xFFF8F0DE))
            drawLine(ink, Offset(50f, 36f), Offset(50.5f, 30f), .9f)
            fill(artPath { m(50.5, 11); c(57, 20, 56, 30, 50.5, 30); c(45, 30, 44, 20, 50.5, 11); close() }, Color(0xFFF2A541))
            drawOval(Color(0xFFFBE7A1), Offset(48.2f, 20f), Size(4.6f, 8f))
        }
        "vase" -> {
            shadow(40f)
            drawPath(artPath { m(50, 52); q(49, 32, 57, 18) }, green, style = Stroke(1.1f))
            leaf(Offset(51f, 36f), Offset(41f, 29f)); blossom(Offset(57f, 17f), 9f)
            fill(artPath { m(45, 48); l(45.5, 55); c(33, 62, 30, 84, 40, 88); l(60, 88); c(70, 84, 67, 62, 54.5, 55); l(55, 48); close() }, Color(0xFF5873A6))
            fill(ellipse(50f, 48f, 6.5f, 2f), Color(0xFF4A6496))
            drawPath(artPath { m(40, 66); q(38, 73, 41, 80) }, white.copy(alpha = .8f), style = Stroke(1.1f))
        }
    }
}
