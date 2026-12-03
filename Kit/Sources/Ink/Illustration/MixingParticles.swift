import Catalog
import CoreGraphics
import Foundation

/// Ingredient particles belong to an addition event, rather than only to an ingredient.
/// A second spoonful remains visible even after the first spoonful has dissolved.
extension Choreography {
    func solidParticles(shaker: Pose, glass: Pose, focus: Double) -> [MixingMotion.Particle] {
        var particles: [MixingMotion.Particle] = []
        let state = storyboard.frame(at: time)
        let servingTotal = max(1, storyboard.frame(at: storyboard.duration).liquids.reduce(0) { $0 + $1.serving })
        let surface =
            geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * storyboard.drink.look.fill
            * min(1, state.liquids.reduce(0) { $0 + $1.serving } / servingTotal)
        for (event, beat) in storyboard.beats.enumerated() {
            guard case .add(let ingredient) = beat.action else { continue }
            let p = (time - storyboard.start(of: event)) / beat.duration
            let destination = storyboard.target(for: beat)
            let parent = destination == .mixing ? shaker : glass
            let item = storyboard.ingredients[ingredient]
            let isLeaf = item.vessel == .leaf
            let granular = ["sugar", "brown_sugar", "vanilla_sugar", "salt", "instant_coffee"].contains(item.identity)
            let floatingDessert = ["vanilla_ice_cream", "ice_cream", "lemon_sorbet"].contains(item.identity)
            let home = bottleHome(ingredient)
            // Visual samples, not a second calculation of recipe quantities.
            let count = min(12, max(1, Int(ceil(Double(item.pieceCount ?? (isLeaf ? 5 : 3)) * beat.quantity))))
            let previous = storyboard.beats[..<event].contains { $0.action == .add(ingredient) }
            let bottomY = destination == .mixing ? 40 : geometry.liquidBottom - 134
            let rimY = destination == .mixing
                ? MixingVesselGeometry(vessel: storyboard.vessel(at: time)).mouthY : geometry.rim.center.y - 134
            let liquid = destination == .mixing ? state.liquids.reduce(0) { $0 + $1.mixing }
                : state.liquids.reduce(0) { $0 + $1.serving }
            let ice = destination == .mixing ? state.mixingIce : state.servingIce
            let stir = MixingStirring(phase: destination == target(.stir) ? phase(.stir) : -1)
            let muddled = destination == target(.muddle) ? span(phase(.muddle), 0.25, 0.85) : 0
            for part in 0..<count {
                let size = granular ? 5.0 : (isLeaf ? 7.0 : 9.0)
                let delay = Double(part) / Double(max(1, count - 1)) * 0.16
                let approach = span(p, 0.10 + delay, 0.36 + delay)
                let fall = span(p, 0.36 + delay, 0.80 + delay)
                let column = Double(part % 3) - 1
                let row = Double(part / 3)
                var y = bottomY - size - 2 - row * (granular ? 2 : 4)
                // Leaves loosen into the lower drink after stirring, constrained by crushed ice.
                if isLeaf {
                    y -= min(18, liquid * 0.17) * (1 - ice * 0.55) * span(phase(.stir), 0.18, 0.85)
                    y += muddled * 2
                }
                if floatingDessert && destination == .serving { y = min(y, surface - 134 + 5) }
                let orbit = stir.offset(x: column * 9, radius: granular ? 3 : 9, layer: part / 3)
                var x = column * (granular ? 6 : 9) + sin(Double(part) * 2.1) * 2 + orbit.x
                y += orbit.y * 0.5
                if destination == .serving, let width = geometry.width(at: y + 134) {
                    let margin = size * 0.75 + 1
                    x = min(width.maxX - 50 - margin, max(width.minX - 50 + margin, x))
                }
                let mouth = parent.point(CGPoint(x: column * 5, y: rimY - size - 3))
                let end = parent.point(CGPoint(x: x, y: y))
                let source = Pose(home.x + column * 8, MixingStage.shelf - 6 - row * 7, rotation: Double(part * 23),
                                  scale: 0.8, opacity: home.opacity)
                let carried = blend(source, Pose(mouth.x, mouth.y, rotation: Double(part * 17), scale: parent.scale), approach, arc: 16)
                var moved = blend(carried, Pose(end.x, end.y, rotation: Double(part * 47 - 32) + parent.rotation + orbit.turn,
                                               scale: parent.scale * (1 - muddled * (isLeaf ? 0.14 : 0))), fall)
                moved.opacity *= (1 - focus) * (previous ? span(p, 0, 0.10) : 1)
                var particleTarget = destination == .mixing ? "shaker" : "glass"
                // Clip only the part already inside the vessel; the mouth is crossed before settlement.
                var landed = p >= 1 || (fall > 0 && moved.y >= parent.point(CGPoint(x: 0, y: rimY + size)).y)
                if destination == .mixing {
                    moved.opacity *= 1 - state.presented * 0.8
                    if let pouring = storyboard.beats.indices.first(where: {
                        $0 > event && [.strain, .dump].contains(storyboard.beats[$0].action)
                    }) {
                        let progress = (time - storyboard.start(of: pouring)) / storyboard.beats[pouring].duration
                        if storyboard.beats[pouring].action == .dump && storyboard.vessel(at: time) != .blender {
                            let release = 0.40 + Double(part) / Double(max(1, count - 1)) * 0.24
                            let amount = span(progress, release, release + 0.25)
                            if progress >= release {
                                let lip = shaker.point(MixingVesselGeometry(vessel: storyboard.vessel(at: time)).outlet)
                                let landingY = geometry.liquidBottom - size - 3 - row * 4
                                let width = geometry.width(at: landingY)
                                let halfWidth = max(0, min(width.map { ($0.maxX - $0.minX) / 2 - size } ?? 10, 12))
                                let bottom = glass.point(CGPoint(x: column * halfWidth, y: landingY - 134))
                                moved = blend(
                                    Pose(lip.x, lip.y, rotation: shaker.rotation, scale: shaker.scale),
                                    Pose(bottom.x, bottom.y, rotation: Double(part * 37), scale: glass.scale), amount)
                                particleTarget = amount >= 1 ? "glass" : "air"
                                landed = amount >= 1
                            }
                        } else {
                            moved.opacity *= 1 - span(progress, 0.85, 1) * 0.5
                        }
                    }
                    if let transfer = storyboard.beats.indices.first(where: { index in
                        guard index > event else { return false }
                        if case .decant = storyboard.beats[index].action { return true }
                        return false
                    }) {
                        let progress = (time - storyboard.start(of: transfer)) / storyboard.beats[transfer].duration
                        moved.opacity *= 1 - span(progress, 0.73, 0.93)
                    }
                }
                particles.append(
                    .init(
                        id: event * 100 + part, pose: moved, size: size, landed: landed,
                        target: particleTarget, ingredient: ingredient, introducedAt: event
                    ))
            }
        }
        return particles
    }
}
