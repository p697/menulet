package com.ziweiliu.xiaojiudan.core

import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlin.math.*

/**
 * One 440-unit sheet, shared by the browser, studio, cover and PNG. The paint has its own heights; everything a reader
 * asked for beyond the names is set below it, so personal copy cannot disappear behind a glass.
 */
internal class PrintLayout(private val measure: MenuTextMeasure, private val menu: DrinkMenu, private val words: L10n, private val cut: (Recipe) -> PaintCut?) {
    private val design = menu.designOptions
    private val style = menu.shownPosterStyle
    private val width = 440.0
    private val margin = 26.0
    /** The reading side: the type itself runs right to left where the language does, boxes are placed by hand. */
    private val leading = MenuAlignment.leading
    private val latin = words.language in setOf("en", "de", "es", "es-419", "fr-FR", "it-IT", "pt-BR", "pt-PT", "tr")
    /** The natural line of the face names are set in; the measurer's own lines are a quarter taller than the letters. */
    private val natural = if (latin) 1.30 else 1.184

    private fun request(value: String, w: Double, size: Double, align: MenuAlignment, font: MenuFont): MenuTextRequest {
        val points = size * design.textScale
        val line = when (font) { MenuFont.face -> natural; MenuFont.english, MenuFont.serif -> 1.30; MenuFont.sign, MenuFont.broad -> 1.24; MenuFont.marker -> 1.2; MenuFont.poster -> 1.16; else -> 1.25 }
        return MenuTextRequest(value, w, points, font, align, (line - 1.25) * points)
    }

    private fun block(role: String, value: String, x: Double, y: Double, w: Double, size: Double,
                      align: MenuAlignment = leading, ink: MenuInk = MenuInk.primary, font: MenuFont = MenuFont.face): MenuTextLayout {
        val request = request(value, w, size, align, font)
        val height = measure.height(request)
        require(height.isFinite() && height >= 0)
        return MenuTextLayout(role, request, MenuRect(x, y, w, height), ink)
    }

    fun compose(entries: List<MenuEntry>, page: Int, count: Int, stickers: List<MenuDesign.Sticker>): MenuPageLayout {
        val header = mutableListOf<MenuTextLayout>(); val footer = mutableListOf<MenuTextLayout>()
        val rows = mutableListOf<MenuRowLayout>(); val paintings = mutableListOf<MenuPainting>()
        var y = 0.0
        if (design.showsTitle && style == MenuPosterStyle.light) y = credit(header, 23.0, 32.0)
        val top = y
        // Each movement fills its own sheet; a long image joins several.
        for ((index, group) in entries.chunked(style.pageCapacity).withIndex()) {
            val scene = when (style) {
                MenuPosterStyle.cut -> cuts(group, y)
                MenuPosterStyle.poem -> poem(group, y)
                in MenuPosterStyle.pictures -> {
                    val heading = if (design.showsTitle && index == 0) heading(y) else Heading(emptyList(), 9.0, 0.0)
                    header += heading.texts
                    val height = PICTURE + heading.extra
                    val painting = MenuPainting(y, height, index * style.pageCapacity, order(group, height, heading.foot, heading.tail), heading.sign)
                    paintings += painting
                    pictured(group, painting, heading)
                }
                else -> {
                    val painting = MenuPainting(y, PAINTED.getValue(style), index * style.pageCapacity, order(group, PAINTED.getValue(style)))
                    paintings += painting
                    when (style) {
                        MenuPosterStyle.group -> portrait(group, painting) { below -> if (design.showsTitle && index == 0) credit(footer, below, 29.0) + 13 else below }
                        MenuPosterStyle.light -> shadows(group, painting)
                        else -> strokes(group, painting)
                    }
                }
            }
            rows += scene
            y = scene.bounds.bottom
        }
        val bottom = y
        if (style == MenuPosterStyle.group && !design.showsTitle) y += 10
        if (design.showsTitle && style != MenuPosterStyle.group && style != MenuPosterStyle.light && !style.isPicture) y = credit(footer, y + 15, 22.0)
        fun line(role: String, content: String, gap: Double, size: Double, ink: MenuInk = MenuInk.primary, font: MenuFont = MenuFont.body) {
            if (content.isBlank()) return
            footer += block(role, content, margin, y + gap, width - margin * 2, size, ink = ink, font = font).also { y = it.bounds.bottom }
        }
        if (menu.date != null) line("date", DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
            .withLocale(words.locale).withZone(ZoneId.systemDefault()).format(DrinkMenu.instant(menu.date)), 8.0, 13.0, MenuInk.soft)
        // An extremely long name also gets its full size here, so the painting never has to drop one.
        for (entry in entries) if (design.showsStrength || menu.showsMeasures || entry.note != null || (if (style.isPicture) entry.overrunsPlate else entry.needsKey)) {
            val start = y + 20 * design.spacing
            val strength = entry.strength.takeIf { design.showsStrength }
            val taken = strength?.let { min(180.0, (measure.preferredWidth(request(it, width, 14.0, leading, MenuFont.body)) ?: 120.0) + 1) } ?: 0.0
            val room = width - margin * 2 - if (strength == null) 0.0 else taken + 8
            val name = block("drink", entry.name, if (words.isRTL && strength != null) margin + taken + 8 else margin, start, room, 18.0)
            footer += name
            y = name.bounds.bottom
            if (strength != null) {
                val text = block("strength", strength, if (words.isRTL) margin else width - margin - taken, start + 4 * design.textScale, taken, 14.0,
                    MenuAlignment.trailing, MenuInk.soft, MenuFont.body)
                footer += text
                y = max(y, text.bounds.bottom)
            }
            entry.note?.let { line("note", it, 5.0, 14.0) }
            if (menu.showsMeasures) line("composition", entry.composition(" · ", words), 5.0, 14.0, MenuInk.soft)
        }
        if (design.showsStrength) line("strengthDisclaimer", words.tr("酒精度为估算值，实际随用料和融水变化。"), 14.0, 12.0, MenuInk.soft)
        line("caption", design.caption, 20.0, 15.0)
        // A plate's own margin is enough for the mark alone; anything printed below it wants more.
        val height = y + if (style == MenuPosterStyle.engraving && footer.isEmpty()) 34 else if (style.isPicture) 47 else 54
        imprint(footer, height, page, count)
        val decorations = stickers.map {
            val side = width * it.size
            MenuDecoration(MenuDecorationKind.sticker, MenuRect(width * it.x - side / 2, height * it.y - side / 2, side, side),
                it.asset, rotation = it.rotation, id = it.id)
        }
        return MenuPageLayout(page, count, width, height, height, style, menu.selectedPaper, MenuPalette.of(style, menu.selectedPaper),
            header, footer, MenuRect(0.0, top, width, bottom - top), rows, decorations, emptyList(), paintings)
    }

    /** The title and its echo. Returns where they end. */
    private fun credit(onto: MutableList<MenuTextLayout>, y: Double, size: Double): Double {
        val room = width - margin * 2
        val title = block("title", menu.displayTitle(words), margin, y, room, size)
        onto += title
        if (menu.subtitle.isEmpty() || menu.subtitle == menu.displayTitle(words)) return title.bounds.bottom
        val ascii = menu.subtitle.all { it.code < 128 }
        val font = if (ascii) MenuFont.english else MenuFont.body
        // The echo is drawn at one size; only a title grows with the menu's own type scale.
        val points = (if (ascii) 18.0 else 15.0) / design.textScale
        val free = '\n' in menu.subtitle || menu.subtitle.length > 58
        val echo = block("subtitle", menu.subtitle, margin, title.bounds.bottom + 2, room, if (free) points else oneLine(menu.subtitle, points, font), ink = MenuInk.soft, font = font)
        onto += echo
        return echo.bounds.bottom
    }

    /** A line one word too long is set a little smaller before that word is left on a line of its own. */
    private fun oneLine(content: String, size: Double, font: MenuFont): Double {
        val room = width - margin * 2
        val natural = measure.preferredWidth(request(content, room, size, leading, font)) ?: return size
        val fit = room / natural * .985
        return if (natural > room && fit >= .62) size * fit else size
    }

    /** The mark every sheet is signed with, always read from the left. */
    private fun imprint(onto: MutableList<MenuTextLayout>, height: Double, page: Int, count: Int) {
        var right = width - margin
        fun sign(role: String, value: String, size: Double, font: MenuFont, ascent: Double, gap: Double, ink: MenuInk = MenuInk.primary) {
            val points = size / design.textScale
            val w = ceil(measure.preferredWidth(request(value, width, points, MenuAlignment.leading, font)) ?: (value.length * size * 1.05)) + 1
            // One baseline for all, as high above the edge as the wordmark's own line; a sheet that brings its own ground carries it lower.
            onto += block(role, value, right - w, height - (if (style.isPicture) 13 else 20) - .31 * 17 - ascent * size, w, points, MenuAlignment.leading, ink, font)
            right -= w + gap
        }
        if (count > 1) sign("pageNumber", "${page + 1} / $count", 17.0, MenuFont.hand, .96, 12.0, MenuInk.soft)
        if (words.isChinese) sign("brand", "小酒单", 7.8, MenuFont.body, .928, 10.0)
        sign("brand", "Menulet", 17.0, MenuFont.serif, .99, 0.0)
    }

    private fun order(entries: List<MenuEntry>, height: Double, head: Double = 0.0, tail: Double = 0.0) = PrintOrder(style, entries.map { PrintDrink.of(it, cut(it.recipe)) }, height / width,
        if (style == MenuPosterStyle.group) seats(entries.size).map { MenuRect(it.x / width, it.y / width, it.width / width, it.height / width) } else emptyList(),
        (style == MenuPosterStyle.dusk || style.isPicture) && words.isRTL,
        if (style == MenuPosterStyle.dusk || style == MenuPosterStyle.swatch) menu.selectedPaper else MenuPaper.ivory, head / width, tail / width)

    // Pages made from the pictures of the drinks

    /**
     * A title set inside its painting before anything is painted: a longer one makes a taller page and never smaller drinks. It takes
     * `foot` from the top of the painting, or `tail` from its lower edge.
     */
    private class Heading(val texts: List<MenuTextLayout>, val foot: Double, val extra: Double, val sign: MenuRect? = null, val tail: Double = 0.0)

    private fun heading(top: Double): Heading {
        val title = menu.displayTitle(words); val subtitle = menu.subtitle.takeIf { it != title }.orEmpty()
        return when (style) {
            MenuPosterStyle.window -> hung(top, title, subtitle)
            MenuPosterStyle.field -> signed(top, title, subtitle)
            MenuPosterStyle.curtain -> footed(top, title, subtitle)
            MenuPosterStyle.night -> lit(top, title, subtitle)
            MenuPosterStyle.mobile -> stamped(top, title, subtitle)
            MenuPosterStyle.impasto -> pressed(top, title, subtitle)
            MenuPosterStyle.memphis -> awned(top, title, subtitle)
            MenuPosterStyle.lily -> floated(top, title, subtitle)
            MenuPosterStyle.engraving -> cut(top, title, subtitle)
            MenuPosterStyle.dots -> aired(top, title, subtitle)
            else -> poster(top, title, subtitle)
        }
    }

    /** `size` before the menu's own type scale; the air a face keeps above and below its letters is not part of the height. */
    private inner class Line(val text: String, val size: Double, val font: MenuFont, val room: Double, val tight: Double, val align: MenuAlignment, apart: Double = 0.0) {
        private val request = request(text, room, size, align, font).let { it.copy(tracking = it.fontSize * apart) }
        val full = measure.height(request)
        private val points = size * design.textScale
        val slack = max(0.0, measure.height(request.copy(text = "国")) - points * tight)
        val height = full - slack
        /** Placed so that its letters, not its air, begin at `y`. */
        fun at(role: String, x: Double, y: Double, ink: MenuInk = MenuInk.primary) = MenuTextLayout(role, request, MenuRect(x, y - slack / 2, room, full), ink)
    }
    private fun wide(text: String, size: Double, font: MenuFont) = measure.preferredWidth(request(text, width, size, MenuAlignment.leading, font)) ?: (PrintDrink.ems(text) * size * design.textScale)

    /** 彩窗: a plate of lead over the glass. */
    private fun hung(top: Double, title: String, subtitle: String): Heading {
        val room = 350.0
        val size = (43 * room / max(1.0, wide(title, 43.0, MenuFont.sign))).coerceIn(25.0, 43.0)
        val name = Line(title, size, MenuFont.sign, room + 14, 1.14, MenuAlignment.center)
        val small = if (subtitle.isEmpty()) null else Line(subtitle, (14.5 * room / max(1.0, wide(subtitle, 14.5, MenuFont.sign))).coerceIn(11.6, 14.5), MenuFont.sign, room + 14, 1.14, MenuAlignment.center)
        val height = name.height + 2 + (small?.let { it.height + 8 } ?: 0.0) + 20
        val x = (width - room - 14) / 2
        return Heading(listOfNotNull(name.at("title", x, top + 25), small?.at("subtitle", x, top + 25 + name.height + 8, MenuInk.soft)),
            14 + height, max(0.0, 14 + height - 98), MenuRect(24.0, top + 14, 392.0, height))
    }

    /** 几何: as large as the page is wide. */
    private fun poster(top: Double, title: String, subtitle: String): Heading {
        val room = 400.0
        val size = (72 * room / max(1.0, wide(title, 72.0, MenuFont.poster)) * .985).coerceIn(35.0, 72.0)
        val name = Line(title, size, MenuFont.poster, room, 1.0, leading); val small = if (subtitle.isEmpty()) null else Line(subtitle, 16.5, MenuFont.posterLight, room, 1.1, leading)
        // Han letters hang low in their line, so the first of them starts a little higher and the second line keeps its distance.
        val gap = 15.0
        val height = ceil(16 + name.height + (small?.let { it.height + gap } ?: 0.0) + 15)
        return Heading(listOfNotNull(name.at("title", 20.0, top + 16), small?.at("subtitle", 20.0, top + 16 + name.height + gap)), height, max(0.0, height - 120))
    }

    /** 色域: small, at the foot of the painting. A short title has room for the other line beside it. */
    private fun signed(top: Double, title: String, subtitle: String): Heading {
        val room = width - 48; val font = MenuFont.broad; val small = 16.0; 
        val size = (37 * room / max(1.0, wide(title, 37.0, font)) * .985).coerceIn(27.0, 37.0)
        val name = Line(title, size, font, room, 1.2, leading); val taken = wide(title, size, font); val other = if (subtitle.isEmpty()) 0.0 else wide(subtitle, small, font)
        val beside = subtitle.isNotEmpty() && '\n' !in subtitle && '\n' !in title && taken + other < room - 22
        val line = if (subtitle.isEmpty()) null else if (beside) Line(subtitle, small, font, other + 2, 1.2, leading) else Line(subtitle, small, font, room, 1.2, leading)
        val height = ceil(13 + name.height + (line?.takeIf { !beside }?.let { it.height + 6 } ?: 0.0) + 16); val extra = max(0.0, height - 76)
        val y = top + PICTURE + extra - height + 13
        val echo = when {
            line == null -> null
            // Both stand on one line of writing.
            beside -> line.at("subtitle", if (words.isRTL) 24.0 else width - 24 - other - 2, y + (size - small) * design.textScale)
            else -> line.at("subtitle", 24.0, y + name.height + 6)
        }
        return Heading(listOfNotNull(name.at("title", 24.0, y), echo), 9.0, extra, tail = height)
    }

    /** 夜场: in the middle, over the room. Chinese is set a little apart. */
    private fun lit(top: Double, title: String, subtitle: String): Heading {
        val apart = if (title.any { it.code >= 0x2E80 }) .07 else 0.0; val room = NightPage.MEASURE / (1 + apart); val font = MenuFont.face; val slanted = if (subtitle.all { it.code < 128 }) MenuFont.english else MenuFont.body
        val size = (50 * room / max(1.0, wide(title, 50.0, font)) * .985).coerceIn(30.0, 50.0)
        val name = Line(title, size, font, 400.0, 1.2, MenuAlignment.center, apart)
        val small = if (subtitle.isEmpty()) null else Line(subtitle, (18 * NightPage.MEASURE / max(1.0, wide(subtitle, 18.0, slanted)) * .985).coerceIn(14.5, 18.0), slanted, 400.0, 1.2, MenuAlignment.center)
        // Latin letters come without the air that Chinese brings over its lines.
        val air = if (title.all { it.code < 0x250 }) 26 else 16; val height = ceil(air + name.height + (small?.let { it.height + 3 } ?: 0.0) + 11)
        return Heading(listOfNotNull(name.at("title", 20 + size * design.textScale * apart / 2, top + air), small?.at("subtitle", 20.0, top + air + name.height + 3)), height, max(0.0, height - 112))
    }

    /** 夜场: the caption of the photograph, each name over its original in italics. */
    private fun captioned(entries: List<MenuEntry>, painting: MenuPainting): MenuRowLayout {
        val plan = MenuPigments.plan(painting.order); val echo = plan.marks.firstOrNull()?.let { NightPage.echo(it.height * width, it.type * width) }
        val cells = plan.marks.map { mark ->
            val entry = entries[mark.drink]; val x = mark.x * width; val y = painting.top + mark.y * width; val w = mark.width * width; val h = mark.height * width
            val at = plan.plates[mark.drink]; val plate = MenuRect(at.x * width, painting.top + at.y * width, at.width * width, at.height * width)
            val second = echo?.let { entry.english }?.let { english ->
                // It keeps to one line and to its own size, whatever type the reader has asked for.
                val size = echo / design.textScale; block("echo", english, x - w / 2, 0.0, w, size * (w / max(1.0, wide(english, size, MenuFont.english)) * .985).coerceIn(.55, 1.0), MenuAlignment.center, MenuInk.gold, MenuFont.english)
            }
            val taken = second?.let { it.bounds.height + 1 } ?: 0.0; val name = lettered(entry.name, w, h - taken, mark.type * width, MenuAlignment.center)
            // Some scripts bring more air over and under a line than the row has; the letters themselves fit.
            val high = min(name.bounds.height, h - taken); val top = y - (high + taken) / 2
            MenuEntryLayout(entry, MenuRect(x - w / 2, y - h / 2, w, h), plate, listOfNotNull(name.copy(bounds = name.bounds.copy(x = x - w / 2, y = top - (name.bounds.height - high) / 2)), second?.let { it.copy(bounds = it.bounds.copy(y = top + high + 1)) }))
        }
        return MenuRowLayout(MenuRect(0.0, painting.top, width, painting.height), cells.sortedBy { entries.indexOf(it.entry) })
    }

    /** 悬: in red at the foot, as large as one line allows. One that has to break is set a little smaller where that saves it a last line of its own. */
    private fun stamped(top: Double, title: String, subtitle: String): Heading {
        val room = 402.0; val x = (width - room) / 2
        fun settle(text: String, most: Double, least: Double, font: MenuFont): Line {
            fun line(size: Double) = Line(text, size, font, room, 1.12, leading)
            val first = line((most * room / max(1.0, wide(text, most, font)) * .985).coerceIn(least, most)); val one = line(first.size).let { it.full - measure.height(request("国", room, it.size, leading, font)) < 1 }
            if (one) return first
            val fewest = line(first.size * .88); fun lines(line: Line) = (line.full / measure.height(request("国", room, line.size, leading, font))).roundToInt()
            return generateSequence(first.size) { it - .5 }.takeWhile { it > first.size * .88 }.map(::line).firstOrNull { lines(it) <= lines(fewest) } ?: fewest
        }
        val name = settle(title, 66.0, 35.0, MenuFont.poster); val small = if (subtitle.isEmpty()) null else settle(subtitle, 17.0, 16.5, MenuFont.posterLight)
        val taken = name.height + (small?.let { it.height + 6 } ?: 0.0); val height = ceil(taken + 6); val extra = max(0.0, height - 62); val y = top + PICTURE + extra - 6 - taken
        return Heading(listOfNotNull(name.at("title", x, y), small?.at("subtitle", x, y + name.height + 6)), 9.0, extra, tail = height)
    }

    /** 一笔: as heavy as the paint under it. */
    private fun pressed(top: Double, title: String, subtitle: String): Heading {
        val room = 398.0; val x = (width - room) / 2; fun size(text: String, most: Double, least: Double) = (most * room / max(1.0, wide(text, most, MenuFont.poster)) * .985).coerceIn(least, most)
        val name = Line(title, size(title, 66.0, 33.0), MenuFont.poster, room, 1.12, leading); val small = if (subtitle.isEmpty()) null else Line(subtitle, size(subtitle, 16.0, 14.5), MenuFont.poster, room, 1.2, leading)
        val height = ceil(15 + name.height + (small?.let { it.height + 4 } ?: 0.0) + 7)
        return Heading(listOfNotNull(name.at("title", x, top + 15), small?.at("subtitle", x, top + 15 + name.height + 4)), height, max(0.0, height - 114))
    }

    /** 孟菲斯: on the yellow head, whose teeth hang down below it. */
    private fun awned(top: Double, title: String, subtitle: String): Heading {
        val room = 396.0; val x = (width - room) / 2; val name = Line(title, (66 * room / max(1.0, wide(title, 66.0, MenuFont.poster)) * .985).coerceIn(33.0, 66.0), MenuFont.poster, room, 1.14, leading)
        val small = if (subtitle.isEmpty()) null else Line(subtitle, 16.0, MenuFont.poster, room, 1.2, leading); val height = ceil(14 + name.height + (small?.let { it.height + 3 } ?: 0.0) + 9) + MemphisPage.TEETH
        return Heading(listOfNotNull(name.at("title", x, top + 14), small?.at("subtitle", x, top + 14 + name.height + 3)), height, max(0.0, height - 116))
    }

    /** 铜版: in the middle under the ribbon, which carries the subtitle if it can hold it. */
    private fun cut(top: Double, title: String, subtitle: String): Heading {
        val slanted = if (subtitle.all { it.code < 128 }) MenuFont.english else MenuFont.sign; val grown = if (latin) 1.2 else 1.0
        val held = subtitle.takeIf { it.isNotEmpty() && '\n' !in it }?.let { (14.5 * EngravingPage.RIBBON / max(1.0, wide(it, 14.5, slanted))).coerceIn(12 / design.textScale, 14.5) }?.takeIf { wide(subtitle, it, slanted) <= EngravingPage.RIBBON + 2 }
        val name = settled(title, MenuFont.sign, 212.0, listOf(38.0, 33.0, 30.0, 27.0, 27.0, 24.5, 24.5, 24.0).map { it * grown })
        val below = if (subtitle.isEmpty() || held != null) null else settled(subtitle, slanted, 224.0, listOf(15.5, 15.0, 14.5, 14.0)); val taken = 74 + name.height
        return Heading(listOfNotNull(name.at("title", (width - name.room) / 2, top + 72), below?.at("subtitle", (width - below.room) / 2, top + 72 + name.height + 4)) + (held?.let { ribbon(subtitle, it, slanted, top) } ?: emptyList()),
            taken + (below?.let { it.height + 4 } ?: 0.0), max(0.0, taken + (below?.let { it.height + 4 } ?: 0.0) - 109))
    }

    /**
     * The largest type that keeps a text to a few lines, and the narrowest measure that keeps it there, so no line is left with one word. A
     * single line may run a little wider than `room`: only the ends of a second one would meet the leaves.
     */
    private fun settled(text: String, font: MenuFont, room: Double, sizes: List<Double>): Line {
        fun line(size: Double, room: Double) = Line(text, size, font, room, 1.2, MenuAlignment.center)
        sizes.take(3).firstOrNull { '\n' !in text && wide(text, it, font) <= room + 16 }?.let { return line(it, wide(text, it, font) + 6) }
        fun high(size: Double) = measure.height(request("国", width, size, MenuAlignment.center, font))
        val size = sizes.withIndex().firstOrNull { (i, size) -> (line(size, room).full / high(size)).roundToInt() <= i / 2 + 1 }?.value ?: sizes.last()
        val whole = line(size, room).full; var narrow = room; val word = text.split(' ', '\n').maxOf { wide(it, size, font) }
        while (narrow > room * .5 && narrow - 6 > (if (' ' in text) word else 0.0) && line(size, narrow - 6).full <= whole) narrow -= 6
        return line(size, narrow + 4)
    }

    /** 铜版: letters on a ribbon that bows upwards, each on its own. Where letters are joined in writing, words stay whole. */
    private fun ribbon(text: String, size: Double, font: MenuFont, top: Double): List<MenuTextLayout> {
        val joined = text.any { it.code in 0x0590..0x109F || it.code in 0x1780..0x17FF }; val all = wide(text, size, font)
        val cuts = if (joined) text.indices.filter { it == 0 || text[it - 1] == ' ' } else java.text.BreakIterator.getCharacterInstance(words.locale).let { found -> found.setText(text); generateSequence(found.first()) { found.next() }.takeWhile { it != java.text.BreakIterator.DONE && it < text.length }.toList() }
        return cuts.mapIndexedNotNull { i, from ->
            val piece = text.substring(from, cuts.getOrElse(i + 1) { text.length }).trim(); if (piece.isEmpty()) return@mapIndexedNotNull null
            val w = wide(piece, size, font); val end = wide(text.take(from) + piece, size, font); val away = (end - w / 2 - all / 2) * if (joined && words.isRTL) -1 else 1
            block("ribbon", piece, 0.0, 0.0, max(w * 1.4, size * design.textScale * 1.5), size, MenuAlignment.center, font = font)
                .centred(EngravingPage.RIBBON_X + away, top + EngravingPage.RIBBON_Y + EngravingPage.hang(away), EngravingPage.lean(away))
        }
    }

    /** 点彩: in the open sky beside the leaves. A word with a hyphen in it goes to the next line whole. */
    private fun aired(top: Double, title: String, subtitle: String): Heading {
        val room = DotsPage.TITLE; val x = if (words.isRTL) width - 25 - room else 25.0; val grown = if (latin) 1.12 else 1.0
        fun set(text: String, most: Double, least: Double) = text.replace("-", "-\u2060").let { Line(it, (most * room / max(1.0, wide(it, most, MenuFont.sign)) * .985).coerceIn(least, most), MenuFont.sign, room, 1.2, leading) }
        val name = set(title, 48 * grown, 30 * grown); val small = if (subtitle.isEmpty()) null else set(subtitle, 18 * grown, 15 * grown)
        val height = ceil(24 + name.height + (small?.let { it.height + 3 } ?: 0.0) + 4)
        return Heading(listOfNotNull(name.at("title", x, top + 24), small?.at("subtitle", x, top + 24 + name.height + 3)), height, max(0.0, height - 112))
    }

    /** 睡莲: on the water at the foot, among the lilies. */
    private fun floated(top: Double, title: String, subtitle: String): Heading {
        val room = 372.0; val x = (width - room - 12) / 2; val grown = if (latin) 1.24 else 1.0; val slanted = if (subtitle.all { it.code < 128 }) MenuFont.english else MenuFont.body; val most = if (slanted == MenuFont.english) 20.4 else 17.0
        val name = Line(title, (54 * grown * room / max(1.0, wide(title, 54 * grown, MenuFont.face)) * .985).coerceIn(31 * grown, 54 * grown), MenuFont.face, room + 12, 1.2, MenuAlignment.center)
        val small = if (subtitle.isEmpty()) null else Line(subtitle, (most * room / max(1.0, wide(subtitle, most, slanted)) * .985).coerceIn(most * .88, most), slanted, room + 12, 1.2, MenuAlignment.center)
        val taken = name.height + (small?.let { it.height + 3 } ?: 0.0); val height = ceil(10 + taken + 14); val extra = max(0.0, height - 112); val y = top + PICTURE + extra - 14 - taken
        return Heading(listOfNotNull(name.at("title", x, y), small?.at("subtitle", x, y + name.height + 3)), 9.0, extra, tail = height)
    }

    /** 一笔: every name on a slip of black paper, no wider than it has to be. */
    private fun slipped(entries: List<MenuEntry>, painting: MenuPainting): MenuRowLayout {
        val plan = MenuPigments.plan(painting.order); val inset = 11.0
        val cells = plan.marks.map { mark ->
            val entry = entries[mark.drink]; val most = mark.width * width; val tall = mark.height * width; val x = mark.x * width; val at = plan.plates[mark.drink]
            val text = snug(lettered(entry.name, most - inset * 2, tall - 4, mark.type * width, MenuAlignment.center, MenuFont.poster))
            val wide = min(most, text.bounds.width + inset * 2 + 2)
            // Arabic and Thai hang further below their line than others.
            val high = min(tall, text.bounds.height + if (entry.name.any { it.code in 0x590..0xE7F }) 9 else 4); val y = painting.top + mark.y * width - (tall - high) / 2
            val turn = Math.toRadians(abs(mark.angle)); val w = cos(turn) * wide + sin(turn) * high; val h = sin(turn) * wide + cos(turn) * high
            // The box around the turned slip; `ImpastoPage.slip` finds the slip in it again.
            MenuEntryLayout(entry, MenuRect(x - w / 2, y - h / 2, w, h), MenuRect(at.x * width, painting.top + at.y * width, at.width * width, at.height * width), listOf(text.centred(x, y, mark.angle)))
        }
        return MenuRowLayout(MenuRect(0.0, painting.top, width, painting.height), cells.sortedBy { entries.indexOf(it.entry) })
    }

    /** As wide as its writing. Two lines come out as alike as they can. */
    private fun snug(text: MenuTextLayout): MenuTextLayout {
        val request = text.request; val wide = { part: String -> measure.preferredWidth(request.copy(text = part)) }; val whole = wide(request.text) ?: return text
        fun narrowed(to: Double): MenuTextLayout { val own = request.copy(width = min(request.width, ceil(to) + 1)); return text.copy(request = own, bounds = text.bounds.copy(width = own.width, height = measure.height(own))) }
        if (whole <= request.width && '\n' !in request.text) return narrowed(whole)
        val name = request.text; val letters = name.codePoints().toArray()
        val spaces = name.indices.filter { name[it] == ' ' }
        val half = if (spaces.isNotEmpty()) spaces.minOf { max(wide(name.take(it)) ?: whole, wide(name.drop(it + 1)) ?: whole) }
            else if (letters.size < 2) return text else wide(String(letters, 0, (letters.size + 1) / 2)) ?: return text
        return narrowed(half).takeIf { it.bounds.height <= text.bounds.height + .5 } ?: text
    }

    /** 色幕: large, on the plain foot under the hangings. */
    private fun footed(top: Double, title: String, subtitle: String): Heading {
        val room = 392.0; val font = MenuFont.marker
        val size = (54 * room / max(1.0, wide(title, 54.0, font)) * .985).coerceIn(31.0, 54.0)
        val name = Line(title, size, font, room, 1.2, leading)
        val small = if (subtitle.isEmpty()) null else Line(subtitle, (17 * room / max(1.0, wide(subtitle, 17.0, font)) * .985).coerceIn(15.0, 17.0), font, room, 1.2, leading)
        val height = ceil(10 + name.height + (small?.let { it.height + 4 } ?: 0.0) + 9); val extra = max(0.0, height - 107); val end = top + PICTURE + extra - 9
        // Chinese letters are drawn a little inside their squares.
        val inset = if (title.first().code >= 0x2E80) size * design.textScale * .05 else 0.0
        return Heading(listOfNotNull(name.at("title", 24 - inset, end - name.height - (small?.let { it.height + 4 } ?: 0.0)), small?.at("subtitle", 24.0, end - small.height)), 9.0, extra, tail = height)
    }

    /** 色幕: a name hangs from the top of its paper, upright letter under letter, or turned whole so that it begins at the top. */
    private fun hanging(entries: List<MenuEntry>, painting: MenuPainting): MenuRowLayout {
        val plan = MenuPigments.plan(painting.order)
        val cells = plan.marks.map { mark ->
            val entry = entries[mark.drink]; val x = mark.x * width; val y = painting.top + mark.y * width; val broad = mark.width * width; val long = mark.height * width; val type = mark.type * width
            val at = plan.plates[mark.drink]; val plate = MenuRect(at.x * width, painting.top + at.y * width, at.width * width, at.height * width); val lines = if (broad > type * 1.6) 2 else 1
            val texts = CurtainPage.letters(entry.name)?.let { letters ->
                val columns = if (lines == 2) CurtainPage.split(letters) else listOf(letters); val size = min(type * design.textScale, long / (columns.maxOf { it.size } * CurtainPage.STEP))
                stacked(columns, x, y - long / 2, size, CurtainPage.STEP, CurtainPage.TURN, MenuFont.marker)
            } ?: CurtainPage.rightToLeft(entry.name).let { left ->
                listOf(lettered(entry.name, long, type * if (lines == 2) 2.9 else 1.6, type, if (left == words.isRTL) MenuAlignment.leading else MenuAlignment.trailing, MenuFont.marker).centred(x, y, if (left) -90.0 else 90.0))
            }
            MenuEntryLayout(entry, (texts.map { it.bounds } + MenuRect(x - broad / 2, y - long / 2, broad, long)).around(), plate, texts)
        }
        return MenuRowLayout(MenuRect(0.0, painting.top, width, painting.height), cells.sortedBy { entries.indexOf(it.entry) })
    }

    /** 色域: the names stand beside their glasses, Chinese ones from top to bottom. */
    private fun fielded(entries: List<MenuEntry>, painting: MenuPainting): MenuRowLayout {
        val plan = MenuPigments.plan(painting.order); val column = plan.marks.size > 1 && painting.order.drinks.all { it.upright }
        val cells = plan.marks.map { mark ->
            val entry = entries[mark.drink]; val x = mark.x * width; val y = painting.top + mark.y * width; val w = mark.width * width; val h = mark.height * width
            val at = plan.plates[mark.drink]; val plate = MenuRect(at.x * width, painting.top + at.y * width, at.width * width, at.height * width)
            val texts = if (column) columns(entry.name, x, y, h, mark.type * width) else {
                val away = (at.x + at.width / 2) * width - x
                val align = if (entries.size == 1) MenuAlignment.center else if (away < 0 != words.isRTL) MenuAlignment.leading else MenuAlignment.trailing
                listOf(lettered(entry.name, w, h, mark.type * width, align, MenuFont.broad).centred(x, y))
            }
            MenuEntryLayout(entry, (texts.map { it.bounds } + MenuRect(x - w / 2, y - h / 2, w, h)).around(), plate, texts)
        }
        return MenuRowLayout(MenuRect(0.0, painting.top, width, painting.height), cells.sortedBy { entries.indexOf(it.entry) })
    }

    private fun List<MenuRect>.around(): MenuRect { val x = minOf { it.x }; val y = minOf { it.y }; return MenuRect(x, y, maxOf { it.right } - x, maxOf { it.bottom } - y) }

    /** One letter under the other around (`x`, `y`), closer than lines of text would stand. A long name goes on in a second column, to the left. */
    private fun columns(name: String, x: Double, y: Double, h: Double, type: Double): List<MenuTextLayout> {
        val letters = name.codePoints().toArray().map { String(Character.toChars(it)) }; val rows = FieldPage.Column.rows(letters.size)
        val size = min(type * design.textScale, h / (rows * FieldPage.Column.PITCH))
        return stacked(letters.chunked(rows), x, y - rows * size * FieldPage.Column.PITCH / 2, size, FieldPage.Column.PITCH, FieldPage.Column.BREADTH, MenuFont.broad)
    }

    /**
     * Upright columns around `x` from `top` down, the first of them on the right. `pitch` and `breadth` are the steps from letter to letter
     * and from column to column, in the size of the type. A stroke that is written along the line lies down with it, and a long number is
     * made to fit one square; both are set apart from the column, which keeps their place free.
     */
    private fun stacked(columns: List<List<String>>, x: Double, top: Double, size: Double, pitch: Double, breadth: Double, font: MenuFont): List<MenuTextLayout> {
        val step = size * pitch; val w = size * 1.3
        fun one(text: String, middle: Double, y: Double, points: Double, room: Double, turn: Double = 0.0): MenuTextLayout {
            val request = MenuTextRequest(text, room, points, font, MenuAlignment.center, step - points * 1.25); val high = measure.height(request)
            return MenuTextLayout("name", request, MenuRect(middle - room / 2, y - high / 2, room, high), MenuInk.primary, turn)
        }
        return columns.flatMapIndexed { i, part ->
            val middle = x + ((columns.size - 1) / 2.0 - i) * size * breadth
            fun apart(letter: String) = letter in LYING || letter.length > 1 && letter.all { it.code < 128 }
            val own = part.withIndex().filter { apart(it.value) }.map { (k, letter) ->
                val wide = measure.preferredWidth(MenuTextRequest(letter, width, size, font, MenuAlignment.leading)) ?: (letter.length * size * .55)
                one(letter, middle, top + (k + .5) * step, if (letter in LYING) size else size * min(1.0, size / max(1.0, wide)), w, if (letter in LYING) 90.0 else 0.0)
            }
            if (own.size == part.size) own else listOf(one(part.joinToString("\n") { if (apart(it)) "\u3000" else it }, middle, top + part.size * step / 2, size, w)) + own
        }
    }

    /** The names on their marks, and the glasses where they were painted. */
    private fun pictured(entries: List<MenuEntry>, painting: MenuPainting, heading: Heading): MenuRowLayout {
        if (style == MenuPosterStyle.field) return fielded(entries, painting)
        if (style == MenuPosterStyle.curtain) return hanging(entries, painting)
        if (style == MenuPosterStyle.night) return captioned(entries, painting)
        if (style == MenuPosterStyle.impasto) return slipped(entries, painting)
        val plan = MenuPigments.plan(painting.order); val marks = plan.marks.withIndex().associateBy { it.value.drink }
        val font = when (style) { MenuPosterStyle.window, MenuPosterStyle.engraving, MenuPosterStyle.dots -> MenuFont.sign; MenuPosterStyle.lily -> MenuFont.face; else -> MenuFont.poster }
        // The thin serif of the Latin languages is set larger where nothing but paint lies under it.
        val grown = if (!latin) 1.0 else if (style == MenuPosterStyle.lily) 1.12 else if (style == MenuPosterStyle.engraving) 1.2 else if (style == MenuPosterStyle.dots) 1.12 else 1.0
        val cells = entries.mapIndexed { i, entry ->
            val (at, mark) = marks.getValue(i); val most = mark.width * width; val high = mark.height * width; val x = mark.x * width; val y = painting.top + mark.y * width
            val text = lettered(entry.name, most - if (style == MenuPosterStyle.window) 10 else 4, high, mark.type * width * grown, MenuAlignment.center, font, tight = when (style) { MenuPosterStyle.lily, MenuPosterStyle.dots, MenuPosterStyle.engraving -> if (latin) 1.04 else 1.17; else -> null })
            val plate = plan.plates[at].let { MenuRect(it.x * width, painting.top + it.y * width, it.width * width, it.height * width) }
            // The plate is as wide as its name, but never a sliver.
            val lines = measure.preferredWidth(text.request) ?: most
            val wide = if (style == MenuPosterStyle.window) min(most, max(min(70.0, most), lines + 20)) else most
            // An engraver numbers his figures, and says on the ribbon which there are when nothing else is written there.
            val figures = if (style != MenuPosterStyle.engraving) emptyList() else listOf(block("figure", EngravingPage.figure(i), 0.0, 0.0, 90.0, (if (entries.size > 6) 12.0 else 13.0) / design.textScale, MenuAlignment.center, font = MenuFont.english).centred(x, y - high / 2 - 5.5)) +
                if (i > 0 || heading.texts.any { it.role == "ribbon" }) emptyList() else ribbon(EngravingPage.figures(entries.size), 14.5 / design.textScale, MenuFont.english, painting.top)
            MenuEntryLayout(entry, MenuRect(x - wide / 2, y - high / 2, wide, high), plate, listOf(text.centred(x, y, mark.angle)) + figures)
        }
        return MenuRowLayout(MenuRect(0.0, painting.top, width, painting.height), cells)
    }

    /** Reduce in measured steps only when necessary, and preserve every character. */
    private fun fitted(name: String, x: Double, y: Double, w: Double, size: Double, limit: Double,
                       alignment: MenuAlignment = MenuAlignment.center): MenuTextLayout {
        for (scale in listOf(1.0, .88, .75, .66, .55)) {
            val label = block("name", name, x, y, w, size * scale, alignment)
            if (label.bounds.height <= limit) return label
        }
        return block("name", name, x, y, w, 12.0, alignment)
    }

    /** A name on the paint, centred on its mark: on one line where it can be, on two where there is room, and never broken inside a word. */
    private fun lettered(name: String, w: Double, h: Double, size: Double, align: MenuAlignment, font: MenuFont = MenuFont.face, tight: Double? = null): MenuTextLayout {
        val points = if (latin && font == MenuFont.face) size * 1.11 else size
        val longest = name.split(' ', '\n').maxBy { it.length }
        // Where a page has set two close lines aside, a name written without spaces is parted in the middle before it is made small.
        val parts = tight != null && h > size * 1.9 && name.none { it.isWhitespace() || it.isLetterOrDigit() && it.code < 0x2E80 }
        var scale = 1.0
        while (scale > .3) {
            val request = request(name, w, points * scale, align, font)
            val wide = measure.preferredWidth(request)
            val word = measure.preferredWidth(request.copy(text = longest))
            if (wide != null && wide <= w && '\n' !in name) return block("name", name, 0.0, 0.0, w, points * scale, align, font = font)
            if (tight != null && (parts || word == null || word <= w)) {
                val close = request.copy(lineSpacing = (tight - 1.25) * request.fontSize); val high = measure.height(close)
                if (high <= h) return MenuTextLayout("name", close, MenuRect(0.0, 0.0, w, high), MenuInk.primary).let { if (parts) snug(it) else it }
            } else if ((word == null || word <= w) && measure.height(request) <= h) return block("name", name, 0.0, 0.0, w, points * scale, align, font = font)
            scale -= .04
        }
        return block("name", name, 0.0, 0.0, w, points * scale, align, font = font)
    }

    /** The box around the turned type, so a tap on any letter finds its drink. */
    private fun MenuTextLayout.centred(x: Double, y: Double, angle: Double = 0.0): MenuTextLayout {
        val a = Math.toRadians(angle)
        val w = abs(cos(a)) * bounds.width + abs(sin(a)) * bounds.height; val h = abs(sin(a)) * bounds.width + abs(cos(a)) * bounds.height
        return copy(bounds = MenuRect(x - w / 2, y - h / 2, w, h), rotation = angle)
    }

    /** 晚霞 and 试色: the names lie on the paint, or on the clean paper beside it. */
    private fun strokes(entries: List<MenuEntry>, painting: MenuPainting): MenuRowLayout {
        val marks = MenuPigments.plan(painting.order).marks.associateBy { it.drink }
        val cells = entries.mapIndexed { i, entry ->
            val mark = marks.getValue(i); val y = painting.top + mark.y * width; val h = mark.height * width
            if (style == MenuPosterStyle.dusk) {
                val text = lettered(entry.name, 384.0, h, mark.type * width, leading).centred(width / 2, y)
                MenuEntryLayout(entry, MenuRect(0.0, y - h * .6, width, h * 1.2), MenuRect(0.0, y, 0.0, 0.0), listOf(text))
            } else {
                val w = mark.width * width + 10
                val text = lettered(entry.name, w, h + 6, mark.type * width, MenuAlignment.center).centred(mark.x * width, y, mark.angle)
                MenuEntryLayout(entry, text.bounds, MenuRect(0.0, y, 0.0, 0.0), listOf(text))
            }
        }
        return MenuRowLayout(MenuRect(0.0, painting.top, width, painting.height), cells)
    }

    /** 长影: the name lies in the light its own glass lets through. */
    private fun shadows(entries: List<MenuEntry>, painting: MenuPainting): MenuRowLayout {
        val plan = MenuPigments.plan(painting.order)
        val cells = entries.mapIndexed { i, entry ->
            val mark = plan.marks[i]; val length = mark.width * width; val breadth = mark.height * width; val x = mark.x * width; val y = painting.top + mark.y * width
            val upright = entry.upright && !entry.needsKey
            val text = if (upright) lettered(entry.name.map(Char::toString).joinToString("\n"), breadth, length + 12, mark.type * width, MenuAlignment.center).centred(x, y, mark.angle)
                else lettered(entry.name, length + 12, breadth, mark.type * width, MenuAlignment.center).centred(x, y, mark.angle + 90)
            val plate = plan.plates[i].let { MenuRect(it.x * width, painting.top + it.y * width, it.width * width, it.height * width) }
            val from = plate.x + plate.width * painting.order.drinks[i].box.left; val to = plate.x + plate.width * painting.order.drinks[i].box.right
            MenuEntryLayout(entry, MenuRect(from, plate.y, to - from, painting.top + painting.height - plate.y), plate, listOf(text))
        }
        return MenuRowLayout(MenuRect(0.0, painting.top, width, painting.height), cells)
    }

    private fun cuts(entries: List<MenuEntry>, top: Double): MenuRowLayout {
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
        return MenuRowLayout(MenuRect(0.0, top, width, 744.0), cells)
    }

    private fun seats(count: Int): List<MenuRect> = when (count) {
        1 -> listOf(220,572,360,540)
        2 -> listOf(145,457,240,416, 310,568,220,378)
        3 -> listOf(174,366,287,342, 117,568,213,282, 320,503,202,326)
        4 -> listOf(132,328,205,278, 319,308,196,279, 97,565,177,311, 269,516,194,277)
        5 -> listOf(92,303,150,249, 324,273,152,238, 211,403,154,256, 110,569,180,284, 329,534,157,270)
        else -> listOf(131,244,160,211, 312,241,149,213, 76,393,138,214, 364,397,135,218, 155,572,167,278, 295,550,139,241)
    }.map(Int::toDouble).chunked(4).map { (x, foot, w, h) -> MenuRect(x - w / 2, foot - h, w, h) }

    /** 合影: the glasses on their table, then their names row by row. */
    private fun portrait(entries: List<MenuEntry>, painting: MenuPainting, sign: (Double) -> Double): MenuRowLayout {
        val plates = MenuPigments.plan(painting.order).plates
        val layout = when (entries.size) {
            2 -> listOf(1, 1)
            3 -> listOf(1, 2)
            5 -> listOf(2, 1, 2)
            else -> entries.chunked(2).map { it.size }
        }
        var i = 0
        var y = sign(painting.top + painting.height)
        val cells = mutableListOf<MenuEntryLayout>()
        for ((row, columns) in layout.withIndex()) {
            val label = if (layout.size == 1) null else {
                val word = when (row) { 0 -> "后排"; layout.lastIndex -> "前排"; else -> "中排" }
                block("rowName", words.tr(word), if (words.isRTL) width - margin - 69 else margin, 0.0, 69.0, 15.0, ink = MenuInk.soft, font = MenuFont.body)
            }
            val left = if (label == null) margin else margin + 80
            val w = (width - margin - left - 11 * (columns - 1)) / columns
            val names = List(columns) { lettered(entries[i + it].name, w, 62.0, 19.0, leading) }
            val height = max(41.0, names.maxOf { it.bounds.height })
            names.forEachIndexed { column, name ->
                val across = left + (w + 11) * column
                val x = if (words.isRTL) width - across - w else across
                val text = name.copy(bounds = name.bounds.copy(x = x, y = y + (height - name.bounds.height) / 2))
                val tag = label?.takeIf { column == 0 }?.let { it.copy(bounds = it.bounds.copy(y = text.bounds.y + 3.7 * design.textScale)) }
                val plate = plates[i].let { MenuRect(it.x * width, painting.top + it.y * width, it.width * width, it.height * width) }
                cells += MenuEntryLayout(entries[i], text.bounds, plate, listOfNotNull(text, tag))
                i++
            }
            y += height
        }
        return MenuRowLayout(MenuRect(0.0, painting.top, width, y - painting.top), cells)
    }

    private fun poem(entries: List<MenuEntry>, top: Double): MenuRowLayout {
        if (!entries.all { it.upright && !it.needsKey }) return verses(entries, top)
        val cell = (width - 40) / entries.size
        val labels = entries.mapIndexed { i, entry ->
            val x = 20.0 + (entries.lastIndex - i) * cell
            val size = if (i == 0) 49.0 else 28.0
            block("name", entry.name.map(Char::toString).joinToString("\n"), x, top + 56 + (i % 3) * 20.0, cell, min(size, cell * .73), MenuAlignment.center)
        }
        val h = max(734.0, labels.maxOf { it.bounds.bottom } - top + 346.0)
        val cells = labels.mapIndexed { i, label ->
            val art = if (i == 0) MenuRect(28.0, top + h - 335, 366.0, 320.0)
                else MenuRect(label.bounds.x, top + 55, 0.0, 0.0)
            MenuEntryLayout(entries[i], MenuRect(label.bounds.x, top, cell, h), art, listOf(label))
        }
        return MenuRowLayout(MenuRect(0.0, top, width, h), cells)
    }

    /** Names that run across the page step from one side to the other. */
    private fun verses(entries: List<MenuEntry>, top: Double): MenuRowLayout {
        val line = (312.0 - 5 * (entries.size - 1)) / entries.size
        val cells = entries.mapIndexed { i, entry ->
            val y = top + 58 + i * (line + 5)
            val text = lettered(entry.name, 366.0, line, if (i == 0) 42.0 else 27.0, if (i % 2 == 0) leading else MenuAlignment.trailing)
                .let { it.copy(bounds = it.bounds.copy(x = 37.0, y = y + (line - it.bounds.height) / 2)) }
            val art = if (i == 0) MenuRect(28.0, top + 744 - 335, 366.0, 320.0) else MenuRect(37.0, y, 0.0, 0.0)
            MenuEntryLayout(entry, MenuRect(0.0, y, width, line), art, listOf(text))
        }
        return MenuRowLayout(MenuRect(0.0, top, width, 744.0), cells)
    }

    private companion object {
        /** The painted height of a page made from the drinks' pictures, before its title asks for more. */
        const val PICTURE = 587.0
        private val LYING = "ー〜～（）「」『』".map(Char::toString).toSet()
        /** The part of a page that holds paint. */
        val PAINTED = mapOf(MenuPosterStyle.dusk to 744.0, MenuPosterStyle.swatch to 744.0, MenuPosterStyle.light to 708.0, MenuPosterStyle.group to 625.0)
    }
}
