package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingMotion.Pose
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/**
 * Tool ownership crosses recipe-step boundaries, but not a vessel change or a reloading action.
 * These rules use the score rather than playback history, so scrubbing and excerpts agree.
 */
internal object MixingToolContinuity {
    enum class Tool { spoon, muddler, whisk, jigger }

    fun uses(tool: Tool, beat: MixingStoryboard.Beat): Boolean {
        when (tool) {
            Tool.spoon -> {
                if (beat.action == Action.Stir || beat.technique == Technique.alongSpoon) return true
                if (beat.action is Action.Float) return true
            }
            Tool.muddler -> return beat.action == Action.Muddle
            Tool.whisk -> return beat.action == Action.Whisk
            Tool.jigger -> if ((beat.action as? Action.Pour)?.measured == true) return true
        }
        return false
    }

    fun connects(tool: Tool, board: MixingStoryboard, from: Int, to: Int): Boolean {
        if (!(to == from + 1 && from in board.beats.indices && to in board.beats.indices)) return false
        val a = board.beats[from]
        val b = board.beats[to]
        return uses(tool, a) && uses(tool, b) && board.target(a) == board.target(b)
    }

    // Finish the actual work before handing off; start the next stroke only after taking over.
    fun departure(beat: MixingStoryboard.Beat): Double = when (beat.action) {
        Action.Stir, Action.Muddle -> 0.86
        Action.Whisk -> 0.84
        else -> 0.80
    }

    fun arrival(beat: MixingStoryboard.Beat): Double =
        if (beat.action == Action.Stir || beat.action == Action.Whisk) 0.18 else 0.22
}

/**
 * Only the first action takes a tool from storage and only the last puts it back.
 * Between uses, one continuous clock spans the outgoing and incoming beat.
 */
internal fun Choreography.workingTool(tool: MixingToolContinuity.Tool, rest: Pose, glass: Pose, shaker: Pose): Pose {
    val index = state.beat
    val beat = storyboard.beats[index]
    val p = state.progress
    if (!MixingToolContinuity.uses(tool, beat)) return rest
    val incoming = MixingToolContinuity.connects(tool, storyboard, index - 1, index)
    val outgoing = MixingToolContinuity.connects(tool, storyboard, index, index + 1)
    fun bridge(from: Int, to: Int): Pose {
        val leave = MixingToolContinuity.departure(storyboard.beats[from])
        val enter = MixingToolContinuity.arrival(storyboard.beats[to])
        val a = toolPlacement(from, leave, glass, shaker).second
        val b = toolPlacement(to, enter, glass, shaker).second
        val start = storyboard.start(from) + storyboard.beats[from].duration * leave
        val end = storyboard.start(to) + storyboard.beats[to].duration * enter
        return blend(a, b, MixingMotionCurve.progress(time, start, end))
    }
    if (incoming && p < MixingToolContinuity.arrival(beat)) return bridge(index - 1, index)
    if (outgoing && p > MixingToolContinuity.departure(beat)) return bridge(index, index + 1)
    val (above, inside) = toolPlacement(index, p, glass, shaker)
    var pose = inside
    if (!incoming) {
        pose = blend(rest, above, span(p, 0.0, 0.12), arc = 20.0)
        pose = blend(pose, inside, span(p, 0.12, 0.22))
    }
    if (!outgoing) {
        pose = blend(pose, above, span(p, 0.80, 0.89))
        pose = blend(pose, rest, span(p, 0.89, 1.0), arc = 20.0)
    }
    return pose
}

/** Swift's `(above:, inside:)` tuple. */
private fun Choreography.toolPlacement(index: Int, p: Double, glass: Pose, shaker: Pose): Pair<Pose, Pose> {
    val beat = storyboard.beats[index]
    val mixing = storyboard.target(beat) == Destination.mixing
    val parent = if (mixing) shaker else glass
    val mouthY = MixingVesselGeometry(storyboard.vessel(time)).mouthY
    val rim = if (mixing) shaker.point(Pt(0.0, mouthY))
    else glass.point(Pt(geometry.rim.center.x - 50, geometry.rim.center.y - 134))
    when (beat.action) {
        Action.Stir -> {
            val circulation = MixingStirring(p)
            val angle = circulation.angle
            val activity = circulation.activity
            val lifting = storyboard.beats.any { it.action == Action.Muddle }
            val bottom = if (mixing) shaker.point(Pt(0.0, 32.0)) else glass.point(Pt(0.0, -27.0))
            return Pose(parent.x, rim.y - 24) to Pose(
                parent.x + (if (lifting) 5 else 13) * sin(angle) * activity,
                bottom.y + (if (lifting) -15 * (1 - cos(angle)) else 4 * cos(angle)) * activity,
                rotation = (if (lifting) 3 else 6) * sin(angle) * activity,
            )
        }
        Action.Muddle -> {
            val pressing = span(p, 0.18, 0.27) * (1 - span(p, 0.74, 0.84))
            val press = (1 - cos(span(p, 0.22, 0.79) * Math.PI * 6)) * 0.5 * pressing
            val bottom = if (mixing) shaker.point(Pt(0.0, 42.0))
            else glass.point(Pt(0.0, geometry.liquidBottom - 141))
            return Pose(parent.x, rim.y - 25) to Pose(bottom.x, bottom.y - 10 * (1 - press))
        }
        Action.Whisk -> {
            val seconds = storyboard.start(index) + storyboard.beats[index].duration * p
            val activity = span(p, 0.18, 0.25) * (1 - span(p, 0.76, 0.84))
            return Pose(251.0, rim.y - 18) to Pose(
                251 + sin(seconds * 19) * 8 * activity,
                310 + cos(seconds * 19) * 3 * activity, rotation = sin(seconds * 19) * 8 * activity,
            )
        }
        else -> { // Spoon-guided pours and floating share the same through-the-mouth entry.
            val frame = if (index == state.beat && p == state.progress) state
            else storyboard.frame(storyboard.start(index) + storyboard.beats[index].duration * p)
            val surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) *
                storyboard.drink.look.fill * min(1.0, frame.liquids.sumOf { it.serving } /
                    kotlin.math.max(1.0, storyboard.ingredients.sumOf { it.millilitres }))
            val contact = glass.point(Pt(
                geometry.rim.rx * 0.25,
                (if (beat.technique == Technique.alongSpoon) geometry.liquidBottom - 12 else surface - 2) - 134,
            ))
            return Pose(rim.x, rim.y - 14, rotation = -4.0, scale = 0.88) to
                Pose(contact.x, contact.y, rotation = -4.0, scale = 0.88)
        }
    }
}
