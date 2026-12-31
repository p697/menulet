package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import java.net.URI
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.util.UUID
import kotlin.math.*

/** An editable quantity owns its unit preference and original exact ml, including across saved-state restoration. */
@Serializable
data class EditableRecipeMeasure(
    val id: String = UUID.randomUUID().toString(), val ingredient: String, val amount: String,
    val unit: AmountUnit = AmountUnit.ml, val optional: Boolean = false, val note: String = "",
    val ounces: Boolean = false, val loaded: Amount? = null, val loadedText: String? = null,
    val pasteOrder: Int? = null,
) {
    val value: Double? get() = L10n.decimal(amount)
    fun item(): RecipeItem? {
        val value = value?.takeIf { it > 0 && it <= 10000 } ?: return null
        val same = loadedText?.let(L10n::decimal)?.let { abs(it - value) < .0000001 } == true
        val stored = if (loaded != null && same && (loaded.unit == unit || loaded.unit.isMillilitres && unit.isMillilitres)) loaded.value
            else if (ounces && unit.isMillilitres) floor(value * Serving.millilitresPerOunce * 10 + .5) / 10 else value
        return RecipeItem(ingredient, Amount(stored, unit), optional, note.takeIf(String::isNotBlank))
    }
    fun unitLabel(unit: AmountUnit, words: L10n): String = when {
        unit == AmountUnit.ml -> if (ounces) "oz" else "ml"
        unit == AmountUnit.topUp -> words.tr("加满（约 {0}）", if (ounces) "oz" else "ml")
        else -> Serving.text(Amount(1.0, unit), l10n = words)
    }
    fun reading(words: L10n): String? = item()?.amount?.takeIf { ounces && unit == AmountUnit.ml && it.value < Serving.millilitresPerOunce / 4 }
        ?.let { "≈ " + Serving.text(it, ounces = true, l10n = words) }
    companion object {
        val units = listOf(AmountUnit.ml, AmountUnit.drop, AmountUnit.scoop, AmountUnit.cm, AmountUnit.dash, AmountUnit.barspoon, AmountUnit.tsp, AmountUnit.piece, AmountUnit.slice, AmountUnit.wedge, AmountUnit.leaf, AmountUnit.sprig, AmountUnit.pinch, AmountUnit.cube, AmountUnit.topUp)
        fun create(ingredient: String, ounces: Boolean): EditableRecipeMeasure = EditableRecipeMeasure(ingredient = ingredient, amount = if (ounces) "1" else "30", ounces = ounces)
        fun from(item: RecipeItem, words: L10n, ounces: Boolean = words.ounces, localizeNote: Boolean = false): EditableRecipeMeasure {
            val raw = item.amount.value
            val oz = raw / Serving.millilitresPerOunce
            val text = if (ounces && item.amount.unit.isMillilitres) DecimalFormat("0.##", DecimalFormatSymbols(words.locale)).format(if (oz < .25) oz else Serving.barMeasure(oz).first)
                else DecimalFormat("0.###############", DecimalFormatSymbols(words.locale)).format(raw)
            return EditableRecipeMeasure(ingredient = item.ingredient, amount = text, unit = item.amount.unit, optional = item.optional,
                note = item.note?.let { if (localizeNote) words.content(it) else it }.orEmpty(), ounces = ounces, loaded = item.amount, loadedText = text)
        }
    }
}

@Serializable
data class PendingRecipeLine(val id: Int, val text: String, val ingredientText: String, val ingredient: String?, val amount: Amount?, val unit: AmountUnit, val parts: Double?, val optional: Boolean) {
    fun line(): RecipeText.Line = RecipeText.Line(id, text, ingredientText, ingredient, amount, unit, parts, optional)
    companion object { fun from(line: RecipeText.Line): PendingRecipeLine = PendingRecipeLine(line.id, line.text, line.ingredientText, line.ingredient, line.amount, line.unit, line.parts, line.optional) }
}

@Serializable
data class RecipeLookChoice(
    val colors: List<String>? = null, val layered: Boolean? = null, val opacity: Double? = null,
    val foam: Boolean? = null, val bubbles: Boolean? = null, val fill: Double? = null, val foamRise: Double? = null,
    val straw: Boolean? = null, val layerWeights: List<Double>? = null,
    val garnishSides: Map<String, Int>? = null,
) {
    fun applied(base: DrinkLook): DrinkLook = DrinkLook(colors ?: base.colors, layered ?: base.layered, opacity ?: base.opacity, foam ?: base.foam,
        bubbles ?: base.bubbles, fill ?: base.fill, foamRise ?: base.foamRise, straw ?: base.straw, layerWeights ?: base.layerWeights?.takeIf { colors == null },
        garnishSides ?: base.garnishSides)
    companion object {
        fun from(look: DrinkLook, suggested: DrinkLook): RecipeLookChoice = RecipeLookChoice(
            look.colors.takeIf { it != suggested.colors || look.layered != suggested.layered }, look.layered.takeIf { look.colors != suggested.colors || it != suggested.layered },
            look.opacity.takeIf { it != suggested.opacity }, look.foam.takeIf { it != suggested.foam }, look.bubbles.takeIf { it != suggested.bubbles },
            look.fill.takeIf { it != suggested.fill }, look.foamRise.takeIf { it != suggested.foamRise }, look.straw.takeIf { it != suggested.straw }, look.layerWeights?.takeIf { it != suggested.layerWeights },
            look.garnishSides,
        )
    }
}

@Serializable
data class RecipeEditorDraft(
    val id: String = "personal_" + UUID.randomUUID().toString(), val cocktailID: String? = null,
    val name: String = "", val nameEn: String = "", val versionName: String = "", val versionLabelKey: String? = "myVersion",
    val tagline: String = "", val items: List<EditableRecipeMeasure> = emptyList(), val pending: List<PendingRecipeLine> = emptyList(),
    val steps: String = "", val method: Method = Method.shake, val glass: Glassware = Glassware.rocks, val ice: Ice = Ice.cubes,
    val garnish: List<Garnish> = emptyList(), val look: RecipeLookChoice = RecipeLookChoice(),
    val sourceURL: String = "", val sourceNote: String = "", val original: Recipe? = null,
    /** Original paste survives edits and process recreation, then is preserved in the saved provenance note. */
    val pastedText: String = "", val ounces: Boolean = false,
) {
    val hasName: Boolean get() = name.isNotBlank()
    val isVersion: Boolean get() = original?.let { !it.isPersonal || it.cocktailID != it.id } ?: false
    fun hasUserInput(initialGlass: Glassware = Glassware.rocks, initialIce: Ice = Ice.cubes): Boolean = original != null || cocktailID != null || name.isNotEmpty() || nameEn.isNotEmpty() || versionLabelKey != "myVersion" || tagline.isNotEmpty() || items.isNotEmpty() || pending.isNotEmpty() || steps.isNotEmpty() || method != Method.shake || glass != initialGlass || ice != initialIce || garnish.isNotEmpty() || look != RecipeLookChoice() || sourceURL.isNotEmpty() || sourceNote.isNotEmpty()
    val invalidSource: Boolean get() = sourceURL.trim().takeIf(String::isNotEmpty)?.let { link -> runCatching { val uri = URI(link); uri.scheme?.lowercase() !in setOf("http", "https") || uri.host.isNullOrBlank() }.getOrDefault(true) } ?: false
    val isValid: Boolean get() = hasName && name.length <= 2000 && nameEn.length <= 2000 && tagline.length <= 10000 && items.size in 1..100 && pending.isEmpty() && items.all { it.item() != null } &&
        steps.lines().count { it.isNotBlank() } <= 100 && steps.length <= 50000 && sourceNote.length <= 100000 && !invalidSource &&
        look.colors.orEmpty().all { it.matches(Regex("#[0-9a-fA-F]{6}")) } && (look.colors == null || look.colors.size in 1..8)
    fun savingHint(): String = when {
        !hasName -> "先写下这一杯的名字"
        pending.isNotEmpty() -> "先核对粘贴的材料和用量"
        items.isEmpty() -> "至少加一样材料"
        items.any { it.item() == null } -> "用量要写成大于 0 的数字"
        invalidSource -> "来源链接需要以 https:// 或 http:// 开头。"
        look.colors != null && (look.colors.isEmpty() || look.colors.any { !it.matches(Regex("#[0-9a-fA-F]{6}")) }) -> "颜色"
        !isValid -> "内容太长，请缩短后重试。"
        else -> ""
    }
    fun moveItem(id: String, delta: Int): RecipeEditorDraft {
        val from = items.indexOfFirst { it.id == id }; val to = from + delta
        if (from < 0 || to !in items.indices) return this
        return copy(items = items.toMutableList().apply { add(to, removeAt(from)) })
    }
    fun toggleGarnish(value: Garnish): RecipeEditorDraft {
        val next = if (value in garnish) garnish - value else garnish.takeLast(2) + value
        return copy(garnish = next, look = look.copy(garnishSides = look.garnishSides.forGarnish(next)))
    }
    fun suggestedLook(catalog: Catalog): DrinkLook = RecipeEditorLook.suggested(items.mapNotNull { it.item() }, method, catalog) ?: RecipeEditorLook.clear
    fun displayLook(catalog: Catalog): DrinkLook = look.copy(garnishSides = look.garnishSides.forGarnish(garnish)).applied(suggestedLook(catalog))
    fun resolveLine(id: Int, ingredient: String, words: L10n): RecipeEditorDraft {
        val changed = pending.map { if (it.id == id) it.copy(ingredient = ingredient) else it }
        return resolved(changed, words)
    }
    /** What the reader wrote for one part, in the unit the recipe is written in, in millilitres. */
    fun partSize(typed: String): Double? = L10n.decimal(typed)?.let { if (ounces) it * Serving.millilitresPerOunce else it }
    fun resolveParts(millilitres: Double, words: L10n): RecipeEditorDraft {
        if (!millilitres.isFinite() || millilitres <= 0 || pending.any { it.parts != null && it.line().resolvedAmount(millilitres) == null }) return this
        return resolved(pending.map { if (it.parts != null) it.copy(amount = it.line().resolvedAmount(millilitres), parts = null) else it }, words)
    }
    private fun resolved(lines: List<PendingRecipeLine>, words: L10n): RecipeEditorDraft {
        val ready = lines.filter { it.ingredient != null && it.parts == null }
        var result = this
        ready.forEach { result = result.append(it, words) }
        return result.copy(pending = lines - ready.toSet())
    }
    private fun append(line: PendingRecipeLine, words: L10n): RecipeEditorDraft {
        val ingredient = line.ingredient ?: return this
        val measure = (line.amount?.let { EditableRecipeMeasure.from(RecipeItem(ingredient, it, line.optional), words, ounces) }
            ?: EditableRecipeMeasure.create(ingredient, ounces).copy(amount = "", unit = line.unit, optional = line.optional)).copy(pasteOrder = line.id)
        val position = items.indexOfFirst { (it.pasteOrder ?: Int.MAX_VALUE) > line.id }.takeIf { it >= 0 } ?: items.size
        return copy(items = items.toMutableList().apply { add(position, measure) })
    }
    fun basicSteps(catalog: Catalog, words: L10n): List<String> {
        val iced = ice in setOf(Ice.cubes, Ice.bigCube, Ice.sphere, Ice.crushed)
        val strain = if (iced) "滤入装好冰的杯中。" else "滤入杯中。"
        val source = when (method) {
            Method.shake -> listOf("把所有材料和冰块放进摇酒壶，用力摇约 12 秒。", strain)
            Method.whipShake -> listOf("把所有材料放进摇酒壶，先不加冰摇一遍，再加冰摇约 10 秒。", strain)
            Method.stir -> listOf("把所有材料和冰块放进调酒杯，搅拌约 20 秒。", strain)
            Method.build -> listOf(if (iced) "杯中加冰，依次倒入所有材料，轻轻搅一下。" else "依次把所有材料倒进杯中，轻轻搅一下。")
            Method.blend -> listOf("把所有材料和碎冰放进搅拌机，打到顺滑。", "倒入杯中。")
            Method.layer -> listOf("按顺序沿吧勺缓缓倒入材料，让每一层浮在上一层上面。")
            Method.muddle -> listOf("", if (iced) "加冰，倒入其余材料，轻轻搅匀。" else "倒入其余材料，轻轻搅匀。")
        }
        val muddled = items.mapNotNull { catalog[it.ingredient] }.filter { it.kind in setOf(IngredientKind.fruit, IngredientKind.herb) }.map(words::ingredientName)
        return source.map { if (it.isEmpty()) if (muddled.isEmpty()) words.tr("在杯中轻轻捣压水果或香草。") else words.tr("在杯中轻轻捣压{0}。", muddled.joinToString(words.listSeparator)) else words.tr(it) } +
            if (garnish.isNotEmpty()) listOf(words.tr("用{0}装饰。", garnish.joinToString(words.listSeparator, transform = words::label))) else emptyList()
    }
    fun recipe(catalog: Catalog, words: L10n): Recipe? {
        if (!isValid) return null
        return preview(catalog, words).copy(steps = steps.lines().map(String::trim).filter(String::isNotEmpty).ifEmpty { basicSteps(catalog, words) })
    }
    /** A bounded drawing model for an unfinished draft; never persist this method's result. */
    fun preview(catalog: Catalog, words: L10n): Recipe {
        val measures = items.mapNotNull { it.item() }
        val provenance = listOf(sourceNote.takeIf(String::isNotBlank), pastedText.takeIf(String::isNotBlank)).filterNotNull().distinct().joinToString("\n\n")
        val instructions = steps.lines().map(String::trim).filter(String::isNotEmpty)
        return Recipe(id, name.trim(), nameEn, tagline.ifEmpty { words.tr("记下自己喜欢的配方") },
            story = original?.story, base = original?.base ?: measures.firstOrNull { catalog[it.ingredient]?.kind == IngredientKind.spirit }?.let { catalog.root(it.ingredient) },
            items = measures, method = method, glass = glass, ice = ice, garnish = garnish, steps = instructions,
            coastMix = original?.retainedMix(measures, method, instructions),
            tips = original?.tips.orEmpty(), flavors = original?.flavors.orEmpty(), occasions = original?.occasions.orEmpty(), difficulty = original?.difficulty ?: 1,
            look = displayLook(catalog), source = RecipeSource.original, cocktailID = cocktailID ?: id,
            versionName = versionName.ifEmpty { words.tr("我的版本") }, versionLabelKey = if (versionName.isEmpty()) "myVersion" else versionLabelKey,
            // A reworked recipe may add alcohol; never inherit the catalog's alcohol-free promise.
            aliases = original?.aliases.orEmpty(), nonAlcoholic = null,
            sourceURL = sourceURL.trim().takeIf(String::isNotEmpty), sourceNote = provenance.ifEmpty { words.tr("用户自行记录的配方") },
            sourceRecipeID = original?.let { if (id == it.id) it.sourceRecipeID else it.sourceRecipeID ?: it.id })
    }
    companion object {
        fun create(words: L10n): RecipeEditorDraft = RecipeEditorDraft(versionName = words.tr("我的版本"), ounces = words.ounces)
        private val persistenceJson = Json(Catalog.json) { explicitNulls = true }
        fun from(recipe: Recipe, catalog: Catalog, words: L10n): RecipeEditorDraft {
            val measures = recipe.items.map { EditableRecipeMeasure.from(it, words, localizeNote = !recipe.isPersonal) }
            val draft = create(words).copy(id = if (recipe.isPersonal) recipe.id else "personal_" + UUID.randomUUID().toString(), cocktailID = recipe.cocktailID,
                name = words.recipeName(recipe), nameEn = recipe.nameEn, tagline = words.recipeContent(recipe, recipe.tagline),
                versionName = if (!recipe.isPersonal || recipe.versionLabelKey == "myVersion") words.tr("我的版本") else if (recipe.versionLabelKey == "goTo") words.tr("我的常用版") else recipe.versionName,
                versionLabelKey = if (recipe.isPersonal) recipe.versionLabelKey else "myVersion",
                items = measures, method = recipe.method, glass = recipe.glass, ice = recipe.ice, garnish = recipe.garnish,
                steps = recipe.steps.joinToString("\n") { words.recipeContent(recipe, it) }, sourceURL = recipe.sourceURL.orEmpty(),
                sourceNote = if (recipe.isPersonal) recipe.sourceNote.orEmpty() else words.tr("个人调整；原配方参考：") + (recipe.sourceNote ?: words.recipeName(recipe)), original = recipe)
            return draft.copy(look = RecipeLookChoice.from(recipe.look, draft.suggestedLook(catalog)),
                steps = if (draft.steps.lines() == draft.basicSteps(catalog, words)) "" else draft.steps)
        }
        fun pasting(reading: RecipeText.Reading, rawText: String, words: L10n): RecipeEditorDraft {
            require(!reading.tooLong && rawText.toByteArray().size <= 50000 && reading.lines.size <= 100)
            val draft = create(words).copy(name = reading.name, sourceURL = reading.sourceURL.orEmpty(), steps = reading.steps.joinToString("\n"),
                method = reading.method ?: Method.shake, glass = reading.glass ?: Glassware.rocks, ice = reading.ice ?: Ice.cubes,
                garnish = reading.garnish.take(3), pastedText = rawText)
            return draft.resolved(reading.lines.map(PendingRecipeLine::from), words)
        }
        /** Keep extension fields while allowing known nullable properties (e.g. deleted source URL) to clear. */
        fun encodedRecipe(recipe: Recipe, existing: JsonObject? = null): JsonObject {
            val encoded = persistenceJson.encodeToJsonElement(Recipe.serializer(), recipe).jsonObject
            fun merge(old: JsonElement?, current: JsonElement): JsonElement = if (old is JsonObject && current is JsonObject) JsonObject(old + current.mapValues { (key, value) -> merge(old[key], value) }) else current
            return merge(existing, encoded).jsonObject
        }
    }
}
