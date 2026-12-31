package com.ziweiliu.xiaojiudan.ui.paint

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.PaintCut
import com.ziweiliu.xiaojiudan.core.PaintDrink
import com.ziweiliu.xiaojiudan.core.PaintRest
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** The drinks as paint, mixed once and shared by every page that asks. */
internal object PaintShelf {
    @Volatile private var cuts: Map<String, PaintCut> = emptyMap()
    @Volatile private var rests: Map<String, PaintRest> = emptyMap()
    private val mixed = HashMap<String, PaintDrink>()

    /** Read once by the shared catalog loader, off the main thread: `pour.json`, `cups.json` and `rest.json`. */
    fun load(cut: String, shapes: String, rest: String) { cuts = PaintCut.load(cut, shapes); rests = PaintRest.load(rest) }

    /** An edited recipe has no print, so its id never answers for another. Main thread. */
    fun of(recipe: Recipe, catalog: Catalog): PaintDrink? {
        if (CoastArt.original(recipe) == null) return null
        return mixed[recipe.id] ?: cuts[recipe.id]?.let { PaintDrink.of(recipe, catalog, it, rests[recipe.id]) }?.also { mixed[recipe.id] = it }
    }

    /** Where the drink ends in its print, for the prints by lamplight. */
    fun silhouette(id: String) = cuts[id]
    fun rest(id: String) = rests[id]
    fun surface(id: String) = cuts[id]?.profile?.firstOrNull()

    /** Whether a print can stand on the first page, without mixing it. */
    fun has(recipe: Recipe) = recipe.id in cuts && CoastArt.original(recipe) != null
}

/**
 * The one picture the shader reads: the print, and beside it its cut (object, how far inside the wall, garnish) over its
 * soft light and a tile of noise.
 */
internal object PaintSheet {
    private const val SIDE = 864
    private const val HALF = 432

    /** The sheet, and the fruit of the drink lifted off it for a line of text. */
    class Picture(val sheet: Bitmap, val fruit: List<ImageBitmap>)

    suspend fun load(context: Context, path: String, id: String): Picture? = withContext(Dispatchers.Default) {
        runCatching {
            fun open(name: String) = context.assets.open(name).use(BitmapFactory::decodeStream)
            val art = open(path) ?: return@runCatching null
            val cut = open("Coast/pour/$id.webp") ?: return@runCatching null
            val fine = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
            val page = createBitmap(SIDE + HALF, SIDE)
            Canvas(page).apply {
                drawColor(Color.BLACK)
                drawBitmap(art, null, Rect(0, 0, SIDE, SIDE), fine)
                drawBitmap(cut, null, Rect(SIDE, 0, SIDE + HALF, HALF), fine)
            }
            val small = createBitmap(HALF, HALF)
            Canvas(small).drawBitmap(art, null, Rect(0, 0, HALF, HALF), fine)
            val pixels = IntArray(HALF * HALF)
            small.getPixels(pixels, 0, HALF, 0, 0, HALF, HALF)
            art.recycle(); cut.recycle(); small.recycle()
            // The shader's own weights, so a deep red is not read as lighter than its own light.
            for (i in pixels.indices) {
                val c = pixels[i]
                pixels[i] = ((c shr 16 and 255) * 77 + (c shr 8 and 255) * 151 + (c and 255) * 28) shr 8
            }
            // Each pass overwrites every sample. Keep only the source and one scratch plane per load.
            val across = IntArray(pixels.size)
            repeat(4) {
                run(pixels, across, HALF, 1)
                run(across, pixels, 1, HALF)
            }
            val grain = noise
            for (i in pixels.indices) pixels[i] = 0xFF shl 24 or (pixels[i] shl 16) or (grain[i].toInt() and 255)
            page.setPixels(pixels, 0, HALF, SIDE, HALF, HALF, HALF)
            Picture(page, PaintShelf.rest(id)?.let { fruit(page, it) }.orEmpty())
        }.getOrNull()
    }

    private fun fruit(sheet: Bitmap, rest: PaintRest): List<ImageBitmap> = rest.fruit.mapNotNull { box ->
        val wide = box[2] - box[0]; val tall = box[3] - box[1]; val k = 66 / max(wide, tall); val width = (wide * k).toInt(); val height = (tall * k).toInt()
        if (width <= 0 || height <= 0) return@mapNotNull null
        fun part(x: Int, side: Int): IntArray {
            val piece = createBitmap(width, height)
            fun at(v: Double) = (v * side).roundToInt()
            Canvas(piece).drawBitmap(sheet, Rect(x + at(box[0]), at(box[1]), x + at(box[2]), at(box[3])), Rect(0, 0, width, height), Paint(Paint.FILTER_BITMAP_FLAG))
            return IntArray(width * height).also { piece.getPixels(it, 0, width, 0, 0, width, height); piece.recycle() }
        }
        val art = part(0, SIDE); val cut = part(SIDE, HALF)
        for (n in art.indices) {
            // Metal and clay hide the drink but not what stands over the rim, which there belongs to the fruit.
            val isAbove = box[1] + n / width / k < rest.rim[1]; val leaf = cut[n] and 255
            val solid = if (rest.isOpaque && isAbove) max(leaf, cut[n] shr 16 and 255) else leaf
            art[n] = (solid shl 24) or (art[n] and 0xFFFFFF)
        }
        Bitmap.createBitmap(art, width, height, Bitmap.Config.ARGB_8888).asImageBitmap()
    }

    private fun run(from: IntArray, to: IntArray, line: Int, next: Int) {
        val reach = 6
        for (n in 0 until HALF) {
            val start = n * line
            fun at(k: Int) = from[start + min(max(k, 0), HALF - 1) * next]
            var sum = (-reach..reach).sumOf(::at)
            for (k in 0 until HALF) { to[start + k * next] = (sum + reach) / (reach * 2 + 1); sum += at(k + reach + 1) - at(k - reach) }
        }
    }

    /** Four octaves of soft noise that tile without a seam. */
    private val noise: ByteArray by lazy {
        var seed = 11L
        fun random(): Float { seed = seed * 16_807 % 2_147_483_647; return seed / 2_147_483_647f }
        val octaves = listOf(8, 16, 32, 64).map { size -> size to FloatArray(size * size) { random() } }
        ByteArray(HALF * HALF) { index ->
            val x = index % HALF; val y = index / HALF
            var value = 0f; var weight = .5f
            for ((size, grid) in octaves) {
                val u = (x * size).toFloat() / HALF; val v = (y * size).toFloat() / HALF
                val i = u.toInt(); val j = v.toInt(); val i1 = (i + 1) % size; val j1 = (j + 1) % size
                val f = (u - i) * (u - i) * (3 - 2 * (u - i)); val h = (v - j) * (v - j) * (3 - 2 * (v - j))
                val top = grid[j * size + i] * (1 - f) + grid[j * size + i1] * f
                val low = grid[j1 * size + i] * (1 - f) + grid[j1 * size + i1] * f
                value += weight * (top * (1 - h) + low * h)
                weight *= .5f
            }
            min(255f, value / .9375f * 255).toInt().toByte()
        }
    }
}
