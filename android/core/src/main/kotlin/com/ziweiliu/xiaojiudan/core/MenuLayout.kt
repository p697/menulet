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

enum class MenuFont { title, body, english, hand, serif }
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

data class MenuTextLayout(val role: String, val request: MenuTextRequest, val bounds: MenuRect, val ink: MenuInk = MenuInk.primary) {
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
                drink.strength(catalog)?.let { l10n.tr("约 {0}%", it.percent) } ?: l10n.tr("酒精度待确认"),
                drink.composition(catalog, menu.showsMeasures, l10n), recipe.isPersonal, copy?.illustrationOnRight)
        }
    }
}

data class MenuEntryLayout(val entry: MenuEntry, val bounds: MenuRect, val illustration: MenuRect, val texts: List<MenuTextLayout>, val illustrationOnRight: Boolean = false) {
    fun translated(dx: Double, dy: Double): MenuEntryLayout = copy(bounds = bounds.translated(dx, dy), illustration = illustration.translated(dx, dy), texts = texts.map { it.translated(dx, dy) })
}
enum class MenuDecorationKind { produce, bottle, sticker, shadow, goldFlecks, rule }
data class MenuDecoration(
    val kind: MenuDecorationKind, val bounds: MenuRect, val asset: String? = null, val ingredient: Ingredient? = null,
    val rotation: Double = 0.0, val id: String? = null, val seed: String = "", val opacity: Double = 1.0,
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
    }
}
data class MenuFrame(val bounds: MenuRect, val notch: Double, val stroke: Double, val opacity: Double)
data class MenuPageLayout(
    val index: Int, val pageCount: Int, val width: Double, val height: Double, val minimumHeight: Double,
    val template: MenuPosterStyle, val paper: MenuPaper, val palette: MenuPalette, val artStyle: MenuDesign.ArtStyle?,
    val header: List<MenuTextLayout>, val footer: List<MenuTextLayout>, val contentBounds: MenuRect,
    val rows: List<MenuRowLayout>, val decorations: List<MenuDecoration>, val frames: List<MenuFrame>,
) {
    val entries: List<MenuEntryLayout> get() = rows.flatMap { it.entries }
    val texts: List<MenuTextLayout> get() = header + entries.flatMap { it.texts } + footer
    val allDecorations: List<MenuDecoration> get() = rows.flatMap { it.decorations } + decorations
}

/** Geometry follows the SwiftUI templates. Pages grow from measured content; 16:9 is never a clipping rectangle. */
class MenuLayoutPlanner(
    private val textMeasure: MenuTextMeasure = MenuTextMeasure.approximate,
    /** Empty top space in the illustration's 100-wide frame. Return 0 when the renderer cannot supply optical framing. */
    private val glassHeadroom: (Recipe) -> Double = { 0.0 },
) {
    companion object { const val width = 440.0 }
    fun plan(menu: DrinkMenu, catalog: Catalog, l10n: L10n = L10n()): List<MenuPageLayout> {
        require(menu.isValid) { "Cannot lay out an invalid or unbounded menu document" }
        val pages = MenuArtworkPlanning.pages(menu, catalog, l10n)
        val stickers = MenuArtworkPlanning.stickers(menu, catalog, l10n)
        return pages.mapIndexed { page, drinks -> page(menu, catalog, l10n, drinks, page, pages.size, stickers.filter { it.page == page }) }
    }

    private fun page(menu: DrinkMenu, catalog: Catalog, l10n: L10n, drinks: List<MenuDrink>, page: Int, count: Int, stickers: List<MenuDesign.Sticker>): MenuPageLayout {
        val style = menu.selectedPosterStyle; val design = menu.designOptions
        val entries = drinks.map { MenuEntry.from(it, menu, catalog, l10n) }
        val header = mutableListOf<MenuTextLayout>(); val footer = mutableListOf<MenuTextLayout>()
        var y = 64.0
        val latin = l10n.language in setOf("en", "de", "es", "es-419", "fr-FR", "it-IT", "pt-BR", "pt-PT", "tr")
        if (design.showsTitle) {
            val title = menu.displayTitle(l10n)
            val size = when (style) { MenuPosterStyle.handwritten -> if (latin) 40.0 else 30.0; MenuPosterStyle.cellar -> if (latin) 46.0 else 31.0; MenuPosterStyle.gilded -> if (latin) 27.0 else 27 * .88; else -> if (latin) 29.0 else 29 * .88 }
            val titleText = when { style == MenuPosterStyle.handwritten && !latin -> "「$title」"; latin && style !in setOf(MenuPosterStyle.handwritten, MenuPosterStyle.cellar) -> title.uppercase(l10n.locale); else -> title }
            val titleFont = if (latin && style in setOf(MenuPosterStyle.handwritten, MenuPosterStyle.cellar)) MenuFont.hand else if (latin) MenuFont.serif else MenuFont.title
            val tracking = if (style in setOf(MenuPosterStyle.handwritten, MenuPosterStyle.cellar)) 0.0 else if (latin) size * .04 else (if (style == MenuPosterStyle.gilded) 27 else 29) * .06
            val block = text("title", titleText, 44.0, y, 352.0, size, titleFont, MenuAlignment.center, tracking = tracking)
            header += block; y = block.bounds.bottom
            if (menu.subtitle.isNotEmpty()) {
                val inset = if (style == MenuPosterStyle.gilded) 88.0 else 44.0
                val subtitle = text("subtitle", menu.subtitle, inset, y + 7, width - inset * 2, if (latin) if (style == MenuPosterStyle.gilded) 15.0 else 19.0 else 14.0, if (latin) MenuFont.english else MenuFont.body, MenuAlignment.center, MenuInk.soft)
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
        }
        val rows = relativeRows.map { it.translated(0.0, contentTop) }
        val contentHeight = relativeRows.lastOrNull()?.bounds?.bottom ?: 0.0
        y = contentTop + contentHeight + 4
        if (style == MenuPosterStyle.list && design.showsStrength) {
            val note = text("strengthDisclaimer", l10n.tr("酒精度为估算值，实际随用料和融水变化。"), 30.0, y + 15, 380.0, 10.0, ink = MenuInk.soft)
            footer += note; y = note.bounds.bottom + 20
        }
        y += 18
        val inset = if (style == MenuPosterStyle.gilded) 40.0 else 30.0
        if (design.caption.isNotEmpty()) { val caption = text("caption", design.caption, inset, y, width - inset * 2, 14.0, alignment = MenuAlignment.center, ink = MenuInk.soft); footer += caption; y = caption.bounds.bottom + 10 }
        if (!design.showsTitle && menu.date != null) { val date = text("date", date(menu, l10n), inset, y, width - inset * 2, 12.0, alignment = MenuAlignment.center, ink = MenuInk.soft); footer += date; y = date.bounds.bottom + 10 }
        val brand = text("brand", l10n.tr("小酒单"), inset, y, width - inset * 2, 18.0, MenuFont.title, MenuAlignment.center, MenuInk.soft)
        footer += brand
        if (count > 1) footer += text("pageNumber", "${page + 1} / $count", width - inset - 60, y, 60.0, 17.0, MenuFont.hand, MenuAlignment.trailing, MenuInk.soft)
        y = max(brand.bounds.bottom, footer.maxOfOrNull { it.bounds.bottom } ?: y) + 48
        val floor = MenuComposition.minimumHeight(style, entries.size, design.showsTitle, design.spacing)
        val height = max(floor, y)
        val decorations = mutableListOf<MenuDecoration>()
        if (style == MenuPosterStyle.cellar) decorations += MenuDecoration(MenuDecorationKind.produce, MenuRect(334.0, contentTop - 62, 118.0, 118.0), asset = "flower", rotation = -24.0, seed = "3")
        if (style == MenuPosterStyle.gilded && menu.subtitle.isNotEmpty() && design.showsTitle) {
            val center = header.first { it.role == "subtitle" }.bounds.let { it.y + it.height / 2 }
            decorations += MenuDecoration(MenuDecorationKind.rule, MenuRect(44.0, center, 34.0, .8), seed = "flourish-left")
            decorations += MenuDecoration(MenuDecorationKind.rule, MenuRect(362.0, center, 34.0, .8), seed = "flourish-right")
        }
        decorations += stickers.map { sticker ->
            val size = width * sticker.size
            MenuDecoration(MenuDecorationKind.sticker, MenuRect(width * sticker.x - size / 2, height * sticker.y - size / 2, size, size), sticker.asset, rotation = sticker.rotation, id = sticker.id)
        }
        val frames = if (style == MenuPosterStyle.gilded) listOf(MenuFrame(MenuRect(14.0, 14.0, 412.0, height - 28), 13.0, 1.2, 1.0), MenuFrame(MenuRect(19.0, 19.0, 402.0, height - 38), 9.0, .6, .7)) else emptyList()
        return MenuPageLayout(page, count, width, height, floor, style, menu.selectedPaper, MenuPalette.forPaper(menu.selectedPaper), design.selectedArtStyle,
            header, footer, MenuRect(0.0, contentTop, width, contentHeight), rows, decorations, frames)
    }

    private fun signature(entries: List<MenuEntry>, menu: DrinkMenu, l10n: L10n): List<MenuRowLayout> {
        var index = 0; var y = 0.0
        return MenuComposition.signatureRows(entries.size).map { count ->
            val rowEntries = entries.subList(index, index + count); index += count
            val glass = if (entries.size == 1) 190.0 else 118.0
            val cellWidth = if (entries.size == 1) 340.0 else 190.0
            val headroom = rowEntries.minOf { safeHeadroom(it.recipe) } * glass / 100
            val start = (width - count * cellWidth - (count - 1) * 18) / 2
            val cells = rowEntries.mapIndexed { column, entry ->
                val s = menu.designOptions.textScale
                val stack = TextStack(cellWidth, MenuAlignment.center)
                stack.y = glass * 1.4 - headroom
                stack.add("name", entry.name, (if (entries.size == 1) 24.0 else 17.0) * s, MenuFont.title, gap = 4.0)
                stack.add(if (entry.note == null) "composition" else "note", entry.note ?: entry.composition(" · ", l10n), 13 * s, gap = 5.0, ink = MenuInk.soft, lineSpacing = 2.0)
                if (menu.showsMeasures && entry.note != null) stack.add("composition", entry.composition(" · ", l10n), 12 * s, gap = 4.0, ink = MenuInk.soft)
                stack.inline("english", entry.english, (if (entries.size == 1) 21.0 else 17.0) * s, MenuFont.hand,
                    "strength", entry.strength.takeIf { menu.designOptions.showsStrength }, 12 * s, gap = 4.0, firstInk = MenuInk.soft)
                MenuEntryLayout(entry, MenuRect(0.0, 0.0, cellWidth, stack.y), MenuRect((cellWidth - glass) / 2, -headroom, glass, glass * 1.4), stack.items).translated(start + column * (cellWidth + 18), y)
            }
            val height = cells.maxOf { it.bounds.height }
            MenuRowLayout(MenuRect(20.0, y, 400.0, height), cells).also { y += height + 18 * menu.designOptions.spacing }
        }
    }

    private fun signatureList(entries: List<MenuEntry>, menu: DrinkMenu, l10n: L10n, page: Int): List<MenuRowLayout> {
        var y = 0.0; val s = menu.designOptions.textScale
        return entries.mapIndexed { index, entry ->
            val right = entry.illustrationOnRight ?: (menu.designOptions.selectedLayout == MenuDesign.Layout.right || (menu.designOptions.selectedLayout == MenuDesign.Layout.alternating && (index + page) % 2 == 0))
            val stack = TextStack(270.0)
            stack.inline("name", entry.name, 22 * s, MenuFont.title, "english", entry.english, 18 * s, secondFont = MenuFont.hand, secondInk = MenuInk.soft)
            val detail = listOfNotNull(entry.strength.takeIf { menu.designOptions.showsStrength }, l10n.tr("特调").takeIf { entry.personal }).joinToString(" · ")
            stack.add("details", detail, 12.5 * s, gap = 3.0, ink = MenuInk.accent)
            stack.add("composition", entry.composition(" · ", l10n), 13 * s, gap = 4.0, ink = MenuInk.soft)
            entry.note?.let { stack.add("note", it, 13 * s, gap = 5.0, lineSpacing = 2.0) }
            val height = max(140.0, stack.y)
            val texts = stack.items.map { it.translated(if (right) 0.0 else 114.0, (height - stack.y) / 2) }
            val cell = MenuEntryLayout(entry, MenuRect(0.0, 0.0, 384.0, height), MenuRect(if (right) 284.0 else 0.0, (height - 140) / 2, 100.0, 140.0), texts, right).translated(28.0, y)
            MenuRowLayout(MenuRect(28.0, y, 384.0, height), listOf(cell)).also { y += height + 20 * menu.designOptions.spacing }
        }
    }

    private fun handwritten(entries: List<MenuEntry>, menu: DrinkMenu, l10n: L10n, latin: Boolean): List<MenuRowLayout> {
        var y = 0.0; val s = menu.designOptions.textScale
        return entries.chunked(2).map { group ->
            val cells = group.mapIndexed { column, entry ->
                val stack = TextStack(135.0)
                stack.add("name", "-" + entry.name, (if (latin) 25.0 else 19.0) * s, if (latin) MenuFont.hand else MenuFont.title)
                entry.english?.let { stack.add("english", it, 12.5 * s, MenuFont.english, gap = 3.0, ink = MenuInk.soft) }
                stack.y += 7
                val details = listOfNotNull(entry.strength.takeIf { menu.designOptions.showsStrength }, entry.recipe.flavors.take(2).joinToString(l10n.listSeparator) { l10n.label(it) }.takeIf(String::isNotEmpty)).joinToString(" · ")
                stack.add("details", details, 13.5 * s, gap = 3.0)
                entry.note?.let { stack.add("note", it, 13 * s, gap = 3.0, ink = MenuInk.soft) }
                stack.add("composition", entry.composition(" / ", l10n), 13 * s, gap = 3.0, ink = MenuInk.soft)
                MenuEntryLayout(entry, MenuRect(0.0, 0.0, 191.0, max(70.0, stack.y)), MenuRect(0.0, 0.0, 50.0, 70.0), stack.items.map { it.translated(56.0, 0.0) }).translated(22.0 + column * 205, y)
            }
            val height = cells.maxOf { it.bounds.height }
            val rules = cells.map { cell ->
                val names = cell.texts.filter { it.role in setOf("name", "english") }
                MenuDecoration(MenuDecorationKind.rule, MenuRect(cell.bounds.x + 56, names.maxOf { it.bounds.bottom } + 3, 135.0, 1.0), seed = cell.entry.recipe.id)
            }
            MenuRowLayout(MenuRect(22.0, y, 396.0, height), cells, rules).also { y += height + 18 * menu.designOptions.spacing }
        }
    }

    private fun gilded(entries: List<MenuEntry>, menu: DrinkMenu, l10n: L10n, latin: Boolean): List<MenuRowLayout> {
        val columns = if (entries.size in setOf(2, 4)) 2 else min(3, max(entries.size, 1))
        val groups = entries.chunked(columns)
        val glass = when { entries.size == 1 -> 160.0; groups.size >= 3 -> 86.0; groups.size == 2 -> 104.0; else -> 116.0 }
        var y = 0.0
        return groups.map { group ->
            val cellWidth = (360.0 - (group.size - 1) * 6) / group.size
            val cells = group.mapIndexed { column, entry ->
                val stack = label(entry, menu, l10n, cellWidth, if (latin) 14.0 else 16.0, if (latin) MenuFont.serif else MenuFont.title, glass * 1.4 + 7, latin)
                MenuEntryLayout(entry, MenuRect(0.0, 0.0, cellWidth, stack.y), MenuRect((cellWidth - glass) / 2, 0.0, glass, glass * 1.4), stack.items).translated(40 + column * (cellWidth + 6), y)
            }
            val height = cells.maxOf { it.bounds.height }
            val decorations = cells.flatMap { cell -> listOf(
                MenuDecoration(MenuDecorationKind.shadow, MenuRect(cell.illustration.x + glass * .1, cell.illustration.bottom - glass * .08, glass * .8, glass * .08), opacity = if (menu.selectedPaper == MenuPaper.chalkboard) .32 else .08),
                MenuDecoration(MenuDecorationKind.goldFlecks, MenuRect(cell.illustration.x - 16, cell.illustration.y - 16, glass + 32, glass * 1.4 + 32), seed = cell.entry.recipe.id),
            ) }
            MenuRowLayout(MenuRect(40.0, y, 360.0, height), cells, decorations).also { y += height + 18 * menu.designOptions.spacing }
        }
    }

    private data class ShelfPiece(val entry: MenuEntry? = null, val asset: MenuStickerAsset? = null, val bottle: Ingredient? = null)
    private fun cellar(entries: List<MenuEntry>, drinks: List<MenuDrink>, menu: DrinkMenu, catalog: Catalog, l10n: L10n, latin: Boolean): List<MenuRowLayout> {
        val props = MenuStickerMatcher.ranked(drinks, catalog, l10n); val bottle = MenuArtworkPlanning.base(drinks, catalog)
        val widthSets = listOf(listOf(136.0, 110.0, 124.0), listOf(118.0, 140.0, 106.0))
        var y = 0.0
        return entries.chunked(3).mapIndexed { row, group ->
            val pieces = group.map { ShelfPiece(entry = it) }.toMutableList()
            val selectedProps = props.drop(row * 2).take(if (group.size >= 3) 2 else 1)
            selectedProps.firstOrNull()?.let { pieces.add(min(1, pieces.size), ShelfPiece(asset = it)) }
            selectedProps.getOrNull(1)?.let { pieces.add(pieces.size - 1, ShelfPiece(asset = it)) }
            if (row == 0 && bottle != null) pieces += ShelfPiece(bottle = bottle)
            val grow = if (entries.size == 1) 1.4 else if (entries.size == 2) 1.2 else 1.0
            var glassIndex = 0
            val naturalWidths = pieces.map { when { it.entry != null -> widthSets[row % 2][glassIndex++ % 3] * grow; it.asset != null -> 66.0; else -> 78.0 } }
            val natural = naturalWidths.sum() - 10 * (pieces.size - 1)
            val fit = min(1.0, 396 / natural); val widths = naturalWidths.map { it * fit }
            val table = pieces.mapIndexed { i, piece -> widths[i] * when { piece.entry != null -> 1.4; piece.asset != null -> .88; else -> 5.0 / 3 } }.maxOrNull() ?: 0.0
            var x = (width - natural * fit) / 2
            val cells = mutableListOf<MenuEntryLayout>(); val decorations = mutableListOf<MenuDecoration>(); var bottom = table
            pieces.forEachIndexed { index, piece ->
                val w = widths[index]
                when {
                    piece.entry != null -> {
                        val stack = label(piece.entry, menu, l10n, w, if (latin) 22.0 else 16.0, if (latin) MenuFont.hand else MenuFont.title, table + 4, false, 2.0)
                        val art = MenuRect(x, y + table - w * 1.4, w, w * 1.4)
                        cells += MenuEntryLayout(piece.entry, MenuRect(x, y, w, stack.y), art, stack.items.map { it.translated(x, y) })
                        decorations += MenuDecoration(MenuDecorationKind.shadow, MenuRect(x + w * .14, y + table - 4, w * .72, 6.0), opacity = if (menu.selectedPaper == MenuPaper.chalkboard) .3 else .07)
                        bottom = max(bottom, stack.y)
                    }
                    piece.asset != null -> { decorations += MenuDecoration(MenuDecorationKind.produce, MenuRect(x, y + table - w * .88, w, w), asset = piece.asset.name, seed = "7"); bottom = max(bottom, table + w * .12) }
                    else -> { decorations += MenuDecoration(MenuDecorationKind.bottle, MenuRect(x, y + table - w * 5 / 3, w, w * 5 / 3), ingredient = piece.bottle) }
                }
                x += w - 10 * fit
            }
            MenuRowLayout(MenuRect(22.0, y, 396.0, bottom), cells, decorations).also { y += bottom + 24 * menu.designOptions.spacing }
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

    private fun label(entry: MenuEntry, menu: DrinkMenu, l10n: L10n, width: Double, nameSize: Double, font: MenuFont, start: Double, uppercase: Boolean, gap: Double = 3.0): TextStack {
        val s = menu.designOptions.textScale; val stack = TextStack(width, MenuAlignment.center); stack.y = start
        stack.add("name", if (uppercase) entry.name.uppercase(l10n.locale) else entry.name, nameSize * s, font, tracking = if (uppercase) .8 else 0.0)
        entry.english?.let { stack.add("english", it, 12 * s, MenuFont.english, gap, MenuInk.soft) }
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
