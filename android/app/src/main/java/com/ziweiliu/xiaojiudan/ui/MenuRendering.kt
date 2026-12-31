package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.content.ContentValues
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalFontFamilyResolver
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import androidx.lifecycle.compose.LifecycleStartEffect
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.*
import com.ziweiliu.xiaojiudan.ui.coast.CoastPrint
import com.ziweiliu.xiaojiudan.ui.coast.fitPrint
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import java.io.File
import androidx.compose.ui.graphics.toArgb
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.ink.InkColors
import com.ziweiliu.xiaojiudan.ui.ink.InkType
import com.ziweiliu.xiaojiudan.ui.ink.PaperGrain
import com.ziweiliu.xiaojiudan.ui.paint.PigmentPlates
import com.ziweiliu.xiaojiudan.ui.paint.PigmentPress
import com.ziweiliu.xiaojiudan.ui.paint.ShapeEasel
import java.util.UUID
import kotlin.math.floor
import kotlin.math.min
import kotlin.math.sqrt
import kotlin.math.roundToInt

internal data class PreparedMenuPage(val layout: MenuPageLayout, val text: List<Pair<MenuTextLayout, TextLayoutResult>>, val words: L10n)

/** Measures and sets the type of a page. Paintings that carry their title take their height from it, so whoever orders one needs this too. */
internal class MenuTypesetter(private val words: L10n, private val fonts: Map<MenuFont, FontFamily>, private val setter: () -> TextMeasurer) : MenuTextMeasure {
    private val measurer = setter()
    /** The same for another thread: a measurer keeps what it has set and is not to be shared. */
    fun aside() = MenuTypesetter(words, fonts, setter)
    fun measure(request: MenuTextRequest, constrained: Boolean = true): TextLayoutResult = measurer.measure(
        text = AnnotatedString(request.text), style = TextStyle(fontFamily = fonts[request.font], fontWeight = when (request.font) { MenuFont.poster -> FontWeight.Black; MenuFont.broad -> FontWeight.Bold; MenuFont.posterLight -> FontWeight.Medium; MenuFont.marker -> if (words.language == "zh-Hans" || words.language in InkType.latinLanguages) null else FontWeight.Bold; else -> null }, fontSize = request.fontSize.sp,
            lineHeight = (request.fontSize * 1.25 + request.lineSpacing).sp, letterSpacing = request.tracking.sp,
            // Balance short centered notes, especially in the narrow column beside a glass.
            lineBreak = if (request.fontSize >= 27 ||
                (request.font == MenuFont.body && request.alignment == MenuAlignment.center && request.text.length <= 120)
            ) LineBreak.Heading else LineBreak.Simple,
            textDirection = if (words.isRTL) TextDirection.Rtl else TextDirection.Ltr,
            textAlign = when (request.alignment) { MenuAlignment.leading -> TextAlign.Start; MenuAlignment.center -> TextAlign.Center; MenuAlignment.trailing -> TextAlign.End }),
        constraints = if (constrained) floor(request.width).toInt().coerceAtLeast(1).let { Constraints(minWidth = it, maxWidth = it) } else Constraints(),
        overflow = TextOverflow.Visible, softWrap = constrained)
    override fun height(request: MenuTextRequest) = measure(request).size.height.toDouble()
    override fun preferredWidth(request: MenuTextRequest) = measure(request, false).size.width.toDouble()
}

@Composable internal fun rememberTypesetter(): MenuTypesetter {
    val words = LocalWords.current
    val assets = LocalContext.current.assets
    val fonts = remember(assets, words.language) {
        val chinese = FontFamily(Font("Fonts/LXGWWenKaiGB-Regular.ttc", assets))
        val serif = FontFamily(Font("Fonts/InstrumentSerif-Regular.ttf", assets))
        mapOf(MenuFont.title to if (words.isChinese) chinese else serif,
            MenuFont.body to if (words.isChinese) chinese else FontFamily(Font("Fonts/InstrumentSans-Regular.ttf", assets)),
            MenuFont.english to FontFamily(Font("Fonts/InstrumentSerif-Italic.ttf", assets)), MenuFont.serif to serif, MenuFont.hand to FontFamily(Font("Fonts/Caveat-VF.ttf", assets)),
            MenuFont.face to when (words.language) {
                "zh-Hans" -> FontFamily(Font("Fonts/LXGWWenKaiGB-Medium.ttc", assets))
                in InkType.latinLanguages -> serif
                else -> FontFamily.Default
            },
            MenuFont.sign to when (words.language) {
                "zh-Hans" -> FontFamily(Font("Fonts/NotoSerifSC-Bold.ttf", assets))
                in InkType.latinLanguages -> serif
                else -> FontFamily.Default
            },
            MenuFont.broad to if (words.language == "zh-Hans") FontFamily(Font("Fonts/NotoSerifSC-Bold.ttf", assets, FontWeight.Bold)) else FontFamily.Serif,
            MenuFont.marker to when (words.language) {
                // Among its Latin letters there is no ã, ä or ı, which English names have too.
                "zh-Hans" -> FontFamily(Font("Fonts/LXGWMarkerGothic-Regular.ttf", assets))
                in InkType.latinLanguages -> FontFamily(Font("Fonts/InstrumentSans-Bold.ttf", assets))
                else -> FontFamily.Default
            },
            MenuFont.poster to if (words.language in InkType.latinLanguages) FontFamily(Font("Fonts/InstrumentSans-Bold.ttf", assets, FontWeight.Black)) else FontFamily.Default,
            MenuFont.posterLight to if (words.language in InkType.latinLanguages) FontFamily(Font("Fonts/InstrumentSans-Regular.ttf", assets, FontWeight.Medium)) else FontFamily.Default)
    }
    val resolver = LocalFontFamilyResolver.current
    val direction = if (words.isRTL) LayoutDirection.Rtl else LayoutDirection.Ltr
    return remember(words, fonts, resolver, direction) { MenuTypesetter(words, fonts) { TextMeasurer(resolver, Density(1f, 1f), direction, cacheSize = 512) } }
}

/** Layout at a constant design density; the exact shaped glyphs are reused for preview and export. */
@Composable internal fun rememberMenuPages(menu: DrinkMenu, catalog: Catalog, programs: Map<String, PreparationProgram> = emptyMap()): List<PreparedMenuPage> {
    val words = LocalWords.current; val type = rememberTypesetter()
    return remember(menu, catalog, words, type, programs) {
        MenuLayoutPlanner(type, cut = PigmentPlates::cut).plan(menu.layered(programs), catalog, words).map { page -> PreparedMenuPage(page, page.texts.map { it to type.measure(it.request) }, words) }
    }
}

/** Load all drinks (at most 100), sampling long sheets at half resolution, decoded away from the UI. */
private fun pagePictures(context: Context, page: PreparedMenuPage, exporting: Boolean = false): Map<String, ImageBitmap> {
    val entries = page.layout.entries
    val style = page.layout.template
    // The largest original is 840². Keep at most five full plates in memory
    // and halve both axes for each larger page tier.
    val sample = when {
        entries.size > 32 -> 8
        entries.size > 12 -> 4
        !exporting && (!style.isPrint || entries.size > 6) -> 4
        !exporting && style != MenuPosterStyle.poem -> 2
        entries.size > 5 -> 2
        else -> 1
    }
    val standing = style == MenuPosterStyle.group || style == MenuPosterStyle.light
    // What is painted into a sheet needs no picture beside it.
    val drinks = entries.asSequence().filter { it.illustration.width > 0 && !style.isPicture }.mapNotNull { cell ->
        val recipe = cell.entry.recipe
        val path = CoastArt.original(recipe)
        // A glass on a painted table is lifted off its own sheet; it stays opaque however pale it is.
        val bitmap = (if (standing && PigmentPlates.cut(recipe) != null) PigmentPlates.lifted(context, recipe.id, recipe.glass) else null)
            ?: (if (path != null && style == MenuPosterStyle.cut) CoastArt.load(context, "Coast/cuts/${recipe.id}.webp", if (exporting) maxOf(1, sample / 2) else 2) else null)
            ?: if (path != null) CoastArt.load(context, path, sample) else CoastPrint.load(context, recipe, small = sample >= 4, dense = sample == 8)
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
    val blot = if (style == MenuPosterStyle.poem) CoastArt.load(context, "Coast/$POEM_BLOT.webp", if (exporting) 1 else 2) else null
    return (drinks + prints).toMap() + listOfNotNull(blot?.let { POEM_BLOT to it })
}

/** Everything a page is printed with. The paint of a long image is laid a little smaller, so the whole stays within one page's memory. */
private suspend fun pagePlates(context: Context, page: PreparedMenuPage, exporting: Boolean = false, edge: PrintEdge = PrintEdge.page, width: Int = MenuPigments.WIDTH,
    turn: PigmentPress.Turn = PigmentPress.Turn.page): PagePlates {
    val paintings = page.layout.paintings
    val sheets = paintings.map { PigmentPress.print(context, it.order, min(width, PigmentPress.width(context, paintings.size)), edge, turn) }
    return PagePlates(withContext(CoastArt.worker) { pagePictures(context, page, exporting) }, sheets)
}

/** The page as it stands until its paint is dry: the same places and colours, made in a moment. */
private suspend fun draftPlates(context: Context, page: PreparedMenuPage, edge: PrintEdge, width: Int): PagePlates? {
    val layout = page.layout
    val sheets = layout.paintings.map { PigmentPress.draft(context, it.order, edge, width) ?: return null }
    if (sheets.isEmpty()) return null
    val standing = layout.template == MenuPosterStyle.group || layout.template == MenuPosterStyle.light
    val glasses = if (!standing) emptyMap() else withContext(CoastArt.worker) {
        layout.paintings.flatMap { painting -> painting.order.drinks.mapIndexedNotNull { i, drink -> PigmentPlates.sketch(context, drink)?.let { layout.entries[painting.first + i].entry.id to it } } }.toMap()
    }
    return PagePlates(glasses, sheets)
}

/** A page its glasses can stand on before it is painted. */
private val PreparedMenuPage.stands get() = layout.paintings.any { MenuPigments.plan(it.order).job is PrintJob.Standing }

/** A window before its glass, or paper before its dye: the drinks alone. */
private suspend fun standingPlates(context: Context, page: PreparedMenuPage): PagePlates = withContext(CoastArt.worker) {
    PagePlates(page.layout.paintings.flatMap { painting -> val job = MenuPigments.plan(painting.order).job as? PrintJob.Standing; painting.order.drinks.mapIndexedNotNull { i, drink ->
        (if (painting.order.style == MenuPosterStyle.night) PigmentPlates.lamplit(context, drink) else if (drink.plate == null) (if (job == null) ShapeEasel.cup(drink, 256) else ShapeEasel.cup(drink, 256, job.behind(i))).asImageBitmap() else PigmentPlates.sketch(context, drink))?.let { page.layout.entries[painting.first + i].entry.id to it }
    } }.toMap())
}

/** The colours of a cover, made on the spot. A page its glasses can stand on has none to lay: its ground is drawn with the blank print. */
private fun flatPlates(page: PreparedMenuPage, edge: PrintEdge): PagePlates? {
    val layout = page.layout
    if (page.stands) return PagePlates()
    val sheets = layout.paintings.map { PigmentPress.flat(it.order, edge) ?: return null }
    return if (sheets.isEmpty()) null else PagePlates(sheets = sheets)
}

/** What is already dry, so leafing back to a page never waits. Without a `width` any size will do, until the right one is there. */
private fun dryPlates(context: Context, page: PreparedMenuPage, edge: PrintEdge, width: Int?): PagePlates? {
    val layout = page.layout
    if (layout.paintings.isEmpty() || layout.allDecorations.isNotEmpty()) return null
    val sheets = layout.paintings.map { (if (width == null) PigmentPress.near(it.order, edge) else PigmentPress.ready(it.order, min(width, PigmentPress.width(context, layout.paintings.size)), edge)) ?: return null }
    if (layout.template.isPicture) return PagePlates(sheets = sheets)
    val glasses = layout.entries.filter { it.illustration.width > 0 }.associate { cell ->
        cell.entry.id to (cell.entry.recipe.takeIf { PigmentPlates.cut(it) != null }?.let { PigmentPlates.kept(it.id) } ?: return null)
    }
    return PagePlates(glasses, sheets)
}

/** Lay the neighbouring sheets out to dry. `edge` is how each of them will meet the paper round it. */
internal suspend fun dryAhead(context: Context, menu: DrinkMenu, catalog: Catalog, words: L10n, programs: Map<String, PreparationProgram>, page: Int, styles: List<MenuPosterStyle>, type: MenuTypesetter, edge: (MenuPageLayout) -> PrintEdge) {
    val aside = type.aside()
    for (style in styles.filter { it in MenuPosterStyle.pigments || it.isPicture }) {
        // A picture with its title inside is as tall as that needs, so it has to be planned with the type it will be shown with.
        val layout = withContext(CoastArt.worker) {
            MenuLayoutPlanner(aside, cut = PigmentPlates::cut).plan(menu.withPosterStyle(style).layered(programs), catalog, words).getOrNull(page)
        } ?: continue
        layout.paintings.forEach { painting ->
            PigmentPress.print(context, painting.order, PigmentPress.width(context, layout.paintings.size), edge(layout), PigmentPress.Turn.ahead)
            if (style == MenuPosterStyle.group || style == MenuPosterStyle.light) withContext(CoastArt.worker) {
                painting.order.drinks.forEach { PigmentPlates.lifted(context, it) }
            }
        }
    }
}

private fun DrinkMenu.layered(programs: Map<String, PreparationProgram>) =
    copy(drinks = drinks.map { drink -> drink.copy(snapshot = drink.snapshot.copy(recipe = drink.snapshot.recipe.withArtworkLayers(programs[drink.snapshot.recipe.id]))) })

/** `onto`: the page a menu is shown on, when both are the same paper and should read as one sheet. */
internal fun DrawScope.paintMenuPage(
    page: PreparedMenuPage, plates: PagePlates = PagePlates(), paper: InkColors? = null,
) {
    // A page made from the pictures of the drinks is a sheet of its own on any paper.
    val onto = paper.takeIf { !page.layout.template.isPicture }
    val layout = page.layout
    val factor = size.height / layout.height.toFloat()
    withTransform({ scale(size.width / layout.width.toFloat(), factor, Offset.Zero) }) {
        if (layout.template.isPrint) {
            paintPrint(page, plates, onto, density / factor)
            return@withTransform
        }
        drawRect(onto?.paper ?: artColor(layout.palette.paper), size = Size(layout.width.toFloat(), layout.height.toFloat()))
        paintMenuDecorations(layout, MenuDecorationLayer.Background, plates.pictures)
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
        paintMenuDecorations(layout, MenuDecorationLayer.Foreground, plates.pictures)
        if (onto != null) drawRect(PaperGrain.brush(onto.night, density / factor), size = Size(layout.width.toFloat(), layout.height.toFloat()),
            alpha = if (onto.night) .15f else .11f, blendMode = if (onto.night) BlendMode.Screen else BlendMode.Multiply)
    }
}

/** The last drafts shown, by the very sheet they were made for: a picture left before it was dry comes back as it was seen. */
private val drafts = kotlin.collections.ArrayDeque<Triple<PreparedMenuPage, PrintEdge, PagePlates>>()
private fun keptDraft(sheet: PreparedMenuPage, edge: PrintEdge) = drafts.firstOrNull { it.first === sheet && it.second == edge }?.third
private fun keepDraft(sheet: PreparedMenuPage, edge: PrintEdge, plates: PagePlates) {
    drafts.removeAll { it.first === sheet && it.second == edge }
    drafts.addLast(Triple(sheet, edge, plates))
    if (drafts.size > 6) drafts.removeFirst()
}

/**
 * A page as printed. `onto` is the paper it lies on when that is its own; `edge` is how far its paint then stops short of it.
 * Without its `ground` it is a cover: its first frame has its colours already, and a table stays plain paper until its
 * glasses stand on it. `onDry` is told once the sheet has all its paint.
 */
@Composable internal fun MenuArtwork(sheet: PreparedMenuPage, modifier: Modifier, onto: InkColors? = null, edge: PrintEdge = PrintEdge.page, width: Int = MenuPigments.WIDTH,
    ground: Boolean = true, onDry: () -> Unit = {}) {
    val told by rememberUpdatedState(onDry)
    val context = LocalContext.current.applicationContext
    val motion = rememberMotionAllowed()
    // Keep the previous complete sheet until all pigment and glasses for the new one have arrived.
    var prepared by remember { mutableStateOf(dryPlates(context, sheet, edge, width)?.let { sheet to it }) }
    var laid by remember { mutableStateOf(prepared?.let { Triple(sheet, edge, width) }) }
    val drying = remember { Animatable(if (prepared == null) 0f else 1f) }
    var draft by remember { mutableStateOf(if (prepared == null) (dryPlates(context, sheet, edge, null) ?: keptDraft(sheet, edge))?.let { sheet to it } else null) }
    val coming = remember { Animatable(if (draft == null) 0f else 1f) }
    val flat = remember(sheet, edge) { if (ground || prepared != null || draft != null) null else flatPlates(sheet, edge) }
    var under by remember { mutableStateOf<Pair<PreparedMenuPage, PagePlates>?>(null) }
    var absences by remember { mutableIntStateOf(0) }
    LifecycleStartEffect(Unit) { onStopOrDispose { absences++ } }
    LaunchedEffect(sheet, edge) {
        if (prepared != null || draft?.first === sheet || !sheet.layout.template.isPrint) return@LaunchedEffect
        if (sheet.stands) {
            val standing = standingPlates(context, sheet)
            if (prepared == null) { draft = sheet to standing; coming.snapTo(1f) }
        }
        val quick = if (prepared == null) draftPlates(context, sheet, edge, width) else null
        if (quick == null || prepared != null) return@LaunchedEffect
        under = draft
        coming.snapTo(0f)
        draft = sheet to quick
        keepDraft(sheet, edge, quick)
        // Over nothing at all it comes quickly.
        if (motion) coming.animateTo(1f, tween(if (under == null) 90 else 220)) else coming.snapTo(1f)
    }
    LaunchedEffect(sheet, edge, width, absences) {
        val wanted = Triple(sheet, edge, width)
        // The system may refuse to paint while the app is leaving the screen. Ask again, and once more on its return.
        val waits = listOf(0L, 1_500L, 6_000L)
        for (wait in waits) {
            if (laid != wanted) {
                delay(wait)
                val plates = pagePlates(context, sheet, edge = edge, width = width, turn = if (width < MenuPigments.WIDTH) PigmentPress.Turn.cover else PigmentPress.Turn.page)
                // A sheet that could not be made never takes the place of one that can be looked at.
                if (plates.sheets.none { it == null } || wait == waits.last() && draft == null) prepared = sheet to plates
                if (plates.finished) laid = wanted
            }
            if (prepared == null) continue
            if (motion) drying.animateTo(1f, tween(350)) else drying.snapTo(1f)
            draft = null; under = null
            if (laid == wanted) { drafts.removeAll { it.first === sheet }; told(); break }
        }
    }
    val dried by remember { derivedStateOf { drying.value == 1f } }
    val state = if (dried && laid == Triple(sheet, edge, width)) "dry" else draft?.let { if (it.second.sheets.isEmpty()) "standing" else "draft" } ?: "wet"
    Canvas(modifier.testTag("menus.artwork.$state")) {
        // The paint dries onto a sheet that already carries its title, so a slow first print is never an empty screen.
        val dry = drying.value
        if (dry < 1f && sheet.layout.template.isPrint && (ground || draft != null || flat != null)) withTransform({ scale(size.width / sheet.layout.width.toFloat(), size.height / sheet.layout.height.toFloat(), Offset.Zero) }) {
            paintBlankPrint(sheet, onto.takeIf { !sheet.layout.template.isPicture })
        }
        fun lay(ready: PreparedMenuPage, plates: PagePlates, cover: Float) {
            if (cover >= 1f) return paintMenuPage(ready, plates, onto)
            val beside = size.width * edge.of(ready.layout.template).spare.toFloat()
            drawIntoCanvas { canvas ->
                canvas.saveLayer(androidx.compose.ui.geometry.Rect(-beside, 0f, size.width + beside, size.height), Paint().apply { alpha = cover })
                paintMenuPage(ready, plates, onto)
                canvas.restore()
            }
        }
        if (dry < 1f && (draft == null || under == null && coming.value < 1f) && flat != null && flat.sheets.isNotEmpty()) lay(sheet, flat, 1f)
        if (dry < 1f) under?.let { (ready, plates) -> lay(ready, plates, 1f) }
        if (dry < 1f) draft?.let { (ready, plates) -> lay(ready, plates, coming.value) }
        prepared?.let { (ready, plates) -> lay(ready, plates, dry) }
    }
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
