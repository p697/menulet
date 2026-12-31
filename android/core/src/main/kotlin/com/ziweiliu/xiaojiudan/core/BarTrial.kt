package com.ziweiliu.xiaojiudan.core

/**
 * A catalog recipe becomes a finite set of moves using available tools. Adaptations retain the original
 * recipe alongside the exercise, explicitly flag missing ingredients, and never award guest stamps.
 */
class BarTrial private constructor(
    val recipe: Recipe, val prepared: BarCup, val guide: BarOrder?, val partial: Boolean,
    val half: Boolean, val hasSidecar: Boolean, val hasRinse: Boolean,
) {
    /** Completion follows the visible guide and allows the normal measured-pour tolerance. */
    fun earned(round: BarRound): Boolean = round.guided && round.trialID == recipe.id &&
        !recipe.isPersonal && guide?.check(round.cup)?.ready == true &&
        round.cup.garnish.toSet() == prepared.garnish.toSet() && round.cup.ice == prepared.ice &&
        round.cup.mintLeaves == prepared.mintLeaves && round.cup.sugar == prepared.sugar

    /** The counter has no hurricane, snifter or mug. Unless someone took another glass or other ice there, the recipe's own stand. */
    fun served(cup: BarCup): Pair<Glassware, Ice> =
        (if (cup.glass == prepared.glass) recipe.glass else cup.glass.glass) to (if (cup.ice == prepared.ice) recipe.ice else cup.ice)

    /** A direct pour or exact recreation opens the source recipe and never spends a personal slot. */
    fun unchanged(cup: BarCup): Boolean =
        cup.glass == prepared.glass && cup.ice == prepared.ice && cup.layer == prepared.layer &&
            cup.garnish.toSet() == prepared.garnish.toSet() && cup.mintLeaves == prepared.mintLeaves &&
            (!recipe.isPersonal || cup.garnishSides == prepared.garnishSides &&
                cup.garnish.filter { it.canPlace } == prepared.garnish.filter { it.canPlace }) &&
            cup.pressed == prepared.pressed && cup.sugar == prepared.sugar && cup.stirredThrough == prepared.stirredThrough &&
            cup.shakenThrough == prepared.shakenThrough && cup.doses.size == prepared.doses.size &&
            cup.doses.all { kotlin.math.abs(it.ml - prepared.amount(it.id)) < .001 }

    fun start(guided: Boolean): BarRound {
        val practice = guided && guide != null
        return BarRound(cup = if (practice) BarCup(prepared.glass) else prepared,
            trialID = recipe.id, guided = practice)
    }

    companion object {
        internal fun create(recipe: Recipe, catalog: Catalog, program: PreparationProgram?): BarTrial? {
            val decorations = program?.garnishes ?: recipe.garnish
            val side = program?.operations.orEmpty().mapNotNullTo(mutableSetOf()) { operation ->
                if (operation.target == PreparationProgram.Destination.sidecar) operation.ingredient else null
            }
            val rinse = program?.operations.orEmpty().mapNotNullTo(mutableSetOf()) { operation ->
                if (operation.kind == PreparationProgram.Kind.rinse) operation.ingredient else null
            }
            val main = if (side.isEmpty() && rinse.isEmpty()) recipe.items
                else recipe.items.filterIndexed { index, _ -> index !in side && index !in rinse }
            val listed = BarGlass.entries.firstOrNull { it.glass == recipe.glass }
            val amounts = linkedMapOf<String, Double>()
            val mint = main.firstOrNull { !it.optional && it.ingredient == "mint" &&
                it.amount.unit in setOf(AmountUnit.leaf, AmountUnit.sprig) }
            val leaves = mint?.amount?.value?.takeIf { it in 1.0..12.0 }?.toInt() ?: 0
            val sugarLine = main.firstOrNull { item ->
                BarSugar.of(item)?.let { type ->
                    (type == BarSugar.Cube || leaves > 0 && recipe.method == Method.muddle || recipe.isPersonal) &&
                        type.accepts(listed ?: BarGlass.highball)
                } == true
            }
            val sugar = sugarLine?.let(BarSugar::of)
            val mintPress = leaves > 0 && recipe.method == Method.muddle
            val press = mintPress || sugar != null && (recipe.method == Method.stir || recipe.method == Method.muddle)
            var exact = side.isEmpty() && rinse.isEmpty() && listed != null &&
                (press || recipe.method in setOf(Method.build, Method.shake, Method.stir, Method.layer))
            for (item in main) {
                if (item.optional || item === sugarLine || leaves > 0 && mint == item) continue
                val ml = item.amount.millilitres
                if (ml == null || !ml.isFinite() || ml <= 0 || catalog[item.ingredient]?.let(BarCup::accepts) != true) {
                    exact = false
                    continue
                }
                amounts[item.ingredient] = (amounts[item.ingredient] ?: 0.0) + ml
                if (amounts.size > BarCup.MAX_DOSES) return null
            }
            if (amounts.isEmpty()) return null
            val largest = BarGlass.entries.maxOf { it.emptyML }
            val half = amounts.values.sum() > largest
            if (half) amounts.replaceAll { _, ml -> ml / 2.0 }
            val total = amounts.values.sum()
            val intended = listed ?: BarGlass.highball
            val glass = intended.takeIf { it.emptyML >= total }
                ?: BarGlass.entries.firstOrNull { it.emptyML >= total } ?: return null
            val ice = when {
                recipe.ice == Ice.none || recipe.ice == Ice.hot || !glass.takesIce -> Ice.none
                total > glass.capacity(recipe.ice) -> Ice.none
                recipe.ice == Ice.sphere -> Ice.bigCube
                else -> recipe.ice
            }
            val available = decorations.filter { it in BarCup.decorations }.take(BarCup.MAX_GARNISH)
            // Placement order is part of a home creation, including when all sides were automatic.
            val garnish = if (recipe.isPersonal) available else available.sortedBy { it == Garnish.mint }
            // A built drink may still require stirring the base and floating the last pour.
            // Only a previously validated official score can contribute these authored moves.
            val operations = program?.operations.orEmpty()
            val terminal = operations.indexOfLast { it.kind == PreparationProgram.Kind.float ||
                it.kind == PreparationProgram.Kind.pour || it.kind == PreparationProgram.Kind.dose }
            val finalFloat = operations.getOrNull(terminal)?.takeIf { it.kind == PreparationProgram.Kind.float }
                ?.ingredient?.let { recipe.items[it].ingredient }?.takeIf { it in amounts && it in BarCup.floats }
            val layered = recipe.method == Method.layer || recipe.look.layered || finalFloat != null
            val layer = if (layered && amounts.size > 1) finalFloat ?: amounts.keys.lastOrNull {
                it in BarCup.floats || recipe.isPersonal && it == "milk" && amounts.keys.any { key -> key in BarCup.coffees }
            } else null
            val liquids = amounts.keys.filter { it != layer }
            // A drink built in its glass can still have been stirred before a soda top-up. Never
            // infer this from translated step text, and never instruct a user to shake carbonation.
            val saved = recipe.coastMix?.takeIf { cue ->
                recipe.isPersonal && exact && cue.mixedCount in 1..liquids.size &&
                    when (cue.technique) {
                        "stir" -> recipe.method !in setOf(Method.shake, Method.whipShake)
                        "shake" -> recipe.method == Method.shake && liquids.take(cue.mixedCount).none { BarCup.fizzy(it, catalog) }
                        else -> false
                    }
            }
            val wet = sugar?.wetting(liquids.take(saved?.mixedCount ?: liquids.size), press, catalog).orEmpty()
            val all = liquids.drop(wet.size)
            val shaken = recipe.method == Method.shake || recipe.method == Method.whipShake
            val afterMix = when {
                saved != null -> liquids.drop(saved.mixedCount)
                shaken -> all.filter { BarCup.fizzy(it, catalog) }
                else -> emptyList()
            }
            val before = all.filterNot { it in afterMix }
            val shake = shaken && (before.isNotEmpty() || wet.isNotEmpty())
            val stir = saved?.technique == "stir" || recipe.method == Method.stir || (finalFloat != null && !shaken && !mintPress &&
                operations.take(terminal).any { it.kind == PreparationProgram.Kind.stir })
            val steps = buildList {
                fun addMeasure(key: String) { add(BarStep(key, amounts.getValue(key))) }
                garnish.filter { it in BarCup.rims }.forEach { add(BarStep(it.name)) }
                if (leaves > 0) add(BarStep("mintLeaves"))
                if (sugar != null) add(BarStep(sugar.key, sugar = sugar))
                wet.forEach(::addMeasure)
                if (press && (sugar == null || wet.isNotEmpty())) add(BarStep("muddle"))
                if (ice != Ice.none && !shake) add(BarStep("ice"))
                before.forEach(::addMeasure)
                if (shake) {
                    add(BarStep("shake"))
                    if (ice != Ice.none) add(BarStep("ice"))
                }
                if (stir) add(BarStep("stir"))
                afterMix.forEach(::addMeasure)
                if (mintPress && !stir) add(BarStep("stir"))
                layer?.let(::addMeasure)
                garnish.filterNot { it in BarCup.rims }.forEach { add(BarStep(it.name)) }
            }
            var cup = BarCup(glass)
            for (step in steps) {
                cup = when (step.key) {
                    "mintLeaves" -> cup.addMint(leaves)
                    "sugarCube", "sugarSpoon" -> cup.sweeten(step.sugar)
                    "muddle" -> cup.press()
                    "shake" -> cup.shake(catalog)
                    "stir" -> cup.stir()
                    "ice" -> cup.ice(ice)
                    else -> if (step.isPour) cup.pour(step.key, step.ml, !recipe.isPersonal || recipe.look.layered) else step.garnish?.let { cup.decorate(it) }
                } ?: return null
            }
            cup = cup.copy(garnishSides = recipe.look.garnishSides.forGarnish(cup.garnish))
            exact = exact && glass == listed && ice == recipe.ice && (!shaken || shake) &&
                cup.garnish.toSet() == decorations.toSet() && (!layered || layer != null)
            val guide = BarOrder(recipe.id, -1, recipe.name, glass, ice, recipe.tagline, "",
                steps = steps, requiresLayer = layer != null, trial = true).takeIf { it.check(cup).ready }
            if (exact) cup = cup.copy(sourceMethod = recipe.method)
            return BarTrial(recipe, cup, guide, partial = !exact, half = half, hasSidecar = side.isNotEmpty(), hasRinse = rinse.isNotEmpty())
        }
    }
}
