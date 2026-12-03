import SwiftUI

/// A small, seekable gravity jet: volume changes its width, acceleration narrows the falling
/// column, and a moving head/tail gives it an arrival and a clean break. No frame history is needed.
struct MixingLiquidJet {
    let stream: MixingMotion.Stream
    let end: CGPoint
    let viscosity: Double

    var flight: Double { min(0.14, max(0.045, sqrt(max(1, end.y - stream.from.y) / 900))) }
    var head: Double { min(1, max(0, stream.elapsed / flight)) }
    var tail: Double {
        let remaining = stream.duration - stream.elapsed
        return MixingStoryboard.ease(1 - max(0, remaining) / min(flight * 0.6, stream.duration * 0.1))
    }
    func point(_ t: Double) -> CGPoint {
        let fall = stream.guided ? t : 0.16 * t + 0.84 * t * t
        let quiver = sin(t * 15 - stream.elapsed * 22) * sin(t * .pi) * (stream.guided ? 0 : 0.35) / viscosity
        return CGPoint(x: stream.from.x + (end.x - stream.from.x) * t + quiver,
                       y: stream.from.y + (end.y - stream.from.y) * fall)
    }
    func radius(_ t: Double) -> Double {
        let source = stream.source == "jigger" ? 1.8 : (stream.source == "fineStrainer" ? 1.0 : 1.55)
        let narrowing = 1 / sqrt(1 + t * 1.6)
        let pulse = 1 + sin(t * 20 - stream.elapsed * 25) * 0.055
        return source * viscosity * sqrt(max(0, stream.strength)) * narrowing * pulse
    }
    var ribbon: Path {
        guard head > tail else { return Path() }
        let samples = (0...20).map { tail + (head - tail) * Double($0) / 20 }
        return Path { p in
            for (index, t) in samples.enumerated() {
                let a = point(t)
                let next = point(min(1, t + 0.005)), prior = point(max(0, t - 0.005))
                let length = max(0.01, hypot(next.x - prior.x, next.y - prior.y))
                let r = radius(t)
                let edge = CGPoint(x: a.x - (next.y - prior.y) / length * r,
                                   y: a.y + (next.x - prior.x) / length * r)
                if index == 0 { p.move(to: edge) } else { p.addLine(to: edge) }
            }
            for t in samples.reversed() {
                let a = point(t)
                let next = point(min(1, t + 0.005)), prior = point(max(0, t - 0.005))
                let length = max(0.01, hypot(next.x - prior.x, next.y - prior.y))
                let r = radius(t)
                p.addLine(to: CGPoint(x: a.x + (next.y - prior.y) / length * r,
                                     y: a.y - (next.x - prior.x) / length * r))
            }
            p.closeSubpath()
        }
    }
    func draw(theme: InkTheme, color: RGB, in context: inout GraphicsContext) {
        let path = ribbon
        context.fill(path, with: .color(theme.illustrationPaper.mix(color, 0.76).color))
        context.stroke(path, with: .color(theme.inkSoft.opacity(0.48 * stream.strength)), lineWidth: 0.42)
        // Short travelling highlights read as moving liquid, without turning the stream into a rope.
        for i in 0..<2 {
            let phase = (stream.elapsed * 2.8 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)
            let a = max(tail, phase), b = min(head, phase + 0.20)
            guard b > a else { continue }
            var shine = Path()
            for n in 0...5 {
                let t = a + (b - a) * Double(n) / 5
                let pt = point(t)
                if n == 0 { shine.move(to: pt) } else { shine.addLine(to: pt) }
            }
            context.stroke(shine, with: .color(theme.shine.opacity(0.8 * stream.strength)),
                           style: StrokeStyle(lineWidth: 0.65, lineCap: .round))
        }
        // Surface tension gathers the last narrow section into a separated bead as the wrist closes.
        if tail > 0, tail < head {
            let pt = point(max(0, tail - 0.07))
            let r = max(0.35, radius(tail) * 1.1)
            context.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r * 1.6,
                                               width: r * 2, height: r * 3.2)),
                         with: .color(theme.illustrationPaper.mix(color, 0.80).color))
        }
    }

    func impact(theme: InkTheme, color: RGB, in context: inout GraphicsContext) {
        guard head >= 1 else { return }
        let energy = stream.strength * min(1, max(0.15, (end.y - stream.from.y) / 65))
        let age = max(0, stream.elapsed - flight)
        // Incoming liquid briefly folds below the surface before blending into the drink.
        let depth = 9 + energy * 13
        var fold = Path()
        fold.move(to: CGPoint(x: end.x - 1.4, y: end.y))
        fold.addCurve(to: CGPoint(x: end.x + 4, y: end.y + depth),
                      control1: CGPoint(x: end.x - 4, y: end.y + depth * 0.45),
                      control2: CGPoint(x: end.x + 7, y: end.y + depth * 0.6))
        context.stroke(fold, with: .color(theme.illustrationPaper.mix(color, 0.8).color.opacity(energy * 0.24)),
                       style: StrokeStyle(lineWidth: 3, lineCap: .round))
        for i in 0..<3 {
            let phase = (age * 2.6 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let radius = 2.5 + phase * 14
            let opacity = (1 - phase) * energy
            let ring = Path(ellipseIn: CGRect(x: end.x - radius, y: end.y - radius * 0.17,
                                             width: radius * 2, height: radius * 0.34))
            context.stroke(ring, with: .color(theme.shine.opacity(opacity * 0.7)), lineWidth: 0.75)
            context.stroke(ring, with: .color(theme.inkSoft.opacity(opacity * 0.17)), lineWidth: 0.35)
        }
        // Tiny entrained bubbles remain inside the receiver, not a decorative spray outside it.
        for i in 0..<3 {
            let phase = (age * 2.1 + Double(i) * 0.31).truncatingRemainder(dividingBy: 1)
            let x = end.x + sin(Double(i) * 3 + age * 4) * (2 + phase * 4)
            let y = end.y + 2 + (1 - phase) * 7
            let r = 0.55 + phase * 0.45
            context.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r * 0.7, width: 2 * r, height: 1.4 * r)),
                           with: .color(theme.shine.opacity(energy * (1 - phase) * 0.6)), lineWidth: 0.55)
        }
    }
}
