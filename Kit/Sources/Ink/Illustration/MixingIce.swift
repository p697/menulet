import Catalog
import CoreGraphics
import Foundation

/// Separate ice channels retain their addition event, scoop contact, flight and final vessel.
/// Chilling ice never silently becomes fresh serving ice; dumping deliberately transfers it.
extension Choreography {
    func iceParticles(
        shaker: Pose, glass: Pose, tilt: Double, focus: Double, shown: Double
    ) -> (particles: [MixingMotion.Particle], scoop: Pose) {
        let iceIndices = storyboard.beats.indices.filter { storyboard.beats[$0].action == .ice }
        let currentIce = iceIndices.last(where: { storyboard.start(of: $0) <= time }) ?? iceIndices.first
        let firstIceTarget = iceIndices.first.map { storyboard.target(for: storyboard.beats[$0]) } ?? .serving
        let scoopPhase = currentIce.map { (time - storyboard.start(of: $0)) / storyboard.beats[$0].duration } ?? -1
        let scoopDestination = currentIce.map { storyboard.target(for: storyboard.beats[$0]) } ?? .serving
        let scoopPose = scoop(scoopPhase, destination: scoopDestination)
        var ice: [MixingMotion.Particle] = []
        let shake = MixingShake(phase: sealedPhase(.shake))
        let servingLiquid = state.liquids.reduce(0) { $0 + $1.serving }
        let servingTotal = max(1, storyboard.frame(at: storyboard.duration).liquids.reduce(0) { $0 + $1.serving })
        let servingFill = min(1, servingLiquid / servingTotal)
        let crystals = MixingServingIce.crystals(for: storyboard.drink)
        for destination in [PreparationProgram.Destination.mixing, .serving] {
            let matches = iceIndices.filter { storyboard.target(for: storyboard.beats[$0]) == destination }
            guard let iceIndex = matches.last(where: { storyboard.start(of: $0) <= time }) ?? matches.first else {
                continue
            }
            let isMixing = destination == .mixing
            let iceParent = isMixing ? shaker : glass
            let capacity =
                isMixing ? 5 : (crystals.isEmpty ? 6 : crystals.count)
            let count = max(
                1, Int(ceil(Double(capacity) * min(1, matches.reduce(0) { $0 + storyboard.beats[$1].quantity }))))
            let particles = (0..<count).map { i -> MixingMotion.Particle in
                let crystal = !isMixing && i < crystals.count ? crystals[i] : nil
                var accumulated = 0.0
                let threshold = (Double(i) + 0.5) / Double(capacity)
                let event =
                    matches.first { index in
                        accumulated += storyboard.beats[index].quantity
                        return accumulated >= threshold
                    } ?? iceIndex
                let icePhase = (time - storyboard.start(of: event)) / storyboard.beats[event].duration
                let release = MixingMotion.iceRelease(i, count: count)
                let flight = MixingStoryboard.unit(icePhase, from: release, to: release + 0.19)
                let settle = span(icePhase, release + 0.19, release + 0.29)
                var local: CGPoint
                if isMixing {
                    local = CGPoint(
                        x: Double(i % 2) * 26 - 13,
                        y: 29 - Double(i / 2) * 25 - tilt * 54)
                    local = shake.ice(index: i, rest: local, size: 23)
                } else if let crystal {
                    local = crystal.position(fill: servingFill)
                } else {
                    // Temporary chilling ice for recipes served without ice.
                    local = CGPoint(x: Double(i % 2) * 24 - 12,
                                    y: geometry.liquidBottom - 145 - Double(i / 2) * 25)
                }
                let circulates = destination == target(.stir)
                let stir = MixingStirring(phase: circulates ? phase(.stir) : -1)
                let radius = isMixing ? 16.0 : (storyboard.drink.ice.isSinglePiece ? 3.0
                    : min(max(3, geometry.rim.rx * 0.48), max(2, geometry.rim.rx - (crystal?.size ?? 22) * 0.65 - 1)))
                let orbit = stir.offset(x: local.x, radius: radius, layer: i / 2)
                local.x += orbit.x
                local.y += orbit.y
                var landed = iceParent.point(local)
                landed.y -= sin(settle * .pi) * 5
                let sourcePose = scoop(min(icePhase, release), destination: destination)
                let load = span(icePhase, 0.08, 0.25)
                let sliding = span(icePhase, release - 0.10, release)
                let pocket = CGPoint(x: Double(i % 3) * 14 - 15, y: -9 - Double(i % 2) * 10)
                let mouth = MixingMotion.scoopMouth
                let onScoop = sourcePose.point(
                    CGPoint(
                        x: pocket.x + (mouth.x - pocket.x) * sliding,
                        y: pocket.y + (mouth.y - pocket.y) * sliding))
                let home = MixingStage.iceInBucket(i)
                let source = CGPoint(x: home.x + (onScoop.x - home.x) * load, y: home.y + (onScoop.y - home.y) * load)
                let path = flight * flight
                let carriedScale = 0.70 + (sourcePose.scale * 0.8 - 0.70) * load
                let pose = Pose(
                    source.x + (landed.x - source.x) * path, source.y + (landed.y - source.y) * path,
                    rotation: (crystal?.angle ?? Double(i * 21 - 8)) + sourcePose.rotation * load * (1 - ease(flight)) + iceParent.rotation
                        * ease(flight) + sin(flight * .pi) * 45 + orbit.turn * ease(flight),
                    scale: carriedScale + (iceParent.scale * (1 + orbit.depth * 0.045) - carriedScale) * ease(flight),
                    opacity: (icePhase < 0 && destination != firstIceTarget ? 0 : 1)
                        * (isMixing
                            ? (1 - shown * 0.8) * (1 - focus * (flight < 1 ? 1 : 0))
                                * (1 - span(phase(.discardIce), 0, 1)) : (1 - focus)))
                return .init(
                    id: i + (isMixing ? 0 : 100), pose: pose,
                    size: crystal?.size ?? (isMixing ? 23 : 22),
                    landed: flight >= 1, target: isMixing ? "shaker" : "glass", introducedAt: event)
            }

            ice += particles
        }

        let dumpPhase = phase(.dump)
        if storyboard.vessel(at: time) != .blender && dumpPhase > 0 {
            for i in ice.indices where ice[i].target == "shaker" {
                let release = 0.42 + Double(i % 5) * 0.055
                let travel = span(dumpPhase, release, release + 0.22)
                let source = shaker.point(mixingOutlet)
                let end = glass.point(
                    CGPoint(x: Double(i % 2) * 21 - 10, y: geometry.liquidBottom - 146 - Double(i / 2) * 20))
                if dumpPhase >= release {
                    ice[i].pose = blend(
                        Pose(source.x, source.y, rotation: shaker.rotation, scale: shaker.scale),
                        Pose(end.x, end.y, rotation: Double(i * 21), scale: glass.scale), travel)
                    ice[i].target = travel >= 1 ? "glass" : "air"
                }
            }
        }
        if storyboard.vessel(at: time) == .blender {
            for i in ice.indices where ice[i].target == "shaker" {
                guard let addition = ice[i].introducedAt,
                    let process = storyboard.beats.indices.first(where: {
                        $0 > addition && storyboard.beats[$0].action == .blend
                    })
                else { continue }
                let progress = (time - storyboard.start(of: process)) / storyboard.beats[process].duration
                ice[i].pose.opacity *= 1 - span(progress, 0.15, 0.8)
            }
        }
        return (ice, scoopPose)
    }
}

extension MixingStoryboard {
    /// The scoop is behind the bucket rim only while dipping or parking. After lifting out it
    /// travels in front of the back-bar bucket, including when pouring into a glass on the left.
    func scoopIsBehindBucket(at time: Double) -> Bool {
        let additions = beats.indices.filter { beats[$0].action == .ice }
        guard let event = additions.last(where: { start(of: $0) <= time }) ?? additions.first else { return false }
        let phase = (time - start(of: event)) / beats[event].duration
        return phase < MixingMotion.scoopClearsBucket || phase > MixingMotion.scoopReturnsToBucket
    }
}
