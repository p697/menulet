import SwiftUI

/// How a hand-drawn line behaves. All lengths are in points of the final drawing.
public struct Pen: Sendable, Hashable {
    /// Nominal line width.
    public var width: CGFloat
    /// How far the line drifts sideways from its ideal path.
    public var wobble: CGFloat
    /// Distance over which the drift completes one gentle undulation.
    public var wavelength: CGFloat
    /// Length of the thin start/end of each stroke.
    public var taper: CGFloat
    /// Extra length added past open ends, like a pen that does not stop exactly.
    public var overshoot: CGFloat
    /// How much the width varies along the stroke (0 = constant).
    public var pressure: CGFloat

    public init(width: CGFloat = 1.6, wobble: CGFloat = 0.55, wavelength: CGFloat = 46, taper: CGFloat = 7,
                overshoot: CGFloat = 1.6, pressure: CGFloat = 0.22) {
        self.width = width
        self.wobble = wobble
        self.wavelength = wavelength
        self.taper = taper
        self.overshoot = overshoot
        self.pressure = pressure
    }

    /// A pen scaled for a drawing that is `factor` times larger than the design space, without going hairline.
    public func scaled(_ factor: CGFloat, minimumWidth: CGFloat = 0.9) -> Pen {
        var pen = self
        pen.width = max(width * factor, minimumWidth)
        pen.wobble = wobble * factor
        pen.wavelength = wavelength * factor
        pen.taper = taper * factor
        pen.overshoot = overshoot * factor
        return pen
    }

    public static let fine = Pen(width: 1.0, wobble: 0.35, taper: 4, overshoot: 0.8, pressure: 0.15)
    public static let regular = Pen()
    public static let bold = Pen(width: 2.4, wobble: 0.7, taper: 9, overshoot: 2, pressure: 0.25)
}

/// Turns ideal geometry into hand-drawn ink outlines.
public enum InkGeometry {
    /// Flattens a path into polylines, one per subpath, sampled roughly every `spacing` points.
    public static func polylines(of path: Path, spacing: CGFloat = 1.5) -> [(points: [CGPoint], closed: Bool)] {
        var result: [(points: [CGPoint], closed: Bool)] = []
        var current: [CGPoint] = []
        var start = CGPoint.zero
        var last = CGPoint.zero

        func flush(closed: Bool) {
            if current.count > 1 { result.append((current, closed)) }
            current = []
        }
        func sample(_ count: Int, _ point: (CGFloat) -> CGPoint) {
            for i in 1...max(count, 1) { current.append(point(CGFloat(i) / CGFloat(max(count, 1)))) }
        }

        path.forEach { element in
            switch element {
            case .move(let to):
                flush(closed: false)
                current = [to]
                start = to
                last = to
            case .line(let to):
                let steps = Int(ceil(distance(last, to) / spacing))
                let from = last
                sample(steps) { t in lerp(from, to, t) }
                last = to
            case .quadCurve(let to, let control):
                let from = last
                let steps = Int(ceil((distance(from, control) + distance(control, to)) / spacing))
                sample(steps) { t in
                    let a = lerp(from, control, t), b = lerp(control, to, t)
                    return lerp(a, b, t)
                }
                last = to
            case .curve(let to, let c1, let c2):
                let from = last
                let steps = Int(ceil((distance(from, c1) + distance(c1, c2) + distance(c2, to)) / spacing))
                sample(steps) { t in
                    let a = lerp(from, c1, t), b = lerp(c1, c2, t), c = lerp(c2, to, t)
                    let d = lerp(a, b, t), e = lerp(b, c, t)
                    return lerp(d, e, t)
                }
                last = to
            case .closeSubpath:
                if distance(last, start) > 0.01 {
                    let from = last
                    sample(Int(ceil(distance(from, start) / spacing))) { t in lerp(from, start, t) }
                }
                last = start
                flush(closed: true)
            }
        }
        flush(closed: false)
        return result
    }

    /// The filled outline of one hand-drawn stroke following `points`.
    ///
    /// Closed shapes are drawn like a person would: start somewhere, go round, and overlap the start a little
    /// instead of meeting it exactly. Open strokes overshoot their ends slightly.
    public static func stroke(_ points: [CGPoint], closed: Bool, pen: Pen, seed: UInt64) -> Path {
        var line = resample(points, spacing: max(pen.width * 0.6, 0.8))
        guard line.count > 2 else { return Path() }
        var random = InkRandom(seed: seed)
        // A pen that does not taper has no ends to overlap: its outline runs back into its own beginning.
        let joins = closed && pen.taper == 0

        if closed {
            // Rotate the start point and overlap the beginning by a small fraction.
            if line.first == line.last { line.removeLast() }
            let offset = Int(random.value(0...1) * CGFloat(line.count))
            line = Array(line[offset...] + line[..<offset])
            let overlap = joins ? 1 : max(2, Int(CGFloat(line.count) * random.value(0.03...0.06)))
            line += line.prefix(overlap)
        } else if pen.overshoot > 0 {
            line = extend(line, by: pen.overshoot * random.value(0.4...1.2), atStart: true)
            line = extend(line, by: pen.overshoot * random.value(0.6...1.4), atStart: false)
        }

        let drift = Wobble(seed: random.next())
        let swell = Wobble(seed: random.next())
        let phase = random.value(0...30)
        let lengths = cumulativeLengths(line)
        let total = lengths.last ?? 0
        guard total > 0 else { return Path() }

        // Closed shapes drift progressively so the overlap does not land on the start.
        let closingDrift = closed ? random.value(-1...1) * pen.wobble * 0.9 : 0

        var left: [CGPoint] = []
        var right: [CGPoint] = []
        left.reserveCapacity(line.count)
        right.reserveCapacity(line.count)
        for i in line.indices {
            let s = lengths[i]
            let normal = normalAt(line, i)
            let t = s / max(pen.wavelength, 1)
            let home = joins ? smoothstep(max(0, s / total - 0.75) / 0.25) : 0
            let wander = drift(t + phase), swollen = swell(t * 1.7 + phase)
            let offset = (wander + (drift(phase) - wander) * home) * pen.wobble + (joins ? 0 : closingDrift * (s / total))
            let centre = CGPoint(x: line[i].x + normal.dx * offset, y: line[i].y + normal.dy * offset)
            let taperIn = smoothstep(min(s / max(pen.taper, 0.001), 1))
            let taperOut = smoothstep(min((total - s) / max(pen.taper, 0.001), 1))
            let taper = joins ? 1 : 0.35 + 0.65 * min(taperIn, taperOut)
            let width = pen.width * taper * (1 + pen.pressure * (swollen + (swell(phase) - swollen) * home))
            let half = max(width, 0.2) / 2
            left.append(CGPoint(x: centre.x + normal.dx * half, y: centre.y + normal.dy * half))
            right.append(CGPoint(x: centre.x - normal.dx * half, y: centre.y - normal.dy * half))
        }

        var path = Path()
        path.move(to: left[0])
        for point in left.dropFirst() { path.addLine(to: point) }
        addCap(to: &path, from: left[left.count - 1], to: right[right.count - 1])
        for point in right.reversed().dropFirst() { path.addLine(to: point) }
        addCap(to: &path, from: right[0], to: left[0])
        path.closeSubpath()
        return path
    }

    // MARK: - Helpers

    static func resample(_ points: [CGPoint], spacing: CGFloat) -> [CGPoint] {
        guard points.count > 1 else { return points }
        var result = [points[0]]
        var carry: CGFloat = 0
        for i in 1..<points.count {
            let a = points[i - 1], b = points[i]
            let segment = distance(a, b)
            guard segment > 0 else { continue }
            var d = spacing - carry
            while d <= segment {
                result.append(lerp(a, b, d / segment))
                d += spacing
            }
            carry = segment - (d - spacing)
        }
        if let last = points.last, distance(result.last!, last) > spacing * 0.3 { result.append(last) }
        return result
    }

    static func extend(_ line: [CGPoint], by amount: CGFloat, atStart: Bool) -> [CGPoint] {
        guard line.count > 2, amount > 0 else { return line }
        let (tip, prev) = atStart ? (line[0], line[2]) : (line[line.count - 1], line[line.count - 3])
        let d = distance(tip, prev)
        guard d > 0 else { return line }
        let extra = CGPoint(x: tip.x + (tip.x - prev.x) / d * amount, y: tip.y + (tip.y - prev.y) / d * amount)
        return atStart ? [extra] + line : line + [extra]
    }

    static func cumulativeLengths(_ line: [CGPoint]) -> [CGFloat] {
        var lengths = [CGFloat](repeating: 0, count: line.count)
        for i in 1..<line.count { lengths[i] = lengths[i - 1] + distance(line[i - 1], line[i]) }
        return lengths
    }

    static func normalAt(_ line: [CGPoint], _ i: Int) -> CGVector {
        let a = line[max(i - 1, 0)], b = line[min(i + 1, line.count - 1)]
        let dx = b.x - a.x, dy = b.y - a.y
        let length = max(sqrt(dx * dx + dy * dy), 0.0001)
        return CGVector(dx: -dy / length, dy: dx / length)
    }

    static func addCap(to path: inout Path, from a: CGPoint, to b: CGPoint) {
        let centre = lerp(a, b, 0.5)
        let radius = distance(a, b) / 2
        guard radius > 0.05 else {
            path.addLine(to: b)
            return
        }
        let start = atan2(a.y - centre.y, a.x - centre.x)
        for step in 1...6 {
            let angle = start - .pi * CGFloat(step) / 6
            path.addLine(to: CGPoint(x: centre.x + cos(angle) * radius, y: centre.y + sin(angle) * radius))
        }
    }

    static func smoothstep(_ x: CGFloat) -> CGFloat { x * x * (3 - 2 * x) }
}

func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(b.x - a.x, b.y - a.y) }
func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }

extension GraphicsContext {
    /// Draws every subpath of `path` as its own hand-drawn stroke.
    public func ink(_ path: Path, pen: Pen, color: Color, seed: UInt64) {
        var random = InkRandom(seed: seed)
        for subpath in InkGeometry.polylines(of: path) {
            fill(InkGeometry.stroke(subpath.points, closed: subpath.closed, pen: pen, seed: random.next()), with: .color(color))
        }
    }
}
