package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.produceState
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.NightPrint
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import com.ziweiliu.xiaojiudan.ui.paint.PaintShelf
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlin.math.max

/**
 * An original print by lamplight (iOS `NightPrint`): no sheet of paper and no light patch behind it on the dark page. Only for
 * the app's own night pages; what is shared, printed or put on the home screen keeps the day's print.
 */
internal object LampPlate {
    private const val LARGE = 700
    private const val SMALL = 280
    /** One at a time: a page of prints asks for all of them at once. */
    val press = Dispatchers.Default.limitedParallelism(1)
    @Volatile private var brimming: Set<String>? = null

    fun cached(id: String, small: Boolean) = CoastArt.kept(key(id, small))
    private fun key(id: String, small: Boolean) = "night:$small:$id"

    fun load(context: Context, id: String, small: Boolean): ImageBitmap? {
        cached(id, small)?.let { return it }
        return runCatching {
            val art = context.assets.open(CoastArt.path(id) ?: return null).use(BitmapFactory::decodeStream) ?: return null
            val ratio = minOf(1f, (if (small) SMALL else LARGE) / max(art.width, art.height).toFloat())
            val width = (art.width * ratio).toInt(); val height = (art.height * ratio).toInt()
            fun mask(folder: String) = runCatching { context.assets.open("Coast/$folder/$id.webp").use(BitmapFactory::decodeStream) }.getOrNull()
            val full = brimming ?: Json.decodeFromString<Set<String>>(context.assets.open("Coast/brimming.json").bufferedReader().use { it.readText() }).also { brimming = it }
            val pixels = NightPrint.make(id, width, height, pixels(art, width, height), mask("pour")?.let { pixels(it, width, height) },
                mask("outline")?.let { pixels(it, width, height) }, id in full, PaintShelf.surface(id))
            // The pixels are already premultiplied, which is how the bitmap keeps them.
            val print = createBitmap(width, height)
            print.copyPixelsFromBuffer(java.nio.IntBuffer.wrap(IntArray(pixels.size) { val c = pixels[it]; c and 0xFF00FF00.toInt() or (c shr 16 and 255) or (c and 255 shl 16) }))
            print.asImageBitmap().also { CoastArt.keep(key(id, small), it) }
        }.getOrNull()
    }

    private fun pixels(image: Bitmap, width: Int, height: Int): IntArray {
        val page = createBitmap(width, height)
        Canvas(page).apply { drawColor(Color.WHITE); drawBitmap(image, null, Rect(0, 0, width, height), Paint(Paint.FILTER_BITMAP_FLAG)) }
        image.recycle()
        return IntArray(width * height).also { page.getPixels(it, 0, width, 0, 0, width, height); page.recycle() }
    }
}

/** An original drink's print in the page's own light. */
@Composable internal fun rememberPlate(id: String, small: Boolean, night: Boolean = LocalInk.current.night): ImageBitmap? {
    val context = LocalContext.current.applicationContext
    return key(id, small, night) {
        val path = CoastArt.path(id); val sample = if (small) 4 else 1
        val plate by produceState(if (night) LampPlate.cached(id, small) else path?.let { CoastArt.cached(it, sample) }) {
            if (value == null) value = if (night) withContext(LampPlate.press) { LampPlate.load(context, id, small) }
                else path?.let { withContext(CoastArt.worker) { CoastArt.load(context, it, sample) } }
        }
        plate
    }
}
