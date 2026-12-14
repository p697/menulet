package com.ziweiliu.xiaojiudan.core

/** A measure is signed by its original slot. Changing the bottle must not move it to the ice step. */
internal class FollowPortions(
    snapshot: RecipeSnapshot, private val catalog: Catalog, private val words: L10n, program: PreparationProgram?,
    measures: List<FollowMeasure>, fallback: () -> List<List<FollowMeasure>>,
) {
    private val recipe = snapshot.recipe
    private val base = snapshot.baseline?.recipe?.takeIf {
        recipe.versionWasAdjusted == true && it.id == recipe.id && recipe.steps == it.steps &&
            it.method == recipe.method && it.glass == recipe.glass && it.ice == recipe.ice
    } ?: recipe
    private val slots = snapshot.followSlots ?: measures.indices.toList()
    private val signed = program?.takeIf {
        !base.isPersonal && it.matchesArtwork(base) && slots.size == measures.size &&
            slots.all(base.items.indices::contains) && slots.zipWithNext().all { pair -> pair.first < pair.second } &&
            base.items.indices.all { id -> base.items[id].optional || id in slots }
    }
    private val changed = if (base === recipe) emptyMap() else base.items.indices.mapNotNull { original ->
        val index = slots.indexOf(original)
        if (base.items[original].ingredient == measures.getOrNull(index)?.item?.ingredient) null else original to index
    }.toMap()
    val steps: List<List<FollowMeasure>> = signed?.let { divide(it, measures) } ?: fallback()

    private fun divide(program: PreparationProgram, measures: List<FollowMeasure>): List<List<FollowMeasure>>? {
        val byStep = List(recipe.steps.size) { mutableListOf<FollowMeasure>() }
        val bySlot = program.operations.filter { it.ingredient != null }.groupBy { it.ingredient }
        for (line in measures) {
            val operations = bySlot[slots[line.id]] ?: return null
            val portions = Serving.portions(line.item.amount, operations.map { it.portion ?: 1.0 }) ?: return null
            operations.forEachIndexed { index, action ->
                val amount = portions[index]
                byStep[action.step] += if (operations.size == 1) line else line.copy(
                    item = line.item.copy(amount = amount), approximate = amount.unit == AmountUnit.ml)
            }
        }
        return byStep
    }

    /** Replace only whole names in the affected instruction, never changing the historical source. */
    fun instruction(index: Int): String {
        val text = words.recipeContent(recipe, recipe.steps[index])
        if (changed.isEmpty()) return text
        val actions = signed?.operations?.filter { it.step == index }
        val edits = if (actions == null) changed else changed.filterKeys { id -> actions.any { it.ingredient == id } }
        if (edits.isEmpty()) return text
        val names = mutableMapOf<String, String>()
        for ((id, current) in edits) {
            val from = catalog[base.items[id].ingredient] ?: continue
            val to = recipe.items.getOrNull(current)?.ingredient?.let { catalog[it] }?.let(words::ingredientName)
            val aliases = listOf(words.ingredientName(from), from.name, from.nameEn) + from.aliases +
                if (from.id == "whiskey") listOf("whisky") else emptyList()
            val match = aliases.filter(String::isNotBlank).sortedByDescending(String::length).firstNotNullOfOrNull { name ->
                val literal = Regex.escape(name)
                val pattern = if (name.first().isLetter() && name.first().code < 0x0530) "(?<!\\p{L})$literal(?!\\p{L})" else literal
                Regex(pattern, RegexOption.IGNORE_CASE).find(text)?.value
            }
            if (match != null && to != null) names[match] = to
            else if (actions != null) {
                // Inflected/omitted ingredient names cannot safely be patched word by word.
                val labels = steps[index].joinToString(words.listSeparator) { it.name }
                val adding = if (labels.isNotEmpty() && steps[index].all { it.item.amount.unit.isMillilitres }) words.tr("倒入{0}", labels) else labels
                val doing = actions.mapNotNull { action ->
                    when (action.kind) {
                        PreparationProgram.Kind.stir -> words.label(Method.stir)
                        PreparationProgram.Kind.shake -> words.label(Method.shake)
                        PreparationProgram.Kind.blend -> words.label(Method.blend)
                        PreparationProgram.Kind.muddle -> words.label(Method.muddle)
                        PreparationProgram.Kind.ice -> words.tr("加冰")
                        else -> null
                    }
                }
                return (listOf(adding) + doing).filter(String::isNotBlank).distinct().joinToString(" · ").ifEmpty { words.tr("这次不加") }
            }
        }
        if (names.isEmpty()) return text
        val terms = names.keys.sortedByDescending(String::length).joinToString("|") { Regex.escape(it) }
        return Regex(terms).replace(text) { names.getValue(it.value) }
    }
}
