package com.ziweiliu.xiaojiudan.ui.art

import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asAndroidPath
import kotlin.math.max
import kotlin.math.min

internal fun artPath(block: Path.() -> Unit) = Path().apply(block)
internal fun Path.m(x: Number, y: Number) = moveTo(x.toFloat(), y.toFloat())
internal fun Path.l(x: Number, y: Number) = lineTo(x.toFloat(), y.toFloat())
internal fun Path.q(cx: Number, cy: Number, x: Number, y: Number) = quadraticBezierTo(cx.toFloat(), cy.toFloat(), x.toFloat(), y.toFloat())
internal fun Path.c(ax: Number, ay: Number, bx: Number, by: Number, x: Number, y: Number) = cubicTo(ax.toFloat(), ay.toFloat(), bx.toFloat(), by.toFloat(), x.toFloat(), y.toFloat())
internal fun Path.closed() = Path().also { it.addPath(this); it.close() }
internal fun ellipse(x: Float, y: Float, rx: Float, ry: Float) = artPath { addOval(Rect(x - rx, y - ry, x + rx, y + ry)) }
internal fun artColor(hex: String, fallback: Color = Color(0xFFD49B54)): Color = runCatching { Color(android.graphics.Color.parseColor(hex)) }.getOrDefault(fallback)
internal fun Color.mix(other: Color, fraction: Float): Color {
    val t = fraction.coerceIn(0f, 1f)
    return Color(red + (other.red - red) * t, green + (other.green - green) * t, blue + (other.blue - blue) * t, alpha + (other.alpha - alpha) * t)
}
