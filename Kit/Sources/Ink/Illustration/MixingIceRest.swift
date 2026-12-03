import SwiftUI

/// Dry serving ice lands on the floor or a preceding cube, rather than on a suspended grid.
/// Packing is computed once by MixingServingIce; playback and scrubbing remain stateless.
enum MixingIceRest {
    private struct Profile {
        let points: [CGPoint]

        init(_ path: Path) {
            points = InkGeometry.polylines(of: path, spacing: 0.8).flatMap(\.points)
        }

        func span(at x: Double) -> (top: Double, bottom: Double)? {
            var top = Double.infinity, bottom = -Double.infinity
            for (a, b) in zip(points, points.dropFirst()) where a.x != b.x && (a.x - x) * (b.x - x) <= 0 {
                let y = a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
                top = min(top, y); bottom = max(bottom, y)
            }
            return top.isFinite ? (top, bottom) : nil
        }
    }

    static func positions(pieces: [DrinkIce.Piece], geometry: GlassGeometry, crushed: Bool) -> [CGPoint] {
        guard !pieces.isEmpty else { return [] }
        if crushed {
            let bottom = pieces.map { $0.shape.boundingRect.maxY }.max()!
            let shift = max(0, geometry.liquidBottom - 0.5 - bottom)
            return pieces.map { CGPoint(x: $0.center.x, y: $0.center.y + shift) }
        }
        let shapes = pieces.map { Profile($0.shape.offsetBy(dx: -$0.center.x, dy: -$0.center.y)) }
        let bowl = Profile(geometry.bowl)
        let floorWidth = geometry.width(at: geometry.liquidBottom - 4)
        let halfWidth = floorWidth.map { ($0.maxX - $0.minX) / 2 } ?? geometry.rim.rx
        let layers = geometry.liquidBottom - geometry.liquidTop > geometry.rim.rx * 2.4 ? 2 : pieces.count
        var centers: [CGPoint] = []
        for i in pieces.indices {
            let shape = shapes[i]
            let extent = shape.points.map { abs($0.x) }.max()!
            let room = max(0, halfWidth - extent - 0.6)
            let x = 50 + min(room, max(-room, pieces[i].center.x - 50))
            var y = Double.infinity
            for point in shape.points {
                let worldX = x + point.x
                guard let lower = shape.span(at: point.x)?.bottom else { continue }
                if let floor = bowl.span(at: worldX)?.bottom {
                    y = min(y, floor - lower)
                }
                // Front/back pieces can overlap in projection; each depth still has support.
                for j in centers.indices where j % layers == i % layers {
                    if let support = shapes[j].span(at: worldX - centers[j].x) {
                        y = min(y, centers[j].y + support.top - lower)
                    }
                }
            }
            centers.append(CGPoint(x: x, y: y.isFinite ? y : pieces[i].center.y))
        }
        return centers
    }
}
