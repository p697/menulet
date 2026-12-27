package com.ziweiliu.xiaojiudan.ui.ink

import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Matrix
import android.graphics.Shader
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** The two moods of the app, as iOS `InkTheme`: a paper menu by day, a chalkboard menu at night. */
@Immutable
data class InkColors(
    val paper: Color,
    /** Slightly deeper paper for grouped areas. */
    val paperShade: Color,
    val ink: Color,
    val inkSoft: Color,
    val inkFaint: Color,
    /** 朱砂: only for selection, missing ingredients, celebratory words, step numbers and key figures. */
    val accent: Color,
    val shine: Color,
    val night: Boolean,
) {
    /** The quieter words beside the glass. At night the lamp lights the paper behind them, where the soft ink would fade. */
    val lamplit: Color get() = if (night) ink.copy(alpha = .86f) else inkSoft

    companion object {
        val day = InkColors(Color(0xFFFAF6EB), Color(0xFFF1EADB), Color(0xFF193C33), Color(0xFF68695B), Color(0xFFA4AAA0),
            Color(0xFFAE4028), Color(0xFFFFFDF8), night = false)
        /** Wrapping paper, for a menu printed on it. */
        val kraft = InkColors(Color(0xFFE3CDA2), Color(0xFFD3B888), Color(0xFF2C2218), Color(0xFF5C4631), Color(0xFFA88C63),
            Color(0xFF9E3F27), Color(0xFFFFFDF8), night = false)
        val night = InkColors(Color(0xFF191715), Color(0xFF23201D), Color(0xFFF4EBDD), Color(0xFFBDB8A8), Color(0xFF64685E),
            Color(0xFFFF9673), Color(0xFFFFFFFF), night = true)
    }
}

val LocalInk = staticCompositionLocalOf { InkColors.day }

/**
 * Type roles, as iOS `InkFont`. 霞鹜文楷 carries the Chinese menu voice; Latin interfaces set names and titles in
 * Instrument Serif (drawn 1.15× larger, it is small on its body) and running text in Instrument Sans. Other scripts keep
 * the system face. Instrument Serif italic carries English names, Caveat the hand-written figures, Instrument Serif
 * the large printed ones.
 */
@Immutable
class InkType(
    private val name: FontFamily,
    private val body: FontFamily,
    private val nameScale: Float,
    private val serifItalic: FontFamily,
    private val hand: FontFamily,
    private val serif: FontFamily,
) {
    private fun name(size: Float) = TextStyle(fontFamily = name, fontSize = (size * nameScale).sp, lineHeight = 1.3.em)
    /** Large page title. */
    fun display(size: Float = 34f) = name(size)
    /** A drink's name on detail pages and cards. */
    fun title(size: Float = 28f) = name(size)
    /** Section heading. */
    fun headline(size: Float = 20f) = name(size)
    /** Menu item name. */
    fun item(size: Float = 19f) = name(size)
    fun body(size: Float = 16f) = TextStyle(fontFamily = body, fontSize = size.sp, lineHeight = 1.45.em)
    fun caption(size: Float = 13.5f) = TextStyle(fontFamily = body, fontSize = size.sp, lineHeight = 1.4.em)
    /** English cocktail names and small serif labels. */
    fun english(size: Float = 16f) = TextStyle(fontFamily = serifItalic, fontStyle = FontStyle.Italic, fontSize = size.sp)
    /** Hand-written figures, only for Latin digits of 20 sp and more. */
    fun hand(size: Float = 20f) = TextStyle(fontFamily = hand, fontSize = size.sp)
    /** Large printed figures, such as a step's number. */
    fun numeral(size: Float) = TextStyle(fontFamily = serif, fontSize = size.sp, lineHeight = 1.em)

    val nameFamily get() = name
    val bodyFamily get() = body
    val nameSizeScale get() = nameScale

    companion object {
        val latinLanguages = setOf("en", "de", "es", "es-419", "fr-FR", "it-IT", "pt-BR", "pt-PT", "tr")
        const val serifScale = 1.15f
    }
}

val LocalInkType = staticCompositionLocalOf { InkType(FontFamily.Serif, FontFamily.Default, 1f, FontFamily.Serif, FontFamily.Cursive, FontFamily.Serif) }

/** Procedural paper grain: soft fibres plus a few specks, generated once and tiled (iOS `PaperGrain`). */
internal object PaperGrain {
    private const val SIZE = 192
    val light: Bitmap by lazy { make(light = true) }
    val dark: Bitmap by lazy { make(light = false) }

    private fun make(light: Boolean): Bitmap {
        val random = InkRandom(7)
        var raw = FloatArray(SIZE * SIZE) { random.value(-1f, 1f) }
        repeat(2) {
            val blurred = FloatArray(raw.size)
            for (y in 0 until SIZE) for (x in 0 until SIZE) {
                var sum = 0f
                for (dy in -1..1) for (dx in -2..2) sum += raw[((y + dy + SIZE) % SIZE) * SIZE + (x + dx + SIZE) % SIZE]
                blurred[y * SIZE + x] = sum / 15
            }
            raw = blurred
        }
        val pixels = IntArray(SIZE * SIZE) { i ->
            var depth = abs(raw[i]) * .9f + random.value(0f, .07f)
            if (random.value(0f, 1f) < .0006f) depth += .3f
            val v = (min(max(if (light) 1 - depth else depth, 0f), 1f) * 255).toInt()
            (0xFF shl 24) or (v shl 16) or (v shl 8) or v
        }
        return Bitmap.createBitmap(pixels, SIZE, SIZE, Bitmap.Config.ARGB_8888)
    }

    /** iOS draws the tile at half its pixel size in points; the same here in dp. */
    fun brush(night: Boolean, density: Float): ShaderBrush = ShaderBrush(
        BitmapShader(if (night) dark else light, Shader.TileMode.REPEAT, Shader.TileMode.REPEAT).apply {
            setLocalMatrix(Matrix().apply { setScale(density / 2, density / 2) })
        },
    )
}

/** Full-bleed paper (or chalkboard) with its subtle grain. */
fun Modifier.paper(colors: InkColors): Modifier = drawWithCache {
    val grain = PaperGrain.brush(colors.night, density)
    onDrawBehind { drawPaper(colors, grain) }
}

internal fun DrawScope.drawPaper(colors: InkColors, grain: ShaderBrush) {
    drawRect(colors.paper)
    drawRect(grain, alpha = if (colors.night) .15f else .11f, blendMode = if (colors.night) BlendMode.Screen else BlendMode.Multiply)
}
