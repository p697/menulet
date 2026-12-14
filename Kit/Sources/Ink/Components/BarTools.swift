import Catalog
import SwiftUI

/// Things on the bar besides the bottles: tools, an empty glass, ice.
public enum BarTool: Hashable, Sendable {
    case shaker, strainer, muddler, barSpoon, blender, jigger
    /// Cut-glass stirring vessel, for stirred drinks served without ice.
    case mixingGlass
    /// The empty glass the drink is served in.
    case glass(Glassware)
    /// Ice as it goes into the glass or tin. `.none` draws nothing.
    case ice(Ice)

    /// Share one scale across the live guide and its paper fallback. This
    /// is the width of a detached accessory in units of the stage height.
    public var vignetteSize: CGFloat {
        switch self {
        case .jigger: 0.31
        case .muddler, .barSpoon, .strainer: 0.39
        case .mixingGlass, .ice: 0.47
        case .shaker: 0.52
        case .blender: 0.66
        case .glass: 0
        }
    }

    /// Small static prints for the preparation shelf and recipe cards. Never
    /// decode these on a film frame; moving tools have their own geometry.
    var printKey: String? {
        switch self {
        case .glass(let kind): "glass-" + kind.rawValue
        case .ice(.none), .ice(.hot): nil
        case .ice(let kind): "ice-" + kind.rawValue
        case .shaker: "tool-shaker"
        case .strainer: "tool-strainer"
        case .jigger: "tool-jigger"
        case .mixingGlass: "tool-mixingGlass"
        case .muddler: "tool-muddler"
        case .blender: "tool-blender"
        case .barSpoon: "tool-barSpoon"
        }
    }
}

/// Static vignettes use the same paper cutouts in the guide and the share card.
/// Watercolor and clients without the art bundle keep the 100 × 140 vector version.
public struct BarToolIllustration: View {
    let tool: BarTool
    let seed: UInt64
    @Environment(\.inkTheme) private var theme

    public init(_ tool: BarTool, seed: UInt64 = 1) {
        self.tool = tool
        self.seed = seed
    }

    public var body: some View {
        if theme.artStyle == .riso, CoastArt.available, let key = tool.printKey {
            CoastArt(key).scaledToFit()
        } else {
            Canvas { context, size in
                BarToolRenderer(tool: tool, seed: seed, theme: theme).draw(in: &context, size: size)
            }
            .aspectRatio(100 / 140, contentMode: .fit)
            .accessibilityHidden(true)
        }
    }
}

/// One moment at the counter: the serving glass as it stands (empty, part-filled or finished) with a tool standing in
/// it (bar spoon, muddler) or set down beside it, the two centred as one group.
///
/// Everything is drawn at one scale: the glass's 100 × 140 box takes `glassShare` of the height, standing on the bottom
/// edge, and the rest above is left for a spoon's handle. Drawn at the same height, a glass keeps its size from scene
/// to scene and a tool keeps its real size next to it.
public struct CounterScene: View {
    let glass: Glassware
    let drink: DrinkSpec?
    let tool: BarTool?
    let seed: UInt64
    @Environment(\.inkTheme) private var theme

    /// The share of the height the glass's box takes.
    public static let glassShare: CGFloat = 0.8
    /// Between the tool and the glass, in points.
    static let gap: CGFloat = 12

    /// `drink` is what is in the glass so far; nil for an empty glass.
    public init(glass: Glassware, drink: DrinkSpec? = nil, tool: BarTool? = nil, seed: UInt64 = 1) {
        self.glass = glass
        self.drink = drink
        self.tool = tool
        self.seed = seed
    }

    public var body: some View {
        if theme.artStyle == .riso, CoastArt.available, drink == nil || beside != nil {
            GeometryReader { box in
                let width = beside?.vignetteSize ?? 0
                let h = min(box.size.height, box.size.width / (0.72 + width))
                HStack(alignment: .bottom, spacing: 0) {
                    if let beside {
                        if beside == .ice(.cubes) {
                            CoastArt("tool-ice").scaledToFit().frame(width: h * width, height: h * width)
                        } else {
                            BarToolIllustration(beside).frame(width: h * width, height: h * width)
                        }
                    }
                    if let drink {
                        Canvas { context, size in
                            DrinkRenderer(spec: drink, theme: theme).draw(in: &context, size: size)
                        }
                        .frame(width: h * 0.59, height: h * Self.glassShare)
                    } else {
                        BarToolIllustration(.glass(glass)).frame(width: h * 0.68, height: h * 0.68)
                    }
                }
                .frame(width: box.size.width, height: box.size.height)
            }
            .accessibilityHidden(true)
        } else {
            Canvas { context, size in draw(in: &context, size: size) }
                .accessibilityHidden(true)
        }
    }

    /// A spoon or muddler stands in a glass that has something in it; any other tool is set down beside it.
    private var standing: BarTool? { drink != nil && tool?.standsInGlass == true ? tool : nil }
    private var beside: BarTool? {
        guard let tool, standing == nil, tool != .glass(glass), tool != .ice(.none) else { return nil }
        return tool
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let scale = size.height * Self.glassShare / 140
        let box = CGSize(width: 100 * scale, height: 140 * scale)
        let glassSpan = GlassGeometry.make(glass).span
        let toolSpan = beside.map(BarToolRenderer.span(of:))
        let toolWidth = toolSpan.map { ($0.upperBound - $0.lowerBound) * scale + Self.gap } ?? 0
        let left = (size.width - toolWidth - (glassSpan.upperBound - glassSpan.lowerBound) * scale) / 2
        let top = size.height - box.height
        if let beside, let toolSpan {
            var layer = context
            layer.translateBy(x: left - toolSpan.lowerBound * scale, y: top)
            BarToolRenderer(tool: beside, seed: seed, theme: theme).draw(in: &layer, size: box)
        }
        var layer = context
        layer.translateBy(x: left + toolWidth - glassSpan.lowerBound * scale, y: top)
        switch (drink, standing) {
        case let (drink?, tool?): drawWorking(drink, tool: tool, in: &layer, size: box)
        case let (drink?, nil): DrinkRenderer(spec: drink, theme: theme).draw(in: &layer, size: box)
        case (nil, _): BarToolRenderer(tool: .glass(glass), seed: seed, theme: theme).draw(in: &layer, size: box)
        }
    }

    /// The tool goes in first, so the liquid covers what is under the surface and the glass's lines cross over it;
    /// a clear drink then lets a little of it show through.
    private func drawWorking(_ spec: DrinkSpec, tool: BarTool, in context: inout GraphicsContext, size: CGSize) {
        let geometry = GlassGeometry.make(spec.glass)
        let renderer = BarToolRenderer(tool: tool, seed: spec.seed, theme: theme)
        let placement = Self.placement(in: geometry)
        renderer.draw(in: &context, size: size, placement: placement)
        DrinkRenderer(spec: spec, theme: theme).draw(in: &context, size: size)
        guard geometry.opaqueBody == nil, spec.look.opacity < 0.75 else { return }
        let fill = CGFloat(min(max(spec.look.fill, 0.2), 1))
        let surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * fill
        let liquid = geometry.bowl.intersection(Path(CGRect(x: 0, y: surface, width: 100, height: 140 - surface)))
        var ghost = context
        ghost.clip(to: liquid.applying(BarToolRenderer.designSpace(size).transform))
        ghost.opacity = (0.75 - spec.look.opacity) * 0.7
        renderer.draw(in: &ghost, size: size, placement: placement)
    }

    /// Stands the tool on the bottom of the glass, leaning so its shaft leaves through the rim's far side.
    private static func placement(in geometry: GlassGeometry) -> CGAffineTransform {
        let rim = geometry.rim
        // An opaque mug only shows its surface; stand the tool deep inside it instead.
        let bottom = geometry.opaqueBody.map { $0.path.boundingRect.maxY - 10 } ?? geometry.liquidBottom - 3
        let foot = CGPoint(x: rim.center.x - rim.rx * 0.2, y: bottom)
        let rest = CGPoint(x: rim.center.x + rim.rx * 0.55, y: rim.center.y)
        let angle = atan2(rest.x - foot.x, foot.y - rest.y)
        let pivot = BarToolRenderer.foot
        return CGAffineTransform(translationX: -pivot.x, y: -pivot.y)
            .concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(translationX: foot.x, y: foot.y))
    }
}

extension BarTool {
    /// Spoons and muddlers do their work standing in the glass.
    var standsInGlass: Bool { self == .barSpoon || self == .muddler }
}

extension GlassGeometry {
    /// Left and right edges of the glass's ink, in design units.
    var span: ClosedRange<CGFloat> {
        let box = strokes.reduce(CGRect.null) { $0.union($1.boundingRect) }
        return box.isNull ? 0...100 : box.minX...box.maxX
    }
}

struct BarToolRenderer {
    let tool: BarTool
    let seed: UInt64
    let theme: InkTheme

    enum Material { case steel, wood, dark, ice, clear, paint(String) }

    struct Sketch {
        var fills: [(path: Path, material: Material)] = []
        /// Light detail lines: holes, ticks, grain.
        var details: [Path] = []
        var strokes: [Path] = []
        var shines: [Path] = []
    }

    /// Maps the 100 × 140 design space onto `size`, centred, keeping proportions.
    static func designSpace(_ size: CGSize) -> (transform: CGAffineTransform, scale: CGFloat) {
        let scale = min(size.width / 100, size.height / 140)
        let origin = CGPoint(x: (size.width - 100 * scale) / 2, y: (size.height - 140 * scale) / 2)
        return (CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: scale, y: scale), scale)
    }

    /// Draws the tool resting on the counter, or, with `placement`, upright and moved by it within the design space.
    func draw(in context: inout GraphicsContext, size: CGSize, placement: CGAffineTransform? = nil) {
        let (designToView, scale) = Self.designSpace(size)
        let toView = (placement ?? Self.restingLean(of: tool)).concatenating(designToView)
        let misregister = CGAffineTransform(translationX: 1.3 * scale, y: 1.0 * scale)
        let watercolor = theme.artStyle == .watercolor
        let pen = (watercolor ? Pen.nib : Pen.regular).scaled(scale)
        let fine = (watercolor ? Pen.hairline : Pen.fine).scaled(scale, minimumWidth: watercolor ? 0.35 : 0.6)
        var glint = fine
        glint.width *= 1.8
        let bounds = CGRect(origin: .zero, size: size)
        var random = InkRandom(seed: seed)
        let sketch = Self.sketch(for: tool, random: &random)

        for fill in sketch.fills {
            if watercolor {
                paintWash(fill, in: &context, toView: toView, scale: scale, seed: random.next())
                continue
            }
            let path = fill.path.applying(toView).applying(misregister)
            context.fill(path, with: .color(color(fill.material)))
            // Glass stays clean; grain on it reads as frosting.
            if case .clear = fill.material { continue }
            context.grain(in: path, bounds: bounds, strength: 0.5, night: theme.isNight)
        }
        for detail in sketch.details {
            context.ink(detail.applying(toView), pen: fine, color: theme.ink.opacity(0.55), seed: random.next())
        }
        for stroke in sketch.strokes {
            context.ink(stroke.applying(toView), pen: pen, color: theme.ink, seed: random.next())
        }
        for shine in sketch.shines {
            context.ink(shine.applying(toView), pen: glint, color: theme.shine.opacity(0.85), seed: random.next())
        }
    }

    private func color(_ material: Material) -> Color { Self.color(material, theme: theme) }

    /// One part as watercolour: steel as a cool wash lifted in the light, glass barely tinted, wood and paint warm.
    private func paintWash(_ fill: (path: Path, material: Material), in context: inout GraphicsContext, toView: CGAffineTransform,
                           scale: CGFloat, seed: UInt64) {
        let (pigment, strength, lift): (RGB, Double, Double) = switch fill.material {
        case .steel: (RGB(hex: "#AEB8BE"), 0.8, 0.6)
        case .wood: (RGB(hex: "#B98552"), 0.9, 0.35)
        case .dark: (theme.isNight ? RGB(hex: "#8A8178") : RGB(hex: "#3A332D"), 0.92, 0.25)
        case .ice: (RGB(hex: "#CFE2E8"), 0.6, 0.6)
        case .clear: (RGB(hex: "#C2D0D7"), 0.25, 0.8)
        case .paint(let hex): (RGB(hex: hex), 0.9, 0.4)
        }
        context.wash(fill.path.applying(toView), color: pigment, theme: theme, scale: scale, seed: seed,
                     strength: strength, edge: 0.6, lift: lift, detail: scale >= 1.1 ? 1 : 0.5)
    }

    static func color(_ material: Material, theme: InkTheme) -> Color {
        // Same paper base the drinks and bottles mix into, so every illustration shares one palette.
        let paper = theme.illustrationPaper
        switch material {
        case .steel: return paper.mix(RGB(hex: "#BCC4C8"), theme.isNight ? 0.62 : 0.8).color
        case .wood: return paper.mix(RGB(hex: "#B98552"), 0.85).color
        case .dark: return theme.isNight ? RGB(hex: "#8A8178").color : RGB(hex: "#3A332D").color
        case .ice: return paper.mix(RGB(hex: "#D3E6EB"), theme.isNight ? 0.4 : 0.9).color
        case .clear: return theme.shine.opacity(theme.isNight ? 0.06 : 0.28)
        case .paint(let hex): return paper.mix(RGB(hex: hex), 0.92).color
        }
    }

    // MARK: - Drawings (100 × 140, ground at y ≈ 132)

    static func sketch(for tool: BarTool, random: inout InkRandom) -> Sketch {
        switch tool {
        case .shaker: shaker
        case .strainer: strainer
        case .muddler: muddler
        case .barSpoon: barSpoon
        case .blender: blender
        case .jigger: jigger
        case .mixingGlass: mixingGlass
        case .glass(let glass): emptyGlass(glass)
        case .ice(let ice): iceSketch(ice, random: &random)
        }
    }

    /// Leans a drawing by `angle` radians around a point on the ground, like something propped on the counter.
    static func lean(_ angle: CGFloat, around pivot: CGPoint) -> CGAffineTransform {
        CGAffineTransform(translationX: pivot.x, y: pivot.y).rotated(by: angle).translatedBy(x: -pivot.x, y: -pivot.y)
    }

    /// Long tools are sketched upright with their working end on the ground at `foot`, and lean like this on the counter.
    static func restingLean(of tool: BarTool) -> CGAffineTransform {
        switch tool {
        case .strainer: lean(-0.2, around: CGPoint(x: 50, y: 131))
        case .muddler: lean(0.14, around: foot)
        case .barSpoon: lean(0.2, around: foot)
        default: .identity
        }
    }

    /// Where the upright spoon and muddler touch the ground.
    static let foot = CGPoint(x: 50, y: 132)

    /// Left and right edges of a tool lying on the counter, in design units.
    static func span(of tool: BarTool) -> ClosedRange<CGFloat> {
        var random = InkRandom(seed: 1)
        let sketch = sketch(for: tool, random: &random)
        let lean = restingLean(of: tool)
        let box = (sketch.fills.map(\.path) + sketch.strokes).reduce(CGRect.null) { $0.union($1.applying(lean).boundingRect) }
        return box.isNull ? 0...100 : box.minX...box.maxX
    }

    static func line(_ a: CGPoint, _ b: CGPoint) -> Path {
        var path = Path()
        path.move(to: a)
        path.addLine(to: b)
        return path
    }

    /// Three-piece cobbler shaker: cap, strainer top, tin.
    static var shaker: Sketch {
        var sketch = Sketch()
        let cap = Path(roundedRect: CGRect(x: 42, y: 12, width: 16, height: 13), cornerSize: CGSize(width: 3.5, height: 3.5))
        var top = Path()
        top.move(to: CGPoint(x: 40.5, y: 25))
        top.addLine(to: CGPoint(x: 59.5, y: 25))
        top.addQuadCurve(to: CGPoint(x: 68, y: 49), control: CGPoint(x: 66, y: 30))
        top.addLine(to: CGPoint(x: 32, y: 49))
        top.addQuadCurve(to: CGPoint(x: 40.5, y: 25), control: CGPoint(x: 34, y: 30))
        top.closeSubpath()
        let collar = Path(roundedRect: CGRect(x: 29, y: 49, width: 42, height: 7), cornerSize: CGSize(width: 1.6, height: 1.6))
        var tin = Path()
        tin.move(to: CGPoint(x: 29.5, y: 56))
        tin.addLine(to: CGPoint(x: 34, y: 127))
        tin.addQuadCurve(to: CGPoint(x: 66, y: 127), control: CGPoint(x: 50, y: 132))
        tin.addLine(to: CGPoint(x: 70.5, y: 56))
        var tinFill = tin
        tinFill.closeSubpath()
        sketch.fills = [(tinFill, .steel), (top, .steel), (collar, .steel), (cap, .steel)]
        sketch.strokes = [tin, collar, top, cap]
        var band = Path()
        band.move(to: CGPoint(x: 31, y: 66))
        band.addQuadCurve(to: CGPoint(x: 69, y: 66), control: CGPoint(x: 50, y: 69))
        sketch.details = [band]
        sketch.shines = [line(CGPoint(x: 36.5, y: 72), CGPoint(x: 39, y: 114)), line(CGPoint(x: 38.5, y: 31), CGPoint(x: 37, y: 42)),
                         line(CGPoint(x: 45.5, y: 15.5), CGPoint(x: 45.5, y: 21))]
        return sketch
    }

    /// Hawthorne strainer seen from above: perforated disc, coiled spring, two ears and a handle.
    static var strainer: Sketch {
        var sketch = Sketch()
        let centre = CGPoint(x: 50, y: 62)
        let radius: CGFloat = 24
        let disc = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
        let handle = Path(roundedRect: CGRect(x: 45, y: 84, width: 10, height: 48), cornerSize: CGSize(width: 5, height: 5))
        var ears = Path()
        for angle in [-2.05, -1.09] as [CGFloat] {
            let base = CGPoint(x: centre.x + cos(angle) * (radius - 1), y: centre.y + sin(angle) * (radius - 1))
            let tip = CGPoint(x: centre.x + cos(angle) * (radius + 7), y: centre.y + sin(angle) * (radius + 7))
            ears.addEllipse(in: CGRect(x: (base.x + tip.x) / 2 - 3.2, y: (base.y + tip.y) / 2 - 3.2, width: 6.4, height: 6.4))
        }
        // The spring: loops running round the rim, leaving the handle side open.
        var spring = Path()
        let loops: CGFloat = 34
        let start: CGFloat = 2.25, end: CGFloat = 2 * .pi + 0.9
        for i in 0...240 {
            let t = start + (end - start) * CGFloat(i) / 240
            let k = (t - start) / (end - start) * loops * 2 * .pi
            let r = radius + 1.5 + 2.6 * cos(k)
            let along = 2.6 * sin(k) / radius
            let p = CGPoint(x: centre.x + cos(t + along) * r, y: centre.y + sin(t + along) * r)
            if i == 0 { spring.move(to: p) } else { spring.addLine(to: p) }
        }
        var holes = Path()
        for ring in [(r: 15.5, count: 12), (r: 8.5, count: 7)] as [(r: CGFloat, count: Int)] {
            for i in 0..<ring.count {
                let a = CGFloat(i) / CGFloat(ring.count) * 2 * .pi + 0.2
                let p = CGPoint(x: centre.x + cos(a) * ring.r, y: centre.y + sin(a) * ring.r)
                holes.addEllipse(in: CGRect(x: p.x - 1.4, y: p.y - 1.4, width: 2.8, height: 2.8))
            }
        }
        holes.addEllipse(in: CGRect(x: centre.x - 1.4, y: centre.y - 1.4, width: 2.8, height: 2.8))
        let slot = Path(roundedRect: CGRect(x: 48.2, y: 116, width: 3.6, height: 10), cornerSize: CGSize(width: 1.8, height: 1.8))
        sketch.fills = [(handle, .steel), (ears, .steel), (disc, .steel)]
        sketch.details = [holes, slot, spring]
        sketch.strokes = [handle, ears, disc]
        sketch.shines = [line(CGPoint(x: 36, y: 52), CGPoint(x: 34.5, y: 62)), line(CGPoint(x: 47.5, y: 92), CGPoint(x: 47.5, y: 108))]
        return sketch
    }

    /// Wooden muddler with a toothed head.
    static var muddler: Sketch {
        var sketch = Sketch()
        var body = Path()
        body.move(to: CGPoint(x: 45.5, y: 22))
        body.addQuadCurve(to: CGPoint(x: 54.5, y: 22), control: CGPoint(x: 50, y: 12))
        body.addLine(to: CGPoint(x: 56.5, y: 116))
        body.addLine(to: CGPoint(x: 57, y: 131))
        body.addLine(to: CGPoint(x: 43, y: 131))
        body.addLine(to: CGPoint(x: 43.5, y: 116))
        body.closeSubpath()
        sketch.fills = [(body, .wood)]
        sketch.strokes = [body]
        var details = [line(CGPoint(x: 43.6, y: 116), CGPoint(x: 56.4, y: 116.6)), line(CGPoint(x: 43.2, y: 124), CGPoint(x: 56.8, y: 124.4))]
        for x in [46.5, 50, 53.5] as [CGFloat] { details.append(line(CGPoint(x: x, y: 125.5), CGPoint(x: x, y: 130.5))) }
        // Wood grain.
        var grain = Path()
        grain.move(to: CGPoint(x: 49, y: 30))
        grain.addQuadCurve(to: CGPoint(x: 49.6, y: 74), control: CGPoint(x: 47.8, y: 52))
        grain.move(to: CGPoint(x: 52.4, y: 62))
        grain.addQuadCurve(to: CGPoint(x: 53.2, y: 108), control: CGPoint(x: 54, y: 86))
        details.append(grain)
        sketch.details = details
        sketch.shines = [line(CGPoint(x: 47, y: 26), CGPoint(x: 47.6, y: 50))]
        return sketch
    }

    /// Long bar spoon with a twisted shaft and a weighted end.
    static var barSpoon: Sketch {
        var sketch = Sketch()
        var bowl = Path()
        bowl.move(to: CGPoint(x: 50, y: 113))
        bowl.addCurve(to: CGPoint(x: 50, y: 132), control1: CGPoint(x: 43, y: 117), control2: CGPoint(x: 43.2, y: 132))
        bowl.addCurve(to: CGPoint(x: 50, y: 113), control1: CGPoint(x: 56.8, y: 132), control2: CGPoint(x: 57, y: 117))
        bowl.closeSubpath()
        let knob = Path(ellipseIn: CGRect(x: 46.6, y: 5, width: 6.8, height: 8.5))
        let shaft = line(CGPoint(x: 50, y: 13), CGPoint(x: 50, y: 113))
        var twist = Path()
        var y: CGFloat = 26
        while y < 104 {
            twist.move(to: CGPoint(x: 48.4, y: y + 1.2))
            twist.addLine(to: CGPoint(x: 51.6, y: y - 1.2))
            y += 4.2
        }
        sketch.fills = [(bowl, .steel), (knob, .steel)]
        sketch.details = [twist]
        sketch.strokes = [shaft, bowl, knob]
        sketch.shines = [line(CGPoint(x: 47.6, y: 119), CGPoint(x: 47.4, y: 126))]
        return sketch
    }

    /// Countertop blender: dark motor base, clear jar with a handle.
    static var blender: Sketch {
        var sketch = Sketch()
        var base = Path()
        base.move(to: CGPoint(x: 28, y: 103))
        base.addLine(to: CGPoint(x: 72, y: 103))
        base.addLine(to: CGPoint(x: 76, y: 131))
        base.addLine(to: CGPoint(x: 24, y: 131))
        base.closeSubpath()
        var jar = Path()
        jar.move(to: CGPoint(x: 30, y: 24))
        jar.addLine(to: CGPoint(x: 36, y: 103))
        jar.addLine(to: CGPoint(x: 64, y: 103))
        jar.addLine(to: CGPoint(x: 70, y: 24))
        jar.closeSubpath()
        let lid = Path(roundedRect: CGRect(x: 28, y: 17, width: 44, height: 7.5), cornerSize: CGSize(width: 2, height: 2))
        var handle = Path()
        handle.move(to: CGPoint(x: 69.2, y: 34))
        handle.addLine(to: CGPoint(x: 80, y: 36))
        handle.addLine(to: CGPoint(x: 78.5, y: 82))
        handle.addLine(to: CGPoint(x: 65.8, y: 86))
        var blade = Path()
        blade.move(to: CGPoint(x: 42, y: 95))
        blade.addLine(to: CGPoint(x: 58, y: 98))
        blade.move(to: CGPoint(x: 43, y: 99))
        blade.addLine(to: CGPoint(x: 57, y: 94))
        var ticks = Path()
        for y in [44, 58, 72] as [CGFloat] {
            ticks.move(to: CGPoint(x: 33 + (y - 24) * 0.076, y: y))
            ticks.addLine(to: CGPoint(x: 39 + (y - 24) * 0.076, y: y))
        }
        var buttons = Path()
        buttons.addEllipse(in: CGRect(x: 39.5, y: 114, width: 5.5, height: 5.5))
        buttons.addEllipse(in: CGRect(x: 55, y: 114, width: 5.5, height: 5.5))
        sketch.fills = [(jar, .clear), (base, .dark), (lid, .dark)]
        sketch.details = [blade, ticks]
        sketch.strokes = [jar, handle, base, lid, buttons]
        sketch.shines = [line(CGPoint(x: 36, y: 32), CGPoint(x: 39.5, y: 84))]
        return sketch
    }

    /// Japanese-style double jigger: a big cup on top of a small one.
    static var jigger: Sketch {
        var sketch = Sketch()
        let rim = CGRect(x: 32, y: 55, width: 36, height: 6)
        var top = Path()
        top.move(to: CGPoint(x: 32, y: 58))
        top.addLine(to: CGPoint(x: 44.5, y: 96))
        top.addLine(to: CGPoint(x: 55.5, y: 96))
        top.addLine(to: CGPoint(x: 68, y: 58))
        // Fill the steel cup, but leave its outline open: the ellipse alone defines the mouth.
        // Closing the outline adds a false black chord through the opening.
        var topFill = top
        topFill.closeSubpath()
        var bottom = Path()
        bottom.move(to: CGPoint(x: 44.5, y: 100))
        bottom.addLine(to: CGPoint(x: 35.5, y: 128))
        bottom.addQuadCurve(to: CGPoint(x: 64.5, y: 128), control: CGPoint(x: 50, y: 133))
        bottom.addLine(to: CGPoint(x: 55.5, y: 100))
        let waist = Path(roundedRect: CGRect(x: 44, y: 95.5, width: 12, height: 5), cornerSize: CGSize(width: 1.2, height: 1.2))
        var bottomFill = bottom
        bottomFill.closeSubpath()
        var ticks = Path()
        for y in [72, 84] as [CGFloat] {
            let inset = (y - 58) * 12.5 / 38
            ticks.move(to: CGPoint(x: 33.5 + inset, y: y))
            ticks.addLine(to: CGPoint(x: 39 + inset, y: y))
        }
        sketch.fills = [(topFill, .steel), (bottomFill, .steel), (Path(ellipseIn: rim), .steel)]
        sketch.details = [ticks]
        sketch.strokes = [top, bottom, waist, Path(ellipseIn: rim)]
        sketch.shines = [line(CGPoint(x: 38, y: 66), CGPoint(x: 42, y: 84)), line(CGPoint(x: 46.5, y: 106), CGPoint(x: 43.5, y: 117))]
        return sketch
    }

    /// Heavy cut-glass mixing glass with a pouring lip and a diamond pattern round its lower half.
    static var mixingGlass: Sketch {
        var sketch = Sketch()
        let rim = Ellipse(center: CGPoint(x: 51, y: 62), rx: 23, ry: 3.6)
        var walls = Path()
        walls.move(to: CGPoint(x: 28, y: 62))
        walls.addLine(to: CGPoint(x: 30, y: 128))
        walls.addQuadCurve(to: CGPoint(x: 72, y: 128), control: CGPoint(x: 51, y: 133))
        walls.addLine(to: CGPoint(x: 74, y: 62))
        var body = walls
        body.closeSubpath()
        // The lip pinches out of the rim on the left.
        var lip = Path()
        lip.move(to: CGPoint(x: 29, y: 59.2))
        lip.addQuadCurve(to: CGPoint(x: 21.5, y: 58.5), control: CGPoint(x: 24.5, y: 57.4))
        lip.addQuadCurve(to: CGPoint(x: 28.4, y: 66), control: CGPoint(x: 23.5, y: 62.5))
        var floor = Path()
        floor.move(to: CGPoint(x: 30.4, y: 117))
        floor.addQuadCurve(to: CGPoint(x: 71.6, y: 117), control: CGPoint(x: 51, y: 122))
        // Diagonal cuts both ways, kept inside the walls.
        var cuts = Path()
        let band = (top: CGFloat(80), bottom: CGFloat(114), left: CGFloat(31.5), right: CGFloat(70.5))
        var x = band.left - (band.bottom - band.top)
        while x < band.right {
            for direction in [1, -1] as [CGFloat] {
                let start = CGPoint(x: direction > 0 ? x : band.left + band.right - x, y: band.bottom)
                let end = CGPoint(x: start.x + direction * (band.bottom - band.top), y: band.top)
                if let segment = clip(start, end, toX: band.left...band.right) {
                    cuts.move(to: segment.0)
                    cuts.addLine(to: segment.1)
                }
            }
            x += 9
        }
        sketch.fills = [(body, .clear)]
        sketch.details = [floor, cuts]
        sketch.strokes = [rim.path, walls, lip]
        sketch.shines = [line(CGPoint(x: 34, y: 68), CGPoint(x: 35.2, y: 98)), line(CGPoint(x: 38, y: 70), CGPoint(x: 38.3, y: 76))]
        return sketch
    }

    /// The part of a straight segment between two vertical lines, if any.
    static func clip(_ a: CGPoint, _ b: CGPoint, toX range: ClosedRange<CGFloat>) -> (CGPoint, CGPoint)? {
        func at(_ x: CGFloat) -> CGPoint { CGPoint(x: x, y: a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)) }
        let low = max(min(a.x, b.x), range.lowerBound), high = min(max(a.x, b.x), range.upperBound)
        guard high - low > 1 else { return nil }
        return (at(low), at(high))
    }

    /// The serving glass, empty and catching the light.
    static func emptyGlass(_ glass: Glassware) -> Sketch {
        let geometry = GlassGeometry.make(glass)
        var sketch = Sketch()
        sketch.strokes = geometry.strokes
        sketch.details = geometry.details
        if let body = geometry.opaqueBody {
            sketch.fills = [(body.path, .paint(body.color))]
            let rim = geometry.rim
            sketch.shines = [line(CGPoint(x: rim.center.x - rim.rx * 0.62, y: rim.center.y + 12),
                                  CGPoint(x: rim.center.x - rim.rx * 0.6, y: rim.center.y + 34))]
        } else {
            sketch.fills = [(geometry.bowl, .clear)]
            let y0 = geometry.liquidTop + 6
            let y1 = min(y0 + (geometry.liquidBottom - y0) * 0.45, y0 + 26)
            if y1 > y0 + 4, let span = geometry.width(at: (y0 + y1) / 2) {
                sketch.shines = [line(CGPoint(x: span.minX + 4.5, y: y0), CGPoint(x: span.minX + 4.5 + (y1 - y0) * 0.04, y: y1)),
                                 line(CGPoint(x: span.minX + 8, y: y0 + 2), CGPoint(x: span.minX + 8.2, y: y0 + 7))]
            }
        }
        return sketch
    }

    /// Cubes stacked on the counter, one big clear block, or a heap of crushed shards.
    static func iceSketch(_ ice: Ice, random: inout InkRandom) -> Sketch {
        var sketch = Sketch()
        func cube(_ centre: CGPoint, side: CGFloat, angle: CGFloat) {
            let transform = CGAffineTransform(rotationAngle: angle).concatenating(CGAffineTransform(translationX: centre.x, y: centre.y))
            let corner = side * 0.16
            let shape = Path(roundedRect: CGRect(x: -side / 2, y: -side / 2, width: side, height: side), cornerSize: CGSize(width: corner, height: corner))
                .applying(transform)
            sketch.fills.append((shape, .ice))
            sketch.strokes.append(shape)
            sketch.shines.append(line(CGPoint(x: -side * 0.3, y: -side * 0.2), CGPoint(x: -side * 0.3, y: side * 0.06)).applying(transform))
        }
        switch ice {
        case .none, .hot:
            break
        case .cubes:
            cube(CGPoint(x: 37, y: 117), side: 26, angle: -0.1)
            cube(CGPoint(x: 64, y: 118.5), side: 24, angle: 0.16)
            cube(CGPoint(x: 51, y: 94), side: 23, angle: 0.32)
        case .sphere:
            let sphere = Path(ellipseIn: CGRect(x: 27, y: 85, width: 46, height: 46))
            sketch.fills.append((sphere, .ice))
            sketch.strokes.append(sphere.trimmedPath(from: 0.08, to: 0.91))
            var glint = Path()
            glint.addArc(center: CGPoint(x: 50, y: 108), radius: 18, startAngle: .degrees(204), endAngle: .degrees(263), clockwise: false)
            sketch.shines.append(glint)
        case .bigCube:
            cube(CGPoint(x: 50, y: 108), side: 46, angle: 0.06)
            // A clear block shows its inner edges.
            let inner = Path(roundedRect: CGRect(x: 34, y: 92, width: 32, height: 32), cornerSize: CGSize(width: 4, height: 4))
                .applying(lean(0.06, around: CGPoint(x: 50, y: 108)))
            sketch.details.append(inner)
        case .crushed:
            // A small mound of a few big shards (4, 3, 2 from the bottom), outlined with the fine pen so it stays light.
            for (row, count) in [4, 3, 2].enumerated() {
                for i in 0..<count {
                    let x = 50 + (CGFloat(i) - CGFloat(count - 1) / 2) * 16 + random.value(-1.5...1.5)
                    let y = 121 - CGFloat(row) * 14 + random.value(-1.5...1.5)
                    var shard = Path()
                    let corners = Int(random.value(5...6.99))
                    let size = random.value(9.5...11.5)
                    for k in 0..<corners {
                        let a = CGFloat(k) / CGFloat(corners) * 2 * .pi + random.value(-0.3...0.3)
                        let r = size * random.value(0.75...1.05)
                        let p = CGPoint(x: x + cos(a) * r, y: y + sin(a) * r * 0.85)
                        if k == 0 { shard.move(to: p) } else { shard.addLine(to: p) }
                    }
                    shard.closeSubpath()
                    sketch.fills.append((shard, .ice))
                    sketch.details.append(shard)
                    sketch.shines.append(line(CGPoint(x: x - size * 0.35, y: y - size * 0.2), CGPoint(x: x - size * 0.3, y: y + size * 0.1)))
                }
            }
        }
        return sketch
    }
}
