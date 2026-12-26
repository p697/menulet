package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.content.ContentValues
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFontFamilyResolver
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.*
import com.ziweiliu.xiaojiudan.ui.coast.CoastPrint
import com.ziweiliu.xiaojiudan.ui.coast.fitPrint
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import java.io.File
import androidx.compose.ui.graphics.toArgb
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import java.util.UUID
import kotlin.math.floor
import kotlin.math.sqrt
import kotlin.math.roundToInt

internal data class PreparedMenuPage(val layout: MenuPageLayout, val text: List<Pair<MenuTextLayout, TextLayoutResult>>, val words: L10n)

/** Layout at a constant design density; the exact shaped glyphs are reused for preview and export. */
@Composable internal fun rememberMenuPages(menu: DrinkMenu, catalog: Catalog, programs: Map<String, PreparationProgram> = emptyMap()): List<PreparedMenuPage> {
    val words = LocalWords.current
    val assets = LocalContext.current.assets
    val fonts = remember(assets, words.language) {
        val chinese = FontFamily(Font("Fonts/LXGWWenKaiGB-Regular.ttc", assets))
        val serif = FontFamily(Font("Fonts/InstrumentSerif-Regular.ttf", assets))
        mapOf(MenuFont.title to if (words.isChinese) chinese else serif,
            MenuFont.body to if (words.isChinese) chinese else FontFamily(Font("Fonts/InstrumentSans-Regular.ttf", assets)),
            MenuFont.english to FontFamily(Font("Fonts/InstrumentSerif-Italic.ttf", assets)), MenuFont.serif to serif, MenuFont.hand to FontFamily(Font("Fonts/Caveat-VF.ttf", assets)))
    }
    val resolver = LocalFontFamilyResolver.current
    val direction = if (words.isRTL) LayoutDirection.Rtl else LayoutDirection.Ltr
    val measurer = remember(resolver, direction) { TextMeasurer(resolver, Density(1f, 1f), direction, cacheSize = 512) }
    return remember(menu, catalog, words, measurer, fonts, programs) {
        fun measure(request: MenuTextRequest, constrained: Boolean = true): TextLayoutResult = measurer.measure(
            text = AnnotatedString(request.text), style = TextStyle(fontFamily = fonts[request.font], fontSize = request.fontSize.sp,
                lineHeight = (request.fontSize * 1.25 + request.lineSpacing).sp, letterSpacing = request.tracking.sp,
                // Balance short centered notes, especially in the narrow column beside a glass.
                lineBreak = if (request.fontSize >= 27 ||
                    (request.font == MenuFont.body && request.alignment == MenuAlignment.center && request.text.length <= 120)
                ) LineBreak.Heading else LineBreak.Simple,
                textDirection = if (words.isRTL) TextDirection.Rtl else TextDirection.Ltr,
                textAlign = when (request.alignment) { MenuAlignment.leading -> TextAlign.Start; MenuAlignment.center -> TextAlign.Center; MenuAlignment.trailing -> TextAlign.End }),
            constraints = if (constrained) floor(request.width).toInt().coerceAtLeast(1).let { Constraints(minWidth = it, maxWidth = it) } else Constraints(),
            overflow = TextOverflow.Visible, softWrap = constrained)
        val native = object : MenuTextMeasure {
            override fun height(request: MenuTextRequest) = measure(request).size.height.toDouble()
            override fun preferredWidth(request: MenuTextRequest) = measure(request, false).size.width.toDouble()
        }
        val artworkMenu = menu.copy(drinks = menu.drinks.map { drink -> drink.copy(snapshot = drink.snapshot.copy(recipe = drink.snapshot.recipe.withArtworkLayers(programs[drink.snapshot.recipe.id]))) })
        MenuLayoutPlanner(native).plan(artworkMenu, catalog, words).map { page -> PreparedMenuPage(page, page.texts.map { it to measure(it.request) }, words) }
    }
}

/** Load all drinks (at most 100), sampling long sheets at half resolution, decoded away from the UI. */
private fun pagePlates(context: Context, page: PreparedMenuPage, exporting: Boolean = false): Map<String, ImageBitmap> {
    val entries = page.layout.entries
    // The largest original is 840². Keep at most five full plates in memory
    // and halve both axes for each larger page tier.
    val sample = when {
        entries.size > 32 -> 8
        entries.size > 12 -> 4
        !exporting && (!page.layout.template.isPrint || entries.size > 6) -> 4
        !exporting && page.layout.template != MenuPosterStyle.poem -> 2
        entries.size > 5 -> 2
        else -> 1
    }
    val pictures = page.layout.template != MenuPosterStyle.swatch
    val drinks = entries.asSequence().filter { pictures && it.illustration.width > 0 }.mapNotNull { cell ->
        val recipe = cell.entry.recipe
        val path = CoastArt.original(recipe)
        val cut = if (path != null && page.layout.template == MenuPosterStyle.cut)
            CoastArt.load(context, "Coast/cuts/${recipe.id}.webp", if (exporting) maxOf(1, sample / 2) else 2)
            else null
        val bitmap = cut ?: if (path != null) CoastArt.load(context, path, sample)
            else CoastPrint.load(context, recipe, small = sample >= 4, dense = sample == 8)
        bitmap?.let { cell.entry.id to it }
    }
    val prints = page.layout.allDecorations.asSequence().distinctBy { it.plateKey() }.mapNotNull { prop ->
        val key = prop.plateKey() ?: return@mapNotNull null
        val image = if (prop.kind == MenuDecorationKind.print) {
            CoastArt.load(context, "Coast/" + prop.asset + ".webp", if (exporting || prop.asset == "menu-orbit") 1 else 2)
        } else prop.ingredient?.let { CoastArt.load(context, "Coast/" + it.shelfArt(), 2) }
            ?: prop.asset?.let { tablePrint(context, it, page.words, artColor(page.layout.palette.ink).toArgb()) }
        image?.let { key to it }
    }
    val masks = page.layout.paperMasks().mapNotNull { key ->
        CoastArt.load(context, "Coast/$key.webp", if (exporting) 1 else 2)?.let { key to it }
    }
    return (drinks + prints + masks.asSequence()).toMap()
}

internal fun DrawScope.paintMenuPage(
    page: PreparedMenuPage, plates: Map<String, ImageBitmap> = emptyMap(),
) {
    val layout = page.layout
    val factor = size.width / layout.width.toFloat()
    withTransform({ scale(factor, factor, Offset.Zero) }) {
        if (layout.template.isPrint) {
            paintPrint(page, plates)
            return@withTransform
        }
        drawRect(artColor(layout.palette.paper), size = Size(layout.width.toFloat(), layout.height.toFloat()))
        paintMenuDecorations(layout, MenuDecorationLayer.Background, plates)
        layout.entries.forEach { entry ->
            val rect = entry.illustration
            if (rect.width > 0 && rect.height > 0) translate(rect.x.toFloat(), rect.y.toFloat()) {
                val plate = plates[entry.entry.id]
                if (plate != null) fitPrint(plate, Size(rect.width.toFloat(), rect.height.toFloat()))
            }
        }
        page.text.forEach { (text, measured) ->
            val color = when (text.ink) { MenuInk.primary -> layout.palette.ink; MenuInk.soft -> layout.palette.soft; MenuInk.faint -> layout.palette.faint; MenuInk.accent -> layout.palette.accent; MenuInk.gold -> layout.palette.gold }
            drawText(measured, color = artColor(color), topLeft = Offset(text.bounds.x.toFloat(), text.bounds.y.toFloat()))
        }
        paintMenuDecorations(layout, MenuDecorationLayer.Foreground, plates)
    }
}

@Composable internal fun MenuArtwork(page: PreparedMenuPage, modifier: Modifier) {
    val context = LocalContext.current.applicationContext
    // Keep the previous complete sheet until all pigment and glasses for the new one have arrived.
    val prepared by produceState<Pair<PreparedMenuPage, Map<String, ImageBitmap>>?>(null, page) {
        value = page to withContext(CoastArt.worker) { pagePlates(context, page) }
    }
    Canvas(modifier) { prepared?.let { (ready, plates) -> paintMenuPage(ready, plates) } }
}

/** One page at a time. 16MP ceiling prevents long-image exports allocating unbounded native memory. */
internal object MenuImageExporter {
    suspend fun export(context: Context, pages: List<PreparedMenuPage>, gallery: Boolean): List<File> = withContext(Dispatchers.Default) {
        require(pages.isNotEmpty())
        val files = mutableListOf<File>()
        val pending = mutableListOf<Uri>()
        val stamp = UUID.randomUUID().toString()
        val directory = File(context.cacheDir, "exports").apply { mkdirs() }
        try {
            for ((index, page) in pages.withIndex()) {
                currentCoroutineContext().ensureActive()
                val ratio = page.layout.height / page.layout.width
                val width = minOf(1760, sqrt(16_000_000.0 / ratio).toInt(), (16000 / ratio).toInt()).coerceAtLeast(1)
                val height = (width * ratio).roundToInt().coerceAtLeast(1)
                val plates = pagePlates(context, page, exporting = true)
                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                try {
                    CanvasDrawScope().draw(Density(1f), LayoutDirection.Ltr, Canvas(bitmap.asImageBitmap()), Size(width.toFloat(), height.toFloat())) { paintMenuPage(page, plates) }
                    val file = File(directory, "Menulet-$stamp-${index + 1}.png")
                    files += file
                    withContext(Dispatchers.IO) { file.outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) } }
                } finally { bitmap.recycle() }
            }
            if (gallery) {
                check(Build.VERSION.SDK_INT >= 29)
                withContext(Dispatchers.IO) {
                    files.forEach { file ->
                        currentCoroutineContext().ensureActive()
                        val values = ContentValues().apply {
                            put(MediaStore.Images.Media.DISPLAY_NAME, file.name); put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                            put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Menulet")
                            put(MediaStore.Images.Media.IS_PENDING, 1)
                        }
                        val uri = requireNotNull(context.contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values))
                        pending += uri
                        requireNotNull(context.contentResolver.openOutputStream(uri)).use { output -> file.inputStream().use { it.copyTo(output) } }
                    }
                    currentCoroutineContext().ensureActive()
                    pending.forEach { uri -> context.contentResolver.update(uri, ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }, null, null) }
                }
            }
            files
        } catch (failure: Throwable) {
            pending.forEach { runCatching { context.contentResolver.delete(it, null, null) } }
            files.forEach(File::delete)
            throw failure
        }
    }
}
