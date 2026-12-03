import Catalog
import SwiftUI
import Synchronization

/// The same crystals as the detail illustration, with dry contact positions for preparation.
/// Nothing is replaced at serving time: each piece retains its size, angle and identity.
enum MixingServingIce {
    struct Crystal: Sendable {
        let center: CGPoint
        let dry: CGPoint
        let size: Double
        let angle: Double
        let variant: Int
        let depth: Double

        func position(fill: Double) -> CGPoint {
            let surface = depth * (1 - min(1, max(0, fill)))
            let travel = max(0, dry.y - center.y)
            // Stay supported until the liquid approaches the final ice position, then lift
            // continuously. At full volume this is exactly the detail illustration's layout.
            let liftRange = max(0.001, min(depth, travel + size * 0.75))
            let lift = MixingStoryboard.ease(1 - surface / liftRange)
            return CGPoint(x: dry.x + (center.x - dry.x) * lift,
                           y: dry.y + (center.y - dry.y) * lift)
        }
    }

    private static let cache = Mutex<[DrinkSpec: [Crystal]]>([:])

    static func crystals(for spec: DrinkSpec) -> [Crystal] {
        cache.withLock { values in
            if let result = values[spec] { return result }
            let result = make(spec)
            values[spec] = result
            return result
        }
    }

    private static func make(_ spec: DrinkSpec) -> [Crystal] {
        var geometry = GlassGeometry.make(spec.glass).preparation
        geometry.opaqueBody = nil
        guard let surface = DrinkIce.restingSurface(spec: spec, geometry: geometry) else { return [] }
        let pieces = DrinkIce.layout(spec: spec, geometry: geometry, surface: surface)
        let dry = MixingIceRest.positions(pieces: pieces, geometry: geometry, crushed: spec.ice == .crushed)
        return zip(pieces, dry).map { piece, rest in
            Crystal(center: CGPoint(x: piece.center.x - 50, y: piece.center.y - 134),
                    dry: CGPoint(x: rest.x - 50, y: rest.y - 134), size: piece.side,
                    angle: piece.angle * 180 / .pi, variant: piece.variant,
                    depth: geometry.liquidBottom - surface.center.y)
        }
    }
}
