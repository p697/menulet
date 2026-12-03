package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingMotion.Pose

/**
 * A real vessel hand-off: the old pot pours through a sieve, leaves the counter, and the
 * receiving jar settles onto its motor. The two silhouettes never morph into one another.
 */
internal class MixingVesselTransfer private constructor(
    val destination: Vessel,
    val source: Pose,
    val receiver: Pose,
    val filter: Pose,
    val poured: Double,
    val replacement: Double,
    val streams: List<MixingMotion.Stream>,
) {
    companion object {
        /** Swift's failable `init?(storyboard:time:)`: null outside a decant beat. */
        operator fun invoke(storyboard: MixingStoryboard, time: Double): MixingVesselTransfer? {
            val frame = storyboard.frame(time)
            val destination = (storyboard.beats[frame.beat].action as? MixingStoryboard.Action.Decant)?.vessel ?: return null
            val p = frame.progress
            fun span(a: Double, b: Double): Double = MixingStoryboard.ease(MixingStoryboard.unit(p, a, b))
            fun blend(a: Pose, b: Pose, t: Double): Pose = Pose(
                a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, rotation = a.rotation + (b.rotation - a.rotation) * t,
                scale = a.scale + (b.scale - a.scale) * t, opacity = a.opacity + (b.opacity - a.opacity) * t,
            )
            val vessel = storyboard.vessel(time)
            val outlet = MixingVesselGeometry(vessel).outlet
            val offset = Pose(0.0, 0.0, rotation = -108.0).point(outlet)
            val tipped = Pose(150 - offset.x, 184 - offset.y, rotation = -108.0)
            val raised = blend(MixingStage.workingVessel, tipped, span(0.12, 0.30))
            val source = blend(raised, Pose(450.0, 270.0, opacity = 0.0), span(0.73, 0.93))
            val entering = blend(Pose(150.0, 420.0, opacity = 0.0), Pose(150.0, 304.0), span(0.0, 0.12))
            val receiver = blend(entering, MixingStage.workingVessel, span(0.83, 1.0))
            val filter = Pose(150.0, 201.0, scale = 0.85, opacity = span(0.10, 0.24) * (1 - span(0.71, 0.83)))
            val poured = span(0.32, 0.70)
            val replacement = span(0.83, 1.0)
            val strength = MixingStoryboard.ease(MixingStoryboard.unit(p, 0.32, 0.37)) *
                (1 - MixingStoryboard.ease(MixingStoryboard.unit(p, 0.65, 0.70)))
            val duration = storyboard.beats[frame.beat].duration
            val streams = if (strength > 0) listOf(
                MixingMotion.Stream(
                    "shaker", "fineStrainer", source.point(outlet), filter.point(),
                    null, strength, elapsed = (p - 0.32) * duration, duration = 0.38 * duration,
                ),
                MixingMotion.Stream(
                    "fineStrainer", "decant.receiver", filter.point(Pt(0.0, 15.0)), receiver.point(Pt(0.0, -75.0)),
                    null, strength * 0.8, elapsed = (p - 0.32) * duration, duration = 0.38 * duration,
                ),
            ) else emptyList()
            return MixingVesselTransfer(destination, source, receiver, filter, poured, replacement, streams)
        }
    }
}
