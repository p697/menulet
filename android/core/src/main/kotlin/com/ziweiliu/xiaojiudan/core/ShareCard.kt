package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/** Share artwork has its own 360-point page, unrelated to menu templates. Every text run is measured natively. */
enum class ShareCardStyle { recipe, classic }
enum class SharePaper { paper, chalkboard }
enum class ShareFont { title, body, english, hand }
enum class ShareInk { primary, soft, faint, accent }
enum class ShareAlignment { start, center, end }
data class ShareTextRequest(val text: String, val width: Double, val size: Double, val font: ShareFont = ShareFont.body,
    val alignment: ShareAlignment = ShareAlignment.start, val lineSpacing: Double = 0.0)
data class ShareTextMetrics(val height: Double, val lineEnds: List<Int>, val lineBottoms: List<Double>)
fun interface ShareTextMeasure { fun measure(request: ShareTextRequest): ShareTextMetrics }
data class ShareText(val role: String, val request: ShareTextRequest, val bounds: MenuRect, val ink: ShareInk = ShareInk.primary)
enum class ShareIllustrationKind { drink, ingredient, ice, photo, method }
data class ShareIllustration(val kind: ShareIllustrationKind, val bounds: MenuRect, val recipe: Recipe? = null,
    val ingredient: Ingredient? = null, val caption: String = "", val rotation: Double = 0.0, val ice: Ice? = null)
data class ShareArrow(val startX: Double, val startY: Double, val endX: Double, val endY: Double)
data class ShareRating(val bounds: MenuRect, val rating: Int)
data class ShareCardPage(val number: Int, val count: Int, val width: Double, val height: Double, val style: ShareCardStyle,
    val paper: SharePaper, val title: String, val texts: List<ShareText>, val illustrations: List<ShareIllustration>,
    val arrows: List<ShareArrow>, val rules: List<MenuRect>, val ratings: List<ShareRating>)
data class ShareCardContent(val snapshot: RecipeSnapshot? = null, val title: String, val date: String, val weekday: String,
    val time: String, val rating: Int = 0, val note: String = "", val tags: List<String> = emptyList(), val journal: Boolean = false,
    val hasPhoto: Boolean = false)

object ShareLinks {
    /** An edited snapshot may retain a catalog id: equality prevents attaching a misleading public recipe. */
    fun publicRecipe(snapshot: RecipeSnapshot?, bundled: Catalog, journal: Boolean): String? {
        val recipe = snapshot?.recipe ?: return null
        if (journal || recipe.isPersonal || recipe.versionWasAdjusted == true || bundled.recipe(recipe.id) != recipe) return null
        if (!recipe.id.matches(Regex("[A-Za-z0-9_-]+"))) return null
        return "https://menulet.app/r/${recipe.id}"
    }
}

object ShareNames {
    fun balanced(name: String): String {
        val codes = name.codePoints().toArray(); val spaces = codes.indices.filter { codes[it] == 32 }
        if (spaces.isEmpty()) {
            if (codes.size < 2 || codes.none { Character.isIdeographic(it) || it in 0x3040..0x30ff }) return name
            val split = (codes.size + 1) / 2
            return String(codes, 0, split) + "\n" + String(codes, split, codes.size - split)
        }
        val split = spaces.minBy { max(it, codes.size - it - 1) }
        return String(codes, 0, split) + "\n" + String(codes, split + 1, codes.size - split - 1)
    }
}

/** A card grows to preserve full copy, then continues on another card before text or pixels become unreadable. */
class ShareCardPlanner(private val measure: ShareTextMeasure) {
    companion object { const val width = 360.0; const val minimumHeight = 480.0; const val maximumHeight = 1200.0 }
    fun plan(content: ShareCardContent, style: ShareCardStyle, paper: SharePaper, catalog: Catalog, words: L10n): List<ShareCardPage> {
        val recipe = content.snapshot?.recipe
        val known = content.snapshot?.catalog(catalog) ?: catalog
        val actualStyle = if (recipe == null || content.journal) ShareCardStyle.classic else style
        val page = Pages(content.title, actualStyle, paper, words.tr("小酒单").takeIf { words.isChinese })
        val title = if (content.journal || recipe == null) content.title else words.recipeName(recipe)
        val lines = recipe?.items.orEmpty().mapIndexed { index, item ->
            val ingredient = known[item.ingredient]
            IngredientLine(index, ingredient, ingredient?.let(words::ingredientName) ?: item.ingredient,
                if (item.amount.unit == AmountUnit.topUp) words.tr("加满") else Serving.text(item.amount, ounces = words.ounces, l10n = words), item.optional,
                content.snapshot?.brands?.get(item.ingredient))
        }
        if (actualStyle == ShareCardStyle.recipe && recipe != null) {
            val strength = StrengthEstimator(known).estimate(recipe)
            var top = page.y
            val latin = title.codePoints().allMatch { !Character.isLetter(it) || Character.UnicodeScript.of(it) == Character.UnicodeScript.LATIN }
            val english = recipe.nameEn.takeIf { !latin && it.isNotBlank() && !it.equals(title, true) }
            val centerTitle = english ?: title
            val titleFont = if (latin || english != null) ShareFont.hand else ShareFont.title
            val titleSize = if (latin || english != null) 36.0 else 28.0
            val tallTitle = measure.measure(ShareTextRequest(centerTitle, 194.0, titleSize, titleFont)).height + (english?.let { measure.measure(ShareTextRequest(title, 194.0, 19.0, ShareFont.title)).height } ?: 0.0) > 150
            if (tallTitle) {
                page.text("title", centerTitle, titleSize, titleFont, ShareAlignment.center, ShareInk.accent, gap = 4.0)
                if (english != null) page.text("translated-title", title, 19.0, ShareFont.title, ShareAlignment.center, gap = 4.0)
                page.ensure(110.0)
                top = page.y
                page.lastBottom = top
            } else {
                page.textAt("title", centerTitle, 83.0, top, 194.0, titleSize, titleFont, ShareAlignment.center, ShareInk.accent)
                if (english != null) page.textAt("translated-title", title, 83.0, page.lastBottom, 194.0, 19.0, ShareFont.title, ShareAlignment.center)
            }
            val titleBottom = page.lastBottom
            page.illustrations += ShareIllustration(ShareIllustrationKind.method, MenuRect(30.0, top, 40.0, 46.0), recipe)
            page.textAt("method", words.label(recipe.method), 17.0, top + 48, 66.0, 10.5, align = ShareAlignment.center, ink = ShareInk.soft)
            val methodBottom = page.lastBottom
            page.textAt("strength", strength.compact, 283.0, top + 10, 60.0, 27.0, ShareFont.hand, ShareAlignment.center, ShareInk.accent)
            page.textAt("strength-label", words.tr(if (strength.isKnown) "酒精度" else "酒精度待确认"), 277.0, top + 48, 66.0, 10.5, align = ShareAlignment.center, ink = ShareInk.soft)
            page.y = maxOf(titleBottom, methodBottom, page.lastBottom) + 8
            if (recipe.tagline.isNotBlank()) page.text("tagline", words.recipeContent(recipe, recipe.tagline), 12.5, align = ShareAlignment.center, ink = ShareInk.soft, gap = 10.0)
            // The diagram keeps every label, with amount beneath it rather than colliding with the arrows.
            val diagram = lines.size <= 10 && lines.all { measure.measure(ShareTextRequest(it.name, 86.0, 11.5)).height <= 55 && (it.brand == null || measure.measure(ShareTextRequest(it.brand, 86.0, 10.0)).height <= 40) }
            if (diagram) board(page, recipe, lines, words)
            else {
                page.block(218.0) { topY -> page.illustrations += ShareIllustration(ShareIllustrationKind.drink, MenuRect(105.0, topY, 150.0, 210.0), recipe) }
                lines.forEach { ingredientRow(page, it, words) }
            }
            recipe.steps.forEachIndexed { index, step -> page.text("step-$index", "${index + 1}.  " + words.recipeContent(recipe, step), 12.5, ink = ShareInk.soft, lineSpacing = 2.0, gap = 6.0) }
        } else {
            val dateTop = page.y
            page.textAt("date", content.date, 28.0, dateTop, 180.0, 18.0, ShareFont.hand, ink = ShareInk.soft)
            val dateBottom = page.lastBottom
            page.textAt("weekday", content.weekday, 208.0, dateTop + 3, 124.0, 11.5, align = ShareAlignment.end, ink = ShareInk.soft)
            page.y = max(page.lastBottom, dateBottom) + 12.0
            page.text("title", title, 30.0, ShareFont.title, gap = 2.0)
            if (recipe != null && recipe.nameEn.isNotBlank() && !recipe.nameEn.equals(title, true) && (words.isChinese || words.language in setOf("ja", "ko", "ar", "hi-IN", "th-TH", "ru-RU", "uk-UA")))
                page.text("english", recipe.nameEn, 18.0, ShareFont.english, ink = ShareInk.soft, gap = 4.0)
            if (recipe != null) page.text("spec", listOf(words.label(recipe.method), words.label(recipe.glass), StrengthEstimator(known).estimate(recipe).text(words)).joinToString(" · "), 11.5, ink = ShareInk.soft, gap = 12.0)
            val drawn = recipe ?: house(title)
            val side = if (content.hasPhoto) 126.0 else 140.0
            val artHeight = if (content.hasPhoto) side * 1.28 + 16 else 196.0
            val rowHeight = lines.sumOf { lineHeight(it, 156.0, words) }
            val beside = lines.isNotEmpty() && rowHeight <= 260.0
            if (beside) {
                page.ensure(max(rowHeight, artHeight) + 16)
                val top = page.y
                page.illustrations += ShareIllustration(if (content.hasPhoto) ShareIllustrationKind.photo else ShareIllustrationKind.drink,
                    MenuRect(196.0, page.y, side, artHeight), drawn, caption = content.time, rotation = if (content.hasPhoto) 2.5 else 0.0)
                lines.forEach { ingredientRow(page, it, words, 156.0) }
                page.y = max(page.y, top + artHeight) + 16
            } else {
                page.block(artHeight + 18) { y -> page.illustrations += ShareIllustration(if (content.hasPhoto) ShareIllustrationKind.photo else ShareIllustrationKind.drink,
                    MenuRect((width - side) / 2, y, side, artHeight), if (content.hasPhoto && recipe == null) null else drawn,
                    caption = content.time, rotation = if (content.hasPhoto) 2.5 else 0.0) }
                lines.forEach { ingredientRow(page, it, words) }
            }
            if (recipe != null && recipe.isPersonal && recipe.look.layered && !content.journal) {
                // Repeat only an instruction actually written into this version of the recipe.
                val layer = recipe.items.asSequence().mapNotNull { BarCup.layerInstruction(it.ingredient, words) }
                    .firstOrNull { it in recipe.steps }
                if (layer != null) page.text("layer", layer, 13.0, ink = ShareInk.accent, lineSpacing = 2.0, gap = 9.0)
            }
            if (content.rating > 0) page.block(30.0) { y -> page.ratings += ShareRating(MenuRect(28.0, y, 106.0, 18.0), content.rating.coerceIn(0, 5)) }
            if (content.note.isNotBlank()) page.text("note", content.note.trim(), 15.0, lineSpacing = 3.0, gap = 14.0)
            else if (recipe?.tagline?.isNotBlank() == true) page.text("tagline", words.recipeContent(recipe, recipe.tagline), 14.5, ink = ShareInk.soft, lineSpacing = 3.0, gap = 14.0)
            content.tags.forEachIndexed { index, tag -> page.text("tag-$index", "# $tag", 12.0, ink = ShareInk.soft, gap = 5.0) }
        }
        return page.finish()
    }
    private data class IngredientLine(val index: Int, val ingredient: Ingredient?, val name: String, val amount: String, val optional: Boolean, val brand: String?)
    private fun lineText(line: IngredientLine, words: L10n) = line.name + (if (line.optional) " · " + words.tr("可省略") else "") + "   " + line.amount + (line.brand?.let { "\n$it" } ?: "")
    private fun lineHeight(line: IngredientLine, width: Double, words: L10n) = measure.measure(ShareTextRequest(lineText(line, words), width, 12.5)).height + 8.0
    private fun ingredientRow(page: Pages, line: IngredientLine, words: L10n, width: Double = 304.0) = page.text("ingredient-${line.index}", lineText(line, words), 12.5,
        ink = if (line.optional) ShareInk.soft else ShareInk.primary, width = width, gap = 8.0)
    private fun board(page: Pages, recipe: Recipe, input: List<IngredientLine>, words: L10n) {
        val lines = input.toMutableList()
        recipe.workingIce?.let { lines += IngredientLine(-1, null, words.label(it), "", false, null) }
        val base = lines.filter { !it.optional }.maxByOrNull { it.ingredient?.abv ?: 0.0 }
        val left = lines.filter { it.ingredient?.vessel !in setOf(VesselShape.fruit, VesselShape.leaf, VesselShape.egg) && it.index != -1 }.toMutableList()
        val right = lines.filter { it !in left }.toMutableList()
        if (base != null && left.remove(base)) left += base
        while (left.size > right.size + 1) right.add(0, left.removeAt(left.indexOfFirst { it != base }.coerceAtLeast(0)))
        while (right.size > left.size + 1) left.add(0, right.removeAt(0))
        val rows = max(left.size, right.size)
        fun rowHeight(line: IngredientLine?): Double = if (line == null) 0.0 else 62 +
            measure.measure(ShareTextRequest(line.name, 86.0, 11.5, alignment = ShareAlignment.center)).height +
            (if (line.optional) measure.measure(ShareTextRequest(words.tr("可省略"), 86.0, 10.0)).height else 0.0) +
            (if (line.amount.isNotBlank()) measure.measure(ShareTextRequest(line.amount, 86.0, 13.0, ShareFont.hand)).height else 0.0) +
            (line.brand?.let { measure.measure(ShareTextRequest(it, 86.0, 10.0)).height } ?: 0.0) + 10
        val rowHeights = (0 until rows).map { row -> max(rowHeight(left.getOrNull(row)), rowHeight(right.getOrNull(row))) }
        val height = max(238.0, rowHeights.sum())
        if (height > 900) {
            page.block(218.0) { top -> page.illustrations += ShareIllustration(ShareIllustrationKind.drink, MenuRect(105.0, top, 150.0, 210.0), recipe) }
            lines.forEach { ingredientRow(page, it, words) }
            return
        }
        page.ensure(height + 12)
        val y = page.y
        val glassHeight = min(370.0, height)
        page.illustrations += ShareIllustration(ShareIllustrationKind.drink, MenuRect(121.0, y + (height - glassHeight) / 2, 118.0, glassHeight), recipe)
        listOf(left, right).forEachIndexed { side, ingredients ->
            var rowY = y + (height - rowHeights.sum()) / 2
            ingredients.forEachIndexed { row, line ->
                val x = if (side == 0) 17.0 else 257.0
                page.illustrations += ShareIllustration(if (line.index == -1) ShareIllustrationKind.ice else ShareIllustrationKind.ingredient,
                    MenuRect(x + 22, rowY, 42.0, 62.0), ingredient = line.ingredient, ice = if (line.index == -1) recipe.workingIce else null)
                page.textAt("board-name-${line.index}", line.name, x, rowY + 62, 86.0, 11.5, align = ShareAlignment.center, ink = if (line.optional) ShareInk.soft else ShareInk.primary)
                var bottom = page.lastBottom
                if (line.optional) { page.textAt("board-optional-${line.index}", words.tr("可省略"), x, bottom, 86.0, 10.0, align = ShareAlignment.center, ink = ShareInk.soft); bottom = page.lastBottom }
                if (line.amount.isNotBlank()) { page.textAt("board-amount-${line.index}", line.amount, x, bottom, 86.0, 13.0, ShareFont.hand, ShareAlignment.center); bottom = page.lastBottom }
                line.brand?.let { page.textAt("board-brand-${line.index}", it, x, bottom, 86.0, 10.0, align = ShareAlignment.center, ink = ShareInk.soft) }
                page.arrows += ShareArrow(if (side == 0) 102.0 else 258.0, rowY + 38, if (side == 0) 143.0 else 217.0, y + height * .5 + (row - rows / 2.0) * 15)
                rowY += rowHeights[row]
            }
        }
        page.y = y + height + 12
    }
    private fun house(title: String) = Recipe("share_house", title, items = emptyList(), method = Method.build, glass = Glassware.rocks, ice = Ice.bigCube,
        steps = emptyList(), look = DrinkLook(listOf("#D9A35B"), fill = .6), source = RecipeSource.original)

    private inner class Pages(val title: String, val style: ShareCardStyle, val paper: SharePaper, val localBrand: String?) {
        val complete = mutableListOf<ShareCardPage>(); var y = 28.0; var lastBottom = y
        var texts = mutableListOf<ShareText>(); var illustrations = mutableListOf<ShareIllustration>(); var arrows = mutableListOf<ShareArrow>()
        var rules = mutableListOf<MenuRect>(); var ratings = mutableListOf<ShareRating>()
        fun ensure(height: Double) { if (y + height > maximumHeight - 70 && y > 70) next() }
        fun block(height: Double, content: (Double) -> Unit) { ensure(height); content(y); y += height }
        fun textAt(role: String, value: String, x: Double, top: Double, width: Double, size: Double, font: ShareFont = ShareFont.body,
            align: ShareAlignment = ShareAlignment.start, ink: ShareInk = ShareInk.primary) {
            val request = ShareTextRequest(value, width, size, font, align); val height = measure.measure(request).height
            texts += ShareText(role, request, MenuRect(x, top, width, height), ink); lastBottom = top + height
        }
        fun text(role: String, value: String, size: Double, font: ShareFont = ShareFont.body, align: ShareAlignment = ShareAlignment.start,
            ink: ShareInk = ShareInk.primary, lineSpacing: Double = 0.0, width: Double = 304.0, gap: Double = 0.0) {
            var remaining = value
            while (remaining.isNotEmpty()) {
                val request = ShareTextRequest(remaining, width, size, font, align, lineSpacing)
                val metrics = measure.measure(request)
                val available = maximumHeight - 70 - y
                val fitting = metrics.lineBottoms.indexOfLast { it <= available }
                if (metrics.height > available && fitting < 0) { next(); continue }
                var line = fitting.coerceAtMost(metrics.lineEnds.lastIndex)
                var end = if (metrics.height <= available) remaining.length else metrics.lineEnds[line].coerceIn(0, remaining.length)
                var part = request.copy(text = remaining.substring(0, end))
                var height = measure.measure(part).height
                // A substring ending at a newline has a new empty final line when Android shapes it.
                // Validate the actual segment, not only line bottoms measured inside the full paragraph.
                while (end > 0 && height > available) {
                    do { line-- } while (line >= 0 && metrics.lineEnds[line] >= end)
                    end = if (line >= 0) metrics.lineEnds[line].coerceIn(0, remaining.length) else 0
                    part = request.copy(text = remaining.substring(0, end))
                    height = measure.measure(part).height
                }
                if (end == 0) { next(); continue }
                texts += ShareText(role, part, MenuRect(28.0, y, width, height), ink); y += height
                remaining = remaining.substring(end)
                if (remaining.isNotEmpty()) next()
            }
            // Trailing whitespace may shrink at a page boundary; source text never does.
            y = min(y + gap, maximumHeight - 70)
        }
        private fun next() {
            endPage(); texts = mutableListOf(); illustrations = mutableListOf(); arrows = mutableListOf(); rules = mutableListOf(); ratings = mutableListOf(); y = 28.0
            // Repeated titles are a continuation label, not a replacement for any source text.
            val short = title.take(180)
            val request = ShareTextRequest(short, 304.0, 16.0, ShareFont.title)
            val h = measure.measure(request).height.coerceAtMost(120.0)
            if (measure.measure(request).height <= 120) { texts += ShareText("continuation", request, MenuRect(28.0, y, 304.0, h), ShareInk.soft); y += h + 14 }
        }
        private fun endPage() {
            val height = max(minimumHeight, y + 68.0)
            rules += MenuRect(28.0, height - 58, 304.0, .65)
            textAt("signature", "Menulet", 28.0, height - 48, 104.0, 23.0, ShareFont.english)
            if (localBrand != null) textAt("local-signature", localBrand, 139.0, height - 38, 44.0, 10.5)
            textAt("site", "menulet.app", 229.0, height - 40, 103.0, 10.5, align = ShareAlignment.end, ink = ShareInk.soft)
            complete += ShareCardPage(complete.size + 1, 0, width, height, style, paper, title, texts.toList(), illustrations.toList(), arrows.toList(), rules.toList(), ratings.toList())
        }
        fun finish(): List<ShareCardPage> {
            endPage()
            return complete.map { page ->
                val request = ShareTextRequest("${page.number} / ${complete.size}", 45.0, 9.0, alignment = ShareAlignment.center)
                val number = if (complete.size > 1) listOf(ShareText("page-number", request, MenuRect(183.0, page.height - 39, 45.0, measure.measure(request).height), ShareInk.soft)) else emptyList()
                page.copy(count = complete.size, texts = page.texts + number)
            }
        }
    }
}
