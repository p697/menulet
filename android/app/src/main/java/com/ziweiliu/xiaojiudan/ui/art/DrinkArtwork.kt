package com.ziweiliu.xiaojiudan.ui.art

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.ziweiliu.xiaojiudan.core.Recipe
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/** Recipe-driven vector artwork. Static cards have no frame clock; detail animation finishes once. */
@Composable
fun DrinkArtwork(recipe: Recipe, modifier: Modifier = Modifier, animated: Boolean = false, watercolor: Boolean = true) {
    val geometry = remember(recipe.glass) { glassGeometry(recipe.glass.toString()) }
    val pigments = remember(recipe.look.colors) { recipe.look.colors.map { artColor(it) }.ifEmpty { listOf(Color(0xFFE5C689)) } }
    val grain = remember(recipe.id) { artGrain(recipe.id.hashCode()) }
    val pour = remember(recipe.id) { Animatable(if (animated) 0f else 1f) }
    val ink = MaterialTheme.colorScheme.onSurface
    val night = MaterialTheme.colorScheme.surface.luminance() < .2f
    LaunchedEffect(recipe.id, animated) {
        if (animated) {
            pour.snapTo(0f)
            pour.animateTo(1f, tween(1050, delayMillis = 120, easing = FastOutSlowInEasing))
        } else pour.snapTo(1f)
    }
    Canvas(modifier.artCanvasBounds(100f / 145f).clearAndSetSemantics { }) {
        paintDrink(recipe, geometry, pigments, grain, pour.value, watercolor, ink, night)
    }
}

internal data class Grain(val center: Offset, val radius: Float, val alpha: Float)
internal fun artGrain(seed: Int): List<Grain> {
    val random = Random(seed)
    return List(120) { Grain(Offset(random.nextFloat() * 100, random.nextFloat() * 145), .15f + random.nextFloat() * 1.1f, .035f + random.nextFloat() * .055f) }
}

/** Where the 100 × 140 glass design space lands in `canvasSize`, leaving headroom for garnish and steam. */
internal fun drinkPlacement(recipe: Recipe, g: GlassGeometry, canvasSize: Size, reserveGarnishHeadroom: Boolean = true): Pair<Offset, Float>? {
    val look = recipe.look
    val accessoryTop = if (recipe.garnish.isNotEmpty() || look.straw || look.foamRise > 0) g.rim.y - 34f - look.foamRise.toFloat() else 0f
    val steamTop = if (recipe.ice.toString() == "hot") g.bottom - (g.bottom - g.rim.y) * look.fill.toFloat() - 29f else 0f
    val topExtra = if (reserveGarnishHeadroom) min(0f, min(accessoryTop, steamTop)) else 0f
    val scale = min(canvasSize.width / 100, canvasSize.height / (140 - topExtra))
    if (scale <= 0f) return null
    return Offset((canvasSize.width - 100 * scale) / 2, (canvasSize.height - (140 - topExtra) * scale) / 2 - topExtra * scale) to scale
}

internal fun DrawScope.paintDrink(recipe: Recipe, g: GlassGeometry, colors: List<Color>, grain: List<Grain>, pour: Float, watercolor: Boolean, ink: Color, night: Boolean, canvasSize: Size = size, drawGarnish: Boolean = true, drawIce: Boolean = true, reserveGarnishHeadroom: Boolean = true, layerWeights: List<Double>? = recipe.look.layerWeights, revealInterior: Boolean = false,
    contactShadow: Boolean = true, liquid: (DrawScope.() -> Unit)? = null, ice: (DrawScope.() -> Unit)? = null) {
    val look = recipe.look
    val (origin, scale) = drinkPlacement(recipe, g, canvasSize, reserveGarnishHeadroom) ?: return
    withTransform({
        translate(origin.x, origin.y)
        scale(scale, scale, Offset.Zero)
    }) {
        val signature = colors.first()
        val white = if (night) Color(0xFFEAE3D2) else Color(0xFFFFFEF8)
        val glassInk = ink.copy(alpha = if (watercolor) .58f else .84f)
        val strength = (.45f + look.opacity.toFloat() * .5f).coerceIn(.35f, .97f)
        val fill = look.fill.toFloat().coerceIn(.05f, 1f) * pour
        val hiddenInterior = g.opaque && !revealInterior
        val surface = if (hiddenInterior) g.rim.y else g.bottom - (g.bottom - g.rim.y) * fill
        val extent = g.widthAt(surface.coerceAtMost(g.bottom - .4f))
        val radius = if (hiddenInterior) g.radius - 1 else ((extent.second - extent.first) / 2 - .6f).coerceAtLeast(.4f)
        val center = if (hiddenInterior) g.rim.x else (extent.first + extent.second) / 2
        val depth = min(g.rimDepth, radius * .16f)
        val bands = if (look.layered) liquidBands(colors.size, layerWeights, surface, g.bottom) else emptyList()
        val liquidTop = colors[bands.lastOrNull()?.index ?: colors.lastIndex]

        if (contactShadow) paintDrinkShadow(ink, signature, night)

        g.handle?.let { handle ->
            drawPath(handle, glassInk, style = Stroke(if (g.opaque) 2.4f else 2.1f, cap = StrokeCap.Round))
            translate(-.6f, -.3f) { drawPath(handle, white.copy(alpha = .65f), style = Stroke(.7f, cap = StrokeCap.Round)) }
        }
        if (g.opaque) {
            val body = g.outline.closed()
            val tint = requireNotNull(g.bodyColor)
            drawPath(body, Brush.horizontalGradient(listOf(tint.mix(Color.Black, .25f), tint.mix(white, .3f), tint, tint.mix(Color.Black, .19f)).map { if (revealInterior) it.copy(alpha = .15f) else it }, 15f, 82f))
            if (watercolor) clipPath(body) { grain.forEach { drawCircle(white.copy(alpha = it.alpha * if (revealInterior) .15f else 1f), it.radius, it.center) } }
        } else {
            drawPath(g.outline.closed(), Brush.horizontalGradient(listOf(Color(0xFF9FC2CB).copy(alpha = .15f), white.copy(alpha = .12f), Color.Transparent, Color(0xFF779AA9).copy(alpha = .14f)), 10f, 88f))
            g.stem.forEach { drawPath(it, Color(0xFF9DAFB4).copy(alpha = .24f), style = Stroke(1.9f, cap = StrokeCap.Round)) }
        }

        if (liquid != null) {
            liquid()
            ice?.invoke(this)
        } else if (pour <= .005f) ice?.invoke(this)
        else {
            clipPath(g.bowl) {
                clipRect(top = surface, bottom = 142f) {
                    if (look.layered && colors.size > 1) {
                        bands.forEachIndexed { position, band ->
                            val color = colors[band.index]
                            drawRect(color.copy(alpha = strength), Offset(0f, band.top), Size(100f, band.bottom - band.top + .3f))
                            if (position > 0) {
                                val sides = g.widthAt(band.bottom)
                                val boundaryDepth = min(g.rimDepth, (sides.second - sides.first) * .08f)
                                drawOval(color.mix(white, .2f).copy(alpha = .42f), Offset(sides.first, band.bottom - boundaryDepth), Size(sides.second - sides.first, boundaryDepth * 2))
                            }
                        }
                    } else {
                        val stops = if (colors.size == 1) listOf(colors[0].mix(white, .12f), colors[0], colors[0].mix(Color.Black, .1f)) else colors.reversed()
                        drawRect(Brush.verticalGradient(stops.map { it.copy(alpha = strength) }, surface, g.bottom), Offset(0f, surface), Size(100f, g.bottom - surface + 6))
                    }
                    // Glaze gathers at the walls; the narrow light column reads as transmitted light.
                    drawRect(Brush.horizontalGradient(0f to ink.copy(alpha = .14f), .24f to Color.Transparent, .36f to white.copy(alpha = .23f), .53f to Color.Transparent, 1f to ink.copy(alpha = .2f), startX = extent.first, endX = extent.second), Offset(0f, surface), Size(100f, 145f - surface))
                    if (watercolor) grain.forEach { drawCircle(white.copy(alpha = it.alpha), it.radius, it.center) }
                }
                if (!hiddenInterior) {
                    if (drawIce && ice == null) paintIce(recipe.ice.toString(), g, surface, white, ink, signature, pour)
                    if (look.bubbles) paintBubbles(g, surface, grain, white)
                }
            }
            drawOval(liquidTop.mix(white, .28f).copy(alpha = strength), Offset(center - radius, surface - depth), Size(radius * 2, depth * 2))
            drawOval(liquidTop.mix(ink, .25f).copy(alpha = .3f), Offset(center - radius, surface - depth), Size(radius * 2, depth * 2), style = Stroke(.38f))
            // The film's own ice lies over the surface, as on iOS.
            ice?.invoke(this)
            if (drawIce && hiddenInterior && recipe.ice.toString() !in listOf("none", "hot")) {
                clipPath(ellipse(center, surface - .9f, radius - 1, depth + 2)) {
                    paintIce("crushed", g, surface - 2, white, ink, signature, pour)
                }
            }
            if (look.foam && pour > .6f) paintFoam(g, surface, radius, center, look.foamRise.toFloat(), white, ink, grain, pour)
            if (look.bubbles) {
                for (i in 0..8) {
                    val x = center - radius * .8f + radius * 1.6f * i / 8
                    drawCircle(white.copy(alpha = .7f), .35f + i % 3 * .13f, Offset(x, surface + sin(i * 2.1).toFloat() * depth * .5f))
                }
            }
        }

        if (recipe.glass.toString() == "rocks") {
            clipPath(g.bowl) {
                clipRect(top = g.bottom - 28) {
                    for (x in -20..100 step 9) {
                        drawLine(white.copy(alpha = .28f), Offset(x.toFloat(), g.bottom - 28), Offset(x + 32f, g.bottom + 7), .35f)
                        drawLine(ink.copy(alpha = .09f), Offset(x.toFloat(), g.bottom + 7), Offset(x + 32f, g.bottom - 28), .35f)
                    }
                }
            }
        }
        drawPath(g.outline, glassInk, style = Stroke(if (watercolor) .72f else 1f, cap = StrokeCap.Round))
        g.stem.forEach { drawPath(it, glassInk.copy(alpha = glassInk.alpha * .8f), style = Stroke(.65f, cap = StrokeCap.Round)) }
        g.details.forEach { drawPath(it, ink.copy(alpha = .3f), style = Stroke(.55f, cap = StrokeCap.Round)) }
        drawPath(g.rimPath, glassInk.copy(alpha = .58f), style = Stroke(.6f))
        // Front rim and wall reflections remain above ice and liquid.
        drawArc(white.copy(alpha = .8f), 5f, 164f, false, Offset(g.rim.x - g.radius, g.rim.y - g.rimDepth), Size(g.radius * 2, g.rimDepth * 2), style = Stroke(.85f, cap = StrokeCap.Round))
        if (!g.opaque) clipPath(g.bowl) {
            val y1 = g.rim.y + 7
            val y2 = min(g.bottom - 8, y1 + (g.bottom - g.rim.y) * .56f)
            if (y2 > y1) {
                val p1 = g.widthAt(y1).first + 3
                val p2 = g.widthAt(y2).first + 3
                drawPath(artPath { m(p1, y1); q((p1 + p2) / 2 - 2, (y1 + y2) / 2, p2, y2) }, white.copy(alpha = .8f), style = Stroke(1.5f, cap = StrokeCap.Round))
            }
        }
        if (drawGarnish && pour > .86f) {
            val garnishProgress = ((pour - .86f) / .14f).coerceIn(0f, 1f)
            translate(0f, (1 - garnishProgress) * -9f) {
                if (look.straw) paintStraw(g, look.foamRise.toFloat(), ink, white)
                paintGarnishes(recipe.garnish.map { it.toString() }, g, surface, ink, white)
            }
        }
        if (recipe.ice.toString() == "hot" && pour > .8f) {
            for (i in -1..1) {
                val x = center + i * 7
                drawPath(artPath { m(x, surface - 5); c(x + 5, surface - 12, x - 5, surface - 19, x + 1, surface - 26) }, ink.copy(alpha = .18f), style = Stroke(.7f, cap = StrokeCap.Round))
            }
        }
    }
}

/** A soft contact shadow and a coloured caustic anchor every cup to the same baseline (100 × 140 space). */
internal fun DrawScope.paintDrinkShadow(ink: Color, signature: Color, night: Boolean) {
    drawOval(Brush.radialGradient(listOf(ink.copy(alpha = .12f), Color.Transparent), Offset(50f, 134f), 29f), Offset(20f, 130f), Size(60f, 8f))
    drawOval(signature.copy(alpha = if (night) .1f else .13f), Offset(31f, 133f), Size(41f, 2.2f))
}

private fun DrawScope.paintIce(type: String, g: GlassGeometry, surface: Float, white: Color, ink: Color, tint: Color, pour: Float) {
    if (type in listOf("none", "hot")) return
    if (type == "crushed" && !g.opaque) {
        drawServingIce(g, com.ziweiliu.xiaojiudan.core.Ice.crushed, pour, white, ink)
        return
    }
    val available = (g.bottom - surface).coerceAtLeast(4f)
    if (type == "sphere") {
        val radius = min(g.radius * .68f, available * .45f).coerceAtLeast(4f)
        val center = Offset(g.rim.x, surface + radius + 2)
        drawCircle(Brush.radialGradient(listOf(white.copy(alpha = .58f), Color(0xFFC8DFE2).copy(alpha = .2f), white.copy(alpha = .45f)), center - Offset(radius * .3f, radius * .35f), radius * 1.4f), radius, center)
        drawCircle(white.copy(alpha = .65f), radius, center, style = Stroke(.65f))
        drawArc(white.copy(alpha = .88f), 198f, 72f, false, center - Offset(radius * .72f, radius * .72f), Size(radius * 1.44f, radius * 1.44f), style = Stroke(1.1f, cap = StrokeCap.Round))
        drawLine(ink.copy(alpha = .12f), center - Offset(radius * .4f, 0f), center + Offset(radius * .3f, radius * .3f), .3f)
        return
    }
    val count = when (type) { "bigCube" -> 1; "crushed" -> 24; else -> if (g.bottom - g.rim.y > 75) 6 else 4 }
    val random = Random(type.hashCode() + g.rim.y.toInt())
    for (i in 0 until count) {
        val cube = when (type) { "bigCube" -> min(g.radius * 1.1f, available * .73f); "crushed" -> 3.5f + random.nextFloat() * 4.5f; else -> min(13f + random.nextFloat() * 3, available * .4f) }.coerceAtLeast(2f)
        val y = if (type == "bigCube") surface + cube * .57f + 2 else if (type == "crushed") surface + random.nextFloat() * min(available, 16f) else surface + 7 + random.nextFloat() * max(1f, available - 14)
        val width = g.widthAt(y.coerceAtMost(g.bottom - .5f))
        val x = if (type == "bigCube") g.rim.x else width.first + cube * .4f + random.nextFloat() * max(1f, width.second - width.first - cube * .8f)
        rotate(random.nextFloat() * 42 - 21, Offset(x, y)) {
            val topLeft = Offset(x - cube / 2, y - cube / 2 - (1 - pour) * 5)
            drawRoundRect(Brush.linearGradient(listOf(white.copy(alpha = .7f), Color(0xFFD9E9E7).copy(alpha = .27f), tint.mix(white, .65f).copy(alpha = .42f)), topLeft, topLeft + Offset(cube, cube)), topLeft, Size(cube, cube), CornerRadius(cube * .13f))
            drawRoundRect(white.copy(alpha = .74f), topLeft, Size(cube, cube), CornerRadius(cube * .13f), style = Stroke(.55f))
            drawLine(white.copy(alpha = .85f), topLeft + Offset(1.5f, cube - 2), topLeft + Offset(1.5f, 2f), .65f, StrokeCap.Round)
            drawPath(artPath { m(x - cube * .2f, y - cube * .3f); l(x + cube * .15f, y + cube * .05f); l(x - cube * .05f, y + cube * .2f) }, ink.copy(alpha = .11f), style = Stroke(.25f))
        }
    }
}

private fun DrawScope.paintBubbles(g: GlassGeometry, surface: Float, grain: List<Grain>, white: Color) {
    grain.take(42).forEachIndexed { i, speck ->
        val y = surface + 3 + (speck.center.y / 145) * max(1f, g.bottom - surface - 5)
        val range = g.widthAt(y)
        val x = range.first + 2 + speck.center.x / 100 * max(1f, range.second - range.first - 4)
        val radius = .28f + (i % 4) * .19f
        drawCircle(white.copy(alpha = .5f), radius, Offset(x, y), style = Stroke(.25f))
        drawCircle(white.copy(alpha = .8f), radius * .23f, Offset(x - radius * .25f, y - radius * .3f))
    }
}

private fun DrawScope.paintFoam(g: GlassGeometry, surface: Float, radius: Float, center: Float, rise: Float, white: Color, ink: Color, grain: List<Grain>, pour: Float) {
    val top = if (rise > 0) g.rim.y - rise * pour else surface - .5f
    val left = center - radius
    val right = center + radius
    val foam = artPath { m(left, surface); c(left, top - 2, center - radius * .4f, top - 3, center, top - 2); c(center + radius * .55f, top - 4, right, top - 1, right, surface); q(center, surface + 7, left, surface); close() }
    drawPath(foam, Brush.verticalGradient(listOf(white, Color(0xFFE5D8BC)), top - 3, surface + 8))
    clipPath(foam) {
        grain.take(52).forEach { speck ->
            val p = Offset(left + speck.center.x / 100 * radius * 2, top + speck.center.y / 145 * (surface - top + 6))
            drawCircle(ink.copy(alpha = .09f), speck.radius * .55f, p, style = Stroke(.16f))
        }
    }
    drawPath(foam, ink.copy(alpha = .18f), style = Stroke(.35f))
}

private fun DrawScope.paintStraw(g: GlassGeometry, foamRise: Float, ink: Color, white: Color) {
    val base = Offset(g.rim.x - g.radius * .3f, g.rim.y - foamRise)
    val tip = base - Offset(3.5f, 21f)
    drawOval(ink.copy(alpha = .23f), base - Offset(1.7f, .6f), Size(3.4f, 1.3f))
    drawLine(Color(0xFF60675E), base, tip, 1.75f, StrokeCap.Round)
    drawLine(white.copy(alpha = .5f), base - Offset(.45f, 1f), tip - Offset(.45f, -.8f), .35f, StrokeCap.Round)
    drawOval(ink, tip - Offset(.85f, .35f), Size(1.7f, .7f))
}
