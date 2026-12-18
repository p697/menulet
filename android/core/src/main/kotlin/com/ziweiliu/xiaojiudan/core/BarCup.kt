package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable
import kotlin.math.*

/** Working capacities for the illustrated glasses. */
@Serializable
enum class BarGlass(val glass: Glassware, val emptyML: Int, val icedML: Int, val ice: Ice) {
    rocks(Glassware.rocks, 240, 150, Ice.bigCube),
    highball(Glassware.highball, 360, 245, Ice.cubes),
    wine(Glassware.wine, 420, 285, Ice.cubes),
    coupe(Glassware.coupe, 180, 180, Ice.none),
    collins(Glassware.collins, 430, 290, Ice.cubes),
    margarita(Glassware.margarita, 200, 200, Ice.none),
    martini(Glassware.martini, 180, 180, Ice.none),
    nickAndNora(Glassware.nickAndNora, 150, 150, Ice.none),
    flute(Glassware.flute, 180, 180, Ice.none),
    shot(Glassware.shot, 60, 60, Ice.none);

    val takesIce: Boolean get() = ice != Ice.none
    fun capacity(type: Ice) = when {
        type == Ice.none || type == Ice.hot -> emptyML
        this == rocks && type != Ice.bigCube && type != Ice.sphere -> 165
        else -> icedML
    }
}

/** A skewer spans the glass and a rim or floating beans are not pinned to a side. */
val Garnish.canPlace: Boolean get() = this in BarCup.attachments

/** Always scan the three slots, never an untrusted imported dictionary. */
fun Map<String, Int>?.forGarnish(items: List<Garnish>): Map<String, Int>? {
    if (isNullOrEmpty()) return null
    val sides = this
    return buildMap {
        items.take(BarCup.MAX_GARNISH).forEach { item ->
            val side = sides[item.name]
            if (item.canPlace && (side == -1 || side == 1)) put(item.name, side)
        }
    }.ifEmpty { null }
}

@Serializable data class Dose(val id: String, val ml: Double)

/** A measured solid keeps its recipe unit and occupies one ingredient slot, never liquid volume. */
@Serializable enum class BarSugar(val key: String, val label: String, val count: Int, val unit: AmountUnit) {
    Cube("sugarCube", "方糖", 1, AmountUnit.cube),
    Spoon("sugarSpoon", "砂糖", 1, AmountUnit.tsp),
    TwoSpoons("sugarSpoon", "砂糖", 2, AmountUnit.tsp);

    fun accepts(glass: BarGlass) = when (glass) {
        BarGlass.rocks, BarGlass.highball, BarGlass.collins -> true
        BarGlass.flute -> this == Cube
        else -> false
    }
    fun quantity(words: L10n) = Serving.text(Amount(count.toDouble(), unit), l10n = words)

    /** Preserve the liquid used to wet a solid before pressing when a home creation is replayed. */
    fun wetting(ids: List<String>, press: Boolean, catalog: Catalog): List<String> {
        val liquids = ids.takeWhile { it == "lime_juice" || it == "lemon_juice" || it == "water" || catalog[it]?.kind == IngredientKind.bitters }
        return if (press && liquids.isEmpty()) ids.take(1) else liquids
    }

    companion object {
        fun of(item: RecipeItem): BarSugar? = if (item.ingredient == "sugar" && !item.optional)
            entries.firstOrNull { it.unit == item.amount.unit && it.count.toDouble() == item.amount.value } else null
        fun forKey(id: String): BarSugar? = entries.firstOrNull { it.key == id }
    }
}

/**
 * No transient animation state is stored in a recipe. One dose per ingredient, in pouring order.
 * The same constraints apply to tapping, holding, manual correction and restoring a previous round.
 */
@Serializable
data class BarCup(
    val glass: BarGlass = BarGlass.highball,
    val ice: Ice = Ice.none,
    val doses: List<Dose> = emptyList(),
    val garnish: List<Garnish> = emptyList(),
    val stirredThrough: Int = 0,
    val shakenThrough: Int = 0,
    val layer: String? = null,
    val sourceMethod: Method? = null,
    val mintLeaves: Int = 0, val pressed: Boolean = false,
    val garnishSides: Map<String, Int>? = null,
    val sugar: BarSugar? = null,
) {
    val iced: Boolean get() = ice != Ice.none
    val layered: Boolean get() = layer != null
    val shaken: Boolean get() = shakenThrough > 0
    val capacity: Int get() = glass.capacity(ice)
    val ml: Double get() = doses.sumOf(Dose::ml)
    val room: Double get() = (capacity - ml).coerceAtLeast(0.0)
    val full: Boolean get() = room < .0001
    val hasLiquid: Boolean get() = doses.isNotEmpty()
    fun amount(id: String): Double = doses.firstOrNull { it.id == id }?.ml ?: 0.0
    fun has(id: String): Boolean = amount(id) > 0.0
    val coffee: Boolean get() = doses.any { it.id in coffees }
    val purple: Boolean get() = has("pea_tea") && (has("lemon_juice") || has("lime_juice"))
    val mint: Boolean get() = mintLeaves > 0

    val canMuddle get() = if (sugar == null) mint else glass != BarGlass.flute

    fun fits(): Boolean = (!iced || glass.takesIce) && mintLeaves in 0..12 && (!pressed || canMuddle) &&
        sugar?.accepts(glass) != false && doses.size + (if (mint) 1 else 0) + (if (sugar != null) 1 else 0) <= MAX_DOSES &&
        doses.map(Dose::id).distinct().size == doses.size && doses.all { it.ml.isFinite() && it.ml > 0 } &&
        stirredThrough in 0..doses.size && shakenThrough in 0..doses.size && (!shaken || stirredThrough == 0) &&
        (layer == null || (layer in floats || layer == "milk") && doses.size > 1 && has(layer)) &&
        ml <= capacity + 1e-6 && garnish.size <= MAX_GARNISH && garnish.all { it in decorations } &&
        garnish.distinctBy(::slot).size == garnish.size && garnishSides == garnishSides.forGarnish(garnish)

    fun addMint(count: Int = 6) = copy(mintLeaves = count, pressed = pressed && count == 0 && sugar != null).takeIf { it.fits() }
    fun sweeten(value: BarSugar?): BarCup? {
        if (value != null && iced) return null
        return copy(sugar = value, pressed = pressed && mint && value == null, sourceMethod = null).takeIf { it.fits() }
    }
    fun press() = takeIf { canMuddle && !iced && (sugar == null || hasLiquid) }?.copy(pressed = true, sourceMethod = null)

    /** Switching back to a pre-iced opening drink restores that ice as part of the same undo step.
     * If the liquid only fits without ice, keep every drop and let the bartender adjust the amounts. */
    fun changeGlass(to: BarGlass, guide: BarOrder? = null): BarCup? {
        val match = guide?.takeIf { it.glass == to }
        val starter = match?.start != null && glass != to
        val nextIce = when {
            !to.takesIce -> Ice.none
            starter -> match.ice
            glass == to -> ice
            !iced -> Ice.none
            match != null && match.ice != Ice.none -> match.ice
            else -> to.ice
        }
        val next = copy(glass = to, ice = nextIce)
        return next.takeIf { it.fits() } ?: if (starter) next.ice(Ice.none) else null
    }
    fun ice(value: Ice) = copy(ice = value).takeIf { it.fits() }
    /** A tap toggles. Placing an existing piece just moves it, without consuming another slot. */
    fun decorate(value: Garnish, side: Int? = null): BarCup? {
        if (value !in decorations || side != null && (!value.canPlace || side != -1 && side != 1)) return null
        val items = when {
            value !in garnish -> garnish.filterNot { slot(it) == slot(value) } + value
            side != null -> garnish
            else -> garnish - value
        }
        if (items.size > MAX_GARNISH) return null
        val sides = if (side == null) garnishSides else garnishSides.orEmpty() + (value.name to side)
        return copy(garnish = items, garnishSides = sides.forGarnish(items))
    }
    fun stir() = if (hasLiquid) copy(stirredThrough = doses.size, layer = null, shakenThrough = 0, sourceMethod = null) else this
    fun shake(catalog: Catalog): BarCup? = takeIf { hasLiquid && doses.none { fizzy(it.id, catalog) } }
        ?.copy(stirredThrough = 0, layer = null, shakenThrough = doses.size, sourceMethod = null)

    /** Clamp additional volume to the lip, but never silently truncate a manual correction. */
    fun pour(id: String, requested: Double, allowLayer: Boolean = true): BarCup? {
        if (!requested.isFinite() || requested <= 0.0 || full) return null
        val corrected = set(id, amount(id) + min(requested, room)) ?: return null
        return corrected.copy(layer = id.takeIf { allowLayer && (it in floats || it == "milk" && coffee) && corrected.doses.size > 1 })
    }
    fun set(id: String, ml: Double): BarCup? {
        if (!ml.isFinite() || ml < 0) return null
        val index = doses.indexOfFirst { it.id == id }
        val list = when {
            ml == 0.0 -> doses.filterNot { it.id == id }
            index < 0 -> doses + Dose(id, ml)
            else -> doses.toMutableList().apply { this[index] = Dose(id, ml) }
        }
        fun adjusted(count: Int) = when {
            index !in 0 until count -> count
            ml == 0.0 -> count - 1
            ml > doses[index].ml -> index
            else -> count
        }
        return copy(doses = list, layer = layer?.takeIf { id -> list.size > 1 && list.any { it.id == id } },
            stirredThrough = adjusted(stirredThrough), shakenThrough = adjusted(shakenThrough)).takeIf { it.fits() }
    }

    private val method get() = sourceMethod ?: when {
        shaken -> Method.shake
        pressed && sugar == BarSugar.Cube && stirredThrough > 0 -> Method.stir
        pressed -> Method.muddle
        iced && ice != Ice.bigCube -> Method.build
        stirredThrough > 0 -> Method.stir
        layered -> Method.layer
        else -> Method.build
    }

    /** Use the same dilution curve here and in the saved recipe. */
    private fun strength(catalog: Catalog): Strength? {
        val estimator = StrengthEstimator(catalog)
        if (!hasLiquid || doses.any { !estimator.known(it.id) }) return null
        val alcohol = doses.sumOf { dose ->
            dose.ml * (catalog.lineage(dose.id).firstNotNullOfOrNull { catalog[it]?.abv } ?: 0.0)
        }
        return estimator.estimate(method, ice, ml, alcohol)
    }

    fun estimatedPercent(catalog: Catalog): Int? = strength(catalog)?.percent

    fun strengthText(catalog: Catalog, words: L10n) =
        strength(catalog)?.text(words) ?: words.tr("酒精度待确认")

    /** Model a drink mixed in its serving glass. Keep layering instructions and dilution aligned with the result. */
    fun recordDraft(catalog: Catalog, words: L10n): RecipeEditorDraft {
        val empty = RecipeEditorDraft.create(words)
        val poured = recipe(empty.id, words.tr("我的版本"), catalog, words)
        return if (poured == null) empty.copy(glass = glass.glass, ice = ice, garnish = garnish, items = draftItems(catalog))
            else RecipeEditorDraft.from(poured, catalog, words).copy(name = "")
    }

    private fun draftItems(catalog: Catalog) = buildList {
        if (mint) add(EditableRecipeMeasure(ingredient = "mint", amount = mintLeaves.toString(), unit = AmountUnit.leaf))
        sugar?.let { add(EditableRecipeMeasure(ingredient = "sugar", amount = it.count.toString(), unit = it.unit)) }
        doses.forEach {
            val dashes = if (catalog[it.id]?.kind == IngredientKind.bitters) it.ml / .8 else 0.0
            if (dashes >= 1 && abs(dashes - round(dashes)) < 1e-6) {
                add(EditableRecipeMeasure(ingredient = it.id, amount = dashes.roundToInt().toString(), unit = AmountUnit.dash))
            } else add(EditableRecipeMeasure(ingredient = it.id, amount = it.ml.toString()))
        }
    }

    fun recipe(id: String, name: String, catalog: Catalog, words: L10n): Recipe? {
        if (!hasLiquid || !fits() || doses.any { catalog[it.id] == null }) return null
        val items = draftItems(catalog)
        val pigment = BarPigment.of(this, catalog)
        val steps = buildList {
            val edge = garnish.firstOrNull { it in rims }
            if (edge != null) add(words.label(edge))
            if (mint) add(words.tr("薄荷叶") + " × " + mintLeaves)
            if (sugar != null) add(words.tr(sugar.label) + " · " + sugar.quantity(words))
            val wet = sugar?.wetting(doses.map(Dose::id), pressed, catalog)?.size ?: 0
            fun step(dose: Dose) = words.ingredientName(catalog[dose.id]!!) + " · " + BarMeasure.text(dose.ml, words)
            for (index in 0 until wet) add(step(doses[index]))
            if (pressed) add(words.tr(if (sugar != null) "轻压杯底的糖。" else "轻压杯底的薄荷叶。"))
            if (iced && !shaken) add(words.tr("加冰"))
            for ((index, dose) in doses.withIndex()) {
                if (dose.id == layer && (layer == "cream" || layer == "grenadine")) continue
                if (index >= wet) add(step(dose))
                if (stirredThrough == index + 1) add(words.tr("轻轻搅一下。"))
                if (shakenThrough == index + 1) {
                    if (iced) add(words.tr("加冰"))
                    add(words.tr("先摇和，再滤入杯中。"))
                }
            }
            if (layer == "grenadine" || layer == "cream") layerInstruction(layer, words)?.let(::add)
            if (layer == "milk") add(words.tr("小心分层，别搅拌"))
            val final = garnish.filterNot { it in rims }
            if (final.isNotEmpty()) add(words.tr("用{0}装饰。", final.joinToString(words.listSeparator, transform = words::label)))
        }
        val mix = when {
            stirredThrough > 0 -> CoastMix("stir", stirredThrough)
            shakenThrough > 0 -> CoastMix("shake", shakenThrough)
            else -> null
        }
        return RecipeEditorDraft.create(words).copy(id = id, name = name, sourceNote = words.tr("海岸酒馆"),
            tagline = doses.joinToString(" · ") { words.ingredientName(catalog[it.id]!!).take(28) },
            items = items, method = method,
            ice = ice, glass = glass.glass, garnish = garnish,
            steps = steps.joinToString("\n"), look = pigment.look().copy(foam = shaken, garnishSides = garnishSides))
            .recipe(catalog, words)?.copy(coastMix = mix)
    }

    companion object {
        fun layerInstruction(layer: String?, words: L10n): String? = when (layer) {
            "grenadine" -> words.tr("最后沿杯壁缓缓倒入红石榴糖浆，不要搅拌。")
            "cream" -> words.tr("最后沿杯壁轻轻淋上奶油。") + " " + words.tr("小心分层，别搅拌")
            "milk" -> words.tr("小心分层，别搅拌")
            else -> null
        }
        const val MAX_DOSES = 12
        const val MAX_GARNISH = 3
        val coffees = setOf("coffee", "espresso", "coffee_liqueur")
        val rims = setOf(Garnish.saltRim, Garnish.sugarRim)
        val skewers = setOf(Garnish.olive, Garnish.onion, Garnish.candiedGinger)
        val decorations = listOf(Garnish.mint, Garnish.orangeSlice, Garnish.limeWedge, Garnish.limeWheel,
            Garnish.lemonWheel, Garnish.coffeeBeans, Garnish.cherry, Garnish.orangeTwist, Garnish.saltRim,
            Garnish.orangeWheel, Garnish.lemonWedge, Garnish.lemonTwist, Garnish.limeTwist, Garnish.grapefruitSlice,
            Garnish.grapefruitTwist, Garnish.olive, Garnish.onion, Garnish.berries, Garnish.sugarRim,
            Garnish.candiedGinger, Garnish.pineapple)
        internal val attachments = decorations.filterTo(mutableSetOf()) {
            it !in rims && it != Garnish.coffeeBeans && it !in skewers
        }
        private fun slot(item: Garnish) = when (item) {
            Garnish.orangeTwist, Garnish.lemonTwist, Garnish.limeTwist, Garnish.grapefruitTwist -> Garnish.orangeTwist
            Garnish.limeWedge, Garnish.lemonWedge -> Garnish.limeWedge
            Garnish.orangeSlice, Garnish.orangeWheel, Garnish.grapefruitSlice -> Garnish.orangeSlice
            Garnish.saltRim, Garnish.sugarRim -> Garnish.saltRim
            in skewers -> Garnish.olive
            else -> item
        }
        internal val floats = setOf("grenadine", "cream", "coffee_liqueur", "red_wine", "dark_rum")
        private val carbonation = setOf("sparkling_wine", "prosecco", "champagne", "beer", "hard_cider", "sparkling_rose", "sparkling_water")
        fun fizzy(id: String, catalog: Catalog) = catalog.lineage(id).any { it in carbonation || catalog[it]?.kind == IngredientKind.soda }
        private val liquids = setOf(IngredientKind.spirit, IngredientKind.tea, IngredientKind.soda, IngredientKind.wine,
            IngredientKind.juice, IngredientKind.liqueur, IngredientKind.syrup, IngredientKind.bitters, IngredientKind.dairy)
        private val notLiquids = setOf("ice_cream", "egg", "lemon_sorbet", "thai_tea_mix", "yogurt")
        private val otherLiquids = setOf("water", "egg_white", "bottled_water", "coffee", "espresso", "bottled_latte", "hot_sauce", "worcestershire_sauce", "soy_sauce", "pickle_brine", "orange_flower_water", "rose_water", "vanilla_extract", "coconut_water")
        fun accepts(ingredient: Ingredient) = ingredient.id in otherLiquids ||
            (ingredient.kind in liquids && ingredient.id !in notLiquids)

        fun single(ingredient: Ingredient): Double = when {
            ingredient.id in setOf("hot_sauce", "soy_sauce", "worcestershire_sauce") -> 1.0
            ingredient.kind == IngredientKind.bitters -> .8
            ingredient.kind == IngredientKind.syrup || ingredient.id in setOf("lemon_juice", "lime_juice", "cream", "egg_white") -> 15.0
            ingredient.kind in setOf(IngredientKind.tea, IngredientKind.soda, IngredientKind.juice) -> 60.0
            else -> 30.0
        }
    }
}

/** Optical approximation. All inputs are catalog colours and proportions, with no pH or safety prediction. */
data class BarPigment(
    val top: Int, val base: Int, val lowerFraction: Double, val fill: Double, val sparkling: Boolean, val opacity: Double,
    val crown: Double = 0.0,
) {
    val syrup get() = lowerFraction > 0.0 && base == grenadine

    fun look(): RecipeLookChoice {
        fun hex(rgb: Int) = "#" + rgb.toString(16).padStart(6, '0').uppercase()
        val layered = lowerFraction > 0
        return RecipeLookChoice(colors = if (layered) listOf(hex(base), hex(top)) else listOf(hex(top)),
            layerWeights = if (layered) listOf(lowerFraction, 1 - lowerFraction) else null,
            layered = layered, bubbles = sparkling, opacity = opacity, fill = fill.coerceIn(.05, .94),
            foamRise = crown * 16.0, straw = crown > .35)
    }
    companion object {
        private const val grenadine = 0xBC1F42
        private val strongerDyes = setOf("grenadine", "campari", "espresso", "coffee_liqueur")
        private val paleGold = setOf("pineapple_juice", "lemon_juice", "lime_juice", "lemon_lime_soda", "triple_sec", "grapefruit_juice")
        private val paleSpirits = setOf("soda_water", "tonic_water", "gin", "white_rum", "vodka")
        private val paper = intArrayOf(248, 235, 210)
        private val latte = intArrayOf(255, 194, 133)
        fun of(cup: BarCup, catalog: Catalog): BarPigment {
            val separated = cup.layer?.let(cup::amount) ?: 0.0
            val total = (cup.ml - separated).coerceAtLeast(.0001)
            val density = DoubleArray(3)
            // A little blue curaçao stains pale juice strongly. Leave the opaque and dark pigments alone.
            val blue = sqrt((cup.amount("blue_curacao") / total).coerceIn(0.0, 1.0))
            var milk = 0.0
            var haze = 0.0
            var sparkling = false
            for (pour in cup.doses) {
                if (pour.id == cup.layer) continue
                val ingredient = catalog[pour.id] ?: continue
                val rgb = ingredient.color.removePrefix("#").toIntOrNull(16) ?: 0xDCE8E4
                val part = (pour.ml / total).coerceIn(0.0, 1.0)
                val weight = when (pour.id) {
                    "blue_curacao" -> min(1.0, 1.35 * blue)
                    "jasmine_tea", "green_tea" -> part * 2.05
                    "chamomile" -> part * 1.36
                    in strongerDyes -> part * 1.72
                    "lemon_juice", "lime_juice" -> part * .48
                    in paleSpirits -> part * .27
                    else -> part
                }
                val factor = if (blue > 0 && pour.id in paleGold) weight * (1 - min(.82, 1.94 * blue)) else weight
                for (i in 0..2) density[i] -= ln(((rgb shr (16 - 8 * i) and 255) / 255.0).coerceAtLeast(.05)) * factor
                if (ingredient.kind == IngredientKind.dairy) milk += part
                if (ingredient.kind == IngredientKind.juice) haze += part
                if (BarCup.fizzy(ingredient.id, catalog)) sparkling = true
            }
            if (cup.purple) {
                val tea = cup.amount("pea_tea")
                val acid = cup.amount("lemon_juice") + cup.amount("lime_juice")
                val reacted = min(1.0, acid / max(3.0, tea * .17)) * (tea / total).pow(.65)
                density[0] -= reacted * .42
                density[1] += reacted * .55
                density[2] -= reacted * .085
            }
            // A light citrus wash appears only once the juice is poured onto the bruised herbs.
            if (cup.mint && cup.pressed && cup.has("lime_juice")) {
                val citrus = min(1.0, 6.0 * cup.amount("lime_juice") / total)
                density[0] += .122 * citrus
                density[1] += .065 * citrus
                density[2] += .52 * citrus
            }
            val opacity = min(.68, milk * 1.3)
            val scattered = if (cup.coffee) latte else paper
            var tint = 0
            for (i in 0..2) {
                val channel = 252 * exp(-density[i])
                tint = (tint shl 8) or (channel + (scattered[i] - channel) * opacity).roundToInt().coerceIn(10, 251)
            }
            val lower = when (cup.layer) {
                null -> 0.0
                "grenadine" -> (separated / cup.ml).pow(.62).coerceIn(.02, .95)
                else -> (1.0 - separated / cup.ml).coerceIn(.05, .97)
            }
            // A dry cube absorbs the first dashes. The colour remains in the cube until it disperses.
            val held = if (cup.sugar == null) 0.0 else min(2.5, cup.ml) * ((10 - cup.ml) / 7.5).coerceIn(0.0, 1.0)
            val ratio = (cup.ml - held) / cup.capacity
            // Water rises around the base of the packed ice before reaching the clearer upper part of the bowl.
            val displacement = when {
                !cup.iced -> 0.0
                cup.ice == Ice.crushed -> .92
                cup.ice == Ice.bigCube || cup.ice == Ice.sphere -> .48
                cup.glass == BarGlass.rocks || cup.glass == BarGlass.wine -> .52
                else -> .84
            }
            val full = (ratio + displacement * ratio * (1 - ratio) * (2 - ratio)).coerceIn(0.0, 1.0)
            val upper = when (val id = cup.layer) {
                null, "grenadine" -> tint
                "cream", "milk" -> 0xFFF2D7
                else -> catalog[id]?.color?.removePrefix("#")?.toIntOrNull(16) ?: tint
            }
            // A Ramos-style head needs aerated egg and cream before the carbonated pour.
            // Only the optical fill changes. Recipe volume and alcohol estimates use the measured doses.
            val aerated = if (cup.shaken && !cup.iced && cup.glass == BarGlass.highball) {
                val beaten = cup.doses.take(cup.shakenThrough)
                val white = beaten.firstOrNull { it.id == "egg_white" }?.ml ?: 0.0
                val cream = beaten.firstOrNull { it.id == "cream" }?.ml ?: 0.0
                val acid = beaten.sumOf { if (it.id == "lemon_juice" || it.id == "lime_juice") it.ml else 0.0 }
                if (white >= 15.0 && cream >= 25.0 && acid >= 10.0) 1.0 else 0.0
            } else 0.0
            val fizz = (cup.amount("soda_water") / 30.0).coerceIn(0.0, 1.0)
            val target = .76 + .15 * min(1.0, fizz / .45)
            val rise = aerated * ((fizz - .29) / .71).coerceIn(0.0, 1.0)
            val fill = full * .91 + max(0.0, target - full * .91) * aerated
            return BarPigment(upper,
                if (cup.layer == "grenadine") grenadine else tint, lower, fill,
                sparkling, (.56 + haze * .25 + milk * .7 + aerated * .18).coerceAtMost(1.0), rise)
        }
    }
}

/** Slower in a short band near the requested measure. A short tap always remains a full default measure. */
object BarMeasure {
    /** A free pour may fall between common bar fractions. Keep its actual amount on the card. */
    fun text(ml: Double, words: L10n): String = when {
        !words.ounces || ml > 0 && ml < .15 -> Serving.volumeReadout(ml, false, words)
        ml >= 7.5 && ml % 7.5 == 0.0 -> Serving.volumeReadout(ml, true, words)
        else -> Serving.number(round(ml / Serving.millilitresPerOunce * 100) / 100, words) + " oz"
    }

    fun amount(heldSeconds: Double, target: Double, room: Double): Double {
        if (target <= 0 || room <= 0 || !heldSeconds.isFinite() || !target.isFinite() || !room.isFinite()) return 0.0
        val rate = (target / .94).coerceIn(3.0, 65.0)
        val start = target * .85
        val near = start / rate
        val slow = .58
        val raw = when {
            heldSeconds < near -> heldSeconds.coerceAtLeast(0.0) * rate
            heldSeconds < near + slow -> start + target * .30 * ((heldSeconds - near) / slow)
            else -> target * 1.15 + (heldSeconds - near - slow) * max(rate, 18.0)
        }
        return min(raw, room)
    }
    fun release(ml: Double, target: Double, room: Double): Double {
        if (room <= 0 || ml <= 0) return 0.0
        if (abs(ml - target) <= max(.42, target * .12)) return min(target, room)
        return min(room, max(1.0, round(ml)))
    }
}
