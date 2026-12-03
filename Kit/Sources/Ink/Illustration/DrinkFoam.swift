import Catalog
import SwiftUI

/// A stable meringue-like crown, distinct from the shallow crema of a sour or espresso martini.
/// Geometry stays in the glass's coordinates; the head grows continuously with the final pour.
enum DrinkFoam {
    struct Crown {
        let body: Path
        let top: Ellipse
        let cap: Path
        let crest: Path
        let emergence: Double
    }

    static func crown(spec: DrinkSpec, geometry: GlassGeometry) -> Crown? {
        guard spec.look.foam, spec.look.foamRise > 0 else { return nil }
        let t = min(1, max(0, (spec.pour - 0.70) / 0.30))
        guard t > 0 else { return nil }
        let emerge = t * t * t * (t * (t * 6 - 15) + 10)
        let rim = geometry.rim
        let surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * min(1, spec.look.fill) * min(1, spec.pour)
        let base = max(rim.center.y, surface)
        let rise = min(24, spec.look.foamRise) * emerge
        let rx = rim.rx - 1.1, left = rim.center.x - rx, right = rim.center.x + rx
        let top = Ellipse(center: CGPoint(x: rim.center.x, y: base - rise), rx: rx * 1.035, ry: rim.ry * 0.92)
        // A gently domed, asymmetric skin, rather than a perfect ellipse on a straight cylinder.
        // Keep the conceptual ellipse for the straw's contact and the perspective of the pores.
        let x = top.center.x, y = top.center.y, r = top.rx, d = top.ry
        var crest = Path()
        crest.move(to: CGPoint(x: x - r, y: y + 0.25))
        crest.addCurve(to: CGPoint(x: x - r * 0.10, y: y - d * 1.38),
                       control1: CGPoint(x: x - r * 0.96, y: y - d * 0.72),
                       control2: CGPoint(x: x - r * 0.45, y: y - d * 1.56))
        crest.addCurve(to: CGPoint(x: x + r, y: y - 0.1),
                       control1: CGPoint(x: x + r * 0.36, y: y - d * 1.12),
                       control2: CGPoint(x: x + r * 0.88, y: y - d * 1.08))
        var cap = crest
        cap.addCurve(to: CGPoint(x: x + r * 0.08, y: y + d * 0.88),
                     control1: CGPoint(x: x + r * 0.94, y: y + d * 0.75),
                     control2: CGPoint(x: x + r * 0.40, y: y + d * 1.03))
        cap.addCurve(to: CGPoint(x: x - r, y: y + 0.25),
                     control1: CGPoint(x: x - r * 0.35, y: y + d * 0.95),
                     control2: CGPoint(x: x - r * 0.88, y: y + d * 0.68))
        cap.closeSubpath()
        let bottom = base + 7 * emerge
        var body = Path()
        body.move(to: CGPoint(x: x - r, y: y + 0.25))
        body.addCurve(to: CGPoint(x: left, y: bottom),
                      control1: CGPoint(x: left - 1.8, y: base - rise * 0.65), control2: CGPoint(x: left + 0.7, y: bottom - 3))
        body.addCurve(to: CGPoint(x: right, y: bottom),
                      control1: CGPoint(x: rim.center.x - rx * 0.5, y: bottom + 3),
                      control2: CGPoint(x: rim.center.x + rx * 0.5, y: bottom + 2.4))
        body.addCurve(to: CGPoint(x: x + r, y: y - 0.1),
                      control1: CGPoint(x: right - 0.4, y: bottom - 3), control2: CGPoint(x: right + 2.0, y: base - rise * 0.55))
        body.closeSubpath()
        body = body.union(cap)
        return Crown(body: body, top: top, cap: cap, crest: crest, emergence: emerge)
    }

    static func draw(spec: DrinkSpec, geometry: GlassGeometry, context: inout GraphicsContext,
                     transform: CGAffineTransform, scale: CGFloat, theme: InkTheme) {
        guard let crown = crown(spec: spec, geometry: geometry) else { return }
        var foam = context
        foam.opacity *= crown.emergence
        let body = crown.body.applying(transform), top = crown.cap.applying(transform)
        let cream = RGB(hex: theme.isNight ? "#E9E2D3" : "#FBF6E9")
        let shade = cream.mix(RGB(hex: "#C2AD86"), 0.32)
        foam.drawLayer { volume in
            volume.fill(body, with: .linearGradient(Gradient(stops: [
                .init(color: cream.mix(shade, 0.22).color, location: 0),
                .init(color: cream.mix(RGB(hex: "#FFFFFF"), 0.2).color, location: 0.24),
                .init(color: cream.color, location: 0.62),
                .init(color: shade.color, location: 1),
            ]), startPoint: CGPoint(x: body.boundingRect.minX, y: body.boundingRect.midY),
                endPoint: CGPoint(x: body.boundingRect.maxX, y: body.boundingRect.midY)))
            // The wet lower edge blends into the drink, without a drawn horizontal seam.
            volume.blendMode = .destinationIn
            volume.fill(body, with: .linearGradient(Gradient(stops: [
                .init(color: .white, location: 0), .init(color: .white, location: 0.78),
                .init(color: .clear, location: 1),
            ]), startPoint: CGPoint(x: body.boundingRect.midX, y: body.boundingRect.minY),
                endPoint: CGPoint(x: body.boundingRect.midX, y: body.boundingRect.maxY)))
        }
        foam.fill(top, with: .linearGradient(Gradient(colors: [
            cream.mix(RGB(hex: "#FFFFFF"), 0.8).color,
            cream.mix(RGB(hex: "#FFFFFF"), 0.25).color,
        ]), startPoint: CGPoint(x: top.boundingRect.minX, y: top.boundingRect.minY),
            endPoint: CGPoint(x: top.boundingRect.maxX, y: top.boundingRect.maxY)))
        foam.grain(in: body, bounds: body.boundingRect, strength: 0.035, night: theme.isNight)
        let hair = Pen.hairline.scaled(scale, minimumWidth: 0.25)
        // A broken soft contour gives the head volume without outlining it as a separate lid.
        foam.ink(crown.crest.applying(transform), pen: hair,
                 color: theme.inkSoft.opacity(theme.artStyle == .watercolor ? 0.22 : 0.36), seed: spec.seed ^ 0xF04)
        DrinkFoamMaterial.draw(in: &foam, crown: crown, transform: transform, scale: scale, theme: theme)
        // A broken, moist highlight follows the soft front roll without outlining a lid.
        let e = crown.top
        var lip = Path()
        lip.move(to: CGPoint(x: e.center.x - e.rx * 0.68, y: e.center.y + e.ry * 0.47))
        lip.addQuadCurve(to: CGPoint(x: e.center.x + e.rx * 0.08, y: e.center.y + e.ry * 0.79),
                         control: CGPoint(x: e.center.x - e.rx * 0.30, y: e.center.y + e.ry * 0.88))
        lip.move(to: CGPoint(x: e.center.x + e.rx * 0.35, y: e.center.y + e.ry * 0.68))
        lip.addQuadCurve(to: CGPoint(x: e.center.x + e.rx * 0.62, y: e.center.y + e.ry * 0.49),
                         control: CGPoint(x: e.center.x + e.rx * 0.53, y: e.center.y + e.ry * 0.65))
        foam.stroke(lip.applying(transform), with: .color(theme.shine.opacity(0.85)),
                    style: StrokeStyle(lineWidth: 0.65 * scale, lineCap: .round))
        // Only the near lip crosses the foam; the rear lip is naturally hidden by the crown.
        if crown.top.center.y < geometry.rim.center.y {
            let rim = geometry.rim
            var front = Path()
            front.move(to: CGPoint(x: rim.center.x - rim.rx, y: rim.center.y))
            front.addCurve(to: CGPoint(x: rim.center.x + rim.rx, y: rim.center.y),
                           control1: CGPoint(x: rim.center.x - rim.rx, y: rim.center.y + rim.ry * 1.34),
                           control2: CGPoint(x: rim.center.x + rim.rx, y: rim.center.y + rim.ry * 1.34))
            foam.ink(front.applying(transform), pen: hair, color: theme.ink.opacity(0.65), seed: spec.seed ^ 0xF017)
        }
    }
}
