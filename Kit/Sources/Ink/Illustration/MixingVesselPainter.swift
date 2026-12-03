import Catalog
import SwiftUI

/// Vessel-specific construction around a shared physical mouth and base. Motion clips operate on
/// contact points; switching from a mixing glass to a blender does not fork the timeline engine.
struct MixingVesselPainter {
    let vessel: PreparationProgram.Vessel
    let theme: InkTheme
    private var geometry: MixingVesselGeometry { .init(vessel: vessel) }
    var polygon: [CGPoint] { geometry.polygon }
    var body: Path { geometry.body }
    var interior: Path { geometry.interior }
    var outline: Path { geometry.outline }
    var mouthY: Double { geometry.mouthY }
    var bottomY: Double { geometry.bottomY }

    func details(active: Double, time: Double, in c: inout GraphicsContext) {
        func line(_ p: Path, width: Double = 0.8) {
            c.ink(p, pen: Pen(width: width, wobble: 0.3), color: theme.inkSoft, seed: 2450)
        }
        c.ink(geometry.rim.path, pen: theme.artStyle == .watercolor ? .nib : .regular, color: theme.ink, seed: 2450)
        if [.shaker, .mixingGlass, .pitcher].contains(vessel) {
            var floor = Path()
            floor.move(to: CGPoint(x: -geometry.heelWidth + 1.8, y: geometry.heelY - 7))
            floor.addQuadCurve(to: CGPoint(x: geometry.heelWidth - 1.8, y: geometry.heelY - 7),
                               control: CGPoint(x: 0, y: geometry.heelY + 2))
            c.ink(floor, pen: Pen(width: 0.7, wobble: 0.2), color: theme.inkSoft.opacity(0.5), seed: 2451)
        }
        switch vessel {
        case .shaker:
            let innerLip = Path(ellipseIn: CGRect(x: -32.7, y: -87.7, width: 65.4, height: 5.4))
            c.stroke(innerLip, with: .color(theme.inkSoft.opacity(0.45)), lineWidth: 0.55)
        case .mixingGlass:
            // Keep the mouth a single open ellipse; a separate folded lip looked like a loose ring.
            for i in 0..<5 {
                let x = Double(i - 2) * 10
                var facet = Path()
                facet.move(to: CGPoint(x: x, y: 10 + abs(Double(i - 2)) * 3))
                facet.addLine(to: CGPoint(x: x * 0.86, y: 39 + (1 - abs(Double(i - 2)) / 2) * 3))
                c.ink(facet, pen: Pen(width: 0.55, wobble: 0.12), color: theme.inkFaint.opacity(0.55), seed: UInt64(2455 + i))
            }
        case .blender:
            var handle = Path()
            handle.move(to: CGPoint(x: 34, y: -63))
            handle.addCurve(to: CGPoint(x: 29, y: 1), control1: CGPoint(x: 65, y: -70), control2: CGPoint(x: 67, y: 6))
            line(handle, width: 2)
            if active > 0 {
                var blades = Path()
                blades.move(to: CGPoint(x: -18, y: 11))
                blades.addLine(to: CGPoint(x: 18, y: 5))
                blades.move(to: CGPoint(x: -18, y: 5))
                blades.addLine(to: CGPoint(x: 18, y: 11))
                line(blades)
                for i in 0..<3 {
                    var vortex = Path()
                    vortex.addArc(
                        center: .zero, radius: Double(12 + i * 6), startAngle: .degrees(time * 600 + Double(i) * 80),
                        endAngle: .degrees(time * 600 + Double(i) * 80 + 220), clockwise: false)
                    vortex = vortex.applying(CGAffineTransform(scaleX: 1, y: 0.24)).applying(
                        CGAffineTransform(translationX: 0, y: -12 - Double(i) * 14))
                    c.stroke(vortex, with: .color(theme.shine.opacity(active * 0.7)), lineWidth: 1)
                }
            }
        case .saucepan:
            var handle = Path()
            handle.move(to: CGPoint(x: 43, y: -19))
            handle.addLine(to: CGPoint(x: 92, y: -27))
            handle.addQuadCurve(to: CGPoint(x: 94, y: -18), control: CGPoint(x: 101, y: -24))
            handle.addLine(to: CGPoint(x: 42, y: -8))
            line(handle, width: 1.8)
            if active > 0 {
                steam(from: CGPoint(x: 0, y: -40), amount: active, time: time, in: &c)
            }
        case .bowl:
            var lip = Path()
            lip.addEllipse(in: CGRect(x: -48, y: -41, width: 96, height: 12))
            line(lip)
        case .pitcher:
            var handle = Path()
            handle.move(to: CGPoint(x: 34, y: -65))
            handle.addCurve(
                to: CGPoint(x: 31, y: 28), control1: CGPoint(x: 76, y: -68), control2: CGPoint(x: 76, y: 31))
            line(handle, width: 2)
        default: break
        }
    }

    /// The front rim passes in front of an inserted spring. A light glass tint lets the lower
    /// turns remain visible inside the bowl instead of looking bolted onto its outside.
    func strainerSeat(in c: inout GraphicsContext) {
        c.fill(geometry.frontRimBand(height: 10), with: .color(theme.shine.opacity(theme.isNight ? 0.12 : 0.24)))
        c.fill(geometry.frontRimBand(height: 1.5), with: .color(theme.paper))
        c.ink(geometry.frontRim, pen: .regular, color: theme.ink, seed: 2450)
    }

    func reflections(in c: inout GraphicsContext) {
        var glass = c
        glass.clip(to: body)
        let left = -geometry.halfWidth + 6
        let top = mouthY + 14
        let bottom = bottomY - 8
        let reflection = Path { p in
            p.move(to: CGPoint(x: left, y: top))
            p.addLine(to: CGPoint(x: left + 2.6, y: top + 9))
            p.addLine(to: CGPoint(x: left + 8, y: bottom))
            p.addLine(to: CGPoint(x: left + 4.8, y: bottom - 7))
            p.closeSubpath()
        }
        glass.fill(reflection, with: .color(theme.shine.opacity(theme.isNight ? 0.46 : 0.78)))
        var glint = Path()
        glint.move(to: CGPoint(x: geometry.halfWidth - 6.5, y: top + 17))
        glint.addLine(to: CGPoint(x: geometry.halfWidth - 9.5, y: top + 47))
        glass.ink(
            glint, pen: Pen(width: 0.7, wobble: 0.13, taper: 3, overshoot: 0),
            color: theme.shine.opacity(0.65), seed: 2453)
    }

    /// Stationary appliances are separate from their removable jar/pan.
    func appliance(active: Double, in c: inout GraphicsContext) {
        if vessel == .blender {
            let base = Path(roundedRect: CGRect(x: -35, y: 22, width: 70, height: 35), cornerRadius: 7)
            c.fill(base, with: .color(theme.paperShade))
            c.ink(base, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.inkSoft, seed: 2460)
            let button = Path(ellipseIn: CGRect(x: -5, y: 35, width: 10, height: 10))
            c.fill(button, with: .color(active > 0.01 ? theme.accent : theme.inkFaint))
            c.ink(button, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.inkSoft, seed: 2461)
        } else if vessel == .saucepan {
            let stove = Path(roundedRect: CGRect(x: -50, y: 51, width: 100, height: 11), cornerRadius: 4)
            c.fill(stove, with: .color(theme.paperShade))
            c.ink(stove, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.inkSoft, seed: 2462)
            c.stroke(
                Path(ellipseIn: CGRect(x: -30, y: 48, width: 60, height: 6)),
                with: .color(theme.accent.opacity(active * 0.55)), lineWidth: 2)
        }
    }

    func steam(from origin: CGPoint, amount: Double, time: Double, in c: inout GraphicsContext) {
        for i in 0..<4 {
            let t = (time * 0.45 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1)
            let x = origin.x + Double(i - 2) * 13
            let y = origin.y - t * 47
            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            p.addCurve(
                to: CGPoint(x: x + 3, y: y - 20), control1: CGPoint(x: x - 7, y: y - 6),
                control2: CGPoint(x: x + 10, y: y - 13))
            c.stroke(
                p, with: .color(theme.inkFaint.opacity(amount * sin(t * .pi) * 0.65)),
                style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        }
    }
}
