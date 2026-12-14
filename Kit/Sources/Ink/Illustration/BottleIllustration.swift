import Catalog
import SwiftUI

/// A hand-drawn bottle, can or fruit for the cabinet shelf. Drawn in a 60 × 100 design space, ground at y = 98.
public struct BottleIllustration: View {
    let vessel: VesselShape
    let color: String
    let seed: UInt64
    let uncapped: Bool
    private var motif: String?
    @Environment(\.inkTheme) private var theme

    public init(vessel: VesselShape, color: String, seed: UInt64, uncapped: Bool = false) {
        self.vessel = vessel
        self.color = color
        self.seed = seed
        self.uncapped = uncapped
    }

    public init(_ ingredient: Ingredient) {
        self.init(vessel: ingredient.vessel, color: ingredient.color, seed: InkRandom.hash(ingredient.id.rawValue))
        motif = CoastArt.motif(ingredient.id.rawValue)
    }

    public var body: some View {
        Group {
            if let motif, theme.artStyle == .riso {
                // The cabinet trims each shelf to its tallest vessel. Keep that measured
                // headroom and bottom edge so short objects still stand on the plank.
                GeometryReader { box in
                    FolioPlate(motif)
                        .frame(width: box.size.width, height: box.size.height * (1 - Self.headroom(for: vessel)), alignment: .bottom)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            } else {
                Canvas { context, size in
                    BottleRenderer(vessel: vessel, color: color, seed: seed, theme: theme).draw(in: &context, size: size, uncapped: uncapped)
                }
            }
        }
        .aspectRatio(60 / 100, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct BottleRenderer {
    let vessel: VesselShape
    let color: String
    let seed: UInt64
    let theme: InkTheme

    func draw(in context: inout GraphicsContext, size: CGSize, uncapped: Bool = false) {
        let watercolor = theme.artStyle == .watercolor
        let scale = min(size.width / 60, size.height / 100)
        let origin = CGPoint(x: (size.width - 60 * scale) / 2, y: size.height - 100 * scale)
        let toView = CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: scale, y: scale)
        var random = InkRandom(seed: seed)
        let pen = (watercolor ? Pen.nib : Pen.regular).scaled(scale * 0.9, minimumWidth: watercolor ? 0.5 : 0.8)
        let fine = (watercolor ? Pen.hairline : Pen.fine).scaled(scale, minimumWidth: watercolor ? 0.35 : 0.55)
        let parts = Self.parts(for: vessel)
        let offset = CGAffineTransform(translationX: parts.fillOffset.width * scale, y: parts.fillOffset.height * scale)
        let bounds = CGRect(origin: .zero, size: size)
        let tint = RGB(hex: color)
        let paper = theme.illustrationPaper

        for fill in parts.fills {
            if uncapped, case .cap = fill.role { continue }
            let path = fill.path.applying(toView).applying(offset)
            let rgb: RGB
            switch fill.role {
            case .body: rgb = paper.mix(tint, parts.clearBody ? 0.45 : 0.9)
            case .label: rgb = parts.clearBody ? paper.mix(RGB(hex: "#FFFDF6"), 0.6) : paper.mix(RGB(r: 1, g: 1, b: 1), 0.5)
            case .accent: rgb = tint.mix(RGB(r: 0, g: 0, b: 0), 0.18)
            case .cap: rgb = theme.isNight ? RGB(hex: "#8A8178") : RGB(hex: "#3A332D")
            case .leaf: rgb = RGB(hex: "#5E9B4C")
            case .metal: rgb = paper.mix(RGB(hex: "#B8BDB7"), 0.65)
            case .shade: rgb = paper.mix(tint, 0.9).mix(RGB(hex: "#352D26"), 0.16)
            }
            if watercolor {
                paintWash(fill, rgb: rgb, tint: tint, clearBody: parts.clearBody, in: &context, toView: toView,
                          scale: scale, seed: random.next(), detail: scale >= 1.6 ? 1 : 0.5)
                continue
            }
            context.fill(path, with: .color(rgb.color))
            context.grain(in: path, bounds: bounds, strength: 0.5, night: theme.isNight)
        }
        for detail in parts.details + (uncapped ? [] : parts.capDetails) {
            context.ink(detail.applying(toView), pen: fine, color: theme.ink.opacity(0.55), seed: random.next())
        }
        let separateCap = parts.fills.contains { if case .cap = $0.role { true } else { false } }
        for (index, stroke) in parts.strokes.enumerated() {
            if uncapped && separateCap && index == 1 { continue }
            context.ink(stroke.applying(toView), pen: pen, color: theme.ink, seed: random.next())
        }
        if uncapped, vessel == .can {
            // The can's pouring contact is at the right of the lid, not at its pull ring.
            let opening = Path(ellipseIn: CGRect(x: 36, y: 38.7, width: 5, height: 2.3)).applying(toView)
            context.fill(opening, with: .color(Color(hex: "#40362E")))
        }
        if uncapped, let lip = parts.openLip {
            // Removing the cap reveals glass, not two severed neck lines. Keep the outlet at
            // the centre of this rolled lip so the stream is attached to the visible opening.
            let outer = Path(ellipseIn: lip).applying(toView)
            context.fill(outer, with: .color(paper.mix(tint, 0.12).color))
            context.ink(outer, pen: fine, color: theme.ink, seed: seed ^ 0xB011)
            let inner = Path(ellipseIn: lip.insetBy(dx: 1.0, dy: 0.8)).applying(toView)
            context.fill(inner, with: .color(theme.inkSoft.opacity(0.40)))
            var collar = Path()
            collar.move(to: CGPoint(x: lip.minX + 0.5, y: lip.midY + 3.1))
            collar.addQuadCurve(to: CGPoint(x: lip.maxX - 0.5, y: lip.midY + 3.1),
                                control: CGPoint(x: lip.midX, y: lip.midY + 4.6))
            context.ink(collar.applying(toView), pen: fine, color: theme.inkSoft.opacity(0.65), seed: seed ^ 0xB012)
        }
        if parts.clearBody {
            var shine = Path()
            shine.move(to: CGPoint(x: parts.shineX, y: 56))
            shine.addLine(to: CGPoint(x: parts.shineX, y: 80))
            var bold = fine
            bold.width *= 1.8
            context.ink(shine.applying(toView), pen: bold, color: theme.shine.opacity(0.85), seed: random.next())
        }
    }

    private func paintWash(_ fill: (path: Path, role: Role), rgb: RGB, tint: RGB, clearBody: Bool, in context: inout GraphicsContext,
                           toView: CGAffineTransform, scale: CGFloat, seed: UInt64, detail: Double) {
        let path = fill.path.applying(toView)
        let pigment: RGB, strength: Double, lift: Double
        switch fill.role {
        case .body: (pigment, strength, lift) = (tint, clearBody ? 0.62 : 0.92, 0.5)
        case .label:
            context.fill(path, with: .color(rgb.color))
            (pigment, strength, lift) = (RGB(hex: "#EFE4CC"), 0.3, 0.6)
        case .accent, .shade: (pigment, strength, lift) = (tint.glazed(0.5), 0.9, 0.2)
        case .cap, .leaf, .metal: (pigment, strength, lift) = (rgb, 0.92, 0.3)
        }
        context.wash(path, color: pigment, theme: theme, scale: scale, seed: seed, strength: strength, edge: 0.6, lift: lift, detail: detail)
    }

    enum Role { case body, label, accent, cap, leaf, metal, shade }

    struct Parts {
        var strokes: [Path] = []
        var details: [Path] = []
        var capDetails: [Path] = []
        var fills: [(path: Path, role: Role)] = []
        var clearBody = true
        var shineX: CGFloat = 20
        var fillOffset = CGSize(width: 1.1, height: 0.9)
        /// The actual open lip, in the same 60 × 100 space as the drawing.
        var outlet = CGPoint(x: 30, y: 40)
        var openLip: CGRect?
    }

    /// Outline of a bottle given half-widths at key heights (shoulder → base), mirrored around x = 30.
    static func bottle(neckTop: CGFloat, neckHalf: CGFloat, shoulderY: CGFloat, bodyHalf: CGFloat, round: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 30 - neckHalf, y: neckTop))
        path.addLine(to: CGPoint(x: 30 - neckHalf, y: shoulderY - round * 1.4))
        path.addQuadCurve(to: CGPoint(x: 30 - bodyHalf, y: shoulderY + round), control: CGPoint(x: 30 - bodyHalf, y: shoulderY - round * 0.6))
        path.addLine(to: CGPoint(x: 30 - bodyHalf, y: 95))
        path.addQuadCurve(to: CGPoint(x: 30 + bodyHalf, y: 95), control: CGPoint(x: 30, y: 99))
        path.addLine(to: CGPoint(x: 30 + bodyHalf, y: shoulderY + round))
        path.addQuadCurve(to: CGPoint(x: 30 + neckHalf, y: shoulderY - round * 1.4), control: CGPoint(x: 30 + bodyHalf, y: shoulderY - round * 0.6))
        path.addLine(to: CGPoint(x: 30 + neckHalf, y: neckTop))
        return path
    }

    static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, radius: CGFloat = 1) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius)
    }

    static func parts(for vessel: VesselShape) -> Parts {
        var parts = Parts()
        switch vessel {
        case .tallBottle, .roundBottle, .squareBottle, .slimBottle, .wineBottle, .squatBottle, .syrupBottle, .smallBottle:
            let spec: (neckTop: CGFloat, neck: CGFloat, shoulder: CGFloat, body: CGFloat, round: CGFloat, label: (CGFloat, CGFloat))
            switch vessel {
            case .tallBottle: spec = (8, 4.2, 36, 13, 6, (52, 26))
            case .roundBottle: spec = (14, 4.4, 42, 15.5, 9, (56, 24))
            case .squareBottle: spec = (16, 4.6, 36, 16, 3, (50, 28))
            case .slimBottle: spec = (6, 3.6, 40, 11, 7, (55, 25))
            case .wineBottle: spec = (4, 3.8, 40, 12.5, 10, (58, 24))
            case .squatBottle: spec = (30, 4.4, 50, 18, 6, (62, 20))
            case .syrupBottle: spec = (34, 3.6, 52, 12, 6, (64, 18))
            default: spec = (34, 4.8, 50, 11.5, 5, (60, 20))
            }
            let outline = bottle(neckTop: spec.neckTop, neckHalf: spec.neck, shoulderY: spec.shoulder, bodyHalf: spec.body, round: spec.round)
            parts.outlet = CGPoint(x: 30, y: spec.neckTop)
            parts.openLip = CGRect(x: 30 - spec.neck - 0.5, y: spec.neckTop - 1.8,
                                   width: spec.neck * 2 + 1, height: 3.6)
            var body = outline
            body.closeSubpath()
            parts.fills.append((body, .body))
            let label = rect(30 - spec.body + 2.5, spec.label.0, spec.body * 2 - 5, spec.label.1, radius: 1.5)
            parts.fills.append((label, .label))
            let band = rect(30 - spec.body + 2.5, spec.label.0 + spec.label.1 * 0.62, spec.body * 2 - 5, spec.label.1 * 0.16, radius: 0.5)
            parts.fills.append((band, .accent))
            let cap = rect(30 - spec.neck - 0.6, spec.neckTop - 6, spec.neck * 2 + 1.2, 7, radius: 1.2)
            parts.fills.append((cap, .cap))
            parts.strokes = [outline, cap]
            parts.details = [label]
            parts.clearBody = vessel != .wineBottle && vessel != .squatBottle
            parts.shineX = 30 - spec.body + 5
            // A couple of hand-written "label lines".
            for i in 0..<2 {
                var line = Path()
                let y = spec.label.0 + 5 + CGFloat(i) * 5
                line.move(to: CGPoint(x: 30 - spec.body * 0.55, y: y))
                line.addLine(to: CGPoint(x: 30 + spec.body * (i == 0 ? 0.5 : 0.25), y: y))
                parts.details.append(line)
            }
        case .dasher:
            parts.outlet = CGPoint(x: 30, y: 46)
            let outline = bottle(neckTop: 46, neckHalf: 3, shoulderY: 60, bodyHalf: 9, round: 5)
            var body = outline
            body.closeSubpath()
            parts.fills.append((body, .body))
            let cap = rect(26.4, 38, 7.2, 9, radius: 1.5)
            parts.fills.append((cap, .accent))
            parts.strokes = [outline, cap]
            parts.clearBody = false
            addPaperLabel(to: &parts, in: CGRect(x: 23.5, y: 68, width: 13, height: 18))
        case .can:
            parts.outlet = CGPoint(x: 40, y: 40)
            var outline = Path()
            outline.move(to: CGPoint(x: 18, y: 40))
            outline.addLine(to: CGPoint(x: 17, y: 44))
            outline.addLine(to: CGPoint(x: 17, y: 92))
            outline.addLine(to: CGPoint(x: 19, y: 96))
            outline.addQuadCurve(to: CGPoint(x: 41, y: 96), control: CGPoint(x: 30, y: 99))
            outline.addLine(to: CGPoint(x: 43, y: 92))
            outline.addLine(to: CGPoint(x: 43, y: 44))
            outline.addLine(to: CGPoint(x: 42, y: 40))
            var top = Path()
            top.addEllipse(in: CGRect(x: 18, y: 37.5, width: 24, height: 5))
            var body = outline
            body.closeSubpath()
            parts.fills.append((body, .body))
            parts.strokes = [outline, top]
            parts.clearBody = false
            parts.fillOffset = .zero
            finishCan(&parts)
        case .carton:
            parts.outlet = CGPoint(x: 30, y: 28)
            var outline = Path()
            outline.move(to: CGPoint(x: 16, y: 40))
            outline.addLine(to: CGPoint(x: 16, y: 96))
            outline.addLine(to: CGPoint(x: 44, y: 96))
            outline.addLine(to: CGPoint(x: 44, y: 40))
            outline.addLine(to: CGPoint(x: 30, y: 28))
            outline.closeSubpath()
            var crease = Path()
            crease.move(to: CGPoint(x: 16, y: 40))
            crease.addLine(to: CGPoint(x: 44, y: 40))
            parts.fills.append((outline, .body))
            parts.strokes = [outline, crease]
            parts.clearBody = false
            parts.fillOffset = .zero
            finishCarton(&parts)
        case .fruit:
            var fruit = Path()
            fruit.addEllipse(in: CGRect(x: 12, y: 62, width: 36, height: 32))
            var nub = Path()
            nub.move(to: CGPoint(x: 47, y: 77))
            nub.addLine(to: CGPoint(x: 50.5, y: 77.5))
            parts.fills.append((fruit, .body))
            var leaf = Path()
            leaf.move(to: CGPoint(x: 30, y: 63))
            leaf.addQuadCurve(to: CGPoint(x: 40, y: 55), control: CGPoint(x: 32, y: 54))
            leaf.addQuadCurve(to: CGPoint(x: 30, y: 63), control: CGPoint(x: 39, y: 63))
            parts.fills.append((leaf, .leaf))
            parts.strokes = [fruit, nub, leaf]
            var dimple = Path()
            dimple.move(to: CGPoint(x: 20, y: 72))
            dimple.addQuadCurve(to: CGPoint(x: 18, y: 82), control: CGPoint(x: 17, y: 76))
            parts.details = [dimple]
            parts.clearBody = false
        case .leaf:
            var stem = Path()
            stem.move(to: CGPoint(x: 30, y: 96))
            stem.addQuadCurve(to: CGPoint(x: 32, y: 50), control: CGPoint(x: 27, y: 72))
            parts.strokes = [stem]
            for (i, y) in [86, 76, 66, 56].enumerated() {
                let side: CGFloat = i % 2 == 0 ? -1 : 1
                var leaf = Path()
                let base = CGPoint(x: 30 + CGFloat(i) * 0.4, y: CGFloat(y))
                leaf.move(to: base)
                leaf.addQuadCurve(to: CGPoint(x: base.x + side * 15, y: base.y - 7), control: CGPoint(x: base.x + side * 7, y: base.y - 9))
                leaf.addQuadCurve(to: base, control: CGPoint(x: base.x + side * 9, y: base.y + 2))
                parts.fills.append((leaf, .leaf))
                parts.strokes.append(leaf)
            }
            parts.clearBody = false
        case .jar:
            var outline = Path()
            outline.addRoundedRect(in: CGRect(x: 15, y: 54, width: 30, height: 42), cornerSize: CGSize(width: 6, height: 6))
            let lid = rect(13, 46, 34, 9, radius: 2)
            parts.fills.append((outline, .body))
            parts.fills.append((lid, .cap))
            parts.strokes = [outline, lid]
            parts.clearBody = false
            parts.fillOffset = .zero
            finishJar(&parts)
        case .egg:
            var egg = Path()
            egg.move(to: CGPoint(x: 30, y: 58))
            egg.addCurve(to: CGPoint(x: 30, y: 96), control1: CGPoint(x: 12, y: 60), control2: CGPoint(x: 12, y: 96))
            egg.addCurve(to: CGPoint(x: 30, y: 58), control1: CGPoint(x: 48, y: 96), control2: CGPoint(x: 48, y: 60))
            parts.fills.append((egg, .body))
            parts.strokes = [egg]
            parts.clearBody = false
        }
        return parts
    }
}
