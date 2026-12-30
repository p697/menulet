import CoreGraphics
import Foundation

/// Flat shapes, loud patterns and the plinths stacked from them. Everything is a path, so it is crisp at any size.
/// Measured in the units of `PigmentEasel`.
public struct MemphisBrush {
    public enum Fill: Sendable {
        case flat(RGB)
        case stripes(RGB, RGB, Double), checks(RGB, RGB, Double), dots(RGB, RGB, Double), grid(RGB, RGB, Double)
        /// The ground, and the colour of what lies on it.
        case squiggles(RGB, RGB, Double)
    }
    /// What stands behind a glass.
    public enum Form: Sendable { case disc, triangle, funnel, square, arch, burst, bloom, diamond }
    /// What a glass stands on.
    public enum Plinth: Sendable { case drum, box, bowl, steps, foot, tower }

    let page: CGContext
    public init(_ page: CGContext) { self.page = page }

    public func lay(_ path: CGPath, _ fill: Fill) {
        let box = path.boundingBoxOfPath
        page.saveGState()
        defer { page.restoreGState() }
        func ground(_ color: RGB) { page.ink(color); page.addPath(path); page.fillPath() }
        func within(_ color: RGB) { page.addPath(path); page.clip(); page.ink(color) }
        switch fill {
        case .flat(let color): ground(color)
        case .stripes(let a, let b, let step):
            ground(a); within(b)
            // An odd number of stripes, so both ends look alike.
            let n = max(1, Int((box.width / step - 1) / 2)) * 2 + 1, w = box.width / Double(n)
            for i in stride(from: 0, to: n, by: 2) { page.fill(CGRect(x: box.minX + Double(i) * w, y: box.minY, width: w, height: box.height)) }
        case .checks(let a, let b, let step):
            ground(a); within(b)
            let n = max(1, Int((box.width / step / 2).rounded())) * 2, w = box.width / Double(n)
            for i in 0..<n { for j in 0...Int(box.height / w) where (i + j) % 2 == 0 {
                page.fill(CGRect(x: box.minX + Double(i) * w, y: box.minY + Double(j) * w, width: w, height: w))
            } }
        case .dots(let a, let b, let step):
            ground(a); within(b)
            let n = max(1, Int((box.width / step).rounded())), w = box.width / Double(n), r = w * 0.27
            for j in 0...Int(box.height / w * 2) { for i in 0...n {
                let x = box.minX + (Double(i) + (j % 2 == 0 ? 0.5 : 0)) * w, y = box.minY + (Double(j) * 0.5 + 0.42) * w
                page.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            } }
        case .grid(let a, let b, let step):
            ground(a); within(b)
            let n = max(1, Int((box.width / step).rounded())), w = box.width / Double(n), line = w * 0.17
            for i in 0...n { page.fill(CGRect(x: box.minX + Double(i) * w - line / 2, y: box.minY, width: line, height: box.height)) }
            for j in 0...Int(box.height / w + 1) { page.fill(CGRect(x: box.minX, y: box.minY + (Double(j) + 0.5) * w - line / 2, width: box.width, height: line)) }
        case .squiggles(let a, let b, let step):
            ground(a); within(b)
            var dice = PigmentDice(31)
            // Whole ones only, in as many rows as fit.
            let n = max(2, Int((box.width / step).rounded())), w = box.width / Double(n), rows = max(1, Int((box.height / w / 0.84).rounded())), h = box.height / Double(rows)
            for j in 0..<rows { for i in 0..<(n - j % 2) {
                let at = CGPoint(x: box.minX + (Double(i) + (j % 2 == 0 ? 0.5 : 1)) * w, y: box.minY + (Double(j) + 0.5) * h)
                stroke(squiggle(at, length: min(w, h) * 0.74, turn: dice.next() * 6.28), w * 0.13)
            } }
        }
    }

    // MARK: Squiggles

    /// A short worm, bent a little as a whole and with a wave in it. The points run along its middle.
    public func squiggle(_ at: CGPoint, length: Double, turn: Double) -> [CGPoint] {
        (0...20).map { i in
            let t = Double(i) / 20 - 0.5, side = sin(t * 10.4) * length * 0.135 + (t * t - 0.08) * length * 0.5
            return CGPoint(x: at.x + cos(turn) * t * length - sin(turn) * side, y: at.y + sin(turn) * t * length + cos(turn) * side)
        }
    }

    public func stroke(_ line: [CGPoint], _ width: Double) {
        page.setLineWidth(width)
        page.addLines(between: line)
        page.strokePath()
    }

    // MARK: Behind a glass

    /// `r` is half of the room to the sides; `foot` is where the glass stands, and nothing here goes much below it.
    public static func shape(_ form: Form, at c: CGPoint, r: Double, top: Double, foot: Double, tilt: Double) -> CGPath {
        let path = CGMutablePath()
        switch form {
        case .disc: path.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        case .triangle:
            path.addLines(between: [CGPoint(x: c.x, y: min(top, foot - r * 1.75)), CGPoint(x: c.x + r, y: foot), CGPoint(x: c.x - r, y: foot)])
            path.closeSubpath()
        case .funnel:
            path.addLines(between: [CGPoint(x: c.x - r, y: top), CGPoint(x: c.x + r, y: top), CGPoint(x: c.x, y: max(foot, top + r * 1.75))])
            path.closeSubpath()
        case .square, .diamond:
            let turn = (form == .square ? 45 + tilt * 9 : 0) * .pi / 180, far = form == .square ? min(r * 1.28, (foot - top) * 0.67) : r * 1.06
            path.addLines(between: (0..<4).map { i in
                let a = turn + Double(i) * .pi / 2
                return CGPoint(x: c.x + cos(a) * far, y: c.y + sin(a) * far * (form == .square ? 1 : 1.1))
            })
            path.closeSubpath()
        case .arch:
            let w = r * 0.92
            path.move(to: CGPoint(x: c.x - w, y: foot))
            path.addLine(to: CGPoint(x: c.x - w, y: top + w))
            path.addArc(center: CGPoint(x: c.x, y: top + w), radius: w, startAngle: .pi, endAngle: 0, clockwise: false)
            path.addLine(to: CGPoint(x: c.x + w, y: foot))
            path.closeSubpath()
        case .burst:
            path.addLines(between: (0..<28).map { i in
                let a = Double(i) * .pi / 14, d = i % 2 == 0 ? r * 1.04 : r * 0.8
                return CGPoint(x: c.x + cos(a) * d, y: c.y + sin(a) * d)
            })
            path.closeSubpath()
        case .bloom:
            path.addLines(between: (0..<180).map { i in
                let a = Double(i) * .pi / 90, d = r * (0.94 + 0.09 * cos(a * 8))
                return CGPoint(x: c.x + cos(a) * d, y: c.y + sin(a) * d)
            })
            path.closeSubpath()
        }
        return path
    }

    // MARK: Under a glass

    /// Where a glass touches the ground: the middle of its foot and how wide that is, in shares of its painted part.
    public static func stance(_ cup: CupCutout) -> (middle: Double, width: Double) {
        let w = 160, h = max(1, cup.image.height * w / max(1, cup.image.width))
        guard let film = PigmentEasel.canvas(w, h, scale: 1) else { return (0.5, 0.6) }
        PigmentEasel.put(cup.image, in: CGRect(x: 0, y: 0, width: w, height: h), on: film)
        guard let pixels = PigmentEasel.pixels(film) else { return (0.5, 0.6) }
        let foot = cup.bounds.maxY * Double(h), deep = cup.bounds.height * Double(h) * 0.07
        var left = w, right = -1
        for y in max(0, Int(foot - deep))..<min(h, max(1, Int(foot))) {
            for x in 0..<w where pixels.bytes[(y * w + x) * 4 + 3] > 70 { (left, right) = (min(left, x), max(right, x)) }
        }
        guard right > left else { return (0.5, 0.6) }
        let across = cup.bounds.width * Double(w)
        return ((Double(left + right + 1) / 2 - cup.bounds.minX * Double(w)) / across, Double(right - left + 1) / across)
    }

    /// The glass stands at `foot`, on the top of a cap in one colour; under it a body in one or two patterns that ends at `floor`.
    /// The cap is seen a little from above, as the glasses are.
    public func plinth(_ kind: Plinth, x: Double, foot: Double, floor: Double, width: Double, stance: Double, cap: RGB, fills: [Fill]) {
        let half = width / 2, deep = max(stance * 0.2, 20), top = foot - deep * 0.62, front = top + deep, edge = 24.0, under = front + edge
        // Shade goes warm, so that yellow turns to amber and not to mud.
        let bright = cap.mix(RGB(hex: "#FFFFFF"), 0.38), shade = RGB(r: cap.r * 0.84, g: cap.g * 0.68, b: cap.b * 0.62)
        func quad(_ y0: Double, _ w0: Double, _ y1: Double, _ w1: Double) -> CGPath {
            let path = CGMutablePath()
            path.addLines(between: [CGPoint(x: x - w0, y: y0), CGPoint(x: x + w0, y: y0), CGPoint(x: x + w1, y: y1), CGPoint(x: x - w1, y: y1)])
            path.closeSubpath()
            return path
        }
        /// An upright tube, round at the foot.
        func tube(_ y0: Double, _ y1: Double, _ w: Double) -> CGPath {
            let path = CGMutablePath(), k = deep / 2
            path.move(to: CGPoint(x: x - w, y: y0))
            path.addLine(to: CGPoint(x: x - w, y: y1))
            path.addCurve(to: CGPoint(x: x + w, y: y1), control1: CGPoint(x: x - w, y: y1 + k * 1.33), control2: CGPoint(x: x + w, y: y1 + k * 1.33))
            path.addLine(to: CGPoint(x: x + w, y: y0))
            path.closeSubpath()
            return path
        }
        let round = kind == .drum || kind == .bowl
        switch kind {
        case .drum: lay(tube(top + deep / 2, floor, half * 0.8), fills[0])
        case .box: lay(quad(under - 1, half * 0.84, floor, half * 0.84), fills[0])
        case .bowl:
            let path = CGMutablePath(), start = top + deep / 2, h = floor - start
            path.move(to: CGPoint(x: x - half * 0.9, y: start))
            path.addCurve(to: CGPoint(x: x, y: floor + 4), control1: CGPoint(x: x - half * 0.9, y: start + h * 0.72), control2: CGPoint(x: x - half * 0.5, y: floor + 4))
            path.addCurve(to: CGPoint(x: x + half * 0.9, y: start), control1: CGPoint(x: x + half * 0.5, y: floor + 4), control2: CGPoint(x: x + half * 0.9, y: start + h * 0.72))
            path.closeSubpath()
            lay(path, fills[0])
        case .steps:
            // A low one has no room for a step.
            let step = floor - under > 110 ? under + (floor - under) * 0.45 : floor
            lay(quad(under - 1, half * 0.76, step, half * 0.76), fills[0])
            if step < floor { lay(quad(step, half * 1.02, floor, half * 1.02), fills[1]) }
        case .foot: lay(quad(under - 1, half * 0.5, floor, half * 1.04), fills[0])
        case .tower:
            // Every second storey is a thin slab.
            let slab = 26.0, thick = (floor - under - slab * Double(fills.count / 2)) / Double((fills.count + 1) / 2), widths = [0.74, 1.0, 0.86, 1.12, 0.98]
            var y = under
            for (i, fill) in fills.enumerated() {
                let next = y + (i % 2 == 0 ? thick : slab), w = half * widths[i % widths.count]
                lay(quad(y - 1, w, next, w), fill)
                y = next
            }
        }
        // The cap, its lit top, and the glass's own shadow falling to one side of it.
        if round {
            lay(tube(top + deep / 2, front - deep / 2 + edge, half), .flat(cap))
            lay(CGPath(ellipseIn: CGRect(x: x - half, y: top, width: width, height: deep), transform: nil), .flat(bright))
        } else {
            lay(quad(front - 1, half, under, half), .flat(cap))
            lay(quad(top, half * 0.86, front, half), .flat(bright))
        }
        page.saveGState()
        page.addPath(round ? CGPath(ellipseIn: CGRect(x: x - half, y: top, width: width, height: deep), transform: nil) : quad(top, half * 0.86, front, half))
        page.clip()
        page.ink(shade)
        page.fillEllipse(in: CGRect(x: x - stance * 0.5, y: foot - deep * 0.56, width: stance * 1.18, height: deep * 0.64))
        page.restoreGState()
    }
}
