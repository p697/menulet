package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable

/** One guest's invitation to finish a second glass by hand. This preview is never committed. */
@Serializable
data class BarTwist(val key: String, val line: String) {
    internal fun preview(cup: BarCup, catalog: Catalog): BarCup? = when (key) {
        "mint", "coffeeBeans", "limeWheel" -> cup.decorate(Garnish.valueOf(key))?.takeIf {
            it.garnish.size == cup.garnish.size + 1
        }
        "stir" -> cup.stir()
        "grenadine", "soda_water" -> catalog[key]?.takeIf(BarCup::accepts)?.let {
            val dose = BarCup.single(it)
            if (cup.has(key) || dose > cup.room) null else cup.pour(key, dose)
        }
        else -> null
    }
}

/** An open request. The tray suggests possibilities; only the three wishes constrain the result. */
@Serializable
data class BarLetter(
    val id: String, val guest: Int, val wish: String, val reply: String,
    val needs: List<BarNeed>, val tray: List<String>, val note: String = "", val request: String = "", val title: String = "",
    val twist: BarTwist? = null,
) {
    val invitation: String get() = request.ifBlank { wish }

    fun start(): BarRound {
        val vessel = when (id) {
            "petals" -> BarGlass.flute
            "horizon", "postmark" -> BarGlass.rocks
            "encore" -> BarGlass.coupe
            "indigo" -> BarGlass.nickAndNora
            else -> BarGlass.highball
        }
        return BarRound(cup = BarCup(vessel), letterID = id)
    }

    fun ready(cup: BarCup, catalog: Catalog): Boolean =
        cup.ml >= MIN_ML && needs.all { it.met(cup, catalog) }

    companion object {
        const val MIN_ML = 45.0

        // Try at most six letters on a served free cup, never on the animation clock.
        private val priority = listOf("mint", "coffeeBeans", "limeWheel", "stir", "grenadine", "soda_water")
        fun oneStepAway(letters: List<BarLetter>, cup: BarCup, catalog: Catalog, available: (BarLetter) -> Boolean): BarLetter? {
            if (cup.ml < MIN_ML) return null
            val candidates = letters.take(6)
            for (key in priority) {
                val visitor = candidates.firstOrNull { it.twist?.key == key } ?: continue
                if (!available(visitor) || visitor.needs.size != 3 || visitor.needs.count { it.met(cup, catalog) } != 2) continue
                val made = visitor.twist?.preview(cup, catalog) ?: continue
                if (visitor.ready(made, catalog)) return visitor
            }
            return null
        }

        /** Fixed editorial order; an old stamp without a saved glass can still receive a real reply. */
        fun willingGuest(letters: List<BarLetter>, cup: BarCup, catalog: Catalog, replies: Map<String, BarCup>): BarLetter? {
            if (cup.ml < MIN_ML) return null
            return letters.asSequence().take(6).firstOrNull { it.id !in replies && it.ready(cup, catalog) }
        }
    }
}

@Serializable
enum class BarNeed(val label: String, vararg val examples: String) {
    tea("茶香", "jasmine_tea", "pea_tea"),
    bubbles("气泡", "soda_water", "tonic_water"),
    zero("无酒精", "pea_tea", "soda_water", "lime_juice"),
    fruit("果汁", "orange_juice", "pineapple_juice"),
    layers("分层", "orange_juice", "grenadine"),
    ice("冰块", "ice"),
    coffee("咖啡", "coffee", "espresso", "coffee_liqueur"),
    shake("摇和", "espresso", "shake"),
    beans("咖啡豆", "coffeeBeans"),
    purple("紫色", "pea_tea", "lemon_juice"),
    mint("薄荷", "mint"),
    citrus("柑橘", "limeWheel", "lemon_juice", "orange_juice"),
    cream("奶香", "cream", "milk"),
    stir("搅拌", "coffee", "milk", "stir");

    fun met(cup: BarCup, catalog: Catalog): Boolean = when (this) {
        tea -> cup.doses.any { catalog[it.id]?.kind == IngredientKind.tea }
        bubbles -> cup.doses.any { BarCup.fizzy(it.id, catalog) }
        zero -> {
            val estimator = StrengthEstimator(catalog)
            cup.hasLiquid && cup.doses.all { estimator.known(it.id) && !catalog.containsAlcohol(it.id) }
        }
        fruit -> cup.doses.any { catalog[it.id]?.kind == IngredientKind.juice }
        layers -> cup.layered
        ice -> cup.iced
        coffee -> cup.coffee
        shake -> cup.doses.take(cup.shakenThrough).any { it.id in BarCup.coffees }
        beans -> Garnish.coffeeBeans in cup.garnish
        purple -> {
            val acid = cup.amount("lime_juice") + cup.amount("lemon_juice")
            if (cup.amount("pea_tea") < 30.0 || acid < 5.0) false else {
                val color = BarPigment.of(cup, catalog).top
                val green = color shr 8 and 255
                (color and 255) > green && (color shr 16 and 255) > green
            }
        }
        mint -> cup.mint || Garnish.mint in cup.garnish
        citrus -> cup.doses.any { it.id in citrusJuices } || cup.garnish.any { it in citrusGarnishes }
        cream -> cup.doses.any { it.id in dairy }
        stir -> cup.doses.take(cup.stirredThrough).let { before ->
            before.any { it.id in BarCup.coffees } && before.any { it.id in dairy }
        }
    }

    companion object {
        private val dairy = setOf("cream", "milk", "coconut_cream", "coconut_milk")
        private val citrusJuices = setOf("lemon_juice", "lime_juice", "orange_juice", "grapefruit_juice")
        private val citrusGarnishes = setOf(Garnish.lemonWheel, Garnish.lemonWedge, Garnish.lemonTwist,
            Garnish.limeWheel, Garnish.limeWedge, Garnish.limeTwist, Garnish.orangeWheel, Garnish.orangeTwist,
            Garnish.orangeSlice, Garnish.grapefruitSlice, Garnish.grapefruitTwist)
    }
}
