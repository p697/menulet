package com.ziweiliu.xiaojiudan.ui.art

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color as PixelColor
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.MenuletTheme
import com.ziweiliu.xiaojiudan.ui.MenuImageExporter
import com.ziweiliu.xiaojiudan.ui.PreparedMenuPage
import com.ziweiliu.xiaojiudan.ui.rememberMenuPages
import java.io.File
import java.time.Instant
import kotlinx.coroutines.runBlocking
import kotlin.math.roundToInt
import kotlin.math.sqrt
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Runs Android's actual paths, native glyph shaping and bitmap canvas, never a mocked JVM canvas. */
@RunWith(AndroidJUnit4::class)
class NativeArtRenderingTest {
    @get:Rule val compose = createComposeRule()
    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val catalog by lazy { loadCatalog() }
    private val scores by lazy { PreparationProgram.load(asset("mixing-programs.json")) }
    private val evidence by lazy { File(requireNotNull(context.getExternalFilesDir(null)), "native-art-evidence").apply { mkdirs() } }

    @Test fun allGlassAndGarnishFamiliesRenderInsideNarrowWideAndShortParents() {
        val base = requireNotNull(catalog.recipe("negroni"))
        val cases = Glassware.entries.map { base.copy(glass = it, garnish = listOf(Garnish.umbrella, Garnish.pineapple), look = base.look.copy(straw = true, foam = true, foamRise = 4.0)) } +
            Garnish.entries.map { base.copy(glass = Glassware.martini, garnish = listOf(it)) }
        val sizes = listOf(120 to 180, 240 to 80, 64 to 220)
        cases.forEachIndexed { index, recipe -> sizes.forEach { (width, height) ->
            val margin = 16
            val image = bitmap(width + margin * 2, height + margin * 2) {
                translate(margin.toFloat(), margin.toFloat()) { drink(recipe, Size(width.toFloat(), height.toFloat())) }
            }
            try {
                val pixels = image.pixels()
                assertTrue("${recipe.glass}/${recipe.garnish} empty", pixels.count { PixelColor.alpha(it) > 24 } > 30)
                for (y in 0 until image.height) for (x in 0 until image.width) {
                    if (x < margin - 1 || x > margin + width || y < margin - 1 || y > margin + height) {
                        assertTrue("${recipe.glass}/${recipe.garnish} overflow at $x,$y for ${width}x$height", PixelColor.alpha(pixels[y * image.width + x]) < 12)
                    }
                }
                if (index < Glassware.entries.size && width == 120) save("glass-${recipe.glass}.png", image)
            } finally { image.recycle() }
        } }
    }

    @Test fun ingredientAndStickerFamiliesUseRealNativePaths() {
        val label = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply { textAlign = android.graphics.Paint.Align.CENTER }
        VesselShape.entries.forEach { vessel ->
            val ingredient = catalog.ingredients.values.firstOrNull { it.vessel == vessel }
                ?: Ingredient("render_$vessel", "Render", "RENDER", IngredientKind.pantry, vessel = vessel)
            val image = bitmap(120, 210) {
                withTransformScale(2f) { paintIngredient(ingredient, artColor(ingredient.color), Color(0xFF302A24), Color(0xFFFAF6EE), label) }
            }
            try { assertTrue("empty vessel $vessel", image.pixels().count { PixelColor.alpha(it) > 30 } > 80); save("ingredient-$vessel.png", image) } finally { image.recycle() }
        }
        (MenuStickerAsset.entries.map { it.name } + listOf("strawberry", "berries", "cucumber", "basil", "egg", "sugar")).forEach { asset ->
            val image = bitmap(200, 200) { withTransformScale(2f) { paintMenuProduce(asset, asset.hashCode(), Color(0xFF302A24), Color(0xFFFAF6EE)) } }
            try { assertTrue("empty sticker $asset", image.pixels().count { PixelColor.alpha(it) > 30 } > 80); save("sticker-$asset.png", image) } finally { image.recycle() }
        }
    }

    @Test fun irishCreamAndEqualB52LayersAreVisibleInActualPixels() {
        val irish = requireNotNull(catalog.recipe("irish_coffee"))
        val corrected = irish.withArtworkLayers(scores[irish.id])
        fun creamHeight(recipe: Recipe): Int {
            val image = bitmap(400, 560) { drink(recipe, Size(400f, 560f), textured = false) }
            try {
                val g = glassGeometry(recipe.glass.name)
                val surface = g.bottom - (g.bottom - g.rim.y) * recipe.look.fill.toFloat()
                return ((surface * 4).roundToInt() + 8 until (g.bottom * 4).toInt() - 8).count { y ->
                    val pixel = image.getPixel((g.rim.x * 4).toInt(), y)
                    PixelColor.red(pixel) > 150 && PixelColor.green(pixel) > 130 && PixelColor.blue(pixel) > 100
                }.also { save(if (recipe.look.layerWeights == null) "layers-irish-before.png" else "layers-irish-after.png", image) }
            } finally { image.recycle() }
        }
        val before = creamHeight(irish.copy(look = irish.look.copy(layerWeights = null)))
        val after = creamHeight(corrected)
        assertTrue("cream still consumes half the cup: $after/$before", after > 10 && after < before * .65)
        val b52 = requireNotNull(catalog.recipe("b52")).withArtworkLayers(scores["b52"])
        val image = bitmap(400, 560) { drink(b52, Size(400f, 560f), textured = false) }
        try {
            val g = glassGeometry(b52.glass.name); val depth = (g.bottom - g.rim.y) * b52.look.fill
            val samples = listOf(1.0 / 6, .5, 5.0 / 6).map { position -> image.getPixel(200, ((g.bottom - depth * position) * 4).toInt()) }
            assertTrue(PixelColor.red(samples[0]) < PixelColor.red(samples[1]) - 50)
            assertTrue(PixelColor.blue(samples[1]) > PixelColor.blue(samples[2]) + 40)
            save("layers-b52-equal.png", image)
        } finally { image.recycle() }
    }

    @Test fun sixProductionMenuTemplatesExportNativeTextArtAndDecorations() {
        val realCatalog = catalog.withArtworkLayers(scores)
        val drinkIDs = listOf("irish_coffee", "b52", "negroni", "margarita", "mint_julep")
        val base = drinkIDs.fold(DrinkMenu.create("今晚这一杯", Instant.parse("2026-10-23T00:00:00Z"))) { menu, id -> menu.adding(requireNotNull(realCatalog.recipe(id)), realCatalog) }
            .copy(subtitle = "A native evening", showsMeasures = true, design = MenuDesign(showsStrength = true, stickers = listOf(
                MenuDesign.Sticker(asset = "candle", page = 0, x = .88, y = .9, size = .14, rotation = -12.0),
                MenuDesign.Sticker(asset = "lime", page = 0, x = .12, y = .9, size = .16, rotation = 18.0),
            )))
        val prepared = linkedMapOf<Pair<MenuPosterStyle, String>, List<PreparedMenuPage>>()
        val english = Catalog.json.decodeFromString<Map<String, String>>(asset("locale-en.json"))
        compose.setContent {
            listOf("zh-Hans", "en").forEach { language ->
                CompositionLocalProvider(LocalWords provides L10n(language, mapOf("en" to english))) {
                    MenuletTheme("light") {
                        MenuPosterStyle.entries.forEach { style ->
                            val pages = rememberMenuPages(base.copy(title = if (language == "en") "Tonight's Menu" else base.title).withPosterStyle(style), realCatalog)
                            SideEffect { prepared[style to language] = pages }
                        }
                    }
                }
            }
        }
        compose.waitForIdle()
        compose.runOnIdle {
            assertEquals(12, prepared.size)
            val signatures = mutableSetOf<Int>()
            prepared.forEach { (key, pages) ->
                val (style, language) = key
                assertTrue(pages.isNotEmpty())
                val entries = pages.flatMap { it.layout.entries }
                assertEquals("$style duplicated or lost drinks", drinkIDs.size, entries.size)
                assertEquals(drinkIDs.toSet(), entries.map { it.entry.recipe.id }.toSet())
                assertEquals(entries.size, entries.map { it.entry.id }.distinct().size)
                val exports = runBlocking { MenuImageExporter.export(context, pages, true, false) }
                pages.forEachIndexed { index, page ->
                    page.text.forEach { (layout, shaped) ->
                        assertFalse("$style ${layout.role} text overflows", shaped.hasVisualOverflow)
                        assertTrue("$style ${layout.role} outside page", layout.bounds.bottom <= page.layout.height + 1)
                        assertTrue("$style ${layout.role} last baseline outside page", layout.bounds.y + shaped.lastBaseline <= page.layout.height)
                    }
                    val file = exports[index]
                    val ratio = page.layout.height / page.layout.width
                    val expectedWidth = minOf(1760, sqrt(16_000_000.0 / ratio).toInt(), (16000 / ratio).toInt()).coerceAtLeast(1)
                    val image = requireNotNull(BitmapFactory.decodeFile(file.absolutePath))
                    try {
                        assertEquals(expectedWidth, image.width)
                        assertEquals((expectedWidth * ratio).roundToInt(), image.height)
                        val pixels = image.pixels()
                        assertTrue("$style blank export", pixels.sampleColors().size > 80)
                        signatures += pixels.contentHashCode()
                        file.copyTo(File(evidence, "menu-${style.name}-$language-${index + 1}.png"), overwrite = true)
                    } finally { image.recycle(); file.delete() }
                }
            }
            assertTrue("templates must produce different geometry", signatures.size >= 6)
            File(evidence, "README.txt").writeText("Android instrumentation 原生绘制证据：六模板的中英文使用生产 MenuRendering 的真实 TextMeasurer、MenuImageExporter 与 CanvasDrawScope。另含17杯型、15容器、22静物、真实分层与可寻址跟调帧。此目录是原生离屏渲染结果；Launcher/交互截屏由主任务单独记录。\n")
        }
    }

    private fun bitmap(width: Int, height: Int, paint: DrawScope.() -> Unit): Bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also { image ->
        CanvasDrawScope().draw(Density(1f), LayoutDirection.Ltr, Canvas(image.asImageBitmap()), Size(width.toFloat(), height.toFloat()), paint)
    }
    private fun DrawScope.drink(recipe: Recipe, bounds: Size, textured: Boolean = true) {
        paintDrink(recipe, glassGeometry(recipe.glass.name), recipe.look.colors.map { artColor(it) }, if (textured) artGrain(recipe.id.hashCode()) else emptyList(), 1f,
            textured, Color(0xFF302A24), false, canvasSize = bounds)
    }
    private fun DrawScope.withTransformScale(factor: Float, block: DrawScope.() -> Unit) = withTransform({ scale(factor, factor, Offset.Zero) }, block)
    private fun Bitmap.pixels(): IntArray = IntArray(width * height).also { getPixels(it, 0, width, 0, 0, width, height) }
    private fun IntArray.sampleColors(): Set<Int> = indices.step(19).map { this[it] }.toSet()
    private fun save(name: String, image: Bitmap) { File(evidence, name).outputStream().use { assertTrue(image.compress(Bitmap.CompressFormat.PNG, 100, it)) } }
    private fun asset(name: String) = context.assets.open(name).bufferedReader().use { it.readText() }
    private fun loadCatalog(): Catalog = Catalog.load(asset("ingredients.json"), asset("products.json"),
        context.assets.list("").orEmpty().filter { it.startsWith("recipes-") && it.endsWith(".json") }.sorted().map(::asset), asset("famous.json"))
}
