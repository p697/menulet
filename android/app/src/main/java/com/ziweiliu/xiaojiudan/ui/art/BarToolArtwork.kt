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
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.ziweiliu.xiaojiudan.core.Ice
import com.ziweiliu.xiaojiudan.core.PreparationProgram
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

// Static bar equipment for equipment cards, share cards and the finished drink's crushed ice. The moving
// demonstration draws its own props (ui/art/mixing); these stay still and carry no film state.

private typealias Vessel = PreparationProgram.Vessel

enum class MixingTool { shaker, mixingGlass, jigger, strainer, spoon, muddler, iceBucket, blender, saucepan, whisk }

/** Static equipment cards reuse the exact tools from the finite demonstration. */
@Composable
fun MixingToolArtwork(tool: MixingTool, modifier: Modifier = Modifier) {
    val ink = MaterialTheme.colorScheme.onSurface; val paper = MaterialTheme.colorScheme.surface.mix(Color(0xFFFFFEF4), .9f)
    Canvas(modifier.artCanvasBounds(160f / 180f).clearAndSetSemantics { }) {
        val fit = min(size.width / 160, size.height / 180)
        withTransform({ translate((size.width - fit * 160) / 2, (size.height - fit * 180) / 2); scale(fit, fit, Offset.Zero) }) {
            when (tool) {
                MixingTool.jigger -> withTransform({ translate(80f, 95f); scale(2f, 2f, Offset.Zero) }) { drawJigger(Offset.Zero, 0f, 0f, paper, ink, paper) }
                MixingTool.strainer -> drawStrainer(Offset(80f, 114f), 44f, ink, paper)
                MixingTool.spoon, MixingTool.whisk -> drawSpoon(Offset(80f, 35f), -8f, ink, paper, tool == MixingTool.whisk)
                MixingTool.muddler -> drawMuddler(Offset(80f, 44f), ink, paper)
                MixingTool.iceBucket -> withTransform({ translate(80f, 104f); scale(1.8f, 1.8f, Offset.Zero) }) { drawIceBucket(Offset.Zero, ink, paper) }
                else -> withTransform({ translate(if (tool == MixingTool.saucepan) 62f else 80f, 128f); scale(.8f, .8f, Offset.Zero) }) {
                    paintEmptyWorkingTool(when (tool) { MixingTool.shaker -> Vessel.shaker; MixingTool.mixingGlass -> Vessel.mixingGlass; MixingTool.blender -> Vessel.blender; else -> Vessel.saucepan }, ink, paper)
                }
            }
        }
    }
}


internal fun DrawScope.drawJigger(position: Offset, angle: Float, amount: Float, tint: Color, ink: Color, white: Color) {
    withTransform({ translate(position.x, position.y); rotate(angle, Offset.Zero) }) {
        val shape = artPath { m(-11, -25); l(-4, 0); l(-9, 20); q(0, 24, 9, 20); l(4, 0); l(11, -25); close() }
        drawPath(shape, Brush.horizontalGradient(listOf(Color(0xFF96A5A0), white, Color(0xFF8FA19B)), -11f, 11f))
        drawPath(shape, ink.copy(alpha = .6f), style = Stroke(.6f))
        drawOval(ink.copy(alpha = .45f), Offset(-11f, -27f), Size(22f, 4f))
        if (amount > 0) drawOval(tint.mix(white, .1f), Offset(-10f, -26.5f), Size(20f, 3f), alpha = amount.coerceIn(.1f, 1f))
        drawOval(white.copy(alpha = .7f), Offset(-11f, -27f), Size(22f, 4f), style = Stroke(.6f))
    }
}

internal fun DrawScope.drawSpoon(top: Offset, angle: Float, ink: Color, white: Color, whisk: Boolean = false) {
    withTransform({ translate(top.x, top.y); rotate(angle, Offset.Zero) }) {
        drawLine(ink.copy(alpha = .65f), Offset.Zero, Offset(0f, 92f), 1.6f, StrokeCap.Round)
        drawLine(white.copy(alpha = .6f), Offset(-.4f, 1f), Offset(-.4f, 84f), .5f)
        repeat(16) { i -> drawLine(ink.copy(alpha = .35f), Offset(-1f, 15 + i * 3f), Offset(1f, 17 + i * 3f), .5f) }
        if (whisk) repeat(3) { i -> drawOval(ink.copy(alpha = .5f), Offset(-5 - i * 2f, 80f), Size(10 + i * 4f, 24f), style = Stroke(.6f)) }
        else drawOval(ink.mix(white, .5f), Offset(-4f, 88f), Size(8f, 15f))
    }
}

internal fun DrawScope.drawMuddler(top: Offset, ink: Color, white: Color) {
    drawRoundRect(Brush.horizontalGradient(listOf(Color(0xFF926B46), Color(0xFFD2B28B), Color(0xFF9B7955)), top.x - 4, top.x + 4), top - Offset(4f, 0f), Size(8f, 89f), CornerRadius(3f))
    drawRoundRect(ink.copy(alpha = .6f), top + Offset(-6f, 79f), Size(12f, 12f), CornerRadius(2f))
    drawLine(white.copy(alpha = .5f), top + Offset(-2f, 5f), top + Offset(-2f, 70f), .6f)
}

internal fun DrawScope.drawStrainer(center: Offset, radius: Float, ink: Color, white: Color) {
    drawOval(white.mix(ink, .12f), center - Offset(radius, radius * .18f), Size(radius * 2, radius * .36f))
    drawOval(ink.copy(alpha = .55f), center - Offset(radius, radius * .18f), Size(radius * 2, radius * .36f), style = Stroke(.7f))
    drawLine(ink.copy(alpha = .5f), center, center - Offset(0f, radius * 1.3f), 2f, StrokeCap.Round)
    repeat(14) { i -> val x = center.x - radius * .9f + i * radius * 1.8f / 13; drawOval(ink.copy(alpha = .45f), Offset(x - .5f, center.y), Size(1.5f, radius * .2f), style = Stroke(.45f)) }
}

internal fun DrawScope.drawIceCube(center: Offset, side: Float, white: Color, ink: Color) {
    drawRoundRect(white.mix(Color(0xFFBFD5D9), .4f).copy(alpha = .85f * white.alpha), center - Offset(side / 2, side / 2), Size(side, side), CornerRadius(1.4f))
    drawRoundRect(ink.copy(alpha = .25f), center - Offset(side / 2, side / 2), Size(side, side), CornerRadius(1.4f), style = Stroke(.5f))
    drawLine(white, center - Offset(side * .3f, side * .25f), center + Offset(side * .2f, -side * .25f), .6f)
}

private data class IceCrystal(val center: Offset, val side: Float, val angle: Float)

private fun workingCrystal(center: Offset, radius: Float, index: Int, orbit: Float): IceCrystal {
    val angle = index * 2.4f + orbit
    return IceCrystal(center + Offset(cos(angle) * radius * .65f, -(index / 3) * 15f + sin(angle) * 3), 12f, sin(angle) * 16)
}

private fun servingCrystal(glass: GlassGeometry, type: Ice, index: Int, orbit: Float = 0f, activity: Float = 0f): IceCrystal {
    val side = glass.radius * 1.1f
    return when (type) {
        Ice.bigCube, Ice.sphere -> IceCrystal(Offset(glass.rim.x, glass.bottom - side * (if (type == Ice.sphere) .5f else .594f) - 1), side, 12f + sin(orbit) * 7 * activity)
        Ice.cubes -> workingCrystal(Offset(glass.rim.x, glass.bottom - 13), glass.radius * .78f, index, orbit * activity)
        else -> {
            val row = index / 4
            val y = glass.bottom - 5 - row * (glass.bottom - glass.rim.y - 10) / 6 + (iceNoise(index, 2) - .5f) * 5
            val extent = glass.widthAt(y)
            val x = extent.first + 4 + (index % 4 + .15f + iceNoise(index, 3) * .7f) * max(1f, extent.second - extent.first - 8) / 4
            IceCrystal(Offset(x, y), 4.8f + iceNoise(index, 5) * 3.4f, -45 + iceNoise(index, 7) * 90)
        }
    }
}

internal fun DrawScope.drawServingIce(glass: GlassGeometry, type: Ice, amount: Float, white: Color, ink: Color, orbit: Float = 0f, activity: Float = 0f) {
    repeat((amount * icePieceCount(type)).roundToInt().coerceIn(0, icePieceCount(type))) { i ->
        val crystal = servingCrystal(glass, type, i, orbit, activity)
        rotate(crystal.angle, crystal.center) {
            if (type == Ice.sphere) drawIceSphere(crystal.center, crystal.side / 2, white.copy(alpha = .65f), ink)
            else drawIceCube(crystal.center, crystal.side, white.copy(alpha = if (type == Ice.crushed) .72f else .65f), ink)
        }
    }
}

internal fun DrawScope.drawIceSphere(center: Offset, radius: Float, white: Color, ink: Color) {
    drawCircle(Brush.radialGradient(listOf(white.copy(alpha = .6f), Color(0xFFC8DDE0).copy(alpha = .18f), white.copy(alpha = .45f)), center - Offset(radius * .3f, radius * .3f), radius * 1.3f), radius, center)
    drawCircle(white.copy(alpha = .8f), radius, center, style = Stroke(.6f))
    drawArc(white.copy(alpha = .85f), 200f, 65f, false, center - Offset(radius * .73f, radius * .73f), Size(radius * 1.46f, radius * 1.46f), style = Stroke(1.1f, cap = StrokeCap.Round))
    drawLine(ink.copy(alpha = .1f), center - Offset(radius * .3f, 0f), center + Offset(radius * .2f, radius * .2f), .4f)
}

internal fun DrawScope.drawIceBucket(position: Offset, ink: Color, white: Color) {
    translate(position.x, position.y) {
        val body = artPath { m(-25, -22); l(-18, 20); q(0, 26, 18, 20); l(25, -22); close() }
        drawPath(body, Brush.horizontalGradient(listOf(Color(0xFFA8B5AE), white.mix(Color(0xFFC5CFC8), .5f), Color(0xFF96A69C)), -25f, 25f))
        drawPath(body, ink.copy(alpha = .45f), style = Stroke(.7f))
        drawOval(ink.copy(alpha = .25f), Offset(-25f, -27f), Size(50f, 10f))
        repeat(6) { i -> drawIceCube(Offset(-15 + i % 3 * 14f, -23 + i / 3 * 4f), 9f, white, ink) }
        drawArc(ink.copy(alpha = .35f), 0f, 180f, false, Offset(-25f, -27f), Size(50f, 10f), style = Stroke(1.4f))
    }
}

private fun DrawScope.drawLid(mouth: Offset, radius: Float, ink: Color, white: Color) {
    translate(mouth.x, mouth.y) {
        val lid = artPath { m(-radius, 1); l(-radius * .72f, -58); q(0, -64, radius * .72f, -58); l(radius, 1); q(0, 7, -radius, 1); close() }
        drawPath(lid, Brush.horizontalGradient(listOf(Color(0xFF899C9A), white.mix(Color(0xFFB5C2BF), .5f), Color(0xFF8C9E99)), -radius, radius))
        drawPath(lid, ink.copy(alpha = .55f), style = Stroke(.9f))
        drawLine(white.copy(alpha = .8f), Offset(-radius * .5f, -53f), Offset(-radius * .7f, -5f), 1.2f, StrokeCap.Round)
    }
}

/** Stable irregularity for the static ice pieces. */
private fun iceNoise(index: Int, salt: Int): Float {
    var value = (index + 1) * 374761393 + salt * 668265263
    value = (value xor (value ushr 13)) * 1274126177
    return ((value xor (value ushr 16)) ushr 8) / 16777215f
}

private fun icePieceCount(type: Ice): Int = when (type) {
    Ice.none, Ice.hot -> 0
    Ice.bigCube, Ice.sphere -> 1
    Ice.cubes -> 6
    Ice.crushed -> 24
}

private data class WorkGeometry(val mouth: Float, val radius: Float, val heel: Float, val bottom: Float) {
    val outline = artPath { m(-radius, mouth); l(-heel, bottom); q(0, bottom + 10, heel, bottom); l(radius, mouth) }
}

private fun workGeometry(vessel: Vessel): WorkGeometry = when (vessel) {
    Vessel.saucepan, Vessel.bowl -> WorkGeometry(-35f, 48f, 33f, 48f)
    Vessel.mixingGlass -> WorkGeometry(-72f, 39f, 31f, 48f)
    Vessel.pitcher -> WorkGeometry(-85f, 35f, 31f, 48f)
    Vessel.blender -> WorkGeometry(-85f, 35f, 24f, 20f)
    else -> WorkGeometry(-85f, 35f, 24f, 48f)
}

/** An empty working vessel standing on its foot at the origin, for equipment cards and share cards. */
internal fun DrawScope.paintEmptyWorkingTool(vessel: Vessel, ink: Color, white: Color) {
    val geometry = workGeometry(vessel)
    val opaque = vessel == Vessel.saucepan || vessel == Vessel.bowl
    val steel = Brush.horizontalGradient(listOf(Color(0xFF889896), white.mix(Color(0xFFC4CFCD), .5f), Color(0xFFA6B3B0), Color(0xFF7D8C88)), -geometry.radius, geometry.radius)
    drawPath(geometry.outline.closed(), if (opaque) steel else Brush.horizontalGradient(listOf(Color(0xFF9BBABF).copy(alpha = .16f), white.copy(alpha = .08f), Color(0xFF98B6BD).copy(alpha = .2f)), -geometry.radius, geometry.radius))
    if (opaque) drawOval(ink.copy(alpha = .14f), Offset(-geometry.radius + 2, geometry.mouth - 3), Size(geometry.radius * 2 - 4, 6f))
    drawPath(geometry.outline, ink.copy(alpha = .55f), style = Stroke(.9f))
    drawOval(ink.copy(alpha = .5f), Offset(-geometry.radius, geometry.mouth - 4.5f), Size(geometry.radius * 2, 9f), style = Stroke(.8f))
    drawLine(white.copy(alpha = .7f), Offset(-geometry.radius + 6, geometry.mouth + 9), Offset(-geometry.heel + 5, geometry.bottom - 11), 1.4f, StrokeCap.Round)
    if (vessel == Vessel.mixingGlass || vessel == Vessel.pitcher) {
        for (i in 0..4) drawLine(ink.copy(alpha = .18f), Offset(geometry.radius - 8, geometry.mouth + 24 + i * 15), Offset(geometry.radius - 15, geometry.mouth + 24 + i * 15), .55f)
    }
    if (vessel == Vessel.pitcher || vessel == Vessel.blender) {
        drawPath(artPath { m(geometry.radius - 2, geometry.mouth + 18); c(geometry.radius + 26, geometry.mouth + 13, geometry.radius + 20, geometry.bottom - 2, geometry.heel, geometry.bottom - 10) }, ink.copy(alpha = .55f), style = Stroke(3f))
    }
    if (vessel == Vessel.saucepan) drawLine(Color(0xFF8F9B95), Offset(geometry.radius - 1, geometry.mouth + 12), Offset(geometry.radius + 47, geometry.mouth - 2), 7f, StrokeCap.Round)
    if (vessel == Vessel.blender) {
        drawRoundRect(Color(0xFF9EA89C), Offset(-33f, 23f), Size(66f, 27f), CornerRadius(5f))
        drawCircle(ink.copy(alpha = .55f), 4f, Offset(15f, 37f))
    }
    if (vessel == Vessel.shaker) drawLid(Offset(0f, geometry.mouth), geometry.radius, ink, white)
}
