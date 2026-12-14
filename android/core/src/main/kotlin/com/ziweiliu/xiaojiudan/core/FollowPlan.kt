package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable

enum class FollowTool(val sourceName: String) {
    glass("杯子"), ice("冰"), shaker("摇酒壶"), strainer("滤冰器"), muddler("捣棒"), barSpoon("吧勺"),
    blender("搅拌机"), jigger("量酒器"), mixingGlass("调酒杯")
}
@Serializable data class FollowPage(val kind: Kind, val step: Int = -1) {
    @Serializable enum class Kind { prep, step, taste, done }
}
data class FollowMeasure(val id: Int, val item: RecipeItem, val name: String, val status: LineStatus, val note: String?, val brand: String?, val approximate: Boolean = false)
data class FollowStep(val text: String, val measures: List<FollowMeasure>, val tool: FollowTool, val glass: Recipe?, val note: String?, val seconds: Int?)
data class FollowTaste(val vessel: TasteFix.Vessel, val fixes: List<TasteFix.Fix>, val room: Double? = null) {
    companion object { const val MAX_ADDITIONS = 200 }

    /** Accept the currently visible suggestion once. Recheck the selection on the event thread. */
    fun confirm(previous: List<FollowTasteAddition>, verdict: String?, remedy: TasteFix.Remedy.Add): List<FollowTasteAddition> {
        if (previous.size >= MAX_ADDITIONS || fixes.none { it.verdict.name == verdict && it.remedy == remedy }) return previous
        return previous + FollowTasteAddition(remedy.ingredient, remedy.perGlass)
    }

    /** Different additions can be interleaved. Undo only the last confirmed dose of this ingredient. */
    fun undo(previous: List<FollowTasteAddition>, ingredient: String): List<FollowTasteAddition> {
        val index = previous.indexOfLast { it.ingredient == ingredient }
        if (index == -1) return previous
        return previous.toMutableList().apply { removeAt(index) }
    }

    /** The home glass may be larger. Warn only on a known personal serving size, never block mixing. */
    fun needsRoom(remedy: TasteFix.Remedy?, additions: List<FollowTasteAddition>): Boolean {
        if (room == null || remedy !is TasteFix.Remedy.Add) return false
        return remedy.perGlass + additions.sumOf { it.perGlass } > room + .0001
    }
}

/** Keep recipe prose, but bind measures to the same validated steps as the demonstration. */
class FollowPlan(val snapshot: RecipeSnapshot, currentCatalog: Catalog, pantry: Pantry = Pantry(), val words: L10n = L10n(), program: PreparationProgram? = null) {
    val catalog = snapshot.catalog(currentCatalog)
    private val recipe = snapshot.recipe
    val measures: List<FollowMeasure>
    val tools: List<FollowTool>
    val steps: List<FollowStep>
    val perGlass: Boolean
    val missingBase: String?
    val pages: List<FollowPage>
    val taste: FollowTaste?
    init {
        val lines = Matcher(catalog).match(recipe, pantry).lines
        measures = lines.mapIndexed { index, line -> FollowMeasure(index, line.item, catalog[line.item.ingredient]?.let(words::ingredientName) ?: line.item.ingredient,
            line.status, line.item.note?.let { if (recipe.isPersonal) it else words.content(it) }, snapshot.brands[line.item.ingredient]) }
        val source = recipe.steps.map { if (recipe.isPersonal) canonicalBasicStep(it, words) else it }
        val portions = FollowPortions(snapshot, catalog, words, program, measures) {
            assign(source, lines, catalog).map { ids -> ids.map(measures::get) }
        }
        val readings = source.map { Reading(it, recipe) }
        val total = measures.sumOf { it.item.amount.millilitres ?: 0.0 }
        val buildsInGlass = recipe.method in setOf(Method.build, Method.muddle, Method.layer) || recipe.method == Method.stir && recipe.ice != Ice.none
        val inGlass = buildsInGlass && source.none { it.contains("调酒杯") || it.contains("搅拌杯") || it.contains("mixing glass", true) }
        perGlass = inGlass && snapshot.servings > 1
        val serving = if (inGlass || snapshot.servings == 1) null else serveStep(readings)
        var poured = 0.0; var iced = false
        steps = source.indices.map { index ->
            val used = portions.steps[index]
            val ml = used.sumOf { it.item.amount.millilitres ?: 0.0 }
            iced = iced || readings[index].ice
            if (inGlass) poured += ml
            val glass = if (index == source.lastIndex) recipe else if (poured > 0) partial(recipe, if (total > 0) poured / total else 1.0, iced) else null
            val note = if (perGlass && index == 0) words.tr("{0} 杯并排一起做，用量都按一杯写。", snapshot.servings)
                else if (index == serving) words.tr("分倒进 {0} 个杯子。", snapshot.servings) else null
            FollowStep(portions.instruction(index), used, readings[index].tool ?: if (ml > 0) FollowTool.jigger else FollowTool.glass, glass, note, seconds(source[index]))
        }
        tools = tools(recipe, readings)
        missingBase = recipe.base?.let { base -> measures.firstOrNull { it.status.blocksMaking && base in catalog.lineage(it.item.ingredient) }?.name }
        val vessel = if (inGlass) TasteFix.Vessel.glass else if (recipe.method == Method.shake) TasteFix.Vessel.shaker else TasteFix.Vessel.mixingGlass
        val fixes = TasteFix.fixes(recipe, catalog, vessel)
        val tasted = if (fixes.isEmpty()) null else if (inGlass) steps.indexOfLast { it.measures.isNotEmpty() || it.tool in setOf(FollowTool.barSpoon, FollowTool.muddler, FollowTool.shaker) }.takeIf { it >= 0 }
            else serveStep(readings)?.takeIf { it > 0 }?.minus(1)
        taste = tasted?.let {
            val glass = if (recipe.isPersonal) BarGlass.entries.firstOrNull { it.glass == recipe.glass } else null
            val room = glass?.let {
                val used = recipe.items.sumOf { item ->
                    if (catalog[item.ingredient]?.let(BarCup::accepts) == true) item.amount.millilitres ?: 0.0 else 0.0
                }
                (it.capacity(recipe.ice) - used).coerceAtLeast(0.0)
            }
            FollowTaste(vessel, fixes, room)
        }
        pages = listOf(FollowPage(FollowPage.Kind.prep)) + steps.indices.flatMap { index ->
            listOf(FollowPage(FollowPage.Kind.step, index)) + if (index == tasted) listOf(FollowPage(FollowPage.Kind.taste)) else emptyList()
        } + if (steps.isNotEmpty()) listOf(FollowPage(FollowPage.Kind.done)) else emptyList()
    }
    fun toolName(tool: FollowTool): String = when (tool) { FollowTool.glass -> words.label(recipe.glass); FollowTool.ice -> words.label(recipe.workingIce ?: Ice.cubes); else -> words.tr(tool.sourceName) }

    private data class Reading(val said: String, val ice: Boolean, val tool: FollowTool?) {
        constructor(step: String, recipe: Recipe): this(affirmative(step), mentionsIce(affirmative(step)), tool(affirmative(step), mentionsIce(affirmative(step)), recipe))
    }
    companion object {
        /** Longest vocabulary match first prevents coffee liqueur from also consuming the coffee line. */
        fun assign(steps: List<String>, lines: List<LineMatch>, catalog: Catalog): List<List<Int>> {
            data class Term(val text: String, val line: Int)
            val terms = lines.flatMapIndexed { index, line -> catalog.lineage(line.item.ingredient).flatMap { id ->
                catalog[id]?.let { ingredient -> (listOf(ingredient.name, ingredient.nameEn) + ingredient.aliases).filter { it.length >= 2 || it == "水" }.map { Term(it, index) } }.orEmpty()
            } }.sortedByDescending { it.text.length }
            fun names(line: Int, step: String) = terms.any { it.line == line && step.contains(it.text, true) }
            val fillSteps = lines.indices.filter { lines[it].item.amount.unit == AmountUnit.topUp }.associateWith { line ->
                steps.indexOfLast { (it.contains("满") || Regex("top\\s*(up|with)|fill", RegexOption.IGNORE_CASE).containsMatchIn(it)) && names(line, it) }
            }.filterValues { it >= 0 }
            val used = mutableSetOf<Int>()
            val assigned = steps.mapIndexed { index, step ->
                val addsAll = ((step.contains("材料") || step.contains("种酒")) && listOf("倒", "放", "加", "摇").any(step::contains)) ||
                    Regex("(?:add|pour|put|shake|combine|blend).*(?:all (?:the )?ingredients|remaining ingredients)", RegexOption.IGNORE_CASE).containsMatchIn(step)
                val picked = if (addsAll) {
                    val rest = listOf("其余", "剩下", "其他", "remaining", "rest").any { step.contains(it, true) }
                    lines.indices.filter { !rest || it !in used }
                } else {
                    var remainder = step; val found = mutableSetOf<Int>()
                    terms.forEach { term -> if (remainder.contains(term.text, true)) {
                        found += term.line; remainder = remainder.replace(term.text, "_".repeat(term.text.length), true)
                    } }
                    found.filter { line -> fillSteps[line]?.let { it == index } ?: (line !in used) }.sorted()
                }
                used += picked; picked.toMutableList()
            }
            if (steps.isNotEmpty()) lines.indices.filterNot(used::contains).forEach { line ->
                val name = catalog[lines[line].item.ingredient]?.name
                val fruit = name?.takeIf { it.endsWith("汁") && it.length > 2 }?.dropLast(1)
                val target = fruit?.let { fruit -> steps.indexOfFirst { it.contains(fruit) }.takeIf { it >= 0 } }
                    ?: assigned.indexOfFirst { it.isNotEmpty() }.takeIf { it >= 0 } ?: 0
                assigned[target] += line; assigned[target].sort()
            }
            return assigned
        }
        fun seconds(step: String): Int? {
            val match = Regex("(\\d+)(?:\\s*(?:到|至|~|～|-|to)\\s*(\\d+))?\\s*(?:秒|seconds?|secs?|s\\b)", RegexOption.IGNORE_CASE).find(step) ?: return null
            return (match.groupValues[2].ifEmpty { match.groupValues[1] }).toIntOrNull()?.takeIf { it in 3..300 }
        }
        fun affirmative(step: String): String = step.replace(Regex("特别|分别|区别|个别|告别|类别|级别"), "")
            .replace(Regex("(不要|不用|不必|不需要|无需|切勿|勿|别|不(?=[加放搅摇滤捣倒]))[^，。；！？,.;!?]*"), "")
            .replace(Regex("\\b(?:do not|don't|without|no need to)\\b[^,.;!?]*", RegexOption.IGNORE_CASE), "")
        fun mentionsIce(said: String): Boolean = said.replace(Regex("冰[过镇好箱冻]|冰杯|滤掉冰|滤冰|去冰"), "").contains("冰") ||
            Regex("(?:with|add|over|fill.*with)\\s+(?:the |some |crushed )?ice", RegexOption.IGNORE_CASE).containsMatchIn(said)
        fun tool(text: String, ice: Boolean, recipe: Recipe): FollowTool? {
            val named = listOf("搅拌机" to FollowTool.blender, "摇酒壶" to FollowTool.shaker, "雪克壶" to FollowTool.shaker, "摇壶" to FollowTool.shaker,
                "滤冰器" to FollowTool.strainer, "捣棒" to FollowTool.muddler, "吧勺" to FollowTool.barSpoon, "量酒器" to FollowTool.jigger, "量杯" to FollowTool.jigger,
                "blender" to FollowTool.blender, "shaker" to FollowTool.shaker, "strainer" to FollowTool.strainer, "muddler" to FollowTool.muddler, "bar spoon" to FollowTool.barSpoon, "jigger" to FollowTool.jigger)
            named.firstOrNull { text.contains(it.first, true) }?.let { return it.second }
            return when {
                recipe.method == Method.blend && listOf("打到", "打匀", "打成", "搅打", "blend").any { text.contains(it, true) } -> FollowTool.blender
                text.contains("摇") || Regex("\\bshake\\b", RegexOption.IGNORE_CASE).containsMatchIn(text) -> FollowTool.shaker
                text.contains("捣") || text.contains("压碎") || Regex("\\bmuddle\\b", RegexOption.IGNORE_CASE).containsMatchIn(text) -> FollowTool.muddler
                text.contains("滤") || Regex("\\bstrain\\b", RegexOption.IGNORE_CASE).containsMatchIn(text) -> FollowTool.strainer
                text.contains("搅") || text.contains("提拉") || Regex("\\bstir\\b", RegexOption.IGNORE_CASE).containsMatchIn(text) -> FollowTool.barSpoon
                text.contains("调酒杯") || text.contains("搅拌杯") || text.contains("mixing glass", true) -> FollowTool.mixingGlass
                ice -> FollowTool.ice
                else -> null
            }
        }
        private fun serveStep(readings: List<Reading>): Int? {
            val vessel = readings.indexOfFirst { it.tool in setOf(FollowTool.shaker, FollowTool.mixingGlass, FollowTool.blender) }
            if (vessel < 0) return readings.lastIndex.takeIf { it >= 0 }
            return readings.indices.firstOrNull { it > vessel && (readings[it].tool == FollowTool.strainer || Regex("倒[进入][^，。；]*杯|pour.*(?:into|in) .*glass", RegexOption.IGNORE_CASE).containsMatchIn(readings[it].said)) } ?: readings.lastIndex
        }
        private fun tools(recipe: Recipe, readings: List<Reading>): List<FollowTool> {
            val needed = when (recipe.method) {
                Method.shake, Method.whipShake -> setOf(FollowTool.shaker, FollowTool.strainer)
                Method.stir -> if (recipe.ice == Ice.none) setOf(FollowTool.mixingGlass, FollowTool.barSpoon, FollowTool.strainer) else setOf(FollowTool.barSpoon)
                Method.muddle -> setOf(FollowTool.muddler, FollowTool.barSpoon)
                Method.blend -> setOf(FollowTool.blender)
                else -> setOf(FollowTool.barSpoon)
            } + readings.mapNotNull { it.tool }
            return listOf(FollowTool.glass) + (if (recipe.workingIce != null) listOf(FollowTool.ice) else emptyList()) +
                listOf(FollowTool.shaker, FollowTool.mixingGlass, FollowTool.strainer, FollowTool.muddler, FollowTool.barSpoon, FollowTool.blender).filter { it in needed } +
                if (recipe.items.any { it.amount.unit == AmountUnit.ml }) listOf(FollowTool.jigger) else emptyList()
        }
        private fun partial(recipe: Recipe, fraction: Double, iced: Boolean): Recipe = recipe.copy(look = recipe.look.copy(foam = false, foamRise = 0.0, straw = false,
            bubbles = recipe.look.bubbles && fraction > .99, fill = recipe.look.fill * fraction.coerceIn(0.0, 1.0)), ice = if (iced) recipe.ice else Ice.none, garnish = emptyList())
        private val basicSources = listOf("把所有材料和冰块放进摇酒壶，用力摇约 12 秒。", "把所有材料放进摇酒壶，先不加冰摇一遍，再加冰摇约 10 秒。", "把所有材料和冰块放进调酒杯，搅拌约 20 秒。", "滤入装好冰的杯中。", "滤入杯中。", "杯中加冰，依次倒入所有材料，轻轻搅一下。", "依次把所有材料倒进杯中，轻轻搅一下。", "把所有材料和碎冰放进搅拌机，打到顺滑。", "倒入杯中。", "按顺序沿吧勺缓缓倒入材料，让每一层浮在上一层上面。", "在杯中轻轻捣压水果或香草。", "在杯中轻轻捣压{0}。", "加冰，倒入其余材料，轻轻搅匀。", "倒入其余材料，轻轻搅匀。", "用{0}装饰。")
        private fun canonicalBasicStep(step: String, words: L10n): String {
            basicSources.forEach { source ->
                val translated = words.tr(source)
                if (!source.contains("{0}") && translated == step) return source
                val parts = translated.split("{0}")
                if (parts.size == 2 && step.startsWith(parts[0]) && step.endsWith(parts[1]) && step.length > parts.sumOf(String::length)) return source.replace("{0}", "")
            }
            return step
        }
    }
}
