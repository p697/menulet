package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import android.provider.MediaStore
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.text.font.createFontFamilyResolver
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.exifinterface.media.ExifInterface
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import kotlinx.coroutines.*
import kotlinx.serialization.json.Json
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import kotlin.math.roundToInt

/** Real Android glyph shaping, vector paths, JPEG orientation and PNG exports. No screenshot capture. */
@RunWith(AndroidJUnit4::class)
class ShareNativeRenderingTest {
    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private fun asset(name: String) = context.assets.open(name).bufferedReader().use { it.readText() }
    private val catalog by lazy { Catalog.load(asset("ingredients.json"), asset("products.json"), context.assets.list("")!!.filter { it.startsWith("recipes-") && it.endsWith(".json") }.map(::asset)) }
    private val tables by lazy { listOf("en", "ar", "zh-Hant").associateWith { Json.decodeFromString<Map<String, String>>(asset("locale-$it.json")) } }
    private val evidence by lazy { File(requireNotNull(context.getExternalFilesDir(null)), "native-share-evidence").apply { mkdirs() } }
    private fun typography(language: String) = ShareTypography(context, L10n(language, tables), createFontFamilyResolver(context))
    private fun content(recipe: Recipe, journal: Boolean = false) = ShareCardContent(FollowSnapshots.capture(recipe, catalog), recipe.name, "2026/10/23", "Friday", "21:40", rating = if (journal) 4 else 0, note = if (journal) "My exact note · 少一点糖，下次还调。" else "", tags = if (journal) listOf("At home", "周五") else emptyList(), journal = journal)

    @Test fun preparationUsesTransparentPlatesForEveryVesselIceAndTool() {
        val source = catalog.recipe("negroni")!!
        val paths = Glassware.entries.map { FollowTool.glass.plate(source.copy(glass = it)) } +
            listOf(Ice.cubes, Ice.bigCube, Ice.sphere, Ice.crushed).map { FollowTool.ice.plate(source.copy(ice = it)) } +
            FollowTool.entries.filterNot { it == FollowTool.glass }.map { it.plate(source.copy(method = Method.build, ice = Ice.none)) }
        assertEquals(29, paths.distinct().size)
        paths.forEach { path ->
            val plate = requireNotNull(CoastArt.load(context, path, 2)) { path }.asAndroidBitmap()
            assertTrue(path, plate.hasAlpha())
            assertTrue(path, android.graphics.Color.alpha(plate.getPixel(0, 0)) < 8)
            assertTrue(path, minOf(plate.width, plate.height) >= 100)
        }
    }

    @Test fun recipeCardsKeepTheWorkingToolAndIceOnBothLightAndDarkPaper() {
        val native = typography("zh-Hans")
        val source = catalog.recipe("negroni")!!
        val cases = listOf(
            Triple(Method.stir, Ice.none, FollowTool.mixingGlass), Triple(Method.stir, Ice.bigCube, FollowTool.barSpoon),
            Triple(Method.build, Ice.cubes, FollowTool.barSpoon), Triple(Method.layer, Ice.sphere, FollowTool.barSpoon),
            Triple(Method.muddle, Ice.crushed, FollowTool.muddler), Triple(Method.blend, Ice.crushed, FollowTool.blender),
            Triple(Method.shake, Ice.none, FollowTool.shaker), Triple(Method.whipShake, Ice.cubes, FollowTool.shaker),
        )
        for ((method, ice, tool) in cases) {
            val recipe = source.copy(method = method, ice = ice)
            val page = native.prepare(content(recipe), ShareCardStyle.recipe, SharePaper.paper, catalog).first()
            assertEquals(tool, recipe.workingTool)
            assertSame(CoastArt.load(context, "Coast/tool-${tool.name}.webp", 2), requireNotNull(page.methodArt))
            assertSame(CoastArt.load(context, "Coast/ice-${requireNotNull(recipe.workingIce).name}.webp", 2), requireNotNull(page.iceArt))
        }
        for (paper in SharePaper.entries) {
            val page = native.prepare(content(source), ShareCardStyle.recipe, paper, catalog).first()
            val print = render(page, watercolor = false)
            val fallback = render(page.copy(methodArt = null, iceArt = null), watercolor = false)
            try {
                assertFalse(print.sameAs(fallback))
                print.save(File(evidence, "negroni-tools-$paper.png"))
            } finally { print.recycle(); fallback.recycle() }
        }
        val watercolor = native.prepare(content(source), ShareCardStyle.recipe, SharePaper.paper, catalog, watercolor = true).first()
        assertNull(watercolor.methodArt)
        assertNull(watercolor.iceArt)
    }

    @Test fun allCardStylesAndPapersShapeChineseEnglishAndArabicWithoutTextClipping() {
        for (language in listOf("zh-Hans", "en", "ar")) {
            val native = typography(language)
            for (id in listOf("margarita", "zombie", "mulled_wine", "b52")) for (style in ShareCardStyle.entries) for (paper in SharePaper.entries) {
                val pages = native.prepare(content(catalog.recipe(id)!!), style, paper, catalog)
                pages.forEach { page -> assertPageBounds(page); assertFalse(page.texts.any { it.second.hasVisualOverflow }) }
                val page = pages.first(); val bitmap = render(page)
                try {
                    assertEquals(1080, bitmap.width); assertEquals((page.layout.height * 3).roundToInt(), bitmap.height)
                    assertEquals(255, android.graphics.Color.alpha(bitmap.getPixel(0, 0)))
                    val pixels = IntArray(bitmap.width * bitmap.height); bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
                    assertTrue("$id $language $style $paper is blank", pixels.indices.step(37).map { pixels[it] }.distinct().size > 60)
                    if (id == "margarita" && language != "ar") bitmap.save(File(evidence, "$language-$style-$paper.png"))
                } finally { bitmap.recycle() }
            }
        }
    }
    @Test fun pngUsesTheSameMeasuredGlyphsAndDrawingAsPreviewAndGalleryIsPublishedOnlyAfterWriting() = runBlocking {
        val pages = typography("en").prepare(content(catalog.recipe("negroni")!!, true), ShareCardStyle.classic, SharePaper.paper, catalog)
        val files = ShareImageExporter.export(context, pages, null, true)
        try {
            assertEquals(pages.size, files.size)
            val exported = requireNotNull(BitmapFactory.decodeFile(files.first().path)); val preview = render(pages.first())
            try { assertTrue("Preview and PNG pixels differ", preview.sameAs(exported)) } finally { exported.recycle(); preview.recycle() }
            if (Build.VERSION.SDK_INT >= 29) {
                val uris = ShareImageExporter.saveGallery(context, files)
                try { uris.forEach { uri -> context.contentResolver.query(uri, arrayOf(MediaStore.Images.Media.IS_PENDING, MediaStore.Images.Media.MIME_TYPE), null, null, null)!!.use { cursor ->
                    assertTrue(cursor.moveToFirst()); assertEquals(0, cursor.getInt(0)); assertEquals("image/png", cursor.getString(1))
                } } } finally { uris.forEach { context.contentResolver.delete(it, null, null) } }
            }
        } finally { files.forEach(File::delete) }
    }
    @Test fun longPersonalNotesAndTagsAreCompleteOnNativeMeasuredContinuationPages() {
        val note = "这是那天的真实笔记。 Keep every sentence. هذه ملاحظة.\n".repeat(300).trim()
        val card = content(catalog.recipe("daiquiri")!!, true).copy(note = note, tags = listOf("Long tag ".repeat(100)))
        val pages = typography("ar").prepare(card, ShareCardStyle.classic, SharePaper.chalkboard, catalog)
        assertTrue(pages.size > 1)
        assertEquals(note, pages.flatMap { it.layout.texts }.filter { it.role == "note" }.joinToString("") { it.request.text })
        pages.forEach(::assertPageBounds)
        val last = render(pages.last()); try { last.save(File(evidence, "journal-long-last-page.png")) } finally { last.recycle() }
    }
    @Test fun photoDecodeIsBoundedUprightAndRenderedAsAnActualPolaroid() {
        val directory = File(context.cacheDir, "share-test-photo").apply { mkdirs() }; val file = File(directory, "rotated.jpg")
        val source = Bitmap.createBitmap(600, 1200, Bitmap.Config.ARGB_8888)
        source.eraseColor(android.graphics.Color.rgb(192, 83, 49)); source.save(file, Bitmap.CompressFormat.JPEG); source.recycle()
        ExifInterface(file).apply { setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_ROTATE_90.toString()); saveAttributes() }
        val upright = SharePhotos.decode(file)
        try {
            assertEquals(1200, upright.width); assertEquals(600, upright.height)
            val card = ShareCardContent(title = "My own evening", date = "2026/10/23", weekday = "Friday", time = "21:40", rating = 5, note = "A private journal entry.", hasPhoto = true, journal = true)
            val pages = typography("en").prepare(card, ShareCardStyle.classic, SharePaper.chalkboard, catalog)
            val image = render(pages.first(), upright)
            try { image.save(File(evidence, "journal-polaroid.png")); assertTrue(pages.first().layout.illustrations.any { it.kind == ShareIllustrationKind.photo }) } finally { image.recycle() }
        } finally { upright.recycle(); file.delete(); directory.delete() }
    }
    @Test fun cancelledExportLeavesNoPartialFilesAndCanBeRetried() = runBlocking {
        val directory = File(context.cacheDir, "exports/share-cards")
        val pages = typography("zh-Hans").prepare(content(catalog.recipe("zombie")!!), ShareCardStyle.recipe, SharePaper.paper, catalog)
        val before = directory.listFiles().orEmpty().map { it.name }.toSet()
        try { withTimeout(1) { ShareImageExporter.export(context, pages, null, true) }; fail("Rendering should exceed the cancellation deadline") }
        catch (_: TimeoutCancellationException) { }
        assertTrue(directory.listFiles().orEmpty().filter { it.name !in before }.isEmpty())
        val retried = ShareImageExporter.export(context, pages, null, true)
        try { assertTrue(retried.all { it.isFile && it.length() > 1000 }) } finally { retried.forEach(File::delete) }
    }
    private fun assertPageBounds(page: PreparedSharePage) {
        assertTrue(page.layout.height in ShareCardPlanner.minimumHeight..ShareCardPlanner.maximumHeight)
        page.texts.forEach { (box, native) ->
            assertTrue("${box.role} horizontal overflow", box.bounds.x >= 0 && box.bounds.right <= page.layout.width)
            assertTrue("${box.role} vertical overflow", box.bounds.y >= 0 && box.bounds.y + native.size.height <= page.layout.height + .1)
            assertEquals(native.size.height.toDouble(), box.bounds.height, .1)
        }
    }
    private fun render(page: PreparedSharePage, photo: Bitmap? = null, watercolor: Boolean = true): Bitmap {
        val image = Bitmap.createBitmap(1080, (page.layout.height * 3).roundToInt(), Bitmap.Config.ARGB_8888)
        CanvasDrawScope().draw(Density(1f), LayoutDirection.Ltr, Canvas(image.asImageBitmap()), Size(image.width.toFloat(), image.height.toFloat())) { paintShareCard(page, photo?.asImageBitmap(), watercolor) }
        return image
    }
    private fun Bitmap.save(file: File, format: Bitmap.CompressFormat = Bitmap.CompressFormat.PNG) { file.outputStream().use { check(compress(format, 100, it)) } }
}
