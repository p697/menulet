package com.ziweiliu.xiaojiudan.ui.paint

import android.graphics.RuntimeShader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.foundation.layout.Spacer
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.drawscope.Stroke
import com.ziweiliu.xiaojiudan.core.ColourDrop
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import kotlin.math.min

/** One drop off the colour card, stained into whatever light paper it stands on. */
@Composable internal fun PaintDrop(drop: ColourDrop, modifier: Modifier) {
    val line = LocalInk.current.inkFaint
    Spacer(modifier.drawWithCache {
        val brush = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) dropBrush(drop, size, density) else null
        onDrawBehind {
            if (brush != null) drawRect(brush, blendMode = BlendMode.Multiply)
            else {
                val radius = min(size.width, size.height) * .42f
                val at = Offset(size.width / 2, size.height / 2)
                drawCircle(Brush.verticalGradient(listOf(drop.high.color, drop.low.color), at.y - radius, at.y + radius), radius, at)
                drawCircle(line, radius, at, style = Stroke(.6f * density))
            }
        }
    })
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private fun dropBrush(drop: ColourDrop, size: Size, density: Float) = ShaderBrush(RuntimeShader(PaintShaders.DROP).apply {
    setFloatUniform("size", size.width, size.height)
    setFloatUniform("grit", density)
    setFloatUniform("seed", drop.id.hashCode().mod(97).toFloat())
    setFloatUniform("low", drop.low.r.toFloat(), drop.low.g.toFloat(), drop.low.b.toFloat())
    setFloatUniform("high", drop.high.r.toFloat(), drop.high.g.toFloat(), drop.high.b.toFloat())
})
