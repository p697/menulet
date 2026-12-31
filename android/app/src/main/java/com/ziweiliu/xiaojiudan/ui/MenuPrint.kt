package com.ziweiliu.xiaojiudan.ui

import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.drawText
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.*
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import com.ziweiliu.xiaojiudan.ui.coast.fitPrint
import com.ziweiliu.xiaojiudan.ui.ink.InkColors
import com.ziweiliu.xiaojiudan.ui.ink.PaperGrain
import com.ziweiliu.xiaojiudan.ui.paint.MemphisEasel
import com.ziweiliu.xiaojiudan.ui.paint.PaintShelf
import com.ziweiliu.xiaojiudan.ui.paint.PigmentPress
import kotlin.math.*

/** What a page is printed with: its pictures by drink and ornament, and one sheet of paint for each of its paintings. */
internal class PagePlates(val pictures: Map<String, ImageBitmap> = emptyMap(), val sheets: List<PigmentPress.Sheet?> = emptyList()) {
    operator fun get(key: String) = pictures[key]
    /** False while the graphics device still owes this page a sheet. */
    val finished get() = sheets.none { it == null || it.plain }
}

/** The colours of everything on and beside a menu's own paper. */
internal val MenuPaper.colors get() = when (this) { MenuPaper.ivory -> InkColors.day; MenuPaper.kraft -> InkColors.kraft; MenuPaper.chalkboard -> InkColors.night }

/** The dot of paint that signs a poem. */
internal const val POEM_BLOT = "menu-bloom-0"

private val ivory = Color(0xFFFAF6EB)
private val forest = Color(0xFF173A34)

private fun MenuEntryLayout.paint(): Color {
    val colors = entry.recipe.look.colors
    val base = artColor(colors.firstOrNull() ?: "#ADBFCB")
    return expandedInk(if (colors.size > 1) base.mix(artColor(colors.last()), .24f) else base)
}

private fun expandedInk(color: Color): Color {
    val high = maxOf(color.red, color.green, color.blue)
    val low = minOf(color.red, color.green, color.blue)
    val gain = when {
        color.luminance() < .56f -> 1.05f
        high - low > .09f -> 2.12f
        else -> return color.mix(if (color.green > color.red) Color(0xFF82ADC9) else Color(0xFFCEA14D), .67f)
    }
    fun stain(value: Float) = (1 - (1 - value) * gain).coerceIn(0f, 1f)
    return Color(stain(color.red), stain(color.green), stain(color.blue))
}

// Plates of lead over stained glass, with pale lettering in them.
private val lead = Color(0xFF17151B)
private val leadEdge = Color(0xFF55505E)
private val leadType = Color(0xFFFFE9B0)
private fun DrawScope.leadPlate(box: MenuRect) {
    val at = Offset(box.x.toFloat(), box.y.toFloat()); val size = Size(box.width.toFloat(), box.height.toFloat())
    drawRoundRect(lead, at, size, CornerRadius(3f))
    drawRoundRect(leadEdge, at + Offset(.6f, .6f), Size(size.width - 1.2f, size.height - 1.2f), CornerRadius(2.4f), Stroke(1.2f))
}
/** The frame of 彩窗, a hair over its lower edge so that nothing shines through there, and the plate its title stands on. They are there before the glass is. */
private fun DrawScope.windowFrame(painting: MenuPainting) {
    drawRect(lead, Offset(4.5f, painting.top.toFloat() + 4.5f), Size(MenuLayoutPlanner.width.toFloat() - 9, painting.height.toFloat() - 8.5f), style = Stroke(10f))
    painting.sign?.let { leadPlate(it) }
}
/** The light behind the glass, in the colours of the drinks: all there is of a window until its first pieces are cut. */
private fun DrawScope.dimWindow(painting: MenuPainting, job: PrintJob.Window) {
    val unit = MenuLayoutPlanner.width.toFloat(); val at = Offset(0f, painting.top.toFloat()); val size = Size(unit, painting.height.toFloat())
    drawRect(job.ground.color, at, size)
    job.lights { x, y, r, color ->
        drawRect(Brush.radialGradient(listOf(color.color, color.color.copy(alpha = 0f)), Offset(x.toFloat() * unit, at.y + y.toFloat() * unit), r.toFloat() * unit), at, size)
    }
}

/** What a page is until it is painted: its ground, and on it the colours of its drinks where they are going to be. */
private fun DrawScope.dim(painting: MenuPainting) = when (val job = MenuPigments.plan(painting.order).job) {
    is PrintJob.Window -> dimWindow(painting, job)
    is PrintJob.Field -> dimFields(painting, job)
    is PrintJob.Curtain -> dimCurtain(painting, job)
    is PrintJob.Night -> dimNight(painting, job)
    is PrintJob.Mobile -> hangMobile(painting, job)
    is PrintJob.Impasto -> dimImpasto(painting, job)
    is PrintJob.Memphis -> flatMemphis(painting, job)
    is PrintJob.Lily -> washed(painting, Brush.verticalGradient(0f to Color(0xFFC99ABF), .35f to Color(0xFF8F92C4), .72f to Color(0xFF7480B8), 1f to job.ground.color, startY = painting.top.toFloat(), endY = painting.bottom))
    is PrintJob.Dots -> {
        // The view from far off: sky, water, lawn and shade inside their frame.
        washed(painting, Brush.verticalGradient(.18f to Color(0xFFDCDDF2), .21f to Color(0xFF7E9C93), .27f to Color(0xFFA9B2EA), .36f to Color(0xFFB3BBEA), .42f to Color(0xFFD2D545), .56f to Color(0xFFD9D53E), .68f to Color(0xFF7561AE), 1f to Color(0xFF6547A8), startY = painting.top.toFloat(), endY = painting.bottom))
        drawRect(job.ground.color, Offset(6f, painting.top.toFloat() + 6), Size(MenuLayoutPlanner.width.toFloat() - 12, painting.height.toFloat() - 12), style = Stroke(12f))
    }
    is PrintJob.Engraving -> washed(painting, Brush.radialGradient(listOf(Color(0xFFF6E9CD), job.ground.color), Offset(MenuLayoutPlanner.width.toFloat() / 2, (painting.top + painting.height / 2).toFloat()), 280f))
    else -> Unit
}

private val MenuPainting.bottom get() = (top + height).toFloat()
/** Evening water, or old paper. */
private fun DrawScope.washed(painting: MenuPainting, wash: Brush) = drawRect(wash, Offset(0f, painting.top.toFloat()), Size(MenuLayoutPlanner.width.toFloat(), painting.height.toFloat()))

/** 悬 is lines and flat shapes, so all of it hangs there at once. */
private fun DrawScope.hangMobile(painting: MenuPainting, job: PrintJob.Mobile) {
    val unit = MenuLayoutPlanner.width.toFloat() / 1080
    withTransform({ translate(0f, painting.top.toFloat()); scale(unit, unit, Offset.Zero) }) {
        fun Spot.at() = Offset(x.toFloat(), y.toFloat())
        drawRect(job.ground.color, Offset.Zero, Size(1080f, painting.height.toFloat() / unit))
        for (mark in job.marks) when (mark) {
            is MobileMark.Blade -> drawPath(Path().apply { mark.outline.forEachIndexed { i, p -> if (i == 0) moveTo(p.x.toFloat(), p.y.toFloat()) else lineTo(p.x.toFloat(), p.y.toFloat()) }; close() }, mark.color.color)
            is MobileMark.Line -> drawLine(mark.color.color, mark.from.at(), mark.to.at(), mark.weight.toFloat(), StrokeCap.Round, alpha = mark.alpha.toFloat())
            is MobileMark.Dot -> drawCircle(mark.color.color, mark.radius.toFloat(), mark.at.at())
            is MobileMark.Eye -> drawCircle(mark.color.color, mark.radius.toFloat(), mark.at.at(), style = Stroke(mark.weight.toFloat()))
        }
    }
}

/** All of 孟菲斯 but its glasses is flat shapes, so it is there at once. */
private fun DrawScope.flatMemphis(painting: MenuPainting, job: PrintJob.Memphis) {
    val unit = MenuLayoutPlanner.width.toFloat() / 1080
    withTransform({ translate(0f, painting.top.toFloat()); scale(unit, unit, Offset.Zero) }) {
        drawRect(job.ground.color, Offset.Zero, Size(1080f, painting.height.toFloat() / unit))
        // What runs off its sides ends there.
        clipRect(0f, 0f, 1080f, painting.height.toFloat() / unit) { drawIntoCanvas { canvas -> job.marks.forEach { MemphisEasel.lay(canvas.nativeCanvas, it) } } }
    }
}

/** Where the brush of 一笔 is going to go, in thin colour. */
private fun DrawScope.dimImpasto(painting: MenuPainting, job: PrintJob.Impasto) {
    val unit = MenuLayoutPlanner.width.toFloat() / 1080
    withTransform({ translate(0f, painting.top.toFloat()); scale(unit, unit, Offset.Zero) }) {
        drawRect(job.ground.color, Offset.Zero, Size(1080f, painting.height.toFloat() / unit))
        for (mark in job.paint) if (mark is ThickPaint.Stroke) drawPath(Path().apply { mark.line.forEachIndexed { i, p -> if (i == 0) moveTo(p.x.toFloat(), p.y.toFloat()) else lineTo(p.x.toFloat(), p.y.toFloat()) } },
            mark.colors[0].color, alpha = .5f, style = Stroke((mark.half * 1.7).toFloat(), join = StrokeJoin.Round))
    }
}

/** The slips of 一笔, torn off by hand: no two sides quite parallel. */
private fun DrawScope.slips(layout: MenuPageLayout) = layout.paintings.forEach { painting ->
    for (mark in MenuPigments.plan(painting.order).marks) {
        val box = ImpastoPage.slip(layout.entries[painting.first + mark.drink].bounds, mark.angle); val dice = PigmentDice(mark.drink + 7); val left = box.x.toFloat(); val top = box.y.toFloat(); val right = box.right.toFloat(); val low = box.bottom.toFloat()
        val slip = Path().apply {
            listOf(left to top, right to top, right to low, left to low).forEachIndexed { i, (x, y) -> val u = x + (dice.next().toFloat() - .5f) * 3; val v = y + (dice.next().toFloat() - .5f) * 2.4f; if (i == 0) moveTo(u, v) else lineTo(u, v) }
            close()
        }
        rotate(mark.angle.toFloat(), Offset((left + right) / 2, (top + low) / 2)) {
            translate(1f, 2f) { drawPath(slip, Color.Black, alpha = .16f); for (soft in listOf(1.2f, 2.8f)) drawPath(slip, Color.Black, alpha = .09f, style = Stroke(soft, join = StrokeJoin.Round)) }
            drawPath(slip, Color(0xFF141416))
        }
    }
}

/** The room with only its lamp lit. */
private fun DrawScope.dimNight(painting: MenuPainting, job: PrintJob.Night) {
    val unit = MenuLayoutPlanner.width.toFloat() / 1080; val top = painting.top.toFloat(); val size = Size(1080 * unit, painting.height.toFloat())
    drawRect(Brush.verticalGradient(0f to Color(0xFF081F19), .6f to Color(0xFF0C2A22), 1f to job.ground.color, startY = top, endY = top + size.height), Offset(0f, top), size)
    val lamp = Offset(540 * unit, top + job.lamp.toFloat() * unit); val far = job.radius.toFloat() * 1.3f * unit
    drawRect(Brush.radialGradient(listOf(Color(0x808A6A34), Color(0x008A6A34)), lamp, far), Offset(0f, top), size)
}

/** 夜场: gold rules over every row of its caption, and upright ones between two names, which would read on from one to the next. */
private fun DrawScope.captionRules(layout: MenuPageLayout) = layout.paintings.forEach { painting ->
    val unit = MenuLayoutPlanner.width; val gold = Color(0xFFDDBF85); val rows = MenuPigments.plan(painting.order).marks.groupBy { it.y - it.height / 2 }.toSortedMap()
    rows.entries.forEachIndexed { i, (y, marks) ->
        // Without a title there is nothing to rule off above the first names.
        if (i > 0 || painting.first == 0 && layout.header.isNotEmpty()) drawRect(gold, Offset(24f, (painting.top + y * unit - 3.35).toFloat()), Size(NightPage.MEASURE.toFloat(), .7f), alpha = .42f)
        marks.sortedBy { it.x }.drop(1).forEach { mark ->
            val high = mark.height * unit * .56
            drawRect(gold, Offset(((mark.x - mark.width / 2) * unit - 4.35).toFloat(), (painting.top + mark.y * unit - high / 2).toFloat()), Size(.7f, high.toFloat()), alpha = .42f)
        }
    }
}

/** The lengths of paper before they are dyed: one flat colour, and the other from where they are dipped. */
private fun DrawScope.dimCurtain(painting: MenuPainting, job: PrintJob.Curtain) {
    val unit = MenuLayoutPlanner.width.toFloat() / 1080; val top = painting.top.toFloat(); val floor = job.floor.toFloat() * unit
    drawRect(job.ground.color, Offset(0f, top), Size(1080 * unit, painting.height.toFloat()))
    for (hanging in job.hangings) {
        val left = hanging.left.toFloat() * unit; val wide = (hanging.right - hanging.left).toFloat() * unit; val line = (hanging.cup.bottom - hanging.stance * hanging.cup.width * .12 - 8).toFloat() * unit
        drawRect(hanging.up.color, Offset(left, top), Size(wide, floor), alpha = .92f)
        drawRect(hanging.deep.color, Offset(left, top + line), Size(wide, floor - line), alpha = .72f)
    }
}

/** Where the fields of 色域 float, in their own colours, until the first of them is glazed. */
private fun DrawScope.dimFields(painting: MenuPainting, job: PrintJob.Field) {
    val unit = MenuLayoutPlanner.width.toFloat() / 1080; val top = painting.top.toFloat()
    drawRect(job.ground.color, Offset(0f, top), Size(1080 * unit, painting.height.toFloat()))
    for (field in job.fields) {
        val area = field.area; val colors = field.glazes.map { it.main.color }.let { if (it.size == 1) it + it else it }
        for ((out, alpha) in listOf(16f to .16f, 9f to .22f, 2f to .34f, -6f to .5f, -14f to .6f))
            drawRoundRect(Brush.horizontalGradient(colors), Offset(area.x.toFloat() * unit - out, top + area.y.toFloat() * unit - out), Size(area.width.toFloat() * unit + out * 2, area.height.toFloat() * unit + out * 2), CornerRadius(16f + out), alpha = alpha)
    }
}

private fun Color.lettering() = if (luminance() > .25f) Color(0xFF152E2A) else Color(0xFFFFFCF0)
private val Pigment.color get() = Color(r.toFloat(), g.toFloat(), b.toFloat())

/** A sheet of paint and the ink each name on it is set in. Without a graphics device the names still stand on their own colours. */
private fun DrawScope.paintSheet(painting: MenuPainting, sheet: PigmentPress.Sheet?, cells: List<MenuEntryLayout>, dark: Boolean, inks: MutableMap<MenuTextLayout, Color>, pictures: Map<String, ImageBitmap>) {
    val plan = MenuPigments.plan(painting.order); val width = MenuLayoutPlanner.width.toFloat(); val top = painting.top.toFloat()
    if (sheet != null) drawImage(sheet.image, srcOffset = IntOffset.Zero, srcSize = IntSize(sheet.image.width, sheet.image.height),
        dstOffset = IntOffset(-(width * sheet.spare).roundToInt(), painting.top.roundToInt()),
        dstSize = IntSize((width * (1 + 2 * sheet.spare)).roundToInt(), painting.height.roundToInt()), filterQuality = FilterQuality.High)
    else (plan.job as? PrintJob.Standing)?.let { job ->
        dim(painting)
        // The glasses stand there already while the page round them is painted, those in front over those behind.
        painting.order.drinks.withIndex().sortedBy { (i, _) -> job.cups[i].bottom }.forEach { (i, drink) ->
            val at = if (drink.plate != null) plan.plates[i] else job.cups[i]
            pictures[cells[painting.first + i].entry.id]?.let { drawImage(it, dstOffset = IntOffset((at.x * width).roundToInt(), (top + at.y * width).roundToInt()),
                dstSize = IntSize((at.width * width).roundToInt(), (at.height * width).roundToInt()), filterQuality = FilterQuality.Medium) }
        }
    }
    val evening = plan.job as? PrintJob.Dusk
    val read = evening?.let { sheet?.inks ?: it.settle<PrintProof> { null }.second } ?: sheet?.inks?.takeIf { it.size == plan.marks.size }
    plan.marks.forEachIndexed { i, mark ->
        val cell = cells[painting.first + mark.drink]
        if (sheet == null && !painting.order.style.isPicture) {
            val w = mark.width.toFloat() * width + 26; val h = mark.height.toFloat() * width
            val at = Offset(mark.x.toFloat() * width - w / 2, top + mark.y.toFloat() * width - h / 2)
            val colors = cell.entry.recipe.look.colors.asReversed().map { expandedInk(artColor(it)) }.ifEmpty { listOf(cell.paint()) }
            withTransform({ rotate(mark.angle.toFloat() + if (painting.order.style == MenuPosterStyle.light) 90f else 0f, at + Offset(w / 2, h / 2)) }) {
                painting.order.ground?.let { drawRect(it.color, at, Size(w, h)) }
                drawRect(Brush.verticalGradient(colors + colors.last(), at.y, at.y + h), at, Size(w, h), alpha = .75f)
            }
        }
        val ink = read?.get(i)?.color ?: if (painting.order.style == MenuPosterStyle.window) leadType else if (dark && !painting.order.style.isPicture) ivory else mark.color.color
        cell.texts.filter { it.role == "name" }.forEach { inks[it] = ink }
    }
}

private val MenuPageLayout.sheetColor get() = if (template.isPicture) artColor(palette.paper) else if (paper == MenuPaper.ivory) ivory else artColor(palette.paper)
private val MenuPageLayout.sheetInk get() = if (palette.dark) ivory else if (template.isPicture) artColor(palette.ink) else if (paper == MenuPaper.ivory) forest else artColor(palette.ink)
/** The title inside a painting is part of it, and takes its ink from there. */
private fun MenuPageLayout.credit(text: MenuTextLayout): Color? = if (text !in header && text.role != "figure" && text.role != "ribbon") null else when (template) {
    MenuPosterStyle.window -> if (text.role == "subtitle") leadType.copy(alpha = .88f) else leadType
    MenuPosterStyle.shape -> Color(0xFF15161B)
    MenuPosterStyle.mobile -> Color(if (text.role == "subtitle") 0xFF17171A else 0xFFE0301E)
    MenuPosterStyle.impasto -> Color(0xFF141416)
    MenuPosterStyle.engraving -> Color(0xFF2A1C12)
    MenuPosterStyle.dots -> Color(0xFF2C1259)
    MenuPosterStyle.memphis -> Color(0xFF14121A)
    MenuPosterStyle.night -> Color(if (text.role == "subtitle") 0xFFDDBF85 else 0xFFF6EBD2)
    MenuPosterStyle.lily -> Color(0xFFFFF6E6)
    MenuPosterStyle.field -> Color(0xFFFFF1DC).copy(alpha = if (text.role == "subtitle") .86f else 1f)
    else -> null
}

/** The night water that gathers behind what is written on 睡莲, close to the letters and further out. */
private fun MenuPageLayout.dusk(text: MenuTextLayout): List<Shadow> {
    if (template != MenuPosterStyle.lily || text in footer) return emptyList()
    val water = artColor(palette.paper)
    return if (text.role == "name") listOf(Shadow(water.copy(alpha = .6f), blurRadius = 7f), Shadow(water.copy(alpha = .85f), blurRadius = 2.4f)) else listOf(Shadow(water.copy(alpha = .8f), blurRadius = 10f), Shadow(water.copy(alpha = .9f), blurRadius = 3.4f))
}

/** One piece of type where it belongs, turned about its middle. */
private fun DrawScope.lay(text: MenuTextLayout, measured: TextLayoutResult, color: Color, shadows: List<Shadow> = emptyList()) {
    val at = Offset(text.bounds.x.toFloat(), text.bounds.y.toFloat())
    shadows.forEach { drawText(measured, color = color, topLeft = at, shadow = it) }
    if (text.rotation == 0.0) return drawText(measured, color = color, topLeft = at)
    val center = Offset((text.bounds.x + text.bounds.width / 2).toFloat(), (text.bounds.y + text.bounds.height / 2).toFloat())
    rotate(text.rotation.toFloat(), center) { drawText(measured, color = color, topLeft = center - Offset(measured.size.width / 2f, measured.size.height / 2f)) }
}

/** A print before its paint: the paper, and what is written beside the drinks. */
internal fun DrawScope.paintBlankPrint(page: PreparedMenuPage, onto: InkColors?) {
    val layout = page.layout
    val names = layout.entries.flatMapTo(HashSet()) { it.texts }
    // On its own page the paper is already there.
    if (onto == null) drawRect(layout.sheetColor, size = Size(layout.width.toFloat(), layout.height.toFloat()))
    val early = HashMap<MenuTextLayout, Color>()
    // The names of a window stand on plates of their own, so they are there before the glass is.
    val leaded = layout.template == MenuPosterStyle.window
    if (leaded) { layout.paintings.forEach { dim(it); windowFrame(it) }; layout.entries.forEach { leadPlate(it.bounds) } }
    // So are the fields and the lengths of paper, and with them the names on them.
    else layout.paintings.filter { MenuPigments.plan(it.order).job is PrintJob.Standing }.forEach { painting ->
        dim(painting)
        MenuPigments.plan(painting.order).marks.forEach { mark -> layout.entries[painting.first + mark.drink].texts.forEach { early[it] = if (it.role == "echo") artColor(layout.palette.gold) else mark.color.color } }
    }
    if (layout.template == MenuPosterStyle.night) captionRules(layout)
    if (layout.template == MenuPosterStyle.impasto) slips(layout)
    page.text.forEach { (text, measured) ->
        if (text in early) lay(text, measured, early.getValue(text), layout.dusk(text))
        else if (leaded && text in names) drawText(measured, color = leadType, topLeft = Offset(text.bounds.x.toFloat(), text.bounds.y.toFloat()))
        else if (text !in names && text.role != "rowName") lay(text, measured, layout.credit(text) ?: layout.sheetInk.copy(alpha = if (text.role == "subtitle") .8f else 1f), layout.dusk(text))
    }
}

/** `onto`: the page a print is shown on, when both are the same paper and should read as one sheet. */
internal fun DrawScope.paintPrint(page: PreparedMenuPage, plates: PagePlates, onto: InkColors? = null, grain: Float = 1f) {
    val layout = page.layout
    val w = layout.width.toFloat(); val h = layout.height.toFloat()
    val style = layout.template
    val cells = layout.entries
    val dark = layout.palette.dark
    val pageColor = onto?.paper ?: layout.sheetColor
    val ink = layout.sheetInk
    val inks = mutableMapOf<MenuTextLayout, Color>()
    fun plate(cell: MenuEntryLayout) {
        val art = cell.illustration
        plates[cell.entry.id]?.let { translate(art.x.toFloat(), art.y.toFloat()) { fitPrint(it, Size(art.width.toFloat(), art.height.toFloat())) } }
    }
    // A drop near the edge is painted whole on the paper beside the page.
    val beside = plates.sheets.maxOfOrNull { it?.spare ?: 0f }?.times(w) ?: 0f
    drawRect(pageColor, Offset(-beside, 0f), Size(w + beside * 2, h))
    clipRect(-beside, 0f, w + beside, h) {
        layout.paintings.forEachIndexed { index, painting -> paintSheet(painting, plates.sheets.getOrNull(index), cells, dark, inks, plates.pictures) }
        when (style) {
            // Back row first, so nobody's glass is drawn over the one in front.
            MenuPosterStyle.group -> layout.paintings.forEach { painting ->
                val count = painting.order.drinks.size; val chairs = painting.order.chairs
                (0 until count).sortedBy { chairs[it].bottom }.forEach { plate(cells[painting.first + it]) }
            }
            MenuPosterStyle.cut -> cells.forEachIndexed { i, cell ->
                val b = cell.bounds; val art = cell.illustration; val x = art.x.toFloat(); val y = art.y.toFloat()
                val backing = listOf(Color(0xFF0F494D), Color(0xFF557C96), Color(0xFFBD3A2C),
                    Color(0xFFDAA446), Color(0xFF1F343D), Color(0xFF728566))[i % 6].mix(cell.paint(), .09f)
                drawRect(backing, Offset(b.x.toFloat() + 1, b.y.toFloat() + 1), Size(b.width.toFloat() - 2, b.height.toFloat() - 2))
                cell.texts.forEach { inks[it] = backing.lettering() }
                plates[cell.entry.id]?.let { plate ->
                    clipRect(x, y, x + art.width.toFloat(), y + art.height.toFloat()) {
                        scale(if (i == 0) 1.34f else 1.21f, Offset(x + art.width.toFloat() / 2, y)) {
                            translate(x, y) { fitPrint(plate, Size(art.width.toFloat(), art.height.toFloat())) }
                        }
                    }
                }
            }
            MenuPosterStyle.poem -> cells.filter { it.illustration.width > 0 }.forEach { cell ->
                val art = cell.illustration; val width = art.width.toFloat(); val height = art.height.toFloat()
                plates[POEM_BLOT]?.let { blot ->
                    drawImage(blot, srcOffset = IntOffset.Zero, srcSize = IntSize(blot.width, blot.height),
                        dstOffset = IntOffset((art.x + width * .71).roundToInt(), (art.y + height * .81).roundToInt()), dstSize = IntSize(32, 32),
                        colorFilter = ColorFilter.tint(cell.paint()), filterQuality = FilterQuality.Medium)
                }
                val recipe = cell.entry.recipe
                val cut = if (CoastArt.original(recipe) != null) PaintShelf.silhouette(recipe.id) else null
                if (cut == null) plate(cell)
                else plates[cell.entry.id]?.let { plate ->
                    val side = min(100 * width / (cut.right - cut.left), 100 * height / (cut.foot - cut.top)).toFloat()
                    val center = ((cut.left + cut.right) / 200).toFloat()
                    translate(art.x.toFloat() + width / 2 - side * center, art.bottom.toFloat() - side * (cut.foot / 100).toFloat()) { fitPrint(plate, Size(side, side)) }
                }
            }
            MenuPosterStyle.window -> { layout.paintings.forEach { windowFrame(it) }; cells.forEach { leadPlate(it.bounds) } }
            MenuPosterStyle.night -> captionRules(layout)
            MenuPosterStyle.impasto -> slips(layout)
            else -> Unit
        }
        // On the page it lies on, the sheet carries that page's own grain, so no edge shows between them.
        if (!style.isPicture) drawRect(PaperGrain.brush(dark, if (onto == null) 1f else grain), Offset(-beside, 0f), Size(w + beside * 2, h),
            alpha = if (dark) .15f else .11f, blendMode = if (dark) BlendMode.Screen else BlendMode.Multiply)
        page.text.forEach { (text, measured) ->
            val color = inks[text] ?: layout.credit(text) ?: if (text.role == "subtitle") ink.copy(alpha = .8f) else if (text.ink == MenuInk.soft) artColor(layout.palette.soft) else if (text.role == "echo") artColor(layout.palette.gold) else ink
            lay(text, measured, color, layout.dusk(text))
        }
        // The names of 长影 lie on the cloth, under the glasses that throw them.
        if (style == MenuPosterStyle.light) cells.forEach(::plate)
        paintMenuDecorations(layout, MenuDecorationLayer.Foreground, plates.pictures)
    }
}
