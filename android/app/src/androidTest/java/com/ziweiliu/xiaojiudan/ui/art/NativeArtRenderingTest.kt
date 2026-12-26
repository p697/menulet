package com.ziweiliu.xiaojiudan.ui.art

import android.content.Context
import com.ziweiliu.xiaojiudan.ui.coast.CoastPrint
import com.ziweiliu.xiaojiudan.ui.coast.fitPrint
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

    @Test fun everyVesselAndStickerHasAPrint() {
        VesselShape.entries.forEach { vessel ->
            val ingredient = Ingredient("render_$vessel", "Render", "RENDER", IngredientKind.pantry, vessel = vessel)
            requireNotNull(com.ziweiliu.xiaojiudan.ui.coast.CoastArt.load(context, "Coast/" + ingredient.shelfArt(), 2))
        }
        (MenuStickerAsset.entries.map { it.name } + listOf("strawberry", "berries", "cucumber", "basil", "egg", "sugar")).forEach { asset ->
            requireNotNull(tablePrint(context, asset, L10n(), 0xFF193C33.toInt()))
        }
    }

    @Test fun productionMenuTemplatesExportNativeTextArtAndDecorations() {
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
            assertEquals(MenuPosterStyle.entries.size * 2, prepared.size)
            val signatures = mutableSetOf<Int>()
            prepared.forEach { (key, pages) ->
                val (style, language) = key
                assertTrue(pages.isNotEmpty())
                val entries = pages.flatMap { it.layout.entries }
                assertEquals("$style duplicated or lost drinks", drinkIDs.size, entries.size)
                assertEquals(drinkIDs.toSet(), entries.map { it.entry.recipe.id }.toSet())
                assertEquals(entries.size, entries.map { it.entry.id }.distinct().size)
                val exports = runBlocking { MenuImageExporter.export(context, pages, false) }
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
            assertTrue("templates must produce different geometry", signatures.size >= MenuPosterStyle.entries.size)
            File(evidence, "README.txt").writeText("Android instrumentation 原生绘制证据：所有画法的中英文使用生产 MenuRendering 的真实 TextMeasurer、MenuImageExporter 与 CanvasDrawScope。另含17杯型、15容器、22静物、真实分层与可寻址跟调帧。此目录是原生离屏渲染结果；Launcher/交互截屏由主任务单独记录。\n")
        }
    }

    private fun bitmap(width: Int, height: Int, paint: DrawScope.() -> Unit): Bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also { image ->
        CanvasDrawScope().draw(Density(1f), LayoutDirection.Ltr, Canvas(image.asImageBitmap()), Size(width.toFloat(), height.toFloat()), paint)
    }
    private fun DrawScope.drink(recipe: Recipe, bounds: Size) {
        val plate = requireNotNull(CoastPrint.load(context, recipe))
        fitPrint(plate, bounds)
    }
    private fun DrawScope.withTransformScale(factor: Float, block: DrawScope.() -> Unit) = withTransform({ scale(factor, factor, Offset.Zero) }, block)
    private fun Bitmap.pixels(): IntArray = IntArray(width * height).also { getPixels(it, 0, width, 0, 0, width, height) }
    private fun IntArray.sampleColors(): Set<Int> = indices.step(19).map { this[it] }.toSet()
    private fun save(name: String, image: Bitmap) { File(evidence, name).outputStream().use { assertTrue(image.compress(Bitmap.CompressFormat.PNG, 100, it)) } }
    private fun asset(name: String) = context.assets.open(name).bufferedReader().use { it.readText() }
    private fun loadCatalog(): Catalog = Catalog.load(asset("ingredients.json"), asset("products.json"),
        context.assets.list("").orEmpty().filter { it.startsWith("recipes-") && it.endsWith(".json") }.sorted().map(::asset), asset("famous.json"))
}
