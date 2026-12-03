package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingMotion.Pose
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import kotlin.math.PI
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** Swift's `(particles:, scoop:)` tuple. */
internal data class MixingIceFrame(val particles: List<MixingMotion.Particle>, val scoop: Pose)

/**
 * Separate ice channels retain their addition event, scoop contact, flight and final vessel.
 * Chilling ice never silently becomes fresh serving ice; dumping deliberately transfers it.
 */
internal fun Choreography.iceParticles(shaker: Pose, glass: Pose, tilt: Double, focus: Double, shown: Double): MixingIceFrame {
    val iceIndices = storyboard.beats.indices.filter { storyboard.beats[it].action == Action.Ice }
    val currentIce = iceIndices.lastOrNull { storyboard.start(it) <= time } ?: iceIndices.firstOrNull()
    val firstIceTarget = iceIndices.firstOrNull()?.let { storyboard.target(storyboard.beats[it]) } ?: Destination.serving
    val scoopPhase = currentIce?.let { (time - storyboard.start(it)) / storyboard.beats[it].duration } ?: -1.0
    val scoopDestination = currentIce?.let { storyboard.target(storyboard.beats[it]) } ?: Destination.serving
    val scoopPose = scoop(scoopPhase, scoopDestination)
    val ice = mutableListOf<MixingMotion.Particle>()
    val shake = MixingShake(sealedPhase(Action.Shake))
    val servingLiquid = state.liquids.sumOf { it.serving }
    val servingTotal = max(1.0, storyboard.frame(storyboard.duration).liquids.sumOf { it.serving })
    val servingFill = min(1.0, servingLiquid / servingTotal)
    val crystals = MixingServingIce.crystals(storyboard.drink)
    for (destination in listOf(Destination.mixing, Destination.serving)) {
        val matches = iceIndices.filter { storyboard.target(storyboard.beats[it]) == destination }
        val iceIndex = matches.lastOrNull { storyboard.start(it) <= time } ?: matches.firstOrNull() ?: continue
        val isMixing = destination == Destination.mixing
        val iceParent = if (isMixing) shaker else glass
        val capacity = if (isMixing) 5 else (if (crystals.isEmpty()) 6 else crystals.size)
        val count = max(1, ceil(capacity * min(1.0, matches.fold(0.0) { sum, it -> sum + storyboard.beats[it].quantity })).toInt())
        val particles = (0 until count).map { i ->
            val crystal = if (!isMixing && i < crystals.size) crystals[i] else null
            var accumulated = 0.0
            val threshold = (i + 0.5) / capacity
            val event = matches.firstOrNull { index ->
                accumulated += storyboard.beats[index].quantity
                accumulated >= threshold
            } ?: iceIndex
            val icePhase = (time - storyboard.start(event)) / storyboard.beats[event].duration
            val release = MixingMotion.iceRelease(i, count)
            val flight = MixingStoryboard.unit(icePhase, release, release + 0.19)
            val settle = span(icePhase, release + 0.19, release + 0.29)
            var local: Pt
            if (isMixing) {
                local = Pt((i % 2) * 26.0 - 13, 29 - (i / 2) * 25.0 - tilt * 54)
                local = shake.ice(i, local, 23.0)
            } else if (crystal != null) {
                local = crystal.position(servingFill)
            } else {
                // Temporary chilling ice for recipes served without ice.
                local = Pt((i % 2) * 24.0 - 12, geometry.liquidBottom - 145 - (i / 2) * 25.0)
            }
            val circulates = destination == target(Action.Stir)
            val stir = MixingStirring(if (circulates) phase(Action.Stir) else -1.0)
            val radius = if (isMixing) 16.0 else (if (storyboard.drink.ice.isSinglePiece) 3.0
            else min(max(3.0, geometry.rim.rx * 0.48), max(2.0, geometry.rim.rx - (crystal?.size ?: 22.0) * 0.65 - 1)))
            val orbit = stir.offset(local.x, radius, i / 2)
            local = Pt(local.x + orbit.x, local.y + orbit.y)
            var landed = iceParent.point(local)
            landed = Pt(landed.x, landed.y - sin(settle * PI) * 5)
            val sourcePose = scoop(min(icePhase, release), destination)
            val load = span(icePhase, 0.08, 0.25)
            val sliding = span(icePhase, release - 0.10, release)
            val pocket = Pt((i % 3) * 14.0 - 15, -9 - (i % 2) * 10.0)
            val mouth = MixingMotion.scoopMouth
            val onScoop = sourcePose.point(Pt(pocket.x + (mouth.x - pocket.x) * sliding, pocket.y + (mouth.y - pocket.y) * sliding))
            val home = MixingStage.iceInBucket(i)
            val source = Pt(home.x + (onScoop.x - home.x) * load, home.y + (onScoop.y - home.y) * load)
            val path = flight * flight
            val carriedScale = 0.70 + (sourcePose.scale * 0.8 - 0.70) * load
            val pose = Pose(
                source.x + (landed.x - source.x) * path, source.y + (landed.y - source.y) * path,
                rotation = (crystal?.angle ?: (i * 21 - 8).toDouble()) + sourcePose.rotation * load * (1 - ease(flight)) +
                    iceParent.rotation * ease(flight) + sin(flight * PI) * 45 + orbit.turn * ease(flight),
                scale = carriedScale + (iceParent.scale * (1 + orbit.depth * 0.045) - carriedScale) * ease(flight),
                opacity = (if (icePhase < 0 && destination != firstIceTarget) 0.0 else 1.0) *
                    (if (isMixing)
                        (1 - shown * 0.8) * (1 - focus * (if (flight < 1) 1 else 0)) * (1 - span(phase(Action.DiscardIce), 0.0, 1.0))
                    else (1 - focus)),
            )
            MixingMotion.Particle(
                i + (if (isMixing) 0 else 100), pose,
                crystal?.size ?: (if (isMixing) 23.0 else 22.0),
                flight >= 1, target = if (isMixing) "shaker" else "glass", introducedAt = event,
            )
        }

        ice += particles
    }

    val dumpPhase = phase(Action.Dump)
    if (storyboard.vessel(time) != Vessel.blender && dumpPhase > 0) {
        for (i in ice.indices) {
            if (ice[i].target != "shaker") continue
            val release = 0.42 + (i % 5) * 0.055
            val travel = span(dumpPhase, release, release + 0.22)
            val source = shaker.point(mixingOutlet)
            val end = glass.point(Pt((i % 2) * 21.0 - 10, geometry.liquidBottom - 146 - (i / 2) * 20.0))
            if (dumpPhase >= release) {
                ice[i] = ice[i].copy(
                    pose = blend(
                        Pose(source.x, source.y, rotation = shaker.rotation, scale = shaker.scale),
                        Pose(end.x, end.y, rotation = (i * 21).toDouble(), scale = glass.scale), travel,
                    ),
                    target = if (travel >= 1) "glass" else "air",
                )
            }
        }
    }
    if (storyboard.vessel(time) == Vessel.blender) {
        for (i in ice.indices) {
            if (ice[i].target != "shaker") continue
            val addition = ice[i].introducedAt ?: continue
            val process = storyboard.beats.indices.firstOrNull { it > addition && storyboard.beats[it].action == Action.Blend }
                ?: continue
            val progress = (time - storyboard.start(process)) / storyboard.beats[process].duration
            val pose = ice[i].pose
            ice[i] = ice[i].copy(pose = pose.copy(opacity = pose.opacity * (1 - span(progress, 0.15, 0.8))))
        }
    }
    return MixingIceFrame(ice, scoopPose)
}

/**
 * The scoop is behind the bucket rim only while dipping or parking. After lifting out it
 * travels in front of the back-bar bucket, including when pouring into a glass on the left.
 */
internal fun MixingStoryboard.scoopIsBehindBucket(time: Double): Boolean {
    val additions = beats.indices.filter { beats[it].action == Action.Ice }
    val event = additions.lastOrNull { start(it) <= time } ?: additions.firstOrNull() ?: return false
    val phase = (time - start(event)) / beats[event].duration
    return phase < MixingMotion.scoopClearsBucket || phase > MixingMotion.scoopReturnsToBucket
}
