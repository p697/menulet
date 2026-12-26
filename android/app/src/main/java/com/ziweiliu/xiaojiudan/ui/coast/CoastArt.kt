package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import android.content.res.AssetManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import com.ziweiliu.xiaojiudan.core.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.*

/**
 * Shared pen-and-wash illustrations. Photo paper is lifted only once, on a worker. Recomposition, drags and
 * frame callbacks never decode bitmaps. The LRU counts pixels, not entries (portraits dwarf the shelf icons).
 */
internal object CoastArt {
    val portraits = listOf("negroni", "tequila_sunrise", "mojito", "spritz", "gin_tonic", "ramos_gin_fizz",
        "espresso_martini", "daiquiri", "boulevardier", "margarita", "whiskey_sour", "cuba_libre")
    private data class Plate(val published: Recipe, val path: String)
    @Volatile private var plates: Map<String, Plate> = emptyMap()

    /** Called once by the shared application catalog loader, never during scrolling or image decoding. */
    fun index(assets: AssetManager, catalog: Catalog) {
        val supplement = assets.list("Coast/plates").orEmpty()
            .filter { it.endsWith(".webp") }.associateBy { it.removeSuffix(".webp") }
        plates = buildMap {
            for (recipe in catalog.recipes) {
                val path = when {
                    recipe.id in portraits -> "Coast/${recipe.id}.jpg"
                    recipe.id in supplement -> "Coast/plates/${supplement.getValue(recipe.id)}"
                    else -> continue
                }
                put(recipe.id, Plate(recipe, path))
            }
        }
    }

    /** A snapshot may reuse the catalog ID after changing the quantities, glass or garnish. */
    fun original(recipe: Recipe): String? {
        if (recipe.isPersonal || recipe.versionWasAdjusted == true) return null
        val candidate = plates[recipe.id] ?: return null
        val source = candidate.published
        return candidate.path.takeIf {
            recipe === source || recipe.items == source.items && recipe.glass == source.glass &&
                recipe.ice == source.ice && recipe.garnish == source.garnish
        }
    }

    /** The catalog's own print, for a page that already knows the drink is unchanged. */
    fun path(id: String): String? = plates[id]?.path

    val worker = Dispatchers.Default.limitedParallelism(2)
    private val cache = object : LruCache<String, ImageBitmap>(16 * 1024 * 1024) {
        override fun sizeOf(key: String, value: ImageBitmap) = value.width * value.height * 4
    }

    fun kept(key: String): ImageBitmap? = cache.get(key)
    fun keep(key: String, image: ImageBitmap) { cache.put(key, image) }
    fun cached(path: String, sample: Int) = cache.get("$sample:$path")

    fun load(context: Context, path: String, sample: Int = 1): ImageBitmap? {
        val key = "$sample:$path"
        return cache.get(key) ?: runCatching {
            val plate = path.endsWith(".jpg") || path.startsWith("Coast/plates/")
            // Only the full-size ice texture keeps its paper for facet sampling. Icons need transparent edges.
            val lift = plate || (path.startsWith("Coast/i") && (sample > 1 || path != "Coast/i19.webp")) ||
                path.startsWith("Coast/obj") || path.startsWith("Coast/post")
            val options = BitmapFactory.Options().apply { inSampleSize = sample; inMutable = lift }
            val bitmap = context.assets.open(path).use { BitmapFactory.decodeStream(it, null, options) } ?: return null
            if (lift && !bitmap.hasAlpha()) cutPaper(bitmap, path.startsWith("CoastBar/"), !plate,
                path.startsWith("CoastBar/") && !path.endsWith("-wash.jpg"))
            bitmap.asImageBitmap().also {
                if (sample == 1 && path == "Coast/i19.webp") IceCuts.prepare(it)
                cache.put(key, it)
            }
        }.getOrNull()
    }

    /** Keep the delicate edge hatching over the live scenery. White paper outside the glass has no alpha. */
    private fun cutPaper(bitmap: Bitmap, isGlass: Boolean, isObject: Boolean, neutral: Boolean) {
        bitmap.setHasAlpha(true)
        val width = bitmap.width
        val row = IntArray(width)
        // The newer plates use a slightly darker paper stock (RGB low channel ~242).
        // Fade the outer wash into the page instead of leaving a light square on dark themes.
        val feather = if (isGlass || isObject) null else FloatArray(width) { index ->
            smooth((min(index, width - 1 - index) / width.toFloat() - .012f) / .075f)
        }
        for (y in 0 until bitmap.height) {
            bitmap.getPixels(row, 0, width, 0, y, width, 1)
            for (x in row.indices) {
                val rgb = row[x]
                val low = min(rgb shr 16 and 255, min(rgb shr 8 and 255, rgb and 255))
                val alpha = if (isObject) ((249 - low) * 9).coerceIn(0, 255)
                else if (isGlass) ((241 - low) * 5).coerceIn(0, 255)
                else {
                    val edge = if (feather != null && y < width) min(feather[x], feather[y]) else 1f
                    (((241 - low) * 4).coerceIn(0, 255) * edge).roundToInt()
                }
                // A trace of the red projection dye can survive along the glass foot. Keep empty glass achromatic.
                val pigment = if (neutral) {
                    val grey = ((rgb shr 16 and 255) + (rgb shr 8 and 255) + (rgb and 255)) / 3
                    grey * 0x010101
                } else rgb and 0xFFFFFF
                row[x] = (alpha shl 24) or pigment
            }
            bitmap.setPixels(row, 0, width, 0, y, width, 1)
        }
    }

    fun motif(id: String): Int? = when (id) {
        "gin" -> 0
        "whiskey", "brandy" -> 1
        "vodka" -> 2
        "rum", "white_rum" -> 3
        "tequila" -> 4
        "sweet_vermouth", "coffee_liqueur" -> 5
        "campari" -> 6
        "aperol", "triple_sec" -> 7
        "soda_water", "tonic_water", "water" -> 8
        "simple_syrup" -> 9
        "champagne", "prosecco", "sparkling_wine" -> 10
        "grenadine" -> 11
        "lime", "lime_juice", "limeWedge", "limeWheel" -> 12
        "lemon", "lemon_juice", "lemonWheel" -> 13
        "orange", "orangeSlice" -> 14
        "mint" -> 15
        "cherry" -> 16
        "pineapple", "pineapple_juice" -> 17
        "espresso", "coffee", "coffeeBeans" -> 18
        "ice" -> 19
        "milk", "cream" -> 20
        "pea_tea" -> 21
        "cola" -> 22
        "angostura_bitters", "orange_bitters" -> 23
        "grapefruit", "grapefruit_juice" -> 24
        "cranberry_juice" -> 25
        "peach_puree" -> 26
        "green_tea", "jasmine_tea", "oolong_tea" -> 27
        "orange_juice" -> 28
        "honey_syrup" -> 29
        else -> null
    }
    fun objectArt(id: String): String? {
        val tool = when (id) {
            "muddle" -> "muddler"
            "mintLeaves", "sugarCube", "sugarSpoon", "egg_white", "dry_vermouth", "maraschino_liqueur", "dark_rum", "green_chartreuse",
            "orgeat", "water", "ginger_beer", "cream_of_coconut", "beer" -> id
            "tonic_water" -> "tonic"
            "espresso", "coffee" -> "espresso"
            "coffeeBeans" -> "beans"
            "cream" -> "cream"
            "lemonWheel" -> "lemon"
            "limeWheel" -> "lime"
            "limeWedge" -> "wedge"
            "orangeTwist" -> "twist"
            "orangeSlice" -> "orange"
            "red_wine" -> "wine"
            "saltRim" -> "salt"
            "shake" -> "shaker"
            "angostura_bitters", "peychauds_bitters" -> "aromatic"
            "orange_bitters" -> "orangeBitters"
            "lemonWedge", "lemonTwist", "limeTwist", "grapefruitSlice", "grapefruitTwist",
            "orangeWheel", "olive", "onion", "berries", "sugarRim", "candiedGinger", "pineapple" -> id
            else -> null
        }
        return tool?.let { "tool-$it.webp" } ?: motif(id)?.let { "i$it.webp" }
    }

    fun garnishPath(item: Garnish): String? =
        if (item in BarCup.rims) null else objectArt(item.name)?.let { "Coast/$it" }

    fun bottle(id: String): Int? = when (id) {
        "gin" -> 0
        "campari" -> 1
        "sweet_vermouth" -> 2
        "tonic_water" -> 3
        "vodka" -> 4
        "coffee_liqueur", "espresso", "coffee" -> 5
        "simple_syrup", "honey_syrup" -> 6
        "pea_tea" -> 7
        "white_rum", "rum" -> 8
        "lime_juice" -> 9
        "cola" -> 10
        "whiskey", "brandy" -> 11
        "soda_water", "water" -> 12
        "lemon_juice" -> 13
        "tequila" -> 15
        "triple_sec" -> 16
        "orange_juice" -> 17
        "grenadine" -> 18
        "prosecco", "champagne", "sparkling_wine" -> 19
        "aperol" -> 20
        "milk", "cream" -> 21
        "creme_de_cassis", "creme_de_mure" -> 22
        "blue_curacao" -> 23
        else -> null
    }
}

/** Keying prevents one frame of the previous image being paired with a new recipe or bottle. */
@Composable
internal fun coastBitmap(path: String?, sample: Int = 1): ImageBitmap? {
    if (path == null) return null
    val context = LocalContext.current.applicationContext
    return key(path, sample) {
        val image by produceState(CoastArt.cached(path, sample)) {
            if (value == null) value = withContext(CoastArt.worker) { CoastArt.load(context, path, sample) }
        }
        image
    }
}

@Composable
internal fun CoastImage(name: String, modifier: Modifier, scale: ContentScale = ContentScale.Fit,
                        sample: Int = 1, alpha: Float = 1f) {
    val image = coastBitmap("Coast/$name", sample)
    if (image != null) Image(image, null, modifier = modifier, contentScale = scale, alpha = alpha)
    else Box(modifier)
}
