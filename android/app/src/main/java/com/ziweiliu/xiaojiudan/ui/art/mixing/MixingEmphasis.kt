package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import kotlin.math.max
import kotlin.math.min

internal class MixingEmphasis(val board: MixingStoryboard, time: Double) {
    val frame: MixingStoryboard.Frame = board.frame(time)
    val blend: Double = ease((time - board.start(frame.beat)) / 0.48)

    fun ingredient(i: Int): Double {
        val current = if (board.beats[frame.beat].action.ingredient == i) 1.0 else 0.0
        val previous = if (frame.beat > 0 && board.beats[frame.beat - 1].action.ingredient == i) 1.0 else 0.0
        return previous + (current - previous) * blend
    }

    private fun foreground(key: String, beat: Int): Double {
        val b = board.beats[beat]
        val target = if (board.target(b) == Destination.mixing) "shaker" else (if (board.target(b) == Destination.sidecar) "sidecar" else "glass")
        if (b.action == Action.Prepare) return 1.0
        if (b.action.ingredient != null) {
            val i = b.action.ingredient
            if (key == "spoon" && b.technique == Technique.alongSpoon) return 1.0
            if (key == "bottle.$i" || key == "rack.$i" || key == "jigger" || key == target) return 1.0
        }
        fun of(vararg keys: String) = if (key in keys) 1.0 else 0.0
        return when (b.action) {
            Action.Ice -> of("scoop", "ice.bucket", target)
            Action.Seal, Action.Shake, Action.Unseal -> of("shaker", "lid")
            Action.FitStrainer, Action.Strain -> of("shaker", "strainer", "glass", "fineStrainer")
            Action.Stir -> of("spoon", target)
            is Action.Float -> of("spoon", target)
            Action.Muddle -> of("muddler", target)
            Action.Blend, Action.Heat, Action.Whisk -> of("shaker", "appliance", "blender.lid", "whisk")
            Action.Roll, Action.Dump, is Action.Decant, Action.ReturnToMixing -> of("shaker", "receiver", "decant.receiver", "glass", "strainer")
            is Action.Rinse, Action.Rim, Action.Chill, Action.DiscardIce, is Action.Prep -> of(target, "rinseBowl", "spoon", "straw")
            Action.Garnish, Action.Serve -> if (key == "glass" || key.startsWith("garnish.")) 1.0 else 0.0
            else -> 0.0
        }
    }

    fun opacity(key: String): Double {
        val now = foreground(key, frame.beat)
        val before = foreground(key, max(0, frame.beat - 1))
        return 0.64 + 0.36 * (before + (now - before) * blend)
    }

    companion object {
        fun ease(value: Double): Double { val p = min(1.0, max(0.0, value)); return p * p * (3 - 2 * p) }
    }
}
