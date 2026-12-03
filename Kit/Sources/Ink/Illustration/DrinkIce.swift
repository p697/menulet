import Catalog
import SwiftUI

/// Finished-drink ice. Layout is shared across media; tutorial particles keep their own choreography.
enum DrinkIce {
    struct Piece {
        let center: CGPoint
        let angle: CGFloat
        let variant: Int
        let shape: Path
        let top: Path
        let sideFace: Path
        let highlight: Path
        let core: Path
        let side: CGFloat
        let sphere: Bool
    }

    static func restingSurface(spec: DrinkSpec, geometry: GlassGeometry) -> Ellipse? {
        let y = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop)
            * CGFloat(min(1, max(0.2, spec.look.fill)))
        guard let span = geometry.width(at: y) else { return nil }
        return Ellipse(center: CGPoint(x: (span.minX + span.maxX) / 2, y: y),
            rx: (span.maxX - span.minX) / 2,
            ry: max(1.4, geometry.rim.ry * (span.maxX - span.minX) / (geometry.rim.rx * 2)))
    }

    static func drawEntrance(spec: DrinkSpec, geometry: GlassGeometry, in context: inout GraphicsContext,
                             transform: CGAffineTransform, scale: CGFloat, theme: InkTheme, color: RGB) {
        guard spec.ice != .none, spec.ice != .hot else { return }
        if geometry.opaqueBody != nil, spec.ice == .crushed {
            let rim = geometry.rim
            let surface = Ellipse(center: rim.center, rx: rim.rx - 1,
                                  ry: max(1.4, rim.ry * (rim.rx - 1) / rim.rx))
            drawHeap(in: &context, surface: surface, transform: transform, scale: scale,
                     theme: theme, seed: spec.seed ^ 0x7710, arrival: spec.iceArrival)
            return
        }
        let opaque = geometry.opaqueBody != nil
        guard !opaque || spec.iceArrival < 1 else { return }
        var interior = opaque ? geometry.preparation : geometry
        interior.opaqueBody = nil
        guard let surface = restingSurface(spec: spec, geometry: interior) else { return }
        let pieces = layout(spec: spec, geometry: interior, surface: surface)
        let currentY = interior.liquidBottom - (interior.liquidBottom - surface.center.y) * CGFloat(spec.pour)
        // A loose single block first reaches the floor, then buoyancy can lift it as liquid arrives.
        let bottom = pieces.map { $0.shape.boundingRect.maxY }.max() ?? interior.liquidBottom
        let gap = max(0, interior.liquidBottom - 3 - bottom)
        let lift = min(gap, max(0, currentY - surface.center.y))
        draw(pieces, in: &context, clip: opaque ? Path() : interior.bowl.applying(transform),
             surfaceY: currentY, transform: transform, scale: scale, theme: theme, color: color,
             crushed: spec.ice == .crushed, seed: spec.seed ^ (theme.artStyle == .watercolor ? 0x1CE5 : 0x1CE),
             arrival: spec.iceArrival, rim: geometry.rim, lift: lift)
    }

    private static func rounded(_ points: [CGPoint], radius: CGFloat = 0.12) -> Path {
        var p = Path()
        for i in points.indices {
            let a = points[(i + points.count - 1) % points.count], b = points[i], c = points[(i + 1) % points.count]
            let start = CGPoint(x: b.x + (a.x - b.x) * radius, y: b.y + (a.y - b.y) * radius)
            let end = CGPoint(x: b.x + (c.x - b.x) * radius, y: b.y + (c.y - b.y) * radius)
            if i == 0 { p.move(to: start) } else { p.addLine(to: start) }
            p.addQuadCurve(to: end, control: b)
        }
        p.closeSubpath()
        return p
    }

    static func piece(center: CGPoint, side: CGFloat, angle: CGFloat, sphere: Bool = false,
                      crushed: Bool = false, variant: Int = 0) -> Piece {
        let a = CGPoint(x: -0.44, y: -0.28), b = CGPoint(x: -0.18, y: -0.49)
        let c = CGPoint(x: 0.42, y: -0.36), d = CGPoint(x: 0.47, y: 0.29)
        let e = CGPoint(x: 0.16, y: 0.47), f = CGPoint(x: -0.43, y: 0.34)
        let joint = CGPoint(x: 0.15, y: -0.13)
        let unit: Path
        if sphere {
            unit = Path(ellipseIn: CGRect(x: -0.49, y: -0.5, width: 0.98, height: 1))
        } else if crushed {
            let shift = CGFloat(variant % 3) * 0.045
            unit = rounded([CGPoint(x: -0.47, y: 0.16), CGPoint(x: -0.28, y: -0.39),
                CGPoint(x: 0.18 + shift, y: -0.46), CGPoint(x: 0.48, y: -0.02),
                CGPoint(x: 0.23, y: 0.42), CGPoint(x: -0.24, y: 0.37)], radius: 0.055)
        } else {
            unit = rounded([a, b, c, d, e, f])
        }
        let transform = CGAffineTransform(translationX: center.x, y: center.y)
            .rotated(by: angle).scaledBy(x: side, y: side)
        var glint = Path()
        if sphere {
            glint.addArc(center: CGPoint(x: 0.01, y: 0.01), radius: 0.40,
                         startAngle: .degrees(204), endAngle: .degrees(258), clockwise: false)
        } else {
            glint.move(to: CGPoint(x: -0.38, y: 0.07))
            glint.addQuadCurve(to: CGPoint(x: -0.38, y: -0.24), control: CGPoint(x: -0.41, y: -0.11))
            glint.addLine(to: CGPoint(x: -0.18, y: -0.41))
        }
        let core = rounded([CGPoint(x: -0.21, y: -0.08), CGPoint(x: -0.04, y: -0.20),
            CGPoint(x: 0.11, y: -0.09), CGPoint(x: 0.16, y: 0.09),
            CGPoint(x: -0.03, y: 0.23), CGPoint(x: -0.20, y: 0.11)], radius: 0.3)
        return Piece(center: center, angle: angle, variant: variant, shape: unit.applying(transform),
            top: sphere ? Path() : rounded([a, b, c, joint], radius: 0.08).applying(transform),
            sideFace: sphere ? Path() : rounded([joint, c, d, e], radius: 0.08).applying(transform),
            highlight: glint.applying(transform), core: core.applying(transform),
            side: side, sphere: sphere)
    }

    static func layout(spec: DrinkSpec, geometry: GlassGeometry, surface: Ellipse) -> [Piece] {
        guard spec.ice != .none, spec.ice != .hot, geometry.opaqueBody == nil else { return [] }
        var rng = InkRandom(seed: spec.seed ^ 0x1CE)
        let floor = geometry.liquidBottom - 3
        let width = surface.rx * 2
        let depth = max(1, floor - surface.center.y)
        let crushed = spec.ice == .crushed
        var items: [Piece] = []
        let edges = InkGeometry.polylines(of: geometry.bowl, spacing: 1)
            .flatMap { Array(zip($0.points, $0.points.dropFirst())) }
        func span(at y: CGFloat) -> (minX: CGFloat, maxX: CGFloat)? {
            let xs = edges.compactMap { a, b -> CGFloat? in
                guard (a.y - y) * (b.y - y) <= 0, a.y != b.y else { return nil }
                return a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y)
            }
            guard let left = xs.min(), let right = xs.max() else { return nil }
            return (left, right)
        }
        func fitted(_ center: CGPoint, _ side: CGFloat, _ angle: CGFloat, _ index: Int) -> Piece {
            var size = side, at = center
            // Fit complete silhouettes before painting; clipping is only a final safety boundary.
            for _ in 0..<24 {
                let item = piece(center: at, side: size, angle: angle, sphere: spec.ice == .sphere,
                                 crushed: crushed, variant: index)
                let bounds = item.shape.boundingRect
                let spans = (0...6).compactMap { i in span(at: bounds.minY + bounds.height * CGFloat(i) / 6) }
                if spans.count == 7 {
                    let left = spans.map(\.minX).max()! + 0.8, right = spans.map(\.maxX).min()! - 0.8
                    if bounds.width <= right - left {
                        at.x += max(left - bounds.minX, min(0, right - bounds.maxX))
                        return piece(center: at, side: size, angle: angle, sphere: spec.ice == .sphere,
                                     crushed: crushed, variant: index)
                    }
                }
                size *= 0.95
            }
            return piece(center: at, side: size, angle: angle, sphere: spec.ice == .sphere,
                         crushed: crushed, variant: index)
        }
        if spec.ice.isSinglePiece {
            let side = min(width * 0.80, (floor - geometry.rim.center.y - 2) * 0.94)
            let center = CGPoint(x: surface.center.x + rng.value(-0.6...0.6),
                y: min(floor - side * 0.5, max(geometry.rim.center.y + side * 0.53,
                                             surface.center.y + side * 0.36)))
            return [fitted(center, side, spec.ice == .sphere ? 0 : -0.09, 0)]
        }
        if crushed {
            let side = min(11, width * 0.23)
            let columns = max(2, Int(width / (side * 0.76)))
            let rows = max(2, min(16, Int(ceil(depth / (side * 0.65)))))
            for row in (0..<rows).reversed() {
                let y = max(geometry.rim.center.y + side * 0.55,
                            surface.center.y + CGFloat(row) / CGFloat(max(1, rows - 1)) * max(0, depth - side * 0.6))
                guard let span = span(at: y) else { continue }
                for column in 0..<columns {
                    let t = (CGFloat(column) + 0.5) / CGFloat(columns)
                    let x = span.minX + side * 0.2 + (span.maxX - span.minX - side * 0.4) * t
                    items.append(fitted(CGPoint(x: x + rng.value(-0.8...0.8), y: y + rng.value(-0.7...0.7)),
                        side * rng.value(0.80...1.20), rng.value(-0.7...0.7), row * columns + column))
                }
            }
        } else {
            let tall = depth / width > 1.2
            let side = min(width * (tall ? 0.67 : 0.59), depth * (tall ? 0.70 : 0.95))
            let count = tall ? max(4, min(6, Int(ceil(depth / (side * 0.66))))) : (depth / width > 0.65 ? 3 : 2)
            let top = max(geometry.rim.center.y + side * 0.53, surface.center.y + side * 0.35)
            let bottom = max(top, floor - side * 0.51)
            for i in (0..<count).reversed() {
                let t = CGFloat(i) / CGFloat(max(1, count - 1))
                let y = top + (bottom - top) * t
                let x = surface.center.x + (i % 2 == 0 ? -1 : 1) * width * (tall ? 0.13 : 0.17)
                items.append(fitted(CGPoint(x: x, y: y), side * rng.value(0.96...1.04),
                    (i % 2 == 0 ? -0.14 : 0.18) + rng.value(-0.06...0.06), i))
            }
        }
        return items
    }

    static func mound(_ surface: Ellipse) -> Path {
        let x = surface.center.x, y = surface.center.y, rx = surface.rx * 0.92
        return rounded([CGPoint(x: x - rx, y: y), CGPoint(x: x - rx * 0.72, y: y - 5),
            CGPoint(x: x - rx * 0.46, y: y - 8), CGPoint(x: x - rx * 0.15, y: y - 11),
            CGPoint(x: x + rx * 0.10, y: y - 9), CGPoint(x: x + rx * 0.35, y: y - 12),
            CGPoint(x: x + rx * 0.65, y: y - 6), CGPoint(x: x + rx, y: y),
            CGPoint(x: x + rx * 0.5, y: y + 4), CGPoint(x: x - rx * 0.5, y: y + 4)], radius: 0.035)
    }

    static func drawHeap(in context: inout GraphicsContext, surface: Ellipse,
                         transform: CGAffineTransform, scale: CGFloat, theme: InkTheme, seed: UInt64,
                         arrival: Double = 1) {
        let clip = mound(surface).applying(transform)
        let formed = DrinkIceArrival.smooth((arrival - 0.32) / 0.48)
        context.fill(clip, with: .color(theme.illustrationPaper.mix(RGB(hex: "#DDE5E3"), 0.35).color.opacity(formed)))
        var rng = InkRandom(seed: seed), chips: [Piece] = []
        for row in 0..<4 {
            let count = 9 - row * 2
            for i in 0..<count {
                let side = surface.rx * 0.24 * rng.value(0.85...1.2)
                chips.append(piece(center: CGPoint(x: surface.center.x + (CGFloat(i) - CGFloat(count - 1) / 2) * side * 0.82,
                    y: surface.center.y + 1 - CGFloat(row) * 3.7), side: side,
                    angle: rng.value(-0.6...0.6), crushed: true, variant: i + row))
            }
        }
        draw(chips, in: &context, clip: clip, surfaceY: surface.center.y + 5,
             transform: transform, scale: scale, theme: theme, color: RGB(hex: "#D9E5E2"), crushed: true, seed: seed,
             arrival: arrival, rim: surface)
        context.ink(clip, pen: Pen.hairline.scaled(scale), color: theme.inkSoft.opacity(0.32 * formed), seed: seed)
    }

    /// Shared optical material for finished drinks and moving tutorial particles.
    /// Whole ice stays clear through the center; facets and a broken edge glint carry its volume.
    static func fill(_ piece: Piece, in context: inout GraphicsContext, transform: CGAffineTransform,
                     theme: InkTheme, color: RGB, frosted: Bool) {
        let shade = color.mix(RGB(hex: "#546365"), 0.40)
        context.fill(piece.shape.applying(transform), with: .color(theme.shine.opacity(theme.isNight ? 0.13 : 0.30)))
        context.fill(piece.top.applying(transform), with: .color(theme.shine.opacity(0.20)))
        context.fill(piece.sideFace.applying(transform), with: .color(shade.color.opacity(theme.isNight ? 0.15 : 0.12)))
        if frosted {
            context.fill(piece.core.applying(transform), with: .color(theme.shine.opacity(theme.isNight ? 0.10 : 0.16)))
        }
    }

    static func draw(_ pieces: [Piece], in context: inout GraphicsContext, clip: Path,
                     surfaceY: CGFloat, transform: CGAffineTransform, scale: CGFloat,
                     theme: InkTheme, color: RGB, crushed: Bool, seed: UInt64,
                     arrival: Double = 1, rim: Ellipse? = nil, lift: CGFloat = 0) {
        var base = context
        var visible = clip
        if arrival < 1, let rim {
            visible.addPath(Path(CGRect(x: rim.center.x - rim.rx, y: -160,
                width: rim.rx * 2, height: rim.center.y + 160)).applying(transform))
        }
        base.clip(to: visible)
        let pen = Pen.hairline.scaled(scale, minimumWidth: 0.35)
        for (index, piece) in pieces.enumerated() {
            let motion = DrinkIceArrival.pose(bounds: piece.shape.boundingRect, index: index, count: pieces.count,
                rimY: rim?.center.y ?? 0, progress: arrival, lift: lift, crushed: crushed)
            guard motion.opacity > 0 else { continue }
            var c = base
            c.opacity *= motion.opacity
            let placement = motion.transform.concatenating(transform)
            let shape = piece.shape.applying(placement)
            let pieceSeed = seed &+ UInt64(index * 31)
            fill(piece, in: &c, transform: placement, theme: theme, color: color,
                 frosted: crushed && index % 4 == 0)
            var submerged = c
            submerged.clip(to: Path(CGRect(x: 0, y: surfaceY, width: 100, height: 150)).applying(transform))
            submerged.fill(shape, with: .color(color.color.opacity(theme.isNight ? 0.10 : 0.07)))
            let contour = shape.trimmedPath(from: 0.07, to: 0.87)
            c.ink(contour, pen: pen, color: theme.inkSoft.opacity(crushed ? 0.22 : 0.40), seed: pieceSeed)
            if !crushed || index % 3 == 0 {
                c.ink(piece.highlight.applying(placement), pen: pen, color: theme.shine.opacity(0.88), seed: pieceSeed &+ 1)
            }
        }
    }
}
