package com.ziweiliu.xiaojiudan.core

import java.text.Normalizer
import java.util.concurrent.ConcurrentHashMap

/** Conservative offline interchange. Missing quantities and unknown materials remain explicit review work. */
object RecipeText {
    data class Line(val id: Int, val text: String, val ingredientText: String, val ingredient: String? = null,
                    val amount: Amount? = null, val unit: AmountUnit = AmountUnit.ml, val parts: Double? = null, val optional: Boolean = false) {
        fun resolvedAmount(partMillilitres: Double? = null): Amount? {
            amount?.let { return it }
            val ratio = parts ?: return null; val ml = partMillilitres ?: return null
            return if (ml.isFinite() && ml > 0 && ratio * ml <= 10000) Amount(ratio * ml, AmountUnit.ml) else null
        }
    }
    data class Reading(var name: String = "", var lines: List<Line> = emptyList(), var steps: List<String> = emptyList(),
                       var sourceURL: String? = null, var method: Method? = null, var glass: Glassware? = null,
                       var ice: Ice? = null, var garnish: List<Garnish> = emptyList(), var servings: Double = 1.0, var tooLong: Boolean = false)

    fun parse(text: String, catalog: Catalog, l10n: L10n = L10n(), simplifyHan: (String) -> String = { it }): Reading {
        val result = Reading()
        val rawLines = text.split(Regex("[\\r\\n\\u0085\\u2028\\u2029]"))
        if (text.toByteArray(Charsets.UTF_8).size > 50000 || rawLines.size > 250) return result.copy(tooLong = true)
        val candidates = mutableListOf<Line>(); var inSteps = false
        for (raw in rawLines) {
            var line = clean(raw)
            if (line.isEmpty()) continue
            expression("""https?://[^\s<>\)）]+""").find(line)?.value?.let { link ->
                if (result.sourceURL == null) result.sourceURL = link
                line = line.replace(link, "").trim()
            }
            if (line.isEmpty() || matches("""^(?:source|来源|出处)\s*[:：]?$""", line)) continue
            val count = servings(line)
            if (count != null) { result.servings = count; continue }
            if (matches("""^(?:ingredients?|材料|配料)\s*[:：]?$""", line)) { inSteps = false; continue }
            if (matches("""^(?:instructions?|directions?|steps?|method|technique|做法|步骤|调法)\s*[:：]?$""", line)) { inSteps = true; continue }
            val metadata = matches("""^(?:method|technique|glass(?:ware)?|ice|garnish|调法|杯型|杯具|冰|杯饰|装饰)\s*[:：]""", line)
            val top = matches("""^(?:top\s*(?:up\s*)?(?:with\s+)?|fill to top|加满|补满)""", line)
            if (metadata || inSteps || !top && isInstruction(line)) {
                readStyle(line, result)
                if (!metadata) result.steps += line
            } else candidates += readAmount(line, candidates.size)
        }
        LabelMatcher(catalog, l10n, simplifyHan).matchRecipeIngredients(candidates.map { it.ingredientText }).forEachIndexed { index, found ->
            if (found.size == 1 && found[0].isConfident) candidates[index] = candidates[index].copy(ingredient = found[0].ingredient)
        }
        val first = candidates.firstOrNull()
        if (first != null && first.ingredient == null && first.amount == null && first.parts == null && first.unit != AmountUnit.topUp && !matches("""^[\d+\-]""", first.text) && !isInstruction(first.text)) {
            result.name = first.text; candidates.removeAt(0)
        }
        result.lines = candidates.map { line -> line.copy(amount = line.amount?.let { it.copy(value = it.value / result.servings) }, parts = line.parts?.div(result.servings)) }
        return result
    }

    fun format(recipe: Recipe, catalog: Catalog, servings: Int = 1, ounces: Boolean = false, l10n: L10n = L10n()): String {
        val count = servings.coerceAtLeast(1)
        val lines = mutableListOf(l10n.recipeName(recipe), l10n.count("{0} 杯", count), "", l10n.tr("材料") + ":")
        lines += recipe.items.map { item ->
            Serving.text(item.amount, count, ounces, l10n) + " " + (catalog[item.ingredient]?.let(l10n::ingredientName) ?: item.ingredient) +
                if (item.optional) " (" + l10n.tr("可选") + ")" else ""
        }
        lines += listOf("", l10n.tr("调法") + ": " + l10n.label(recipe.method), l10n.tr("杯型") + ": " + l10n.label(recipe.glass), l10n.tr("冰") + ": " + l10n.label(recipe.ice))
        if (recipe.garnish.isNotEmpty()) lines += l10n.tr("装饰") + ": " + recipe.garnish.joinToString(l10n.listSeparator, transform = l10n::label)
        if (recipe.steps.isNotEmpty()) lines += listOf("", l10n.tr("做法") + ":") + recipe.steps.map { l10n.recipeContent(recipe, it) }
        recipe.sourceURL?.let { lines += listOf("", it) }
        return lines.joinToString("\n")
    }

    private fun clean(raw: String): String {
        var expanded = raw
        listOf("¼" to "1/4", "½" to "1/2", "¾" to "3/4", "⅓" to "1/3", "⅔" to "2/3", "⅛" to "1/8", "⅜" to "3/8", "⅝" to "5/8", "⅞" to "7/8")
            .forEach { (glyph, fraction) -> expanded = expanded.replace(glyph, " $fraction") }
        return Normalizer.normalize(expanded, Normalizer.Form.NFKC).trim()
            .replace(Regex("""^(?:[•·*○●◦▪☐☑✓✔›>#]+\s*|[\-–—]\s+|\d{1,3}[.)、]\s+)"""), "").trim()
    }
    private const val number = """(?:\d+\s+\d+[/⁄]\d+|\d+[/⁄]\d+|\d+(?:[.,]\d+)?|半)"""
    private const val units = """(?:fluid\s+ounces?|fl\.?\s*oz|ounces?|oz|millilit(?:er|re)s?|ml|cl|centilit(?:er|re)s?|tablespoons?|tbsp|teaspoons?|tsp|bar\s*spoons?|dashes|dash|drops?|parts?|pieces?|items?|slices?|wedges?|leaves|leaf|sprigs?|pinches|pinch|cubes?|scoops?|cm|毫升|盎司|厘升|大匙|汤匙|茶匙|小匙|吧勺|抖|滴|份|个|片|角|叶|枝|撮|块|球|厘米)"""
    private fun readAmount(line: String, id: Int): Line {
        var value = Line(id, line, line, optional = matches("""\boptional\b|可选""", line))
        val top = matches("""(?:\btop\s*(?:up\s*)?(?:with)?\b|fill to top|加满|补满)""", line)
        if (top) value = value.copy(unit = AmountUnit.topUp)
        val quantities = expression("($number)\\s*($units)(?![A-Za-z])").findAll(line).toList()
        if (quantities.size == 1) {
            val first = quantities[0]; val amountText = first.groupValues[1]; val unitText = first.groupValues[2].lowercase()
            val before = line.take(first.range.first); val after = line.drop(first.range.last + 1)
            val (unit, multiplier, isParts) = unit(unitText)
            value = value.copy(ingredientText = (before + " " + after).trim(), unit = if (top) AmountUnit.topUp else unit)
            val n = numeric(amountText)
            if (!matches("""[\d.\-–—]\s*$|\d\s*(?:to|至|到)\s*$""", before) && n != null && n > 0 && n * multiplier <= 10000) {
                value = if (isParts) value.copy(parts = n) else value.copy(amount = Amount(n * multiplier, value.unit))
            }
        }
        return value.copy(ingredientText = expression("""\bfill to top\b|\btop\s*(?:up\s*)?(?:with)?\b|加满|补满|[()（）]|\babout\b|约|\boptional\b|可选""")
            .replace(value.ingredientText, "").trim { it.isWhitespace() || it in ":：-–—" })
    }
    private data class UnitReading(val unit: AmountUnit, val multiplier: Double = 1.0, val parts: Boolean = false)
    private fun unit(raw: String): UnitReading {
        val word = raw.replace(" ", "")
        if (word == "份" || word.startsWith("part")) return UnitReading(AmountUnit.ml, parts = true)
        if ("oz" in word || "ounce" in word || word == "盎司") return UnitReading(AmountUnit.ml, Serving.millilitresPerOunce)
        if (word == "cl" || word.startsWith("centilit") || word == "厘升") return UnitReading(AmountUnit.ml, 10.0)
        if (word.startsWith("tablespoon") || word in setOf("tbsp", "大匙", "汤匙")) return UnitReading(AmountUnit.tsp, 3.0)
        if (word.startsWith("teaspoon") || word in setOf("tsp", "茶匙", "小匙")) return UnitReading(AmountUnit.tsp)
        val names = listOf(AmountUnit.barspoon to listOf("barspoon", "吧勺"), AmountUnit.dash to listOf("dash", "抖"), AmountUnit.drop to listOf("drop", "滴"),
            AmountUnit.piece to listOf("piece", "item", "个"), AmountUnit.slice to listOf("slice", "片"), AmountUnit.wedge to listOf("wedge", "角"),
            AmountUnit.leaf to listOf("leaf", "leaves", "叶"), AmountUnit.sprig to listOf("sprig", "枝"), AmountUnit.pinch to listOf("pinch", "撮"),
            AmountUnit.cube to listOf("cube", "块"), AmountUnit.scoop to listOf("scoop", "球"), AmountUnit.cm to listOf("cm", "厘米"))
        return UnitReading(names.firstOrNull { (_, aliases) -> aliases.any(word::startsWith) }?.first ?: AmountUnit.ml)
    }
    private fun numeric(text: String): Double? {
        if (text == "半") return 0.5
        val pieces = text.replace('⁄', '/').split(Regex("\\s+")).filter { it.isNotEmpty() }
        fun number(value: String): Double? {
            val fraction = value.split('/')
            if (fraction.size == 2) { val n = fraction[0].toDoubleOrNull(); val d = fraction[1].toDoubleOrNull(); if (n != null && d != null && d > 0) return n / d }
            return value.replace(',', '.').toDoubleOrNull()
        }
        if (pieces.size == 2) { val whole = number(pieces[0]); val fraction = number(pieces[1]); if (whole != null && fraction != null) return whole + fraction }
        return if (pieces.size == 1) number(pieces[0]) else null
    }
    private fun servings(line: String): Double? {
        val match = expression("""^(?:serves?|servings?|份数|杯数)\s*[:：]?\s*(\d+)\s*(?:杯|份)?$""").find(line)
            ?: expression("""^(\d+)\s*(?:servings?|drinks?|杯|份)$""").find(line)
        return match?.groupValues?.get(1)?.toDoubleOrNull()?.takeIf { it > 0 && it <= 100 }
    }
    private fun isInstruction(line: String): Boolean = matches("""^(?:shake|stir|build|blend|muddle|strain|pour|add|garnish|serve|chill|dry.shake)\b|^(?:摇匀|摇和|搅拌|倒入|滤入|加冰|放入|将|把|捣压|装饰)""", line)
    private fun readStyle(line: String, result: Reading) {
        if (result.method == null || matches("""^(?:method|technique|调法)\s*[:：]""", line)) RecipeStyle.methods.firstOrNull { matches(it.second, line) }?.let { result.method = it.first }
        if (result.glass == null || matches("""^(?:glass(?:ware)?|杯型|杯具)\s*[:：]""", line)) RecipeStyle.glasses.firstOrNull { matches(it.second, line) }?.let { result.glass = it.first }
        if (result.ice == null || matches("""^(?:ice|冰)\s*[:：]""", line)) {
            val ice = when {
                matches("crushed|碎冰", line) -> Ice.crushed
                matches("ice (?:ball|sphere)|球冰|冰球", line) -> Ice.sphere
                matches("large (?:ice )?cube|big cube|大冰块", line) -> Ice.bigCube
                matches("""no ice|without ice|served up|^ice:\s*none|不加冰""", line) -> Ice.none
                matches("""^ice:\s*hot|热饮""", line) -> Ice.hot
                matches("""ice cubes|cubed ice|on (?:the )?rocks|^ice:\s*ice$|冰块""", line) -> Ice.cubes
                else -> null
            }
            if (ice != null) result.ice = ice
        }
        if (matches("garnish|杯饰|装饰", line)) RecipeStyle.garnishes.filter { matches(it.second, line) }.forEach { if (it.first !in result.garnish) result.garnish += it.first }
    }
    private val expressions = ConcurrentHashMap<String, Regex>()
    private fun expression(pattern: String): Regex = expressions.getOrPut(pattern) { Regex(pattern, RegexOption.IGNORE_CASE) }
    private fun matches(pattern: String, text: String): Boolean = expression(pattern).containsMatchIn(text)
}
