import CoreGraphics
import Foundation

/// How a glass is held: its rim, and what stands above it. In shares of the painted part of its picture, from its top left.
public struct MobileGrip: Sendable {
    /// The middle of the rim, half its width, and how far down it lies.
    public let middle: Double, half: Double, rim: Double
    /// The highest thing in the middle, where the thread comes down.
    public let crown: Double
    /// From the left edge to the right one of what is painted, row by row, all of the same height.
    public let outline: [(left: Double, right: Double)]

    public init(_ cup: CupCutout) {
        let w = 200, h = max(1, cup.image.height * w / max(1, cup.image.width)), bounds = cup.bounds
        let wide = max(1, bounds.width * Double(w)), high = max(1, bounds.height * Double(h)), left = bounds.minX * Double(w), top = bounds.minY * Double(h)
        let film = PigmentEasel.canvas(w, h, scale: 1)
        film.map { PigmentEasel.put(cup.image, in: CGRect(x: 0, y: 0, width: w, height: h), on: $0) }
        guard let bytes = film.flatMap(PigmentEasel.pixels)?.bytes else {
            (middle, half, rim, crown, outline) = (0.5, 0.4, 1 - cup.body, 1 - cup.body, [(0, 1)])
            return
        }
        /// The painted pixels of one row, first to last.
        func run(_ share: Double) -> (Double, Double)? {
            let y = min(h - 1, max(0, Int(top + share * high))), row = (0..<w).filter { bytes[(y * w + $0) * 4 + 3] > 60 }
            return row.first.map { (Double($0), Double(row[row.count - 1] + 1)) }
        }
        // A glass is as wide to the left of its foot as to the right; whatever hangs over one side of it is not glass.
        let foot = run(0.97) ?? (left, left + wide), axis = (foot.0 + foot.1) / 2
        func reach(_ share: Double) -> Double { run(share).map { max(0, min(axis - $0.0, $0.1 - axis)) } ?? 0 }
        // The rim is where the glass has reached its width and keeps it; a balloon goes on growing from there, but slowly.
        let middle = (axis - left) / wide, widest = stride(from: 0.1, to: 0.7, by: 0.02).map(reach).max() ?? 1
        var y = 0.0
        while y < 0.6, reach(y) < widest * 0.6 || max(reach(y + 0.02), reach(y + 0.04)) > reach(y) * 1.08 { y += 0.005 }
        var over = 0.0
        let beside = max(0, Int(axis) - w / 40)...min(w - 1, max(0, Int(axis) + w / 40))
        while over < y, !beside.contains(where: { bytes[(min(h - 1, Int(top + over * high)) * w + $0) * 4 + 3] > 60 }) { over += 0.005 }
        (self.middle, half, rim, crown) = (middle, max(reach(y), 1) / wide, y, min(over, y))
        outline = (0..<30).map { row in run((Double(row) + 0.5) / 30).map { (($0.0 - left) / wide, ($0.1 - left) / wide) } ?? (middle, middle) }
    }
}

/// An arm of the mobile: one wire bent into a long bow, held somewhere along it.
public struct MobileArm: Sendable {
    public let left: CGPoint, pivot: CGPoint, right: CGPoint
    public let line: [CGPoint]

    /// `lean` tips the bow where it is held: more than 0 lifts its right side.
    public init(_ left: CGPoint, _ pivot: CGPoint, _ right: CGPoint, lean: Double = 0) {
        (self.left, self.pivot, self.right) = (left, pivot, right)
        let a = pivot.x - left.x, b = right.x - pivot.x
        line = MobileWire.curve(left, CGPoint(x: left.x + a / 3, y: left.y + 2 * (pivot.y - left.y) / 3 + a / 3 * lean), CGPoint(x: pivot.x - a / 3, y: pivot.y + a / 3 * lean), pivot).dropLast()
            + MobileWire.curve(pivot, CGPoint(x: pivot.x + b / 3, y: pivot.y - b / 3 * lean), CGPoint(x: right.x - b / 3, y: right.y - 2 * (right.y - pivot.y) / 3 - b / 3 * lean), right)
    }

    /// The spot on the wire over `x`, for something to hang from.
    public func at(_ x: Double) -> CGPoint {
        let i = min(line.count - 1, max(1, line.firstIndex { $0.x >= x } ?? line.count - 1)), a = line[i - 1], b = line[i]
        return CGPoint(x: x, y: a.y + (b.y - a.y) * min(1, max(0, (x - a.x) / max(0.001, b.x - a.x))))
    }
}

/// A sheet-metal leaf, cut by hand. It grows from its stalk.
public enum MobileLeaf: Sendable {
    case fin, petal, pebble

    /// `long` from the stalk to the tip, pointing where `degrees` says, clockwise from the right.
    public func path(at stalk: CGPoint, long: Double, degrees: Double, flipped: Bool = false) -> CGPath {
        let p: [(Double, Double)] = switch self {
        case .fin: [(0, 0), (0.16, -0.2), (0.4, -0.38), (0.7, -0.36), (0.92, -0.35), (1.06, -0.2), (1.0, -0.04), (0.94, 0.12), (0.72, 0.08), (0.5, 0.15), (0.3, 0.21), (0.12, 0.13), (0, 0)]
        case .petal: [(0, 0), (0.16, -0.08), (0.26, -0.33), (0.56, -0.36), (0.84, -0.39), (1.08, -0.14), (1.0, 0.08), (0.92, 0.29), (0.64, 0.31), (0.42, 0.24), (0.22, 0.17), (0.12, 0.06), (0, 0)]
        case .pebble: [(0, 0), (0.06, -0.24), (0.14, -0.53), (0.4, -0.56), (0.68, -0.59), (1.0, -0.3), (1.02, 0.0), (1.04, 0.28), (0.8, 0.44), (0.55, 0.41), (0.3, 0.38), (0.12, 0.2), (0, 0)]
        }
        let turn = degrees * .pi / 180, c = cos(turn) * long, s = sin(turn) * long
        let points = p.map { x, y in CGPoint(x: stalk.x + x * c - (flipped ? -y : y) * s, y: stalk.y + x * s + (flipped ? -y : y) * c) }
        let path = CGMutablePath()
        path.move(to: points[0])
        for i in stride(from: 1, to: points.count, by: 3) { path.addCurve(to: points[i + 2], control1: points[i], control2: points[i + 1]) }
        path.closeSubpath()
        return path
    }
}

/// Black wire, bent once and thinner towards its ends. Measured in the units of `PigmentEasel`.
public struct MobileWire {
    let page: CGContext, ink: RGB
    public init(_ page: CGContext, ink: RGB) { (self.page, self.ink) = (page, ink) }

    public static func curve(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> [CGPoint] {
        (0...48).map { i in
            let t = Double(i) / 48, u = 1 - t, p = u * u * u, q = 3 * u * u * t, r = 3 * u * t * t, s = t * t * t
            return CGPoint(x: p * a.x + q * b.x + r * c.x + s * d.x, y: p * a.y + q * b.y + r * c.y + s * d.y)
        }
    }

    /// `width` along the way, 0 to 1.
    private func bend(_ line: [CGPoint], _ width: (Double) -> Double) {
        var over: [CGPoint] = [], under: [CGPoint] = []
        for (i, p) in line.enumerated() {
            let a = line[max(0, i - 1)], b = line[min(line.count - 1, i + 1)], long = max(0.001, hypot(b.x - a.x, b.y - a.y)), half = width(Double(i) / Double(line.count - 1)) / 2
            over.append(CGPoint(x: p.x + (b.y - a.y) / long * half, y: p.y - (b.x - a.x) / long * half))
            under.append(CGPoint(x: p.x - (b.y - a.y) / long * half, y: p.y + (b.x - a.x) / long * half))
        }
        page.ink(ink)
        page.addLines(between: over + under.reversed())
        page.closePath()
        page.fillPath()
    }

    public func arm(_ arm: MobileArm, _ weight: Double) {
        bend(arm.line) { weight * (1 - 0.5 * abs($0 * 2 - 1)) }
        ring(arm.left, weight); ring(arm.right, weight)
        knot(arm.pivot, weight)
    }

    /// Where a wire is held.
    public func knot(_ at: CGPoint, _ weight: Double) {
        page.ink(ink)
        page.fillEllipse(in: CGRect(x: at.x - weight * 1.15, y: at.y - weight * 1.15, width: weight * 2.3, height: weight * 2.3))
    }

    /// One long bend from `a` to the stalk of a leaf.
    public func limb(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, _ weight: Double) { bend(Self.curve(a, b, c, d)) { weight * (1 - 0.45 * $0) } }

    public func thread(_ a: CGPoint, _ b: CGPoint, _ weight: Double = 2.6) {
        page.ink(ink)
        page.setLineWidth(weight)
        page.addLines(between: [a, b])
        page.strokePath()
    }

    /// The end of a wire, turned into an eye.
    public func ring(_ at: CGPoint, _ weight: Double) {
        let r = weight * 0.95
        page.ink(ink)
        page.setLineWidth(weight * 0.45)
        page.strokeEllipse(in: CGRect(x: at.x - r, y: at.y - r * 0.2, width: r * 2, height: r * 2))
    }
}
