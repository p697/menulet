package com.ziweiliu.xiaojiudan.ui.wall

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.core.MenuPosterStyle
import com.ziweiliu.xiaojiudan.core.PaintedStyles
import com.ziweiliu.xiaojiudan.ui.ink.InkColors
import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** The small samples in the tray of styles. */
@RunWith(AndroidJUnit4::class)
class SampleSheetTest {
    @Test fun everyPaintingHasASample() {
        val styles = PaintedStyles.deck.filter { it in MenuPosterStyle.scenes }; val sheet = ImageBitmap(styles.size * 344, 400); val canvas = Canvas(sheet)
        styles.forEachIndexed { i, style ->
            canvas.save(); canvas.translate(i * 344f, 0f); canvas.clipRect(0f, 0f, 312f, 400f); canvas.scale(4f, 4f)
            CanvasDrawScope().draw(Density(1f), LayoutDirection.Ltr, canvas, Size(78f, 100f)) { sample(style, InkColors.day) }
            canvas.restore()
        }
        val seen = sheet.asAndroidBitmap(); val context: Context = ApplicationProvider.getApplicationContext()
        File(File(requireNotNull(context.getExternalFilesDir(null)), "press").apply { mkdirs() }, "samples.png").outputStream().use { seen.compress(Bitmap.CompressFormat.PNG, 100, it) }
        styles.forEachIndexed { i, style ->
            val colors = (4 until 400 step 8).flatMap { y -> (4 until 312 step 8).map { x -> seen.getPixel(i * 344 + x, y) } }.toSet()
            assertTrue("$style has ${colors.size} colours", colors.size >= 3)
        }
    }
}
