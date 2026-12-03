package com.ziweiliu.xiaojiudan.ui.art

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** Rim fruit, inserted herbs and floating toppings have distinct, physical contact points. */
internal fun DrawScope.paintGarnishes(names: List<String>, g: GlassGeometry, surface: Float, ink: Color, white: Color) {
    var rimSlot = 0
    val inserted = setOf("mint", "basil", "coriander", "rosemary", "cinnamon", "celery", "umbrella")
    val floating = setOf("coffeeBeans", "nutmeg", "passionFruit", "flower", "jasmine")
    val picked = setOf("olive", "onion", "berries", "lychee", "grapes", "candiedGinger")
    names.sortedBy { if (it == "saltRim" || it == "sugarRim") 0 else if (it in inserted) 1 else 2 }.forEach { name ->
        if (name == "saltRim" || name == "sugarRim") {
            repeat(72) { index ->
                val angle = index * 2 * PI / 72
                val x = g.rim.x + cos(angle).toFloat() * g.radius
                val y = g.rim.y + sin(angle).toFloat() * g.rimDepth
                drawCircle(if (index % 3 == 0) ink.copy(alpha = .18f) else white, .36f + index % 3 * .13f, Offset(x, y))
            }
            return@forEach
        }
        val point = when (name) {
            in floating -> Offset(g.rim.x + if (name in listOf("flower", "jasmine")) g.radius * .2f else 0f, surface - 1)
            in picked -> g.rim
            "umbrella" -> Offset(g.rim.x - g.radius * .38f, g.rim.y + 4)
            in inserted -> Offset(g.rim.x + g.radius * if (names.contains("pineapple")) -.32f else .3f, g.rim.y + 1)
            else -> {
                val slots = floatArrayOf(.8f, -.8f, .25f, -.25f)
                Offset(g.rim.x + g.radius * slots[rimSlot++ % 4], g.rim.y)
            }
        }
        translate(point.x, point.y) { paintGarnish(name, ink, white) }
    }
}

private fun DrawScope.paintGarnish(name: String, ink: Color, white: Color) {
    val green = Color(0xFF55874D)
    val lime = Color(0xFF7DAB3B)
    val lemon = Color(0xFFE3BC3E)
    val orange = Color(0xFFE99435)
    when (name) {
        "lemonWheel", "limeWheel", "orangeWheel", "grapefruitSlice", "orangeSlice", "appleSlice", "cucumber", "lemonWedge", "limeWedge" -> {
            val tint = when (name) { "limeWheel", "limeWedge", "cucumber" -> lime; "orangeWheel", "orangeSlice" -> orange; "grapefruitSlice" -> Color(0xFFDD817B); "appleSlice" -> Color(0xFFB54843); else -> lemon }
            val wedge = name.endsWith("Wedge") || name.endsWith("Slice")
            rotate(if (name == "cucumber") 18f else -18f, Offset.Zero) {
                val shape = if (wedge) artPath { m(-8, -2); q(-1, -24, 10, -3); l(0, 1); close() } else ellipse(0f, -5.5f, 9.5f, 10.5f)
                drawPath(shape, tint)
                drawPath(shape, tint.mix(ink, .25f), style = Stroke(.5f))
                clipPath(shape) {
                    drawOval(white.mix(tint, .24f), Offset(-7.7f, -14.4f), Size(15.4f, 17.7f))
                    drawOval(tint.mix(white, .48f), Offset(-6.6f, -13.3f), Size(13.2f, 15.4f))
                    if (name == "cucumber" || name == "appleSlice") {
                        repeat(5) { i ->
                            val a = i * 2 * PI / 5
                            drawOval(white.copy(alpha = .9f), Offset(cos(a).toFloat() * 3 - .7f, -6 + sin(a).toFloat() * 4), Size(1.4f, 2.8f))
                        }
                    } else repeat(9) { i ->
                        val a = i * 2 * PI / 9
                        drawLine(white.copy(alpha = .82f), Offset(0f, -5.5f), Offset(cos(a).toFloat() * 6.5f, -5.5f + sin(a).toFloat() * 7.5f), .5f)
                    }
                }
                // A slit makes the fruit sit on the rim instead of hovering above it.
                drawLine(ink.copy(alpha = .24f), Offset(0f, -3f), Offset(0f, 2f), .45f)
            }
        }
        "lemonTwist", "limeTwist", "orangeTwist", "grapefruitTwist" -> {
            val tint = if (name == "limeTwist") lime else if (name == "orangeTwist") orange else if (name == "grapefruitTwist") Color(0xFFE8A07B) else lemon
            val peel = artPath { m(-7, -10); c(13, -17, 14, -3, 3, -3); c(-9, -3, -5, 8, 5, 7) }
            drawPath(peel, tint.mix(ink, .15f), style = Stroke(3.4f, cap = StrokeCap.Round))
            translate(-.4f, -.4f) { drawPath(peel, tint.mix(white, .3f), style = Stroke(2.2f, cap = StrokeCap.Round)) }
            drawPath(peel, white.copy(alpha = .55f), style = Stroke(.45f, cap = StrokeCap.Round))
        }
        "mint", "basil", "coriander", "rosemary" -> {
            drawLine(green.mix(ink, .3f), Offset(0f, 2f), Offset(2f, -24f), .65f, StrokeCap.Round)
            val needle = name == "rosemary"
            repeat(if (needle) 9 else 5) { i ->
                val y = -5f - i * if (needle) 2.1f else 4.2f
                val side = if (i % 2 == 0) -1 else 1
                val leafSize = if (needle) 5f else if (name == "basil") 9f else 7f
                paintLeaf(Offset(1f, y), Offset(side * leafSize, y - if (needle) 3 else 5), leafSize * if (needle) .13f else .4f, green, ink, white)
            }
        }
        "cherry" -> {
            val center = Offset(0f, -3f)
            drawCircle(Brush.radialGradient(listOf(Color(0xFFDF6270), Color(0xFF9D2B3B), Color(0xFF681E32)), center - Offset(2f, 2f), 8f), 5.5f, center)
            drawCircle(white.copy(alpha = .68f), .9f, center - Offset(1.6f, 2f))
            drawPath(artPath { m(0, -8); c(0, -14, 5, -18, 8, -16) }, green.mix(ink, .3f), style = Stroke(.7f, cap = StrokeCap.Round))
        }
        "olive", "onion", "lychee", "grapes", "berries", "candiedGinger" -> {
            drawLine(Color(0xFFB0946D), Offset(-18f, 4f), Offset(18f, -8f), .65f, StrokeCap.Round)
            val tint = when (name) { "olive" -> Color(0xFF879549); "onion" -> Color(0xFFE7DEC8); "lychee" -> Color(0xFFF0DAD8); "grapes" -> Color(0xFF85944C); "candiedGinger" -> Color(0xFFD4A34D); else -> Color(0xFF665D8E) }
            val count = if (name == "berries" || name == "grapes") 5 else 2
            repeat(count) { i ->
                val x = if (count > 2) (i % 3 - 1) * 5f else -5 + i * 10f
                val y = if (count > 2) (i / 3) * 4f - 4 else -2 - i * 3f
                drawOval(Brush.radialGradient(listOf(tint.mix(white, .35f), tint, tint.mix(ink, .2f)), Offset(x - 1, y - 1), 6f), Offset(x - 4, y - 3), Size(8f, 6f))
                if (name == "olive") drawCircle(Color(0xFFBA5D4D), 1.1f, Offset(x + 2, y))
                if (name == "lychee") repeat(7) { j -> drawCircle(white.copy(alpha = .5f), .4f, Offset(x - 3 + j, y + sin(j.toDouble()).toFloat())) }
            }
        }
        "coffeeBeans" -> repeat(3) { i ->
            rotate(-30f + i * 55, Offset(-5 + i * 5f, -1f)) {
                drawOval(Color(0xFF6A3F2E), Offset(-8 + i * 5f, -3f), Size(6f, 3.6f))
                drawPath(artPath { m(-7 + i * 5, -1.5); q(-5 + i * 5, -2.8, -3 + i * 5, -1.2) }, white.copy(alpha = .45f), style = Stroke(.4f))
            }
        }
        "nutmeg" -> repeat(30) { i ->
            val x = ((i * 17) % 29 - 14) * .75f
            val y = ((i * 11) % 9 - 4) * .35f
            drawCircle(Color(0xFF79533B).copy(alpha = .5f), .15f + i % 3 * .08f, Offset(x, y))
        }
        "umbrella" -> {
            drawLine(Color(0xFFB69B6A), Offset(1f, 5f), Offset(-7f, -27f), .65f, StrokeCap.Round)
            val canopy = artPath { m(-24, -15); q(-15, -22, -7, -27); q(5, -25, 13, -20); q(4, -21, 2, -17); q(-5, -19, -10, -15); q(-18, -17, -24, -15); close() }
            drawPath(canopy, Color(0xFFD96262))
            drawPath(canopy, ink.copy(alpha = .35f), style = Stroke(.45f))
            for (x in listOf(-24f, -10f, 2f, 13f)) drawLine(white.copy(alpha = .45f), Offset(-7f, -27f), Offset(x, if (x < 0) -15f else -19f), .35f)
        }
        "pineapple" -> {
            val fruit = artPath { m(-7, 0); l(-4, -21); q(7, -17, 11, -7); close() }
            drawPath(fruit, Color(0xFFF3C44F))
            drawPath(fruit, Color(0xFFBA8B37), style = Stroke(.6f))
            clipPath(fruit) {
                repeat(6) { i -> drawLine(Color(0xFFCF9F39).copy(alpha = .5f), Offset(-7f, -i * 4f), Offset(12f, -i * 4f - 8), .45f) }
            }
            repeat(3) { i -> paintLeaf(Offset(-3f, -18f), Offset(-10 + i * 7f, -29f + i % 2 * 4), 2f, green, ink, white) }
        }
        "strawberry" -> {
            val fruit = artPath { m(-7, -12); c(-12, -1, -1, 3, 1, 5); c(8, -2, 12, -14, 3, -15); q(-2, -17, -7, -12); close() }
            drawPath(fruit, Brush.linearGradient(listOf(Color(0xFFEE8A79), Color(0xFFB73F4C)), Offset(-8f, -12f), Offset(7f, 5f)))
            clipPath(fruit) { repeat(14) { i -> drawOval(Color(0xFFF1D392), Offset((i % 4 - 2) * 3f + 1, -12 + i / 4 * 4f), Size(.65f, 1.2f)) } }
            repeat(4) { i -> paintLeaf(Offset(0f, -13f), Offset(-8 + i * 5f, -17f - i % 2 * 4), 1.5f, green, ink, white) }
        }
        "flower", "jasmine" -> {
            val tint = if (name == "jasmine") Color(0xFFFAF3D9) else Color(0xFFD890B5)
            repeat(6) { i ->
                rotate(i * 60f, Offset.Zero) {
                    drawOval(tint, Offset(-2.4f, -7.6f), Size(4.8f, 7.8f))
                    drawLine(white.copy(alpha = .55f), Offset.Zero, Offset(0f, -6f), .35f)
                }
            }
            drawCircle(Color(0xFFD4AA48), 1.9f, Offset.Zero)
            drawCircle(white.copy(alpha = .6f), .6f, Offset(-.6f, -.6f))
        }
        "cinnamon" -> {
            rotate(-14f, Offset.Zero) {
                drawRoundRect(Brush.horizontalGradient(listOf(Color(0xFF8D5938), Color(0xFFC68A52), Color(0xFF85502F)), -2f, 2f), Offset(-2f, -24f), Size(4f, 27f), androidx.compose.ui.geometry.CornerRadius(1f))
                drawLine(Color(0xFF70452D), Offset(.3f, -23f), Offset(.3f, 2f), .5f)
                drawOval(Color(0xFF70452D), Offset(-2f, -24.6f), Size(4f, 1.5f), style = Stroke(.6f))
            }
        }
        "celery" -> {
            drawLine(Color(0xFFA8BA64), Offset(1f, 5f), Offset(-4f, -25f), 2.6f, StrokeCap.Round)
            drawLine(white.copy(alpha = .5f), Offset(.5f, 4f), Offset(-4.5f, -24f), .6f)
            repeat(3) { i -> paintLeaf(Offset(-3f, -20f), Offset(-10 + i * 5f, -30f), 2f, green, ink, white) }
        }
        "chili" -> {
            drawPath(artPath { m(-4, -17); c(7, -16, 6, -5, -5, 5); c(0, -6, -6, -8, -4, -17); close() }, Color(0xFFBE4438))
            drawPath(artPath { m(-3, -16); q(-3, -22, 2, -23) }, green, style = Stroke(1.1f))
            drawPath(artPath { m(-1, -13); q(3, -7, -3, 1) }, white.copy(alpha = .4f), style = Stroke(.65f))
        }
        "passionFruit" -> {
            drawOval(Color(0xFF7B4D57), Offset(-9f, -5f), Size(18f, 10f))
            drawOval(Color(0xFFF1D680), Offset(-7.5f, -4f), Size(15f, 8f))
            repeat(16) { i -> drawOval(Color(0xFF514C35), Offset((i % 5 - 2) * 2.7f, (i / 5 - 1) * 1.8f - .5f), Size(1.2f, .9f)) }
        }
    }
}

internal fun DrawScope.paintLeaf(from: Offset, to: Offset, width: Float, green: Color, ink: Color, white: Color) {
    val center = (from + to) / 2f
    val leaf = artPath { m(from.x, from.y); q(center.x - width, center.y - width * .3f, to.x, to.y); q(center.x + width, center.y + width * .3f, from.x, from.y); close() }
    drawPath(leaf, Brush.linearGradient(listOf(green.mix(white, .2f), green.mix(ink, .14f)), from, to))
    drawLine(white.copy(alpha = .38f), from, to, .3f)
}
