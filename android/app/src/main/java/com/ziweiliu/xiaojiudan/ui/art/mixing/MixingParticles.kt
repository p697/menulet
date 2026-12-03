package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.core.VesselShape
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingMotion.Pose
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * Ingredient particles belong to an addition event, rather than only to an ingredient.
 * A second spoonful remains visible even after the first spoonful has dissolved.
 */
internal fun Choreography.solidParticles(shaker: Pose, glass: Pose, focus: Double): List<MixingMotion.Particle> {
    val particles = mutableListOf<MixingMotion.Particle>()
    val state = storyboard.frame(time)
    val servingTotal = max(1.0, storyboard.frame(storyboard.duration).liquids.sumOf { it.serving })
    val surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * storyboard.drink.look.fill *
        min(1.0, state.liquids.sumOf { it.serving } / servingTotal)
    for ((event, beat) in storyboard.beats.withIndex()) {
        val ingredient = (beat.action as? Action.Add)?.index ?: continue
        val p = (time - storyboard.start(event)) / beat.duration
        val destination = storyboard.target(beat)
        val parent = if (destination == Destination.mixing) shaker else glass
        val item = storyboard.ingredients[ingredient]
        val isLeaf = item.vessel == VesselShape.leaf
        val granular = item.identity in listOf("sugar", "brown_sugar", "vanilla_sugar", "salt", "instant_coffee")
        val floatingDessert = item.identity in listOf("vanilla_ice_cream", "ice_cream", "lemon_sorbet")
        val home = bottleHome(ingredient)
        // Visual samples, not a second calculation of recipe quantities.
        val count = min(12, max(1, ceil((item.pieceCount ?: (if (isLeaf) 5 else 3)) * beat.quantity).toInt()))
        val previous = storyboard.beats.take(event).any { it.action == Action.Add(ingredient) }
        val bottomY = if (destination == Destination.mixing) 40.0 else geometry.liquidBottom - 134
        val rimY = if (destination == Destination.mixing) MixingVesselGeometry(storyboard.vessel(time)).mouthY
        else geometry.rim.center.y - 134
        val liquid = if (destination == Destination.mixing) state.liquids.sumOf { it.mixing } else state.liquids.sumOf { it.serving }
        val ice = if (destination == Destination.mixing) state.mixingIce else state.servingIce
        val stir = MixingStirring(if (destination == target(Action.Stir)) phase(Action.Stir) else -1.0)
        val muddled = if (destination == target(Action.Muddle)) span(phase(Action.Muddle), 0.25, 0.85) else 0.0
        for (part in 0 until count) {
            val size = if (granular) 5.0 else (if (isLeaf) 7.0 else 9.0)
            val delay = part.toDouble() / max(1, count - 1) * 0.16
            val approach = span(p, 0.10 + delay, 0.36 + delay)
            val fall = span(p, 0.36 + delay, 0.80 + delay)
            val column = (part % 3).toDouble() - 1
            val row = (part / 3).toDouble()
            var y = bottomY - size - 2 - row * (if (granular) 2 else 4)
            // Leaves loosen into the lower drink after stirring, constrained by crushed ice.
            if (isLeaf) {
                y -= min(18.0, liquid * 0.17) * (1 - ice * 0.55) * span(phase(Action.Stir), 0.18, 0.85)
                y += muddled * 2
            }
            if (floatingDessert && destination == Destination.serving) y = min(y, surface - 134 + 5)
            val orbit = stir.offset(column * 9, if (granular) 3.0 else 9.0, part / 3)
            var x = column * (if (granular) 6 else 9) + sin(part * 2.1) * 2 + orbit.x
            y += orbit.y * 0.5
            if (destination == Destination.serving) {
                geometry.width(y + 134)?.let { width ->
                    val margin = size * 0.75 + 1
                    x = min(width.second - 50 - margin, max(width.first - 50 + margin, x))
                }
            }
            val mouth = parent.point(Pt(column * 5, rimY - size - 3))
            val end = parent.point(Pt(x, y))
            val source = Pose(home.x + column * 8, MixingStage.shelf - 6 - row * 7, rotation = (part * 23).toDouble(),
                scale = 0.8, opacity = home.opacity)
            val carried = blend(source, Pose(mouth.x, mouth.y, rotation = (part * 17).toDouble(), scale = parent.scale), approach, arc = 16.0)
            var moved = blend(carried, Pose(end.x, end.y, rotation = (part * 47 - 32) + parent.rotation + orbit.turn,
                scale = parent.scale * (1 - muddled * (if (isLeaf) 0.14 else 0.0))), fall)
            moved = moved.copy(opacity = moved.opacity * (1 - focus) * (if (previous) span(p, 0.0, 0.10) else 1.0))
            var particleTarget = if (destination == Destination.mixing) "shaker" else "glass"
            // Clip only the part already inside the vessel; the mouth is crossed before settlement.
            var landed = p >= 1 || (fall > 0 && moved.y >= parent.point(Pt(0.0, rimY + size)).y)
            if (destination == Destination.mixing) {
                moved = moved.copy(opacity = moved.opacity * (1 - state.presented * 0.8))
                val pouring = storyboard.beats.indices.firstOrNull {
                    it > event && (storyboard.beats[it].action == Action.Strain || storyboard.beats[it].action == Action.Dump)
                }
                if (pouring != null) {
                    val progress = (time - storyboard.start(pouring)) / storyboard.beats[pouring].duration
                    if (storyboard.beats[pouring].action == Action.Dump && storyboard.vessel(time) != Vessel.blender) {
                        val release = 0.40 + part.toDouble() / max(1, count - 1) * 0.24
                        val amount = span(progress, release, release + 0.25)
                        if (progress >= release) {
                            val lip = shaker.point(MixingVesselGeometry(storyboard.vessel(time)).outlet)
                            val landingY = geometry.liquidBottom - size - 3 - row * 4
                            val width = geometry.width(landingY)
                            val halfWidth = max(0.0, min(width?.let { (it.second - it.first) / 2 - size } ?: 10.0, 12.0))
                            val bottom = glass.point(Pt(column * halfWidth, landingY - 134))
                            moved = blend(
                                Pose(lip.x, lip.y, rotation = shaker.rotation, scale = shaker.scale),
                                Pose(bottom.x, bottom.y, rotation = (part * 37).toDouble(), scale = glass.scale), amount,
                            )
                            particleTarget = if (amount >= 1) "glass" else "air"
                            landed = amount >= 1
                        }
                    } else {
                        moved = moved.copy(opacity = moved.opacity * (1 - span(progress, 0.85, 1.0) * 0.5))
                    }
                }
                val transfer = storyboard.beats.indices.firstOrNull { index ->
                    index > event && storyboard.beats[index].action is Action.Decant
                }
                if (transfer != null) {
                    val progress = (time - storyboard.start(transfer)) / storyboard.beats[transfer].duration
                    moved = moved.copy(opacity = moved.opacity * (1 - span(progress, 0.73, 0.93)))
                }
            }
            particles += MixingMotion.Particle(
                event * 100 + part, moved, size, landed,
                target = particleTarget, ingredient = ingredient, introducedAt = event,
            )
        }
    }
    return particles
}
