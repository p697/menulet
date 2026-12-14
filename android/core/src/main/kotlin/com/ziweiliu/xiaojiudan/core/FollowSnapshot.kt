package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable
import java.util.UUID

object FollowSnapshots {
    fun capture(recipe: Recipe, catalog: Catalog, servings: Int = 1, brands: Map<String, String> = emptyMap()): RecipeSnapshot {
        val reference = SpecDiff.reference(recipe, catalog)
        return RecipeSnapshot(recipe, servings.coerceIn(1, 1000), brands, ingredients(recipe.items, catalog),
            reference?.let { RecipeBaseline(it, brands, ingredients(it.items, catalog)) })
    }
    fun ingredients(items: List<RecipeItem>, catalog: Catalog): List<Ingredient> = items.flatMap { catalog.lineage(it.ingredient) }.distinct().mapNotNull(catalog::ingredient)
    /** Old snapshots lacking a reference acquire a baseline of themselves, never today's different catalog recipe. */
    fun withBaseline(snapshot: RecipeSnapshot): RecipeSnapshot = if (snapshot.baseline != null) snapshot else snapshot.copy(baseline = RecipeBaseline(snapshot.recipe, snapshot.brands, snapshot.ingredients))
    fun tasted(snapshot: RecipeSnapshot, remedies: List<TasteFix.Remedy>, catalog: Catalog): RecipeSnapshot {
        val before = withBaseline(snapshot); val known = before.catalog(catalog); val made = before.tasted(remedies, known)
        return made.copy(ingredients = ingredients(made.recipe.items, known))
    }
}

@Serializable data class FollowMeasureLine(val measure: EditableRecipeMeasure, val brand: String = "")
@Serializable data class FollowMeasureDraft(val original: RecipeSnapshot, val lines: List<FollowMeasureLine>, val skipped: Set<String> = emptySet(), val servings: Int = original.servings, val savesVersion: Boolean = false) {
    val kept: List<FollowMeasureLine> get() = lines.filterNot { it.measure.id in skipped }
    val isValid: Boolean get() = servings in 1..1000 && kept.isNotEmpty() && kept.all { it.measure.item() != null }
    fun replace(id: String, ingredient: String): FollowMeasureDraft = copy(lines = lines.map { line ->
        if (line.measure.id != id || line.measure.ingredient == ingredient) line else line.copy(measure = line.measure.copy(ingredient = ingredient, note = ""), brand = "")
    })
    fun snapshot(catalog: Catalog): RecipeSnapshot? {
        if (!isValid) return null
        val known = original.catalog(catalog); val items = kept.map { it.measure.item()!! }
        val before = FollowSnapshots.withBaseline(original)
        val made = before.withItems(items, known)
        val brands = linkedMapOf<String, String>()
        kept.forEach { line -> line.brand.trim().takeIf(String::isNotEmpty)?.let { brands.putIfAbsent(line.measure.ingredient, it) } }
        val slots = if (skipped.isEmpty()) original.followSlots else lines.mapIndexedNotNull { index, line ->
            if (line.measure.id in skipped) null else original.followSlots?.getOrNull(index) ?: index
        }
        val recipe = made.recipe
        // Omission affects only explicit garnish ingredients, never juice, syrup or unrelated artwork.
        val removed = original.recipe.items.map { it.ingredient }.toSet() - items.map { it.ingredient }.toSet()
        val garnish = if (removed.isEmpty()) recipe.garnish else recipe.garnish.filterNot { piece ->
            val id = if (piece == Garnish.appleSlice) "apple" else PartyPrep.garnishRequirement(piece)?.first
            id != null && id in removed
        }
        val liquidIDs = { rows: List<RecipeItem> -> rows.filter { it.amount.unit.isMillilitres }.map { it.ingredient } }
        val changed = liquidIDs(original.recipe.items) != liquidIDs(items)
        val color = if (changed) RecipeEditorLook.suggested(items, recipe.method, known)?.copy(
            fill = recipe.look.fill) else null
        val look = (color ?: recipe.look).copy(garnishSides = recipe.look.garnishSides.forGarnish(garnish))
        return made.copy(servings = servings, brands = brands, ingredients = FollowSnapshots.ingredients(items, known), followSlots = slots,
            recipe = recipe.copy(look = look, garnish = garnish, nonAlcoholic = recipe.nonAlcoholic?.takeUnless { items.any { known.containsAlcohol(it.ingredient) } }))
    }
    fun version(catalog: Catalog, words: L10n, program: PreparationProgram? = null): Recipe? {
        if (!savesVersion) return null
        val made = snapshot(catalog) ?: return null
        val recipe = made.recipe
        val instructions = FollowPlan(made, catalog, words = words, program = program).steps.map { it.text }
        return recipe.copy(id = "personal_" + UUID.randomUUID().toString(), name = words.recipeName(recipe), tagline = words.recipeContent(recipe, recipe.tagline),
            story = recipe.story?.let { words.recipeContent(recipe, it) }, steps = instructions, tips = recipe.tips.map { words.recipeContent(recipe, it) },
            items = recipe.items.map { if (recipe.isPersonal) it else it.copy(note = it.note?.let(words::content)) },
            sourceRecipeID = recipe.sourceRecipeID ?: recipe.id, versionName = words.tr("我的常用版"), versionLabelKey = "goTo", source = RecipeSource.original,
            sourceNote = words.tr("用户保存的个人版本，基于{0}调整。", original.recipe.versionName))
    }
    companion object { fun from(snapshot: RecipeSnapshot, words: L10n): FollowMeasureDraft = FollowMeasureDraft(snapshot,
        snapshot.recipe.items.map { FollowMeasureLine(EditableRecipeMeasure.from(it, words, localizeNote = !snapshot.recipe.isPersonal), snapshot.brands[it.ingredient].orEmpty()) }) }
}

@Serializable data class FollowTasteAddition(val ingredient: String, val perGlass: Double) {
    fun remedy(): TasteFix.Remedy.Add = TasteFix.Remedy.Add(ingredient, perGlass)
}

/** Raise only the finished illustration. Saved quantities, ABV and the original plate remain independent. */
fun Recipe.tastedArtwork(additions: List<FollowTasteAddition>): Recipe {
    if (additions.isEmpty() || look.fill >= .95) return this
    val capacity = BarGlass.entries.firstOrNull { it.glass == glass }?.capacity(ice) ?: return this
    val extra = additions.sumOf { it.perGlass }
    if (!extra.isFinite() || extra <= 0.0) return this
    return copy(look = look.copy(fill = minOf(.95, look.fill + .9 * extra / capacity)))
}

/** One monotonic timer keeps running across page changes; ringing is acknowledged exactly once by the UI. */
@Serializable data class FollowClock(val step: Int, val startedMillis: Long, val deadlineMillis: Long, val rang: Boolean = false) {
    // An elapsedRealtime clock moving backwards means the saved timer predates a device reboot.
    fun remainingSeconds(nowMillis: Long): Int = if (nowMillis < startedMillis) 0 else ((deadlineMillis - nowMillis + 999).coerceAtLeast(0) / 1000).toInt()
    fun progress(nowMillis: Long): Float = if (nowMillis < startedMillis || deadlineMillis <= startedMillis) 1f else ((nowMillis - startedMillis).toDouble() / (deadlineMillis - startedMillis)).coerceIn(0.0, 1.0).toFloat()
    companion object { fun start(step: Int, seconds: Int, nowMillis: Long): FollowClock = FollowClock(step, nowMillis, nowMillis + seconds.coerceIn(1, 600) * 1000L) }
}
