import Catalog
import SwiftUI

/// A fine, hollow drinking straw. Its lower end disappears into the opaque foam instead
/// of showing through the drink; the contact ellipse stays attached while the straw settles.
enum DrinkStraw {
    struct Shape {
        let stem: Path
        let mouth: Ellipse
        let contact: Ellipse
        let highlight: Path
        var bounds: CGRect { stem.boundingRect.union(mouth.path.boundingRect).union(contact.path.boundingRect) }
    }

    static func shape(spec: DrinkSpec, geometry: GlassGeometry) -> Shape? {
        guard spec.look.straw else { return nil }
        let crown = DrinkFoam.crown(spec: spec, geometry: geometry)
        let rim = geometry.rim
        let surface = crown?.top ?? rim
        let contact = Ellipse(center: CGPoint(x: surface.center.x - surface.rx * 0.30,
                                              y: surface.center.y + surface.ry * 0.08), rx: 1.75, ry: 0.65)
        let mouth = Ellipse(center: CGPoint(x: contact.center.x - 2.3, y: contact.center.y - 17), rx: 0.85, ry: 0.38)
        let stem = Path { p in
            p.move(to: CGPoint(x: mouth.center.x - mouth.rx, y: mouth.center.y))
            p.addLine(to: CGPoint(x: contact.center.x - 0.85, y: contact.center.y + 3))
            p.addQuadCurve(to: CGPoint(x: contact.center.x + 0.85, y: contact.center.y + 3),
                           control: CGPoint(x: contact.center.x, y: contact.center.y + 3.4))
            p.addLine(to: CGPoint(x: mouth.center.x + mouth.rx, y: mouth.center.y))
            p.closeSubpath()
        }
        let highlight = Path { p in
            p.move(to: CGPoint(x: mouth.center.x - 0.30, y: mouth.center.y + 1.4))
            p.addLine(to: CGPoint(x: contact.center.x - 0.30, y: contact.center.y + 1))
        }
        return Shape(stem: stem, mouth: mouth, contact: contact, highlight: highlight)
    }

    static func draw(spec: DrinkSpec, geometry: GlassGeometry, context: inout GraphicsContext,
                     transform: CGAffineTransform, scale: CGFloat, theme: InkTheme) {
        guard spec.pour >= 0.999, spec.garnishDrop > 0, let shape = shape(spec: spec, geometry: geometry) else { return }
        let progress = min(1, max(0, spec.garnishDrop))
        var layer = context
        layer.opacity *= min(1, progress * 3)
        let contact = shape.contact
        let settling = CGAffineTransform(translationX: -0.8 * (1 - progress), y: -8 * (1 - progress))
        let placed = settling.concatenating(transform)
        // The depression is behind the tube; its near lip hides the submerged section.
        layer.fill(contact.path.applying(transform), with: .color(theme.inkSoft.opacity(0.18 * progress)))
        var tube = layer
        tube.clip(to: Path(CGRect(x: -100, y: -150, width: 300, height: contact.center.y + 150 + 0.35)).applying(transform))
        tube.fill(shape.stem.applying(placed), with: .color(Color(hex: theme.isNight ? "#A4A59A" : "#50564F")))
        tube.stroke(shape.highlight.applying(placed), with: .color(theme.shine.opacity(0.4)),
                    style: StrokeStyle(lineWidth: 0.26 * scale, lineCap: .round))
        tube.fill(shape.mouth.path.applying(placed), with: .color(theme.ink))
        tube.stroke(shape.mouth.path.applying(placed), with: .color(theme.shine.opacity(0.55)), lineWidth: 0.22 * scale)
        let front = Path { p in
            p.move(to: CGPoint(x: contact.center.x - contact.rx, y: contact.center.y + 0.2))
            p.addQuadCurve(to: CGPoint(x: contact.center.x + contact.rx, y: contact.center.y + 0.2),
                           control: CGPoint(x: contact.center.x, y: contact.center.y + 1.25))
        }
        layer.stroke(front.applying(transform), with: .color(Color(hex: theme.isNight ? "#E9E2D3" : "#FCFAF1")),
                     style: StrokeStyle(lineWidth: 0.65 * scale, lineCap: .round))
    }
}
