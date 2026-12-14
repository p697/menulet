import Catalog
import SwiftUI

/// Everything needed to draw a drink. Built from a `Recipe`, or by hand in previews.
public struct DrinkSpec: Sendable, Hashable {
    public var glass: Glassware
    public var look: DrinkLook
    public var ice: Ice
    public var garnish: [Garnish]
    public var seed: UInt64
    /// How much has been poured, 0–1. Below 1 the liquid is lower and garnish/foam are not on yet.
    public var pour: Double = 1
    /// Independent rigid-ice entrance progress. Static illustrations and exports use the settled default.
    public var iceArrival: Double = 1
    /// The garnish dropping onto the poured drink: 0 is held 14 pt above and unseen, 1 has landed. A spring carries it
    /// a little past 1, which reads as the bounce.
    public var garnishDrop: Double = 1
    /// Optional physical proportions for an animated layered drink, ordered bottom to top.
    public var layerWeights: [Double]? = nil

    public init(glass: Glassware, look: DrinkLook, ice: Ice, garnish: [Garnish], seed: UInt64) {
        self.glass = glass
        self.look = look
        self.ice = ice
        self.garnish = garnish
        self.seed = seed
    }

    public init(_ recipe: Recipe) {
        self.init(glass: recipe.glass, look: recipe.look, ice: recipe.ice, garnish: recipe.garnish, seed: InkRandom.hash(recipe.id))
    }
}

/// A drink assembled once: after the page push, rigid ice falls as liquid rises, then garnish drops onto the rim with a
/// small bounce, felt as one light tap. `onPoured` comes as the garnish settles, for the page to set down what follows
/// (the recipe page's availability status). Static renders show it finished; Reduce Motion shows it finished and calls `onPoured` at once.
public struct PouringDrink: View {
    let spec: DrinkSpec
    let onPoured: (() -> Void)?
    @State private var pour = 0.0
    @State private var garnish = 0.0
    @State private var garnishLanded = false
    @State private var played = false
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Waits out the push onto the page, so its first part is not poured behind the transition.
    private static let start: Duration = .milliseconds(320)
    private static let pouring: Duration = .milliseconds(800)
    private static let icedPouring: Duration = .milliseconds(1200)
    private static let drop = Animation.spring(response: 0.3, dampingFraction: 0.45)
    /// When `drop` first reaches the rim, given the spring response and damping: ≈ 109 ms.
    private static let fall: Duration = .milliseconds(110)
    /// `onPoured` comes this long after the pour, when the garnish has settled on the rim.
    private static let settle: Duration = .milliseconds(170)

    public init(_ recipe: Recipe, onPoured: (() -> Void)? = nil) { self.init(DrinkSpec(recipe), onPoured: onPoured) }
    public init(_ spec: DrinkSpec, onPoured: (() -> Void)? = nil) {
        self.spec = spec
        self.onPoured = onPoured
    }

    public var body: some View {
        let settled = isStatic || reduceMotion
        PourFrame(spec: spec, pour: settled ? 1 : pour, garnish: settled ? 1 : garnish)
            .sensoryFeedback(.impact(weight: .light), trigger: garnishLanded) { _, new in new }
            .task { await play() }
    }

    private func play() async {
        guard !played, !isStatic else { return }
        guard !reduceMotion else {
            // Finished for good: turning Reduce Motion off later must not empty the glass.
            (pour, garnish, played) = (1, 1, true)
            onPoured?()
            return
        }
        let garnished = !spec.garnish.isEmpty || spec.look.straw
        do {
            try await Task.sleep(for: Self.start)
            let iced = spec.ice != .none && spec.ice != .hot
            withAnimation(iced ? .linear(duration: DrinkIceArrival.duration)
                : .timingCurve(0.3, 0, 0.2, 1, duration: 0.8)) { pour = 1 }
            try await Task.sleep(for: iced ? Self.icedPouring : Self.pouring)
            withAnimation(garnished ? Self.drop : nil) { garnish = 1 }
            try await Task.sleep(for: Self.fall)
            garnishLanded = garnished
            try await Task.sleep(for: Self.settle - Self.fall)
        } catch { return }
        played = true
        onPoured?()
    }
}

private struct PourFrame: View, Animatable {
    let spec: DrinkSpec
    var pour: Double
    var garnish: Double

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(pour, garnish) }
        set { (pour, garnish) = (newValue.first, newValue.second) }
    }

    var body: some View {
        var current = spec
        let iced = spec.ice != .none && spec.ice != .hot
        current.pour = iced ? DrinkIceArrival.liquid(pour) : pour
        current.iceArrival = iced ? pour : 1
        current.garnishDrop = garnish
        return DrinkIllustration(current)
    }
}

/// A hand-drawn drink: ink outline, riso-style colour that sits slightly off the line, paper grain.
public struct DrinkIllustration: View {
    let spec: DrinkSpec
    @Environment(\.inkTheme) private var theme
    @Environment(\.inkIllustrationOutline) private var outline

    public init(_ spec: DrinkSpec) { self.spec = spec }
    public init(_ recipe: Recipe) { spec = DrinkSpec(recipe) }

    public var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 100, size.height / 140)
            let frame = DrinkFraming.transform(spec)
            context.translateBy(x: frame.tx * scale, y: frame.ty * scale)
            context.scaleBy(x: frame.a, y: frame.d)
            let renderer = DrinkRenderer(spec: spec, theme: theme)
            if outline { renderer.drawOutline(in: &context, size: size) }
            else { renderer.draw(in: &context, size: size) }
        }
        .aspectRatio(Self.aspect, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A drink framed close: the whole glass filling the frame, or just its rim and whatever sits on it. Choices of glass,
/// ice and garnish show these, so a short rocks glass reads as clearly as a tall Collins.
public struct DrinkCloseUp: View {
    public enum Framing: Sendable { case glass, rim }

    let spec: DrinkSpec
    let framing: Framing
    @Environment(\.inkTheme) private var theme

    public init(_ spec: DrinkSpec, framing: Framing) {
        self.spec = spec
        self.framing = framing
    }

    public var body: some View {
        Canvas { context, size in
            let geometry = GlassGeometry.make(spec.glass)
            let window: CGRect = switch framing {
            case .glass:
                geometry.strokes.reduce(CGRect.null) { $0.union($1.boundingRect) }.insetBy(dx: -4, dy: -4)
            case .rim:
                // Garnishes perch on the rim's right, hang over its front or rise above it: a square a little wider
                // than the rim, centred there.
                {
                    let floating = spec.garnish.contains { [.passionFruit, .coffeeBeans, .nutmeg, .flower, .jasmine].contains($0) }
                    let centered = floating || spec.garnish.contains { [.onion, .olive, .berries, .lychee, .grapes, .candiedGinger].contains($0) }
                    let surface = geometry.opaqueBody == nil
                        ? geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * spec.look.fill
                        : geometry.rim.center.y
                    let centerY = floating ? surface - 2 : geometry.rim.center.y - 8
                    let centerX = spec.garnish.contains(.umbrella)
                        ? geometry.rim.center.x - geometry.rim.rx * 0.38 - 4
                        : geometry.rim.center.x + (centered ? 0 : geometry.rim.rx * 0.32)
                    return CGRect(x: centerX - geometry.rim.rx - 6,
                                  y: centerY - geometry.rim.rx - 6, width: geometry.rim.rx * 2 + 12, height: geometry.rim.rx * 2 + 12)
                }()
            }
            let scale = min(size.width, size.height) / max(window.width, window.height)
            context.translateBy(x: size.width / 2 - window.midX * scale, y: size.height / 2 - window.midY * scale)
            DrinkRenderer(spec: spec, theme: theme).draw(in: &context, size: CGSize(width: 100 * scale, height: 140 * scale))
        }
        .accessibilityHidden(true)
    }
}

extension DrinkIllustration {
    /// Width over height of the 100 × 140 design space every drink is drawn in.
    nonisolated public static let aspect: CGFloat = 100 / 140
    /// Unused headroom in the 100 × 140 drawing, for tighter poster rows. Keep a margin
    /// around ink and garnish; callers change layout only, never clip or rescale the drawing.
    nonisolated public static func topHeadroom(for recipe: Recipe) -> CGFloat {
        let geometry = GlassGeometry.make(recipe.glass)
        let surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * recipe.look.fill
        var top = geometry.strokes.reduce(CGRect.null) { $0.union($1.boundingRect) }.minY
        for (index, garnish) in recipe.garnish.enumerated() {
            let anchor = MixingGarnishGeometry.placement(garnish, index: index, garnishes: recipe.garnish, sides: recipe.look.garnishSides,
                                                         geometry: geometry, surface: surface)
            let bounds = MixingGarnishDish.footprint(garnish, geometry: geometry,
                onLeft: anchor.x < geometry.rim.center.x, progress: 1)
            top = min(top, anchor.y + bounds.minY)
        }
        if recipe.ice == .hot { top = min(top, surface - 28) }
        if recipe.ice == .crushed { top = min(top, surface - 8) }
        if recipe.look.foamRise > 0 { top = min(top, geometry.rim.center.y - recipe.look.foamRise - geometry.rim.ry) }
        if let straw = DrinkStraw.shape(spec: DrinkSpec(recipe), geometry: geometry) { top = min(top, straw.bounds.minY) }
        top = CGPoint(x: 50, y: top).applying(DrinkFraming.transform(DrinkSpec(recipe))).y
        return max(0, min(30, top - 6))
    }

    /// Every glass stands on y ≈ 134: the floor's share of the drawing's height, for lining glasses up on a line.
    nonisolated public static let ground: CGFloat = 134 / 140
}

/// Draws a drink into a `GraphicsContext`. Separate from the view so share cards can reuse it.
public struct DrinkRenderer {
    let spec: DrinkSpec
    let theme: InkTheme

    public init(spec: DrinkSpec, theme: InkTheme) {
        self.spec = spec
        self.theme = theme
    }

    func drawShadow(in context: inout GraphicsContext, size: CGSize) {
        guard theme.artStyle == .watercolor else { return }
        WatercolorDrinkRenderer(spec: spec, theme: theme).paintShadow(
            in: &context, layout: DrinkLayout(spec: spec, size: size))
    }

    /// Transparent line work keeps a tinted or clear widget from becoming a solid silhouette.
    public func drawOutline(in context: inout GraphicsContext, size: CGSize) {
        let scale = min(size.width / 100, size.height / 140)
        let origin = CGPoint(x: (size.width - 100 * scale) / 2, y: (size.height - 140 * scale) / 2)
        let transform = CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: scale, y: scale)
        let geometry = GlassGeometry.make(spec.glass)
        let top = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * CGFloat(min(max(spec.look.fill, 0.2), 1))
        var liquid = context
        liquid.clip(to: geometry.bowl.applying(transform))
        liquid.fill(Path(CGRect(x: 0, y: top, width: 100, height: geometry.liquidBottom - top)).applying(transform),
                    with: .color(theme.ink.opacity(0.15)))
        var surface = Path()
        surface.move(to: CGPoint(x: 0, y: top))
        surface.addLine(to: CGPoint(x: 100, y: top))
        liquid.stroke(surface.applying(transform), with: .color(theme.ink.opacity(0.6)), lineWidth: max(0.8, scale))
        for (index, line) in geometry.strokes.enumerated() {
            context.ink(line.applying(transform), pen: Pen.regular.scaled(scale), color: theme.ink, seed: spec.seed &+ UInt64(index))
        }
    }

    public func draw(in context: inout GraphicsContext, size: CGSize, revealInterior: Bool = false, castsShadow: Bool = true,
                     liquidOverride: ((inout GraphicsContext) -> Void)? = nil,
                     iceOverride: ((inout GraphicsContext) -> Void)? = nil) {
        if theme.artStyle == .watercolor {
            WatercolorDrinkRenderer(spec: spec, theme: theme, bloom: theme.watercolorBloom, revealInterior: revealInterior)
                .draw(in: &context, size: size, castsShadow: castsShadow, liquidOverride: liquidOverride, iceOverride: iceOverride)
            return
        }
        let scale = min(size.width / 100, size.height / 140)
        let origin = CGPoint(x: (size.width - 100 * scale) / 2, y: (size.height - 140 * scale) / 2)
        let toView = CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: scale, y: scale)
        let servingGeometry = GlassGeometry.make(spec.glass)
        let geometry = revealInterior ? servingGeometry.preparation : servingGeometry
        var random = InkRandom(seed: spec.seed)
        let pen = Pen.regular.scaled(scale)
        let fine = Pen.fine.scaled(scale, minimumWidth: 0.6)
        let misregister = CGAffineTransform(translationX: 1.3 * scale, y: 1.0 * scale)
        let bounds = CGRect(origin: .zero, size: size)

        // 1. Opaque vessel body (copper, ceramic, silver).
        if let body = geometry.opaqueBody {
            let path = body.path.applying(toView).applying(misregister)
            var metal = context
            metal.opacity *= revealInterior ? 0.15 : 1
            if spec.glass == .julep {
                metal.fill(path, with: .linearGradient(Gradient(colors: [
                    paint("#ADB4B0", opacity: 1), paint("#F2F0E6", opacity: 1),
                    paint("#D5D9D3", opacity: 1), paint("#B5BDB9", opacity: 1)]),
                    startPoint: CGPoint(x: 21, y: 0).applying(toView),
                    endPoint: CGPoint(x: 79, y: 0).applying(toView)))
            } else { metal.fill(path, with: .color(paint(body.color, opacity: 1))) }
            // Silver and glazed porcelain are smooth; copper and the tiki's fired clay keep the full grain.
            let smooth = spec.glass == .julep || spec.glass == .teacup
            context.grain(in: path, bounds: bounds, strength: revealInterior ? 0.08 : (smooth ? 0.18 : 0.6), night: theme.isNight)
        }

        // 2. Liquid, clipped to the bowl and printed slightly off-register.
        let pour = CGFloat(min(max(spec.pour, 0), 1))
        let fillLevel = CGFloat(min(max(spec.look.fill, 0.2), 1)) * pour
        let surfaceY = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * fillLevel
        let bowl = geometry.bowl.applying(toView)
        var contents = context
        contents.opacity *= min(1, Double(pour) / 0.02)
        if let liquidOverride {
            liquidOverride(&contents)
        } else {
            var liquid = contents
            liquid.clip(to: bowl.applying(misregister))
            let liquidRect = CGRect(x: 0, y: surfaceY, width: 100, height: geometry.liquidBottom - surfaceY + 2)
            if spec.pour > 0 { drawLiquid(in: &liquid, rect: liquidRect, toView: toView, revealInterior: revealInterior) }

            if spec.pour > 0, let span = (geometry.opaqueBody == nil || revealInterior) ? geometry.width(at: surfaceY) : (geometry.rim.center.x - geometry.rim.rx + 1, geometry.rim.center.x + geometry.rim.rx - 1) {
                let surface = Ellipse(
                    center: CGPoint(x: (span.minX + span.maxX) / 2, y: (geometry.opaqueBody == nil || revealInterior) ? surfaceY : geometry.rim.center.y),
                    rx: (span.maxX - span.minX) / 2,
                    ry: max(1.4, geometry.rim.ry * (span.maxX - span.minX) / (geometry.rim.rx * 2))
                )
                let top = topColor()
                let surfacePath = surface.path.applying(toView).applying(misregister)
                contents.fill(surfacePath, with: .color(top.mix(shineRGB, spec.look.foam ? 0.7 : 0.28).color))
                if spec.look.foam, spec.look.foamRise <= 0, pour > 0.97 {
                    drawFoam(in: &liquid, surface: surface, toView: toView, scale: scale, random: &random)
                }
                if spec.ice == .hot {
                    drawSteam(in: &contents, surface: surface, toView: toView, scale: scale, random: &random)
                } else if let iceOverride {
                    iceOverride(&context)
                } else {
                    DrinkIce.drawEntrance(spec: spec, geometry: geometry, in: &context, transform: toView,
                                          scale: scale, theme: theme, color: topColor())
                }
                if spec.look.bubbles, pour > 0.6 {
                    let layout = DrinkLayout(spec: spec, size: size, revealInterior: revealInterior)
                    var bubbleRandom = InkRandom(seed: spec.seed ^ 0x50F)
                    DrinkBubbles.draw(in: &contents, layout: layout, theme: theme, random: &bubbleRandom)
                }
                contents.ink(surface.path.applying(toView), pen: fine, color: theme.ink.opacity(0.38), seed: random.next())
            }
        }

        if let iceOverride, liquidOverride != nil || spec.pour <= 0 {
            iceOverride(&context)
        } else if iceOverride == nil, liquidOverride == nil, spec.pour <= 0, spec.ice != .hot {
            DrinkIce.drawEntrance(spec: spec, geometry: geometry, in: &context, transform: toView,
                                  scale: scale, theme: theme, color: topColor())
        }

        // 3. Glassware: shine, details and the main ink line.
        var glassRandom = InkRandom(seed: spec.seed ^ 0x61A55)
        drawShine(in: &context, geometry: geometry, toView: toView, pen: fine, random: &glassRandom)
        for detail in geometry.details {
            context.ink(detail.applying(toView), pen: fine, color: theme.ink.opacity(0.6), seed: glassRandom.next())
        }
        for stroke in geometry.strokes {
            context.ink(stroke.applying(toView), pen: pen, color: theme.ink, seed: glassRandom.next())
        }

        if liquidOverride == nil {
            DrinkFoam.draw(spec: spec, geometry: geometry, context: &context, transform: toView, scale: scale, theme: theme)
            DrinkStraw.draw(spec: spec, geometry: geometry, context: &context, transform: toView, scale: scale, theme: theme)
        }

        // 4. Garnish on top of everything, dropping in from above while `garnishDrop` is short of 1.
        var layer = context
        let lift = 1 - spec.garnishDrop
        if lift != 0 {
            let pivot = geometry.rim.center.applying(toView)
            layer.opacity = min(max(spec.garnishDrop * 4, 0), 1)
            layer.translateBy(x: pivot.x, y: pivot.y - 14 * lift)
            layer.rotate(by: .degrees(2 * lift))
            layer.translateBy(x: -pivot.x, y: -pivot.y)
        }
        var garnish = GarnishPainter(context: layer, theme: theme, rim: geometry.rim, surfaceY: geometry.opaqueBody == nil ? surfaceY : geometry.rim.center.y,
                                     toView: toView, scale: scale, random: InkRandom(seed: random.next()))
        if pour >= 0.999, spec.garnishDrop > 0 {
            for index in MixingGarnishGeometry.paintOrder(spec.garnish) {
                let item = spec.garnish[index]
                let anchor = MixingGarnishGeometry.placement(item, index: index, garnishes: spec.garnish, sides: spec.look.garnishSides,
                                                             geometry: geometry, surface: surfaceY)
                garnish.draw(item, geometry: geometry, placement: anchor)
            }
        }
    }

    // MARK: Liquid

    private var shineRGB: RGB { theme.isNight ? RGB(r: 1, g: 1, b: 1) : RGB(hex: "#FFFDF8") }
    private var paperRGB: RGB { theme.illustrationPaper }

    func paint(_ hex: String, opacity: Double) -> Color {
        let liquid = RGB(hex: hex)
        let strength = 0.42 + 0.58 * opacity
        let base = theme.isNight ? liquid.mix(RGB(r: 1, g: 1, b: 1), 0.1) : liquid
        return paperRGB.mix(base, strength).color
    }

    private func topColor() -> RGB {
        let hex = spec.look.colors.last ?? "#EEEEEE"
        let strength = 0.42 + 0.58 * spec.look.opacity
        return paperRGB.mix(RGB(hex: hex), strength)
    }

    private func drawLiquid(in context: inout GraphicsContext, rect: CGRect, toView: CGAffineTransform, revealInterior: Bool) {
        let colors = spec.look.colors.isEmpty ? ["#EEEEEE"] : spec.look.colors
        let viewRect = rect.applying(toView)
        if colors.count == 1 {
            context.fill(Path(viewRect), with: .color(paint(colors[0], opacity: spec.look.opacity)))
        } else if spec.look.layered {
            let layout = DrinkLayout(spec: spec, size: CGSize(width: 100, height: 140), revealInterior: revealInterior)
            for band in layout.bands {
                context.fill(band.path.applying(toView), with: .color(paperRGB.mix(band.color, 0.42 + 0.58 * spec.look.opacity).color))
            }
            for boundary in layout.layerSurfaces {
                context.fill(boundary.ellipse.path.applying(toView), with: .color(boundary.color.color.opacity(0.58)))
            }
        } else {
            let stops = colors.reversed().enumerated().map { index, hex in
                Gradient.Stop(color: paint(hex, opacity: spec.look.opacity), location: CGFloat(index) / CGFloat(colors.count - 1))
            }
            context.fill(Path(viewRect), with: .linearGradient(Gradient(stops: stops),
                                                               startPoint: CGPoint(x: viewRect.midX, y: viewRect.minY),
                                                               endPoint: CGPoint(x: viewRect.midX, y: viewRect.maxY)))
        }
        if spec.look.foamRise > 0, spec.look.opacity >= 0.8 {
            // Light diffuses through emulsified cream instead of leaving a flat paper-coloured column.
            let geometry = revealInterior ? GlassGeometry.make(spec.glass).preparation : GlassGeometry.make(spec.glass)
            let glass = geometry.bowl.boundingRect.applying(toView)
            context.fill(Path(viewRect), with: .linearGradient(Gradient(stops: [
                .init(color: theme.shine.opacity(0), location: 0),
                .init(color: theme.shine.opacity(0.30), location: 0.24),
                .init(color: theme.shine.opacity(0.38), location: 0.38),
                .init(color: theme.shine.opacity(0), location: 0.68),
                .init(color: theme.shine.opacity(0), location: 1),
            ]), startPoint: CGPoint(x: glass.minX, y: glass.midY), endPoint: CGPoint(x: glass.maxX, y: glass.midY)))
        }
        // Emulsified cream is smooth; heavy printed grain makes Ramos look transparent and sandy.
        context.grain(in: Path(viewRect), bounds: viewRect, strength: spec.look.foamRise > 0 ? 0.14 : 0.45, night: theme.isNight)
    }

    private func drawFoam(in context: inout GraphicsContext, surface: Ellipse, toView: CGAffineTransform, scale: CGFloat, random: inout InkRandom) {
        let depth: CGFloat = 6
        var foam = Path()
        let left = surface.center.x - surface.rx, right = surface.center.x + surface.rx
        foam.move(to: CGPoint(x: left - 2, y: surface.center.y + depth))
        foam.addLine(to: CGPoint(x: left - 2, y: surface.center.y))
        foam.addLine(to: CGPoint(x: right + 2, y: surface.center.y))
        foam.addLine(to: CGPoint(x: right + 2, y: surface.center.y + depth))
        var x = right + 2
        while x > left - 2 {
            let next = x - random.value(4...7)
            foam.addQuadCurve(to: CGPoint(x: next, y: surface.center.y + depth),
                              control: CGPoint(x: (x + next) / 2, y: surface.center.y + depth + random.value(1.2...2.6)))
            x = next
        }
        foam.closeSubpath()
        // Foam reads as crema/cream: the drink's colour lifted towards a warm cream, never grey.
        let cream = topColor().mix(RGB(hex: theme.isNight ? "#E9DCC4" : "#F1E2C4"), 0.68)
        context.fill(foam.applying(toView), with: .color(cream.color))
    }

    /// Three soft wisps rising off a warm drink.
    private func drawSteam(in context: inout GraphicsContext, surface: Ellipse, toView: CGAffineTransform, scale: CGFloat, random: inout InkRandom) {
        var pen = Pen.fine.scaled(scale, minimumWidth: 0.6)
        pen.width *= 1.3
        pen.taper *= 2.5
        for index in 0..<3 {
            let x = surface.center.x + (CGFloat(index) - 1) * min(surface.rx * 0.45, 9) + random.value(-1...1)
            let base = surface.center.y - 5 - (index == 1 ? 3 : 0)
            let height = random.value(14...20)
            var wisp = Path()
            wisp.move(to: CGPoint(x: x, y: base))
            wisp.addCurve(to: CGPoint(x: x + random.value(-1...1), y: base - height),
                          control1: CGPoint(x: x + 4.5, y: base - height * 0.35),
                          control2: CGPoint(x: x - 4.5, y: base - height * 0.7))
            context.ink(wisp.applying(toView), pen: pen, color: theme.inkSoft.opacity(0.55), seed: random.next())
        }
    }

    private func drawShine(in context: inout GraphicsContext, geometry: GlassGeometry, toView: CGAffineTransform,
                           pen: Pen, random: inout InkRandom) {
        guard geometry.opaqueBody == nil else {
            // A single vertical highlight on metal or ceramic.
            let rim = geometry.rim
            var line = Path()
            line.move(to: CGPoint(x: rim.center.x - rim.rx * 0.62, y: rim.center.y + 12))
            line.addLine(to: CGPoint(x: rim.center.x - rim.rx * 0.6, y: rim.center.y + 34))
            var bold = pen
            bold.width *= 2.2
            context.ink(line.applying(toView), pen: bold, color: theme.shine.opacity(0.75), seed: random.next())
            return
        }
        let y0 = geometry.liquidTop + 6
        let y1 = min(y0 + (geometry.liquidBottom - y0) * 0.45, y0 + 26)
        guard y1 > y0 + 4, let span = geometry.width(at: (y0 + y1) / 2) else { return }
        var long = Path()
        long.move(to: CGPoint(x: span.minX + 4.5, y: y0))
        long.addLine(to: CGPoint(x: span.minX + 4.5 + (y1 - y0) * 0.04, y: y1))
        var short = Path()
        short.move(to: CGPoint(x: span.minX + 8, y: y0 + 2))
        short.addLine(to: CGPoint(x: span.minX + 8.2, y: y0 + 7))
        var bold = pen
        bold.width *= 1.6
        context.ink(long.applying(toView), pen: bold, color: theme.shine.opacity(0.9), seed: random.next())
        context.ink(short.applying(toView), pen: bold, color: theme.shine.opacity(0.9), seed: random.next())
    }
}

extension EnvironmentValues {
    @Entry public var inkIllustrationOutline = false
}
