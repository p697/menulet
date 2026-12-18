package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.core.AmountUnit
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.IngredientKind
import com.ziweiliu.xiaojiudan.core.Ice
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.core.LineMatch
import com.ziweiliu.xiaojiudan.core.LineStatus
import com.ziweiliu.xiaojiudan.core.Method
import com.ziweiliu.xiaojiudan.core.PreparationProgram.Kind
import com.ziweiliu.xiaojiudan.core.Serving
import com.ziweiliu.xiaojiudan.core.VesselShape
import com.ziweiliu.xiaojiudan.ui.art.ResolvedMixingPlan
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Beat
import kotlin.math.ceil
import kotlin.math.max

/**
 * One recipe-bound score, consumed by the full film and the step player (iOS `MixingPlan`). A bundled score binds
 * ingredient indices, never translated names; `resolveMixingPlan` has already checked that it still fits the recipe.
 */
internal class MixingPlan(val recipe: com.ziweiliu.xiaojiudan.core.Recipe, val name: String, val storyboard: MixingStoryboard) {
    companion object {
        /** Stand-in notes that are a recipe ("白糖和热水 1:1 化开") rather than a trade-off ("酸感更圆润"). */
        private val makingWords = listOf("化开", "煮", "泡", "萃", "放凉", "稀释", "兑", "榨")

        fun make(resolved: ResolvedMixingPlan, catalog: Catalog, words: L10n, lines: List<LineMatch>? = null): MixingPlan? {
            val recipe = resolved.recipe
            val program = resolved.program
            val matched = lines ?: recipe.items.map { LineMatch(it, LineStatus.Have(it.ingredient)) }
            if (matched.size != recipe.items.size || matched.zip(recipe.items).any { (line, item) -> line.item != item }) return null
            val ingredients = ingredients(resolved, matched, catalog, words) ?: return null
            val steps = recipe.steps.map { words.recipeContent(recipe, it) }
            val reference = resolved.reference.steps
            fun name(method: Method) = words.label(method)
            val beats = mutableListOf(Beat(Action.Prepare, 0.7, null, words.tr("先把这些备齐"), words.tr("看一遍，再动手")))
            for ((operationIndex, operation) in program.operations.withIndex()) {
                if (operation.ingredient?.let { it !in ingredients.indices } == true) return null
                if (operation.step !in steps.indices) return null
                val item = operation.ingredient ?: 0
                var detail = steps[operation.step]
                val action: Action
                val duration: Double
                var caption: String
                when (operation.kind) {
                    Kind.pour -> {
                        action = Action.Pour(item, operation.portion ?: 1.0, operation.measured ?: false)
                        duration = if (operation.measured == true) 3.6 else if (operation.technique == Technique.alongSpoon) 3.5 else 1.65
                        caption = words.tr("倒入{0}", ingredients[item].name)
                        detail = ingredients[item].measure
                    }
                    Kind.dose -> {
                        val count = ceil(recipe.items[item].amount.value).coerceIn(1.0, 12.0).toInt()
                        action = Action.Dose(item, count)
                        duration = 1.25 + count * 0.15
                        caption = ingredients[item].name
                        detail = ingredients[item].measure
                    }
                    Kind.fitStrainer -> { action = Action.FitStrainer; duration = 1.25; caption = words.tr("过滤") }
                    Kind.add -> {
                        // A liquid stand-in (e.g. syrup for sugar) must flow, not fall as solid pieces.
                        val solid = ingredients[item].isSolid
                        action = if (solid) Action.Add(item) else Action.Pour(item, operation.portion ?: 1.0, false)
                        duration = if (solid) 1.25 else 1.65
                        caption = ingredients[item].name
                        detail = ingredients[item].measure
                    }
                    Kind.float -> { action = Action.Float(item); duration = 2.3; caption = words.tr("倒入{0}", ingredients[item].name) }
                    Kind.rinse -> { action = Action.Rinse(item); duration = 2.4; caption = ingredients[item].name }
                    Kind.rim -> { action = Action.Rim; duration = 1.9; caption = words.tr("备料") }
                    Kind.ice -> {
                        action = Action.Ice; duration = 3.2
                        caption = words.tr(if (recipe.ice == Ice.crushed && operation.target != Destination.mixing) "装满碎冰" else "加满冰")
                    }
                    Kind.seal -> { action = Action.Seal; duration = 0.85; caption = words.tr("盖紧摇酒壶") }
                    Kind.shake -> { action = Action.Shake; duration = MixingStoryboard.shakeDuration; caption = name(Method.shake) }
                    Kind.open -> {
                        action = Action.Unseal; duration = 1.6
                        val willStrain = program.operations.drop(operationIndex + 1).takeWhile { it.kind != Kind.seal }.any { it.kind == Kind.strain }
                        caption = words.tr(if (willStrain) "取下壶盖，放好滤冰器" else "开盖")
                    }
                    Kind.strain -> { action = Action.Strain; duration = 3.8; caption = words.tr("过滤") }
                    Kind.dump -> { action = Action.Dump; duration = 3.4; caption = words.tr("倒入{0}", words.label(recipe.glass)) }
                    Kind.stir -> { action = Action.Stir; duration = 2.4; caption = name(Method.stir) }
                    Kind.muddle -> { action = Action.Muddle; duration = 1.8; caption = name(Method.muddle) }
                    Kind.blend -> { action = Action.Blend; duration = 2.5; caption = name(Method.blend) }
                    Kind.heat -> { action = Action.Heat; duration = 2.2; caption = words.tr("加热") }
                    Kind.whisk -> { action = Action.Whisk; duration = 2.2; caption = words.tr("打发") }
                    Kind.roll -> { action = Action.Roll; duration = 3.3; caption = words.tr("滚调") }
                    Kind.rest -> { action = Action.Rest; duration = 1.3; caption = words.tr("静置") }
                    Kind.chill -> { action = Action.Chill; duration = 1.1; caption = words.tr("备料") }
                    Kind.returnToMixing -> { action = Action.ReturnToMixing; duration = 2.3; caption = words.tr("转移") }
                    Kind.discardIce -> { action = Action.DiscardIce; duration = 0.9; caption = words.tr("过滤") }
                    Kind.garnish -> {
                        action = Action.Garnish
                        duration = max(1.2, (program.garnishes ?: recipe.garnish).size * 0.7)
                        caption = words.tr("放好杯饰")
                    }
                    Kind.decant -> {
                        action = Action.Decant(operation.vessel ?: return null); duration = 3.3; caption = words.tr("过滤")
                    }
                    Kind.prep -> {
                        val technique = operation.technique ?: return null
                        action = Action.Prep(technique)
                        duration = if (technique == Technique.discardMeltwater) 3.8 else 1.8
                        caption = words.tr("备料")
                    }
                }
                if (operation.kind == Kind.shake && resolved.referenceID == "daiquiri") detail = words.tr("动作示意 · 实际摇和 10–12 秒")
                if (operation.kind == Kind.stir && resolved.referenceID == "negroni") detail = words.tr("动作示意 · 实际搅拌约 20 秒")
                if (operation.kind == Kind.shake || operation.kind == Kind.stir) {
                    reference.getOrNull(operation.step)?.let(::actionDuration)?.let { caption += " " + words.tr("{0} 秒", it) }
                }
                beats += Beat(action, duration, operation.step, caption, detail, operation.target, operation.technique, operation.portion ?: 1.0,
                    if (operation.kind == Kind.prep || operation.kind == Kind.rim) operation.ingredient else null)
            }
            // Release the mint on the dry glass before the first pour. Only reorder a single
            // preparation step where nothing but liquid separates whole leaves from the muddler.
            val leaves = beats.indexOfFirst { (it.action as? Action.Add)?.let { add -> ingredients[add.index].identity == "mint" } == true }
            val press = beats.indexOfFirst { it.action == Action.Muddle }
            if (leaves >= 0 && press > leaves + 1 && beats[leaves].step == beats[press].step &&
                beats.subList(leaves + 1, press).all { it.action is Action.Pour }) {
                beats.add(leaves + 1, beats.removeAt(press))
            }
            beats += Beat(Action.Serve, 1.6, program.servingStep, words.tr("这杯，给你"),
                program.servingStep?.let { steps.getOrNull(it) } ?: words.recipeName(recipe))
            val openings = mutableListOf(0)
            val process = beats.indexOfFirst { it.action in listOf(Action.Seal, Action.Stir, Action.Muddle, Action.Blend, Action.Heat, Action.Whisk, Action.Roll) }
            if (process > 1) openings += process
            val transfer = beats.indexOfFirst { it.action in listOf(Action.Strain, Action.Dump, Action.Garnish) }
            if (transfer >= 0 && transfer > openings.last()) openings += transfer
            openings += beats.size - 1
            val times = mutableListOf(0.0)
            for (beat in beats) times += times.last() + beat.duration
            fun stageTitle(beat: Beat) = when (beat.action) {
                Action.Seal -> name(Method.shake)
                Action.Stir -> name(Method.stir)
                Action.Garnish -> words.tr("杯饰")
                Action.Dump -> words.tr("转移")
                Action.Serve -> words.tr("上桌")
                else -> beat.caption
            }
            val stages = openings.mapIndexed { i, index ->
                MixingStoryboard.Stage(i, if (i == 0) words.tr("备料") else stageTitle(beats[index]), times[index],
                    times[if (i + 1 < openings.size) openings[i + 1] else beats.size])
            }
            val drink = DrinkSpec(recipe).copy(garnish = program.garnishes ?: recipe.garnish)
            return MixingPlan(recipe, words.recipeName(recipe), MixingStoryboard(ingredients, beats, drink, program.vessel == Vessel.shaker, stages, program.vessel))
        }

        /**
         * Recipe time remains distinct from the shorter demonstration. Parse canonical instructions once, so
         * translations and saved unit choices cannot change it.
         */
        fun actionDuration(step: String): String? {
            val match = Regex("""(\d+)(?:\s*(?:到|至|~|～|-|–)\s*(\d+))?\s*秒""").find(step) ?: return null
            val second = match.groupValues[2]
            return if (second.isNotEmpty()) "${match.groupValues[1]}–$second" else match.groupValues[1]
        }

        private fun ingredients(resolved: ResolvedMixingPlan, lines: List<LineMatch>, catalog: Catalog, words: L10n): List<MixingStoryboard.Ingredient>? {
            val recipe = resolved.recipe
            val program = resolved.program
            val result = lines.mapIndexed { index, line ->
                val original = line.item.ingredient
                val status = line.status
                val makesStandIn = status is LineStatus.Substitute && status.note?.let { note -> makingWords.any(note::contains) } == true
                val used = if (status is LineStatus.Substitute && !makesStandIn) status.owned else original
                val ingredient = catalog[used] ?: return null
                val originalName = catalog[original]?.let(words::ingredientName) ?: original
                val name = when {
                    makesStandIn -> words.tr("自制{0}", originalName)
                    used != original -> words.ingredientName(ingredient)
                    else -> originalName
                }
                val amount = line.item.amount
                val liquidStandIn = used != original && amount.millilitres != null && ingredient.kind in liquidKinds
                val solid = !liquidStandIn && (program.operations.any { it.ingredient == index && it.kind in solidKinds } || amount.millilitres == null)
                val vessel = if (!solid && ingredient.vessel in solidVessels) VesselShape.smallBottle else ingredient.vessel
                val counted = amount.unit in countedUnits || ingredient.vessel == VesselShape.egg
                MixingStoryboard.Ingredient(
                    name, Serving.text(amount, 1, words.ounces, words), vessel, ingredient.color, amount.millilitres ?: 0.0, solid,
                    used, if (counted) ceil(amount.value).coerceIn(1.0, 12.0).toInt() else null, amount,
                )
            }
            return result.takeIf { it.size == recipe.items.size }
        }

        private val liquidKinds = setOf(IngredientKind.syrup, IngredientKind.juice, IngredientKind.soda, IngredientKind.spirit,
            IngredientKind.liqueur, IngredientKind.wine, IngredientKind.bitters, IngredientKind.tea)
        private val solidKinds = setOf(Kind.add, Kind.rim, Kind.prep)
        private val solidVessels = setOf(VesselShape.fruit, VesselShape.leaf, VesselShape.jar, VesselShape.egg)
        private val countedUnits = setOf(AmountUnit.leaf, AmountUnit.sprig, AmountUnit.slice, AmountUnit.wedge, AmountUnit.cube, AmountUnit.scoop)
    }
}
