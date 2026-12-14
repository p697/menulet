package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** A customer's written request is also the set of ingredients to put within easy reach. */
@Serializable
data class BarOrder(
    val id: String, val guest: Int, val name: String, val glass: BarGlass, val ice: Ice,
    val wish: String, val reply: String, val start: BarStep? = null, val steps: List<BarStep>,
    val requiresLayer: Boolean? = null,
    val trial: Boolean = false,
) {
    fun opening(): BarCup {
        val empty = BarCup(glass, if (start == null) Ice.none else ice)
        return if (start == null) empty else checkNotNull(empty.pour(start.key, start.ml))
    }

    fun measure(id: String): Double? = start?.takeIf { it.key == id }?.ml ?: steps.find { it.key == id }?.ml

    /**
     * A tap is a comfortable serve, not a precision test. A wrong pour never corrupts the recipe or starts over.
     * Compare ingredients in the cup, not a stale cursor, so undo/manual edits always reveal the right next move.
     */
    fun check(cup: BarCup): BarCheck {
        val targets = listOfNotNull(start) + steps
        var completed = 0
        var next: BarStep? = null
        var issue: BarIssue? = null
        val pouredBeforeMixing = mutableSetOf<String>()
        val lastPour = targets.indexOfLast { it.isPour }
        var unfinishedBase = false
        var afterMix: String? = null
        var iceBeforePress = false
        for ((index, step) in targets.withIndex()) {
            val problem = when {
                step.isPour -> {
                    pouredBeforeMixing += step.key
                    val amount = cup.amount(step.key)
                    val error = abs(amount - step.ml)
                    when {
                        amount > 0 && error <= tolerance(step.ml) -> null
                        amount > step.ml -> BarIssue.TooMuch
                        else -> BarIssue.Missing
                    }
                }
                step.garnish != null -> BarIssue.Missing.takeUnless { step.garnish in cup.garnish }
                step.sugar != null -> BarIssue.Missing.takeUnless { step.sugar == cup.sugar }
                step.key == "mintLeaves" -> BarIssue.Missing.takeUnless { cup.mint }
                step.key == "muddle" -> BarIssue.Missing.takeUnless { cup.pressed }
                step.key == "stir" -> BarIssue.Missing.takeUnless {
                    cup.doses.take(cup.stirredThrough).map { it.id }.containsAll(pouredBeforeMixing)
                }
                step.key == "shake" -> BarIssue.Missing.takeUnless {
                    cup.doses.take(cup.shakenThrough).map { it.id }.containsAll(pouredBeforeMixing)
                }
                else -> BarIssue.Missing.takeUnless { cup.ice == ice }
            }
            if (problem == null) {
                if (step != start) completed++
            } else {
                if (next == null) {
                    next = step
                    issue = problem
                }
                if (index < lastPour && (step.isPour || step.key == "shake" || step.key == "stir")) unfinishedBase = true
                if (cup.iced && (step.sugar != null || step.key == "muddle")) iceBeforePress = true
            }
            if (step.key == "shake" || step.key == "stir") {
                // A top-up added early must not enter the shaker. An already mixed-in top-up
                // can still be lifted out without discarding the base or changing its quantities.
                val mixed = if (step.key == "shake") cup.shakenThrough else cup.stirredThrough
                afterMix = targets.drop(index + 1).firstOrNull { late ->
                    late.isPour && cup.doses.indexOfFirst { it.id == late.key } in
                        0 until (if (problem != null) cup.doses.size else mixed)
                }?.key
            }
        }
        val extra = cup.doses.firstOrNull { dose -> targets.none { it.key == dose.id } }
        val cap = targets.getOrNull(lastPour)?.key
        val layered = requiresLayer ?: ((cap == "grenadine" || cap == "cream") &&
            targets.drop(lastPour + 1).none { it.key == "shake" || it.key == "stir" })
        val excess = targets.firstOrNull { it.isPour && cup.amount(it.key) - it.ml > tolerance(it.ml) }
        // Trials and their stamp use the same completion test. Optional extras are still
        // allowed in a guest's glass, or the user can serve an experiment as their own version.
        val decoration = if (trial) cup.garnish.firstOrNull { g -> targets.none { it.garnish == g } }?.name
            ?: "mintLeaves".takeIf { cup.mint && targets.none { it.key == "mintLeaves" } }
            ?: cup.sugar?.key?.takeIf { targets.none { it.sugar != null } } else null
        val correction = when {
            glass != cup.glass -> BarIssue.Glass
            extra != null -> BarIssue.Extra
            excess != null -> BarIssue.TooMuch
            iceBeforePress -> BarIssue.Sequence
            (start != null || trial && cup.iced) && ice != cup.ice -> BarIssue.Ice
            decoration != null -> BarIssue.Extra
            layered && cap != null && cup.has(cap) && (cup.layer != cap || unfinishedBase) -> BarIssue.Layers
            afterMix != null -> BarIssue.Sequence
            else -> issue
        }
        val ingredient = when (correction) {
            BarIssue.Extra -> extra?.id
            BarIssue.TooMuch -> excess?.key
            BarIssue.Sequence -> if (iceBeforePress) "ice" else afterMix
            BarIssue.Layers -> cap
            else -> null
        }
        // A disrupted layer or a wrong glass can invalidate a recipe even if all quantities match.
        if (correction != null && completed == steps.size && completed > 0) completed--
        return BarCheck(next, correction, ingredient, completed, decoration)
    }

    companion object {
        fun tolerance(ml: Double) = min(ml * .4, max(2.0, ml * .18))
    }
}

@Serializable data class BarStep(val key: String, val ml: Double = 0.0, val sugar: BarSugar? = null) {
    val isPour: Boolean get() = ml > 0
    val garnish: Garnish? get() = if (isPour) null else Garnish.entries.firstOrNull { it.name == key }
}

enum class BarIssue { Missing, TooMuch, Extra, Glass, Ice, Layers, Sequence }
data class BarCheck(val next: BarStep?, val issue: BarIssue?, val correctionID: String?, val completed: Int,
    val extraDecoration: String? = null) {
    val ready: Boolean get() = next == null && issue == null
    val recommended: BarStep? get() = next?.takeIf { issue == BarIssue.Missing }
    val setAside: String? get() = correctionID?.takeIf { issue == BarIssue.Layers || issue == BarIssue.Sequence }
    fun withoutBlocker(cup: BarCup): BarCup? = when (val key = setAside) {
        null -> null
        "ice" -> cup.ice(Ice.none)
        else -> cup.set(key, 0.0)
    }
}

@Serializable data class BarRound(
    val orderID: String? = null, val cup: BarCup = BarCup(), val blind: Boolean = false, val byHand: Boolean = false,
    val letterID: String? = null, val trialID: String? = null, val guided: Boolean = false,
) {
    fun awards(order: BarOrder?): Int {
        if (order == null || order.id != orderID || !order.check(cup).ready) return 0
        return SERVED or (if (byHand) MEASURED else 0) or (if (blind) MEMORY else 0)
    }
    fun order(orders: List<BarOrder>) = orders.firstOrNull { it.id == orderID }

    /** Existing entries are topped up, capped at the remaining room. Never dispense a negative amount. */
    fun target(ingredient: Ingredient, order: BarOrder?): Double {
        val remaining = if (blind) 0.0 else (order?.measure(ingredient.id) ?: 0.0) - cup.amount(ingredient.id)
        return min(if (remaining > .01) remaining else BarCup.single(ingredient), cup.room)
    }
    companion object {
        const val SERVED = 1
        const val MEASURED = 2
        const val MEMORY = 4
        fun start(order: BarOrder, blind: Boolean = false) = BarRound(order.id, order.opening(), blind)
    }
}
