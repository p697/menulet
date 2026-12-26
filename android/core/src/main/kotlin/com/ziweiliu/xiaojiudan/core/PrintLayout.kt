package com.ziweiliu.xiaojiudan.core

import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlin.math.*

/**
 * One 440-unit sheet, shared by the browser, studio, cover and PNG. The letterpress and the
 * image have separate geometry so long names or personal copy cannot disappear behind a glass.
 */
internal class PrintLayout(private val measure: MenuTextMeasure, private val menu: DrinkMenu, private val words: L10n) {
    private val design = menu.designOptions
    private val style = menu.selectedPosterStyle
    private val width = 440.0
    private val leading = if (words.isRTL) MenuAlignment.trailing else MenuAlignment.leading
    private val gap = design.spacing * 10
    private val titleFont = if (words.isChinese) MenuFont.title else MenuFont.serif

    private fun block(role: String, value: String, x: Double, y: Double, w: Double, size: Double,
                      align: MenuAlignment = leading, ink: MenuInk = MenuInk.primary, font: MenuFont = titleFont): MenuTextLayout {
        val request = MenuTextRequest(value, w, size * design.textScale, font, align)
        val height = measure.height(request)
        require(height.isFinite() && height >= 0)
        return MenuTextLayout(role, request, MenuRect(x, y, w, height), ink)
    }

    fun compose(entries: List<MenuEntry>, page: Int, count: Int, stickers: List<MenuDesign.Sticker>): MenuPageLayout {
        val extra = menu.showsMeasures || menu.showsDescriptions || design.showsStrength
        val dense = entries.size > style.pageCapacity || entries.any { it.name.length > if (words.isChinese) 10 else 27 }
        val top = when {
            dense -> 182.0
            extra && style == MenuPosterStyle.swatch -> 297.0
            extra -> 182.0
            else -> 0.0
        }
        val scenes = when {
            dense -> detailed(entries, top)
            style == MenuPosterStyle.dusk -> horizon(entries, top)
            style == MenuPosterStyle.swatch -> spots(entries, top)
            style == MenuPosterStyle.cut -> cuts(entries, top)
            style == MenuPosterStyle.group -> portrait(entries, top)
            style == MenuPosterStyle.light -> shadows(entries, top)
            else -> poem(entries, top)
        }
        val rows = scenes.ifEmpty { detailed(entries, top) }
        val footer = mutableListOf<MenuTextLayout>()
        val bottom = rows.last().bounds.bottom
        var y = bottom + 2 * gap
        fun line(role: String, content: String, size: Double, ink: MenuInk = MenuInk.primary) {
            if (content.isBlank()) return
            val text = block(role, content, 27.0, y, width - 54, size, ink = ink)
            footer += text
            y = text.bounds.bottom + gap * .42
        }
        if (design.showsTitle) {
            line("title", menu.displayTitle(words), 23.0)
            if (menu.subtitle != menu.title) line("subtitle", menu.subtitle, 15.0, MenuInk.soft)
        }
        if (menu.date != null) line("date", DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
            .withLocale(words.locale).withZone(ZoneId.systemDefault()).format(DrinkMenu.instant(menu.date)), 15.0, MenuInk.soft)
        if (extra && !dense) entries.forEach { entry ->
            y += gap
            line("drink", entry.name, 18.0)
            if (design.showsStrength) line("strength", entry.strength, 14.0, MenuInk.soft)
            if (menu.showsMeasures) line("composition", entry.composition(" · ", words), 14.0, MenuInk.soft)
            entry.note?.let { line("note", it, 14.0) }
        }
        if (design.showsStrength) line("strengthDisclaimer", words.tr("酒精度为估算值，实际随用料和融水变化。"), 12.0, MenuInk.soft)
        line("caption", design.caption, 16.0)
        if (count > 1) line("pageNumber", "${page + 1} / $count", 16.0, MenuInk.soft)
        val height = max(764.0, y + if (dense || extra) 221.0 else 45.0)
        val decorations = stickers.map {
            val side = width * it.size
            MenuDecoration(MenuDecorationKind.sticker, MenuRect(width * it.x - side / 2, height * it.y - side / 2, side, side),
                it.asset, rotation = it.rotation, id = it.id)
        }
        return MenuPageLayout(page, count, width, height, 764.0, style, menu.selectedPaper, MenuPalette.forPaper(menu.selectedPaper),
            emptyList(), footer, MenuRect(0.0, top, width, bottom - top), rows, decorations, emptyList(), detailedPrint = dense || scenes.isEmpty())
    }

    private fun horizon(entries: List<MenuEntry>, top: Double): List<MenuRowLayout> {
        var y = top
        val weights = listOf(1.43, 1.06, .93, .87, 1.03, .92, 1.01).take(entries.size)
        val unit = 732.0 / weights.sum()
        return entries.mapIndexed { i, entry ->
            val target = weights[i] * unit
            val line = fitted(entry.name, 29.0, 0.0, width - 58, min(55.0, target * .36), target * .72, leading)
            val height = max(target, line.bounds.height + 26.0)
            val zone = MenuRect(0.0, y, width, height)
            val text = line.translated(0.0, y + (height - line.bounds.height) / 2)
            val cell = MenuEntryLayout(entry, zone, zone.copy(width = 0.0, height = 0.0), listOf(text))
            y += height
            MenuRowLayout(zone, listOf(cell))
        }
    }

    /** Reduce in measured steps only when necessary. If the full label still needs more
     * room, use a measured key in the margin, preserving every character. */
    private fun fitted(name: String, x: Double, y: Double, w: Double, size: Double, limit: Double,
                       alignment: MenuAlignment = MenuAlignment.center): MenuTextLayout {
        for (scale in listOf(1.0, .88, .75, .66, .55)) {
            val label = block("name", name, x, y, w, size * scale, alignment)
            if (label.bounds.height <= limit) return label
        }
        return block("name", name, x, y, w, 12.0, alignment)
    }

    /** Asymmetric swatches share positions with the book edition. */
    private fun spots(entries: List<MenuEntry>, top: Double): List<MenuRowLayout> {
        val n = entries.size
        val dots = when (n) {
            1 -> listOf(202,288,520)
            2 -> listOf(293,152,375, 95,502,281)
            3 -> listOf(324,124,362, 74,216,183, 185,534,286)
            4 -> listOf(313,116,362, 70,203,171, 155,504,235, 335,551,192)
            5 -> listOf(314,94,389, 78,183,169, 143,457,188, 49,546,120, 339,594,189)
            6 -> listOf(308,91,325, 65,152,174, 120,393,177, 319,380,155, 317,601,204, 90,580,126)
            else -> listOf(318,102,294, 72,160,154, 46,365,116, 179,342,160, 341,391,134, 110,576,187, 308,611,145)
        }.chunked(3)
        val cells = entries.mapIndexed { i, entry ->
            val (cx, cy, d) = dots[i]
            val w = min(d + 25.0, when { n < 5 -> 211.0; i == 0 -> 230.0; n == 7 -> 126.0; else -> 143.0 })
            val (tx, ty) = when (n to i) {
                5 to 2 -> 305.0 to 435.0
                5 to 3 -> 91.0 to 640.0
                7 to 2 -> 76.0 to 469.0
                7 to 3 -> 208.0 to 449.0
                7 to 4 -> 356.0 to 476.0
                else -> cx.toDouble() to min(709.0, cy + d * .46 + 28)
            }
            val line = fitted(entry.name, (tx - w / 2).coerceIn(12.0, width - w - 12), 0.0, w,
                if (i == 0) 31.0 else 21.0, 49.0)
            if (line.bounds.height > 55) return emptyList()
            val text = line.translated(0.0, top + ty - line.bounds.height / 2)
            val art = MenuRect(cx - d * .5, top + cy - d * .5, d.toDouble(), d.toDouble())
            MenuEntryLayout(entry, text.bounds, art, listOf(text))
        }
        return listOf(MenuRowLayout(MenuRect(0.0, top, width, 744.0), cells))
    }

    private fun cuts(entries: List<MenuEntry>, top: Double): List<MenuRowLayout> {
        val boxes = when (entries.size) {
            1 -> listOf(0,0,440,744)
            2 -> listOf(0,0,440,401, 0,401,440,343)
            3 -> listOf(0,0,277,450, 277,0,163,450, 0,450,440,294)
            4 -> listOf(0,0,263,366, 263,0,177,366, 0,366,186,378, 186,366,254,378)
            5 -> listOf(0,0,270,365, 270,0,170,365, 0,365,128,379, 128,365,185,379, 313,365,127,379)
            else -> listOf(0,0,247,287, 247,0,193,287, 0,287,157,457, 157,287,142,252, 299,287,141,252, 157,539,283,205)
        }.map(Int::toDouble).chunked(4)
        val cells = entries.mapIndexed { i, entry ->
            val (x, y, w, h) = boxes[i]
            val area = MenuRect(x, top + y, w, h)
            val label = fitted(entry.name, x + 13, top + y + 12, w - 26, min(47.0, w * .144), h * .26, leading)
            val art = MenuRect(x + 2, label.bounds.bottom + 9, w - 4, area.bottom - label.bounds.bottom - 9)
            MenuEntryLayout(entry, area, art, listOf(label))
        }
        return listOf(MenuRowLayout(MenuRect(0.0, top, width, 744.0), cells))
    }

    private fun portrait(entries: List<MenuEntry>, top: Double): List<MenuRowLayout> {
        val seats = when (entries.size) {
            1 -> listOf(220,572,360,540)
            2 -> listOf(145,457,240,416, 310,568,220,378)
            3 -> listOf(174,366,287,342, 117,568,213,282, 320,503,202,326)
            4 -> listOf(111,253,181,222, 319,246,190,218, 97,572,166,288, 286,535,216,259)
            5 -> listOf(92,303,150,249, 324,273,152,238, 211,403,154,256, 110,569,180,284, 329,534,157,270)
            else -> listOf(131,244,160,211, 312,241,149,213, 76,393,138,214, 364,397,135,218, 155,572,167,278, 295,550,139,241)
        }.map(Int::toDouble).chunked(4)
        val layout = when (entries.size) {
            2 -> listOf(1, 1)
            3 -> listOf(1, 2)
            5 -> listOf(2, 1, 2)
            else -> entries.chunked(2).map { it.size }
        }
        var i = 0
        var y = top + 626
        val cells = mutableListOf<MenuEntryLayout>()
        for ((row, columns) in layout.withIndex()) {
            val label = if (layout.size == 1) null else {
                val word = when (row) { 0 -> "后排"; layout.lastIndex -> "前排"; else -> "中排" }
                fitted(words.tr(word), 26.0, y + 3, 69.0, 15.0, 39.0, leading)
                    .copy(role = "rowName", ink = MenuInk.soft)
            }
            val left = if (label == null) 26.0 else 106.0
            val w = (414.0 - left) / columns
            var bottom = label?.bounds?.bottom ?: y
            repeat(columns) { column ->
                val (cx, foot, breadth, h) = seats[i]
                val art = MenuRect(cx - breadth / 2, top + foot - h, breadth, h)
                val line = fitted(entries[i].name, left + w * column, y, w - 6, 19.0, 47.0, leading)
                bottom = max(bottom, line.bounds.bottom)
                cells += MenuEntryLayout(entries[i], line.bounds, art, listOfNotNull(line, label?.takeIf { column == 0 }))
                i++
            }
            y = max(y + 41.0, bottom + gap)
        }
        return listOf(MenuRowLayout(MenuRect(0.0, top, width, max(738.0, y - top)), cells))
    }

    /** The measured name, tap target and the watercolour shadow share one line of light. */
    private fun shadows(entries: List<MenuEntry>, top: Double): List<MenuRowLayout> {
        val breadth = 358.0 / entries.size
        val base = top + if (entries.size > 4) 188.0 else 228.0
        val cells = entries.mapIndexed { i, entry ->
            val x = 17 + (i + .5) * breadth
            val angle = -6.8 - 2.4 * (x - 170) / 170
            val length = top + 702 - base - entry.recipe.id.hashCode().mod(61)
            val upright = entry.name.all { Character.isIdeographic(it.code) }
            val name = if (upright) entry.name.map(Char::toString).joinToString("\n") else entry.name
            val label = if (upright) fitted(name, 0.0, 0.0, min(118.0, breadth - 6), min(28.0, breadth * .38), length * .74)
                else fitted(name, 0.0, 0.0, length - 76, 25.0, min(101.0, breadth - 10))
            val rad = Math.toRadians(angle)
            val along = length * .50
            val cx = x - sin(rad) * along
            val cy = base + cos(rad) * along
            val turn = angle + if (upright) 0.0 else 90.0
            val a = Math.toRadians(turn)
            val w = abs(cos(a)) * label.bounds.width + abs(sin(a)) * label.bounds.height
            val h = abs(sin(a)) * label.bounds.width + abs(cos(a)) * label.bounds.height
            val frame = MenuRect(cx - w / 2, cy - h / 2, w, h)
            val art = MenuRect(x - breadth * .435, base - min(199.0, base - top - 15), breadth * .87, min(199.0, base - top - 15))
            MenuEntryLayout(entry, MenuRect(17 + i * breadth, top, breadth, 734.0), art,
                listOf(label.copy(bounds = frame, rotation = turn)), ray = MenuRay(angle, length))
        }
        return listOf(MenuRowLayout(MenuRect(0.0, top, width, 734.0), cells))
    }

    private fun poem(entries: List<MenuEntry>, top: Double): List<MenuRowLayout> {
        val vertical = words.isChinese && entries.all { it.name.all { c -> Character.isIdeographic(c.code) } }
        val cell = (width - 40) / entries.size
        val labels = entries.mapIndexed { i, entry ->
            val x = 20.0 + (entries.lastIndex - i) * cell
            val size = if (i == 0) 49.0 else 28.0
            val name = if (vertical) entry.name.map(Char::toString).joinToString("\n") else entry.name
            block("name", name, x, top + 56 + (i % 3) * 20.0, cell, min(size, cell * .73), MenuAlignment.center)
        }
        val h = max(734.0, labels.maxOf { it.bounds.bottom } - top + 346.0)
        val cells = labels.mapIndexed { i, label ->
            val art = if (i == 0) MenuRect(28.0, top + h - 335, 366.0, 320.0)
                else MenuRect(label.bounds.x, top + 55, 0.0, 0.0)
            MenuEntryLayout(entries[i], MenuRect(label.bounds.x, top, cell, h), art, listOf(label))
        }
        return listOf(MenuRowLayout(MenuRect(0.0, top, width, h), cells))
    }

    /** Explicit notes, ounces, strength and oversized text are editorial, never cropped. */
    private fun detailed(entries: List<MenuEntry>, top: Double): List<MenuRowLayout> {
        var y = top
        return entries.map { entry ->
            val texts = mutableListOf<MenuTextLayout>()
            var baseline = y + gap
            fun add(role: String, value: String, size: Double) {
                val text = block(role, value, 135.0, baseline, width - 161.0, size,
                    ink = if (role == "name") MenuInk.primary else MenuInk.soft, font = if (role == "name") titleFont else MenuFont.body)
                texts += text
                baseline = text.bounds.bottom + gap * .45
            }
            add("name", entry.name, 22.0)
            if (design.showsStrength) add("strength", entry.strength, 13.0)
            if (menu.showsMeasures) add("composition", entry.composition(" · ", words), 14.0)
            entry.note?.let { add("note", it, 15.0) }
            val h = max(142.0, baseline + gap - y)
            val zone = MenuRect(0.0, y, width, h)
            val cell = MenuEntryLayout(entry, zone, MenuRect(14.0, y + (h - 120) / 2, 114.0, 120.0), texts)
            y += h
            MenuRowLayout(zone, listOf(cell))
        }
    }
}
