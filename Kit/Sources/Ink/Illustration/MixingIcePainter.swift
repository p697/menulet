import SwiftUI
import Synchronization

/// Use the finished drink's crystal geometry and optical material while retaining tutorial choreography.
/// All hand-inked edges are cached in local space; animation changes only the particle's rigid transform.
struct MixingIcePainter {
    private struct Key: Hashable {
        let size: Double
        let id: Int
        let variant: Int
        var sphere = false
        let crushed: Bool
        let seed: UInt64
    }
    struct Drawing {
        let crystal: DrinkIce.Piece
        let outline: Path
        let highlight: Path
        let crushed: Bool
        let frosted: Bool
    }

    private static func drawing(_ key: Key) -> Drawing {
        let crushed = key.crushed
        let crystal = DrinkIce.piece(center: .zero, side: key.size, angle: 0,
                                    sphere: key.sphere, crushed: crushed, variant: key.variant)
        let pen = Pen.hairline.scaled(1, minimumWidth: 0.35)
        let seed = key.seed
        func ink(_ path: Path, seed: UInt64) -> Path {
            var result = Path()
            var random = InkRandom(seed: seed)
            for part in InkGeometry.polylines(of: path) {
                result.addPath(InkGeometry.stroke(part.points, closed: part.closed, pen: pen, seed: random.next()))
            }
            return result
        }
        return Drawing(crystal: crystal,
            outline: ink(crystal.shape.trimmedPath(from: 0.07, to: 0.87), seed: seed),
            highlight: !crushed || key.id % 3 == 0 ? ink(crystal.highlight, seed: seed &+ 1) : Path(),
            crushed: crushed, frosted: crushed && key.id % 4 == 0)
    }

    private struct Cache {
        var drawings: [Key: Drawing] = [:]
        var order: [Key] = []
    }
    private static let drawings = Mutex(Cache())

    static func artwork(size: Double, id: Int, sphere: Bool = false,
                        crushed: Bool? = nil, seed: UInt64? = nil, variant: Int? = nil) -> Drawing {
        let key = Key(size: size, id: id, variant: variant ?? id, sphere: sphere,
                      crushed: crushed ?? (size <= 14 && !sphere), seed: seed ?? UInt64(872 + id))
        return drawings.withLock { cache in
            if let art = cache.drawings[key] { return art }
            let art = drawing(key)
            // Bound retained ink paths when browsing many recipes and both art styles.
            if cache.order.count >= 1024 { cache.drawings.removeValue(forKey: cache.order.removeFirst()) }
            cache.order.append(key)
            cache.drawings[key] = art
            return art
        }
    }

    static func draw(size: Double, id: Int, sphere: Bool = false, theme: InkTheme,
                     color: RGB = RGB(hex: "#EEF2EC"), crushed: Bool? = nil, seed: UInt64? = nil,
                     submergedClip: Path? = nil, variant: Int? = nil, in context: inout GraphicsContext) {
        let art = artwork(size: size, id: id, sphere: sphere, crushed: crushed, seed: seed, variant: variant)
        DrinkIce.fill(art.crystal, in: &context, transform: .identity, theme: theme, color: color, frosted: art.frosted)
        if let submergedClip {
            var liquid = context
            liquid.clip(to: submergedClip)
            liquid.fill(art.crystal.shape, with: .color(color.color.opacity(theme.isNight ? 0.10 : 0.07)))
        }
        context.fill(art.outline, with: .color(theme.inkSoft.opacity(art.crushed ? 0.22 : 0.40)))
        context.fill(art.highlight, with: .color(theme.shine.opacity(0.88)))
    }
}
