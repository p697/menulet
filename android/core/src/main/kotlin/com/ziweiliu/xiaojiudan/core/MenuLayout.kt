package com.ziweiliu.xiaojiudan.core

import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlin.math.*

data class MenuRect(val x: Double, val y: Double, val width: Double, val height: Double) {
    val right: Double get() = x + width
    val bottom: Double get() = y + height
    fun translated(dx: Double, dy: Double): MenuRect = copy(x = x + dx, y = y + dy)
}

enum class MenuFont { title, body, english, hand, serif, /** Names and titles on a painted sheet: the script's medium face. */ face,
    /** Lettering cut for a sign, read from across a room. */ sign,
    /** A serif as heavy as paint. */ broad,
    /** A broad round pen. */ marker,
    /** The heaviest sans there is, and its lighter companion. */ poster, posterLight }
enum class MenuAlignment { leading, center, trailing }
enum class MenuInk { primary, soft, faint, accent, gold }
data class MenuTextRequest(
    val text: String, val width: Double, val fontSize: Double, val font: MenuFont = MenuFont.body,
    val alignment: MenuAlignment = MenuAlignment.leading, val lineSpacing: Double = 0.0, val tracking: Double = 0.0,
)

/** Measure actual Android font shaping with unlimited lines at the specified width (all units are 440-wide page units). */
fun interface MenuTextMeasure {
    fun height(request: MenuTextRequest): Double
    /** Optional unconstrained native advance width for inline name/English/strength groups. */
    fun preferredWidth(request: MenuTextRequest): Double? = null
    companion object {
        /** Preview/testing fallback only. Production preview/export should inject the same native TextMeasurer. */
        val approximate = MenuTextMeasure { request ->
            var lines = 1; var used = 0.0
            request.text.codePoints().forEach { code ->
                if (code == 10) { lines++; used = 0.0 }
                else {
                    val units = if (Character.isIdeographic(code) || Character.UnicodeScript.of(code) in setOf(Character.UnicodeScript.HANGUL, Character.UnicodeScript.HIRAGANA, Character.UnicodeScript.KATAKANA)) 1.0 else .55
                    val advance = units * request.fontSize + request.tracking
                    if (used > 0 && used + advance > request.width) { lines++; used = 0.0 }
                    used += advance
                }
            }
            if (request.text.isEmpty()) 0.0 else lines * request.fontSize * 1.25 + (lines - 1) * request.lineSpacing
        }
    }
}

data class MenuTextLayout(val role: String, val request: MenuTextRequest, val bounds: MenuRect, val ink: MenuInk = MenuInk.primary, val rotation: Double = 0.0) {
    fun translated(dx: Double, dy: Double): MenuTextLayout = copy(bounds = bounds.translated(dx, dy))
}

data class MenuEntry(
    val id: String, val recipe: Recipe, val name: String, val english: String?, val note: String?,
    val strength: String, val composition: String, val personal: Boolean, val illustrationOnRight: Boolean?,
) {
    fun composition(separator: String, l10n: L10n): String = composition.split(" · ").joinToString(separator) { name ->
        if (l10n.isChinese && name.length <= 10) name.map(Char::toString).joinToString("\u2060") else name
    }
    companion object {
        fun from(drink: MenuDrink, menu: DrinkMenu, catalog: Catalog, l10n: L10n): MenuEntry {
            val copy = menu.designOptions.copyFor(drink.id); val recipe = drink.snapshot.recipe
            val name = copy?.name?.takeUnless(String::isBlank) ?: l10n.recipeName(recipe)
            val english = recipe.nameEn.takeIf { copy?.name == null && !recipe.isPersonal && it.isNotBlank() && !it.equals(name, true) &&
                l10n.language in setOf("zh-Hans", "zh-Hant", "ja", "ko", "th-TH", "hi-IN", "ar", "ru-RU", "uk-UA") }
            val note = (copy?.note ?: l10n.recipeContent(recipe, recipe.tagline)).takeIf { menu.showsDescriptions && it.isNotEmpty() }
            return MenuEntry(drink.id, recipe, name, english, note,
                drink.strength(catalog)?.text(l10n) ?: l10n.tr("酒精度待确认"),
                drink.composition(catalog, menu.showsMeasures, l10n), recipe.isPersonal, copy?.illustrationOnRight)
        }
    }
}

data class MenuEntryLayout(val entry: MenuEntry, val bounds: MenuRect, val illustration: MenuRect, val texts: List<MenuTextLayout>,
                           val illustrationOnRight: Boolean = false) {
    fun translated(dx: Double, dy: Double): MenuEntryLayout = copy(bounds = bounds.translated(dx, dy), illustration = illustration.translated(dx, dy), texts = texts.map { it.translated(dx, dy) })
}
enum class MenuDecorationKind { print, produce, bottle, sticker, goldFlecks, rule }
data class MenuDecoration(
    val kind: MenuDecorationKind, val bounds: MenuRect, val asset: String? = null, val ingredient: Ingredient? = null,
    val rotation: Double = 0.0, val id: String? = null, val seed: String = "",
) {
    fun translated(dx: Double, dy: Double): MenuDecoration = copy(bounds = bounds.translated(dx, dy))
}
data class MenuRowLayout(val bounds: MenuRect, val entries: List<MenuEntryLayout>, val decorations: List<MenuDecoration> = emptyList()) {
    fun translated(dx: Double, dy: Double): MenuRowLayout = copy(bounds = bounds.translated(dx, dy), entries = entries.map { it.translated(dx, dy) }, decorations = decorations.map { it.translated(dx, dy) })
}
data class MenuPalette(val paper: String, val shade: String, val ink: String, val soft: String, val faint: String, val accent: String, val gold: String, val dark: Boolean) {
    companion object {
        fun forPaper(paper: MenuPaper): MenuPalette = when (paper) {
            MenuPaper.ivory -> MenuPalette("#FAF6EE", "#EFE7D8", "#211C18", "#6E645A", "#B5AA9C", "#B23A24", "#B08A45", false)
            MenuPaper.kraft -> MenuPalette("#E3CDA2", "#D3B888", "#2C2218", "#5C4631", "#A88C63", "#9E3F27", "#B08A45", false)
            MenuPaper.chalkboard -> MenuPalette("#191715", "#23201D", "#EDE5D6", "#A79D90", "#5C554D", "#EE6A50", "#D6BA7E", true)
        }
        /** A page made from the pictures of the drinks brings its own sheet, whatever paper the menu has. */
        fun of(style: MenuPosterStyle, paper: MenuPaper): MenuPalette = when (style) {
            MenuPosterStyle.window -> forPaper(MenuPaper.chalkboard).copy(paper = "#17151B", ink = "#FAF6EB")
            MenuPosterStyle.shape -> forPaper(MenuPaper.ivory).copy(paper = "#F1E7D3", ink = "#173A34")
            MenuPosterStyle.field -> forPaper(MenuPaper.chalkboard).copy(paper = "#2A0E1E", ink = "#FAF6EB")
            MenuPosterStyle.night -> forPaper(MenuPaper.chalkboard).copy(paper = "#081A16", ink = "#F6EBD2", gold = "#DDBF85")
            MenuPosterStyle.curtain -> forPaper(MenuPaper.ivory).copy(paper = "#F7F1E4", ink = "#1D2A26")
            MenuPosterStyle.mobile -> forPaper(MenuPaper.ivory).copy(paper = "#F3ECDD", ink = "#173A34")
            MenuPosterStyle.memphis -> forPaper(MenuPaper.ivory).copy(paper = "#FCE4E0", ink = "#173A34")
            MenuPosterStyle.impasto -> forPaper(MenuPaper.ivory).copy(paper = "#F3EDE1", ink = "#173A34")
            MenuPosterStyle.engraving -> forPaper(MenuPaper.ivory).copy(paper = "#EFE2C4", ink = "#173A34")
            MenuPosterStyle.dots -> forPaper(MenuPaper.chalkboard).copy(paper = "#2A1C63", ink = "#FAF6EB")
            MenuPosterStyle.lily -> forPaper(MenuPaper.chalkboard).copy(paper = "#2B2A56", ink = "#FAF6EB")
            else -> forPaper(paper)
        }
    }
}
data class MenuFrame(val bounds: MenuRect, val notch: Double, val stroke: Double, val opacity: Double)
data class MenuPageLayout(
    val index: Int, val pageCount: Int, val width: Double, val height: Double, val minimumHeight: Double,
    val template: MenuPosterStyle, val paper: MenuPaper, val palette: MenuPalette,
    val header: List<MenuTextLayout>, val footer: List<MenuTextLayout>, val contentBounds: MenuRect,
    val rows: List<MenuRowLayout>, val decorations: List<MenuDecoration>, val frames: List<MenuFrame>,
    val paintings: List<MenuPainting> = emptyList(),
) {
    val entries: List<MenuEntryLayout> get() = rows.flatMap { it.entries }
    val texts: List<MenuTextLayout> get() = header + entries.flatMap { it.texts } + footer
    val allDecorations: List<MenuDecoration> get() = rows.flatMap { it.decorations } + decorations

    /** The drink printed at a point: its name first, then the glass that stands in front, then the space that is its own. */
    fun drinkAt(x: Double, y: Double): MenuEntryLayout? {
        fun MenuRect.holds() = x in this.x..right && y in this.y..bottom
        val all = entries
        all.firstOrNull { cell -> cell.texts.any { it.bounds.holds() } }?.let { return it }
        // A print's square is mostly empty paper; only the glass on it answers.
        val glasses = paintings.flatMap { painting -> painting.order.drinks.mapIndexed { i, drink -> all[painting.first + i] to drink.box } }.map { (cell, box) ->
            val side = cell.illustration.width
            cell to MenuRect(cell.illustration.x + box.left * side, cell.illustration.y + box.top * side, (box.right - box.left) * side, (box.foot - box.top) * side)
        }.ifEmpty { all.map { it to it.illustration } }
        return glasses.filter { it.second.width > 0 && it.second.holds() }.maxByOrNull { it.second.bottom }?.first ?: all.firstOrNull { it.bounds.holds() }
    }
}

/** One sheet of paint on a page. Its drinks start at `first` among the page's entries. `sign` is the plate under a title that hangs in the painting. */
data class MenuPainting(val top: Double, val height: Double, val first: Int, val order: PrintOrder, val sign: MenuRect? = null)

/** Geometry follows the SwiftUI templates. Pages grow from measured content; 16:9 is never a clipping rectangle. */
class MenuLayoutPlanner(
    private val textMeasure: MenuTextMeasure = MenuTextMeasure.approximate,
    /** Empty top space in the illustration's 100-wide frame. Return 0 when the renderer cannot supply optical framing. */
    private val glassHeadroom: (Recipe) -> Double = { 0.0 },
    /** What was measured on a drink's original print; null when it has none. */
    private val cut: (Recipe) -> PaintCut? = { null },
) {
    companion object { const val width = 440.0 }
    fun plan(menu: DrinkMenu, catalog: Catalog, l10n: L10n = L10n()): List<MenuPageLayout> {
        require(menu.isValid) { "Cannot lay out an invalid or unbounded menu document" }
        val pages = MenuArtworkPlanning.pages(menu, catalog, l10n)
        val stickers = MenuArtworkPlanning.stickers(menu, catalog, l10n)
        return pages.mapIndexed { page, drinks -> page(menu, catalog, l10n, drinks, page, pages.size, stickers.filter { it.page == page }) }
    }

    private fun page(menu: DrinkMenu, catalog: Catalog, l10n: L10n, drinks: List<MenuDrink>, page: Int, count: Int, stickers: List<MenuDesign.Sticker>): MenuPageLayout {
        val style = menu.shownPosterStyle; val design = menu.designOptions
        val entries = drinks.map { MenuEntry.from(it, menu, catalog, l10n) }
        if (style.isPrint) return PrintLayout(textMeasure, menu, l10n, cut).compose(entries, page, count, stickers)
        val header = mutableListOf<MenuTextLayout>(); val footer = mutableListOf<MenuTextLayout>()
        val decorations = mutableListOf<MenuDecoration>()
        val hasSubtitle = menu.subtitle.isNotEmpty() && menu.subtitle != menu.displayTitle(l10n)
        val coastal = design.showsTitle && style == MenuPosterStyle.signature && design.stickers == null
        val cellar = design.showsTitle && style == MenuPosterStyle.cellar
        // Measure user content relative to zero and translate once the margins are known.
        var y = 0.0
        val latin = l10n.language in setOf("en", "de", "es", "es-419", "fr-FR", "it-IT", "pt-BR", "pt-PT", "tr")
        if (design.showsTitle) {
            val title = menu.displayTitle(l10n)
            if (cellar) {
                decorations += MenuDecoration(MenuDecorationKind.print, MenuRect(0.0, 6.0, 102.0, 102.0), "menu-flower")
                decorations += MenuDecoration(MenuDecorationKind.print, MenuRect(338.0, 6.0, 102.0, 102.0), "menu-flower", rotation = 90.0)
                MenuArtworkPlanning.base(drinks, catalog)?.let {
                    decorations += MenuDecoration(MenuDecorationKind.bottle, MenuRect(191.5, 9.5, 57.0, 95.0), ingredient = it)
                }
            }
            val size = when (style) {
                MenuPosterStyle.handwritten -> if (latin) 40.0 else 30.0
                MenuPosterStyle.cellar -> if (latin) 46.0 else 31.0
                MenuPosterStyle.gilded -> if (latin) 36.0 else 28.0
                else -> if (latin) 40.0 else 31.0
            }
            val titleText = if (style == MenuPosterStyle.handwritten && !latin) "「$title」" else title
            val titleFont = if (latin && style in setOf(MenuPosterStyle.handwritten, MenuPosterStyle.cellar)) MenuFont.hand else if (latin) MenuFont.serif else MenuFont.title
            val tracking = if (latin || l10n.isRTL) 0.0 else size * .07
            val margin = 44.0
            // If a single line only just misses, tighten the headline before
            // handing genuine multiline headings to native balanced wrapping.
            val available = width - margin * 2
            val natural = textMeasure.preferredWidth(MenuTextRequest(titleText, available, size, titleFont,
                MenuAlignment.center, tracking = tracking))
            val scale = if (natural != null && natural > available && natural < available * 1.16)
                (available - 2) / natural else 1.0
            val block = text("title", titleText, margin, y, available, size * scale, titleFont, MenuAlignment.center, tracking = tracking * scale)
            header += block; y = block.bounds.bottom
            if (hasSubtitle) {
                val inset = if (style == MenuPosterStyle.gilded) 88.0 else margin
                val italic = menu.subtitle.all { it.code < 128 }
                val subtitle = text("subtitle", menu.subtitle, inset, y + 3, width - inset * 2,
                    if (italic) 19.0 else 14.0, if (italic) MenuFont.english else MenuFont.body, MenuAlignment.center, MenuInk.soft)
                header += subtitle; y = subtitle.bounds.bottom
            }
            if (menu.date != null) { val date = text("date", date(menu, l10n), 44.0, y + 7, 352.0, 12.0, alignment = MenuAlignment.center, ink = MenuInk.soft); header += date; y = date.bounds.bottom }
            y += 12
        }
        val contentTop = y + 4
        val relativeRows = when (style) {
            MenuPosterStyle.signature -> signature(entries, menu, l10n)
            MenuPosterStyle.signatureList -> signatureList(entries, menu, l10n, page)
            MenuPosterStyle.handwritten -> handwritten(entries, menu, l10n, latin)
            MenuPosterStyle.gilded -> gilded(entries, menu, l10n, latin)
            MenuPosterStyle.cellar -> cellar(entries, drinks, menu, catalog, l10n, latin)
            MenuPosterStyle.list -> list(entries, menu, l10n)
            else -> error("Printed pages are composed as a whole")
        }
        val contentHeight = relativeRows.lastOrNull()?.bounds?.bottom ?: 0.0
        y = contentTop + contentHeight + 4
        if (style == MenuPosterStyle.list && design.showsStrength) {
            val note = text("strengthDisclaimer", l10n.tr("酒精度为估算值，实际随用料和融水变化。"), 30.0, y + 15, 380.0, 10.0, ink = MenuInk.soft)
            footer += note; y = note.bounds.bottom + 20
        }
        if (design.caption.isNotEmpty()) {
            val caption = text("caption", design.caption, 40.0, y + 14, width - 80, 14.0, alignment = MenuAlignment.center, ink = MenuInk.soft)
            footer += caption
            y = caption.bounds.bottom
        }
        if (!design.showsTitle && menu.date != null) {
            val date = text("date", date(menu, l10n), 40.0, y + 10, width - 80, 12.0, alignment = MenuAlignment.center, ink = MenuInk.soft)
            footer += date
            y = date.bounds.bottom
        }
        val margins = MenuComposition.Margins(y, coastal, cellar)
        val floor = 440.0
        val extra = max(0.0, floor - y - margins.top - margins.bottom) / 2
        val top = margins.top + extra
        val bottom = margins.bottom + extra
        val height = top + y + bottom
        val rows = relativeRows.map { it.translated(0.0, top + contentTop) }
        val markY = y + max(26.0, (bottom - if (coastal) 80 else 0) * .42)
        val brand = text("brand", l10n.tr("小酒单"), if (count > 1) 70.0 else 100.0,
            markY, 240.0, 17.0, MenuFont.title, MenuAlignment.center, MenuInk.soft)
        footer += brand.translated(0.0, -brand.bounds.height / 2)
        if (count > 1) {
            val number = text("pageNumber", "${page + 1} / $count", 260.0, markY, 74.0, 17.0, MenuFont.hand, MenuAlignment.leading, MenuInk.soft)
            footer += number.translated(0.0, -number.bounds.height / 2)
        }
        if (coastal) {
            val scene = MenuComposition.landscape(captions(entries, menu), menu.selectedPaper)
            decorations += MenuDecoration(MenuDecorationKind.print, MenuRect(0.0, -20.0, width, 164.0), scene)
            decorations += MenuDecoration(MenuDecorationKind.print, MenuRect(0.0, height - 80, width, 80.0),
                scene.replace("menu-", "menu-tide-"))
        }
        if (design.showsTitle && !coastal && !cellar && design.stickers == null) {
            decorations += MenuDecoration(MenuDecorationKind.print, MenuRect(164.0, max(27.0, (top - 44) / 2), 112.0, 44.0), "menu-crest")
        }
        if (style == MenuPosterStyle.gilded && hasSubtitle && design.showsTitle) {
            val center = top + header.first { it.role == "subtitle" }.bounds.let { it.y + it.height / 2 }
            decorations += MenuDecoration(MenuDecorationKind.rule, MenuRect(44.0, center, 34.0, .8), seed = "flourish-left")
            decorations += MenuDecoration(MenuDecorationKind.rule, MenuRect(362.0, center, 34.0, .8), seed = "flourish-right")
        }
        decorations += stickers.map { sticker ->
            val size = width * sticker.size
            MenuDecoration(MenuDecorationKind.sticker, MenuRect(width * sticker.x - size / 2, height * sticker.y - size / 2, size, size), sticker.asset, rotation = sticker.rotation, id = sticker.id)
        }
        val frames = if (style == MenuPosterStyle.gilded) listOf(MenuFrame(MenuRect(14.0, 14.0, 412.0, height - 28), 13.0, 1.2, 1.0), MenuFrame(MenuRect(19.0, 19.0, 402.0, height - 38), 9.0, .6, .7)) else emptyList()
        return MenuPageLayout(page, count, width, height, floor, style, menu.selectedPaper, MenuPalette.forPaper(menu.selectedPaper),
            header.map { it.translated(0.0, top) }, footer.map { it.translated(0.0, top) },
            MenuRect(0.0, top + contentTop, width, contentHeight), rows, decorations, frames)
    }

    private fun captions(entries: List<MenuEntry>, menu: DrinkMenu) = entries.map {
        val fallback = menu.shownPosterStyle == MenuPosterStyle.signature && it.note == null
        val measures = menu.showsMeasures || menu.shownPosterStyle == MenuPosterStyle.handwritten
        val detail = it.note.orEmpty() + if (fallback || measures) "\n" + it.composition else ""
        MenuComposition.Caption(it.name, detail, menu.designOptions.textScale, it.recipe.look.colors)
    }

    private fun groups(entries: List<MenuEntry>, menu: DrinkMenu, columns: Int): List<List<MenuEntry>> {
        var i = 0
        return MenuComposition.rows(captions(entries, menu), columns).map { size ->
            entries.subList(i, i + size).also { i += size }
        }
    }

    private fun signature(entries: List<MenuEntry>, menu: DrinkMenu, l10n: L10n): List<MenuRowLayout> {
        val copy = captions(entries, menu)
        val sizes = MenuComposition.rows(copy, 2)
        var index = 0; var y = 0.0
        val s = menu.designOptions.textScale
        return sizes.map { count ->
            val hero = count == 1
            val split = hero && entries.size > 1 && copy[index].height(96) <= 6
            val glass = when {
                split -> 108.0
                hero -> if (entries.size == 1) 270.0 else 182.0
                sizes.size == 1 -> 190.0
                sizes.size == 2 -> 158.0
                else -> 120.0
            }
            val cellWidth = if (split) 304.0 else if (hero) 320.0 else 190.0
            val start = (width - count * cellWidth - (count - 1) * 18) / 2
            val cells = entries.subList(index, index + count).mapIndexed { column, entry ->
                val top = if (split) 0.0 else safeHeadroom(entry.recipe) * glass / 100
                val name = TextStack(if (split) 96.0 else cellWidth, MenuAlignment.center)
                name.y = if (split) 0.0 else glass - top
                name.add("name", entry.name, (if (split) 18.0 else if (hero) 26.0 else 19.0) * s, MenuFont.title)
                entry.english?.let { name.add("english", it, (if (split) 16 else 18) * s, MenuFont.english, 3.0, MenuInk.accent) }
                if (menu.designOptions.showsStrength) name.add("strength", entry.strength, 12 * s, gap = 3.0, ink = MenuInk.accent)
                val detail = if (split) TextStack(96.0, MenuAlignment.center) else name
                entry.note?.let { detail.add("note", it, 13 * s, gap = 5.0, ink = MenuInk.soft, lineSpacing = 2.0) }
                if (menu.showsMeasures || entry.note == null) detail.add("composition", entry.composition(" · ", l10n), 12.5 * s, gap = 3.0, ink = MenuInk.soft)
                val h = if (split) maxOf(glass, name.y, detail.y) else name.y
                val texts = if (!split) name.items else name.items.map { it.translated(0.0, (h - name.y) / 2) } +
                    detail.items.map { it.translated(cellWidth - detail.width, (h - detail.y) / 2) }
                val art = MenuRect((cellWidth - glass) / 2, if (split) (h - glass) / 2 else -top, glass, glass)
                MenuEntryLayout(entry, MenuRect(0.0, 0.0, cellWidth, h), art, texts).translated(start + column * (cellWidth + 18), y)
            }
            index += count
            MenuRowLayout(MenuRect(start, y, width - 2 * start, cells.maxOf { it.bounds.height }), cells)
                .also { y = it.bounds.bottom + 10 * menu.designOptions.spacing }
        }
    }

    private fun signatureList(entries: List<MenuEntry>, menu: DrinkMenu, l10n: L10n, page: Int): List<MenuRowLayout> {
        var y = 0.0; val s = menu.designOptions.textScale
        return entries.mapIndexed { index, entry ->
            val right = entry.illustrationOnRight ?: (menu.designOptions.selectedLayout == MenuDesign.Layout.right || (menu.designOptions.selectedLayout == MenuDesign.Layout.alternating && (index + page) % 2 == 0))
            val stack = TextStack(190.0, MenuAlignment.center)
            stack.add("name", entry.name, 21 * s, MenuFont.title)
            entry.english?.let { stack.add("english", it, 18 * s, MenuFont.english, 3.0, MenuInk.accent) }
            val detail = listOfNotNull(entry.strength.takeIf { menu.designOptions.showsStrength }, l10n.tr("特调").takeIf { entry.personal }).joinToString(" · ")
            stack.add("details", detail, 12 * s, gap = 3.0, ink = MenuInk.accent)
            entry.note?.let { stack.add("note", it, 13 * s, gap = 5.0, ink = MenuInk.soft, lineSpacing = 2.0) }
            stack.add("composition", entry.composition(" · ", l10n), 12.5 * s, gap = 3.0, ink = MenuInk.soft)
            val height = max(146.0, stack.y)
            val texts = stack.items.map { it.translated(if (right) 24.0 else 226.0, y + (height - stack.y) / 2) }
            val art = MenuRect(if (right) 222.0 else 72.0, y + (height - 146) / 2, 146.0, 146.0)
            val cell = MenuEntryLayout(entry, MenuRect(if (right) 24.0 else 72.0, y, 344.0, height), art, texts, right)
            MenuRowLayout(cell.bounds, listOf(cell), listOf(MenuDecoration(MenuDecorationKind.print, art, "menu-orbit")))
                .also { y += height + 12 * menu.designOptions.spacing }
        }
    }

    private fun handwritten(entries: List<MenuEntry>, menu: DrinkMenu, l10n: L10n, latin: Boolean): List<MenuRowLayout> {
        var y = 0.0; val s = menu.designOptions.textScale
        return groups(entries, menu, 2).map { group ->
            val cellWidth = if (group.size == 1) 396.0 else 191.0
            val glass = if (group.size == 1) 132.0 else 64.0
            val indent = glass + 6.0
            val cells = group.mapIndexed { column, entry ->
                val stack = TextStack(cellWidth - indent)
                stack.add("name", entry.name, (if (latin) 25.0 else 19.0) * s, if (latin) MenuFont.hand else MenuFont.title)
                entry.english?.let { stack.add("english", it, 12.5 * s, MenuFont.english, gap = 3.0, ink = MenuInk.soft) }
                stack.y += 7
                val details = listOfNotNull(entry.strength.takeIf { menu.designOptions.showsStrength }, entry.recipe.flavors.take(2).joinToString(l10n.listSeparator) { l10n.label(it) }.takeIf(String::isNotEmpty)).joinToString(" · ")
                stack.add("details", details, 13.5 * s, gap = 3.0)
                entry.note?.let { stack.add("note", it, 13 * s, gap = 3.0, ink = MenuInk.soft) }
                stack.add("composition", entry.composition(" / ", l10n), 13 * s, gap = 3.0, ink = MenuInk.soft)
                val h = max(glass, stack.y)
                MenuEntryLayout(entry, MenuRect(0.0, 0.0, cellWidth, h), MenuRect(0.0, (h - glass) / 2, glass, glass),
                    stack.items.map { it.translated(indent, (h - stack.y) / 2) }).translated(22.0 + column * 205, y)
            }
            val height = cells.maxOf { it.bounds.height }
            val rules = cells.map { cell ->
                val names = cell.texts.filter { it.role in setOf("name", "english") }
                MenuDecoration(MenuDecorationKind.rule, MenuRect(cell.bounds.x + indent, names.maxOf { it.bounds.bottom } + 3, cellWidth - indent, 1.0), seed = cell.entry.recipe.id)
            }
            MenuRowLayout(MenuRect(22.0, y, 396.0, height), cells, rules).also { y += height + 18 * menu.designOptions.spacing }
        }
    }

    private fun gilded(entries: List<MenuEntry>, menu: DrinkMenu, l10n: L10n, latin: Boolean): List<MenuRowLayout> {
        var y = 0.0
        return groups(entries, menu, 3).map { group ->
            val glass = when (group.size) { 3 -> 116.0; 2 -> 166.0; else -> 218.0 }
            val cellWidth = (370.0 - (group.size - 1) * 8) / group.size
            val cells = group.mapIndexed { column, entry ->
                val stack = label(entry, menu, l10n, cellWidth, if (latin) 19.0 else 16.0, if (latin) MenuFont.serif else MenuFont.title, glass + 3)
                MenuEntryLayout(entry, MenuRect(0.0, 0.0, cellWidth, stack.y), MenuRect((cellWidth - glass) / 2, 0.0, glass, glass), stack.items).translated(35 + column * (cellWidth + 8), y)
            }
            val height = cells.maxOf { it.bounds.height }
            val decorations = cells.map { MenuDecoration(MenuDecorationKind.goldFlecks, it.illustration, seed = it.entry.recipe.id) }
            MenuRowLayout(MenuRect(35.0, y, 370.0, height), cells, decorations).also { y += height + 18 * menu.designOptions.spacing }
        }
    }

    private fun cellar(entries: List<MenuEntry>, drinks: List<MenuDrink>, menu: DrinkMenu, catalog: Catalog, l10n: L10n, latin: Boolean): List<MenuRowLayout> {
        var y = 0.0; var index = 0
        return groups(entries, menu, 3).map { group ->
            val side = when (group.size) { 1 -> 224.0; 2 -> 182.0; else -> 126.0 }
            val w = (396.0 - (group.size - 1) * 8) / group.size
            val decorations = mutableListOf<MenuDecoration>()
            val cells = group.mapIndexed { column, entry ->
                val x = 22.0 + column * (w + 8)
                val offset = if (column == 1) 24.0 else 0.0
                val stack = label(entry, menu, l10n, w, if (latin) 22.0 else 16.0, if (latin) MenuFont.hand else MenuFont.title, side + offset + 4, 2.0)
                val art = MenuRect(x + (w - side) / 2, y + offset, side, side)
                if (column % 2 == 0) {
                    MenuStickerMatcher.ranked(listOf(drinks[index + column]), catalog, l10n)
                        .firstOrNull { it.name !in setOf("rosemary", "cinnamon") }?.let {
                            val size = side * .3
                            decorations += MenuDecoration(MenuDecorationKind.produce, MenuRect(art.right - size, art.bottom - size, size, size), it.name)
                        }
                }
                MenuEntryLayout(entry, MenuRect(x, y, w, stack.y), art, stack.items.map { it.translated(x, y) })
            }
            index += group.size
            MenuRowLayout(MenuRect(22.0, y, 396.0, cells.maxOf { it.bounds.height }), cells, decorations)
                .also { y = it.bounds.bottom + 24 * menu.designOptions.spacing }
        }
    }

    private fun list(entries: List<MenuEntry>, menu: DrinkMenu, l10n: L10n): List<MenuRowLayout> {
        var y = 1.0; val s = menu.designOptions.textScale
        return entries.mapIndexed { index, entry ->
            val stack = TextStack(302.0)
            stack.inline("number", "%02d".format(index + 1), 11 * s, MenuFont.body, "name", entry.name, 23 * s, secondFont = MenuFont.title, firstWidth = 24.0, firstInk = MenuInk.soft, secondInk = MenuInk.primary)
            val detail = listOfNotNull(l10n.tr("特调").takeIf { entry.personal }, entry.strength.takeIf { menu.designOptions.showsStrength }).joinToString(" · ")
            stack.add("details", detail, 12 * s, gap = 7.0, ink = if (entry.personal) MenuInk.accent else MenuInk.soft)
            stack.add("composition", entry.composition, 13 * s, gap = 7.0, ink = MenuInk.soft)
            entry.note?.let { stack.add("note", it, 13 * s, gap = 7.0, ink = MenuInk.soft) }
            val body = max(92.0, stack.y); val padding = 23 * menu.designOptions.spacing
            val cell = MenuEntryLayout(entry, MenuRect(30.0, y, 380.0, body + padding * 2), MenuRect(30.0, y + padding + (body - 92) / 2, 60.0, 92.0), stack.items.map { it.translated(108.0, y + padding + (body - stack.y) / 2) })
            val rule = MenuDecoration(MenuDecorationKind.rule, MenuRect(30.0, y - 1, 380.0, 1.0), seed = if (index == 0) "71" else (index + 10).toString())
            MenuRowLayout(cell.bounds, listOf(cell), listOf(rule)).also { y += cell.bounds.height + 1 }
        }
    }

    private fun label(entry: MenuEntry, menu: DrinkMenu, l10n: L10n, width: Double, nameSize: Double, font: MenuFont, start: Double, gap: Double = 3.0): TextStack {
        val s = menu.designOptions.textScale; val stack = TextStack(width, MenuAlignment.center); stack.y = start
        stack.add("name", entry.name, nameSize * s, font)
        entry.english?.let { stack.add("english", it, 15 * s, MenuFont.english, gap, MenuInk.soft) }
        if (menu.designOptions.showsStrength) stack.add("strength", entry.strength, 11 * s, gap = gap, ink = MenuInk.soft)
        entry.note?.let { stack.add("note", it, 12 * s, gap = gap, ink = MenuInk.soft) }
        if (menu.showsMeasures) stack.add("composition", entry.composition(" · ", l10n), 11 * s, gap = gap, ink = MenuInk.soft)
        return stack
    }
    private fun safeHeadroom(recipe: Recipe): Double = glassHeadroom(recipe).takeIf(Double::isFinite)?.coerceIn(0.0, 140.0) ?: 0.0
    private fun date(menu: DrinkMenu, l10n: L10n): String = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(l10n.locale).withZone(ZoneId.systemDefault()).format(DrinkMenu.instant(menu.date))
    private fun text(role: String, value: String, x: Double, y: Double, width: Double, size: Double, font: MenuFont = MenuFont.body, alignment: MenuAlignment = MenuAlignment.leading, ink: MenuInk = MenuInk.primary, lineSpacing: Double = 0.0, tracking: Double = 0.0): MenuTextLayout {
        val request = MenuTextRequest(value, width, size, font, alignment, lineSpacing, tracking)
        val height = textMeasure.height(request)
        require(height.isFinite() && height >= 0) { "Text measurement must return a finite nonnegative height" }
        return MenuTextLayout(role, request, MenuRect(x, y, width, height), ink)
    }
    private inner class TextStack(val width: Double, val alignment: MenuAlignment = MenuAlignment.leading) {
        val items = mutableListOf<MenuTextLayout>(); var y = 0.0
        fun add(role: String, value: String, size: Double, font: MenuFont = MenuFont.body, gap: Double = 0.0, ink: MenuInk = MenuInk.primary, lineSpacing: Double = 0.0, tracking: Double = 0.0) {
            if (value.isEmpty()) return
            val block = text(role, value, 0.0, y + gap, width, size, font, alignment, ink, lineSpacing, tracking)
            items += block; y = block.bounds.bottom
        }
        fun inline(firstRole: String, first: String?, firstSize: Double, firstFont: MenuFont, secondRole: String, second: String?, secondSize: Double, secondFont: MenuFont = MenuFont.body, gap: Double = 0.0, firstWidth: Double? = null, firstInk: MenuInk = MenuInk.primary, secondInk: MenuInk = MenuInk.soft) {
            if (first.isNullOrEmpty()) { if (!second.isNullOrEmpty()) add(secondRole, second, secondSize, secondFont, gap, secondInk); return }
            if (second.isNullOrEmpty()) { add(firstRole, first, firstSize, firstFont, gap, firstInk); return }
            // Both pieces retain their face/size; constrained widths permit multiline titles rather than truncation.
            fun advance(value: String, size: Double, font: MenuFont): Double =
                textMeasure.preferredWidth(MenuTextRequest(value, width, size, font))?.takeIf { it.isFinite() && it > 0 }
                    ?: value.codePoints().toArray().sumOf { if (Character.isIdeographic(it)) size else size * .55 }
            val firstWeight = advance(first, firstSize, firstFont)
            val secondWeight = advance(second, secondSize, secondFont)
            val available = width - 8
            val naturalFit = firstWidth == null && firstWeight + secondWeight <= available
            val leftWidth = firstWidth ?: if (naturalFit) firstWeight else (available * firstWeight / (firstWeight + secondWeight)).coerceIn(available * .3, available * .7)
            val rightWidth = if (naturalFit) secondWeight else available - leftWidth
            val start = if (naturalFit && alignment == MenuAlignment.center) (width - leftWidth - rightWidth - 8) / 2 else 0.0
            val a = text(firstRole, first, start, y + gap, leftWidth, firstSize, firstFont, alignment, firstInk)
            val b = text(secondRole, second, start + leftWidth + 8, y + gap, rightWidth, secondSize, secondFont, alignment, secondInk)
            items += a; items += b; y = max(a.bounds.bottom, b.bounds.bottom)
        }
    }
}
