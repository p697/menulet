import Catalog
import SwiftUI

/// A drink painted in watercolour: a fine sketched nib outline, liquid in transparent glazes that deepen toward the base
/// and pool against the glass, ice lifted out of the colour, a cool tint in the empty glass, a coloured shadow and,
/// on cards and menus, a loose bloom of the drink's own colour behind it.
///
/// Same `DrinkSpec` and 100 × 140 design space as `DrinkRenderer`, so every recipe, every composer choice and the pour
/// animation paint the same way.
struct WatercolorDrinkRenderer {
    let spec: DrinkSpec
    let theme: InkTheme
    var bloom = false
    var revealInterior = false

    private var night: Bool { theme.isNight }
    private var inkColor: Color { night ? theme.ink : theme.ink.opacity(0.9) }
    private var whiteRGB: RGB { night ? RGB(r: 1, g: 1, b: 1) : RGB(hex: "#FFFDF8") }

    func draw(in context: inout GraphicsContext, size: CGSize, castsShadow: Bool = true, liquidOverride: ((inout GraphicsContext) -> Void)? = nil,
              iceOverride: ((inout GraphicsContext) -> Void)? = nil) {
        let layout = DrinkLayout(spec: spec, size: size, revealInterior: revealInterior)
        let (geometry, toView, scale, signature) = (layout.geometry, layout.toView, layout.scale, layout.signature)
        let detail: Double = scale >= 1.1 ? 1 : 0.5
        var random = InkRandom(seed: spec.seed)

        if bloom { paintBloom(in: &context, geometry: geometry, signature: signature, toView: toView, detail: detail) }
        if castsShadow { paintShadow(in: &context, layout: layout) }

        // The vessel itself: metal or ceramic as a wash, glass as a cool tint with a thick base.
        if let body = geometry.opaqueBody {
            let shape = body.path.applying(toView)
            context.wash(shape, color: RGB(hex: body.color), theme: theme, scale: scale, seed: random.next(),
                         strength: 0.9, edge: 0.65, lift: 0.5, detail: detail)
        } else {
            // Clear in the middle, cooler toward the walls where the eye looks through more glass.
            let cool = night ? RGB(r: 1, g: 1, b: 1) : RGB(hex: "#C2D0D7")
            var glass = context
            glass.clip(to: layout.bowl)
            glass.blendMode = night ? .screen : .multiply
            glass.fill(layout.bowl, with: .color(cool.color.opacity(night ? 0.03 : 0.06)))
            if detail >= 1 { glass.addFilter(.blur(radius: 1.6 * scale)) }
            glass.stroke(layout.bowl, with: .color(cool.color.opacity(night ? 0.1 : 0.42)), lineWidth: (detail >= 1 ? 5 : 2.5) * scale)
            paintGlassBase(in: &context, layout: layout, detail: detail)
        }

        // Liquid changes independently of the stable glass material around it.
        var contents = context
        contents.opacity *= layout.liquidVisibility
        if let liquidOverride {
            liquidOverride(&contents)
        } else {
            if let liquid = layout.liquid { paintLiquid(in: &contents, shape: liquid, layout: layout, detail: detail) }
            if let surface = layout.surface {
                paintSurfaceBase(in: &contents, surface: surface, layout: layout, detail: detail)
            }
            // Ice is a solid crossing the liquid plane. The tinted surface must sit behind it,
            // including during entry, or it erases every exposed facet and crushed-ice peak.
            if let iceOverride { iceOverride(&context) }
            else { paintIce(in: &context, layout: layout) }
            if let surface = layout.surface {
                paintSurfaceDetails(in: &contents, surface: surface, layout: layout)
            }
        }

        if liquidOverride != nil { iceOverride?(&context) }

        // In daylight, keep the thin glass contour above its white glints: a bright lip
        // painted over the nib otherwise looks like a chip. Preserve the night/opaque finish.
        let highlightsUnderContour = !night && !layout.opaque
        if highlightsUnderContour {
            paintHighlights(in: &context, geometry: geometry, toView: toView, scale: scale)
        }
        let nib = Pen.nib.scaled(scale, minimumWidth: 0.45)
        let hair = Pen.hairline.scaled(scale, minimumWidth: 0.35)
        if spec.glass == .rocks, spec.seed % 2 == 0 { paintCutCrystal(in: &context, geometry: geometry, toView: toView, pen: hair) }
        for line in geometry.details {
            context.ink(line.applying(toView), pen: hair, color: inkColor.opacity(layout.opaque ? 0.55 : 0.45), seed: random.next())
        }
        for stroke in geometry.strokes {
            context.sketch(stroke.applying(toView), pen: nib, color: inkColor, seed: random.next(), scale: scale, ghost: detail >= 1)
        }
        if !highlightsUnderContour {
            paintHighlights(in: &context, geometry: geometry, toView: toView, scale: scale)
        }
        if liquidOverride == nil {
            DrinkFoam.draw(spec: spec, geometry: geometry, context: &context, transform: toView, scale: scale, theme: theme)
            DrinkStraw.draw(spec: spec, geometry: geometry, context: &context, transform: toView, scale: scale, theme: theme)
        }
        layout.paintGarnish(on: context, theme: theme, seed: random.next())
    }

    // MARK: Backdrop and shadow

    /// A loose splash behind the glass, pushed to one side, and a smaller one pooled by the foot on the other. Painted
    /// around the vessel, as a painter would, so it never muddies the drink. Chalkboard art has no blooms.
    private func paintBloom(in context: inout GraphicsContext, geometry: GlassGeometry, signature: RGB, toView: CGAffineTransform, detail: Double) {
        guard !night else { return }
        var random = InkRandom(seed: spec.seed ^ 0xB100)
        let vessel = geometry.opaqueBody?.path ?? geometry.bowl
        let body = vessel.boundingRect
        let side: CGFloat = random.value(0...1) < 0.5 ? -1 : 1
        let frame = CGRect(x: 1, y: 1, width: 98, height: 138)
        let width = max(body.width * 1.45, 50), height = max(body.height * 1.15, 44)
        let splash = CGRect(x: body.midX + side * 9 - width / 2, y: body.midY - 4 - height / 2, width: width, height: height)
        var around = context
        var knockout = Path(frame.insetBy(dx: -10, dy: -10))
        knockout.addPath(vessel)
        around.clip(to: knockout.applying(toView), style: FillStyle(eoFill: true))
        around.bloom(in: splash.intersection(frame).applying(toView), color: signature, theme: theme, seed: spec.seed ^ 0xB10B,
                     strength: 1, splatter: detail >= 1 ? 8 : 0)
        let pool = CGRect(x: 50 - side * 20 - 17, y: 120, width: 34, height: 15)
        around.bloom(in: pool.intersection(frame).applying(toView), color: signature.glazed(0.3), theme: theme,
                     seed: spec.seed ^ 0xB0B0, strength: 0.8, splatter: detail >= 1 ? 4 : 0)
    }

    func paintShadow(in context: inout GraphicsContext, layout: DrinkLayout) {
        let (minX, maxX, ground) = layout.footprint
        let half = (maxX - minX) / 2
        let pool = Path(ellipseIn: CGRect(x: (minX + maxX) / 2 - half * 1.1 + 3, y: ground - 3.4, width: half * 2.2 + 8, height: 6.2))
        let shade = night ? RGB(hex: "#0B0A09") : RGB(hex: "#A29C95").mix(layout.signature, 0.25 * Double(layout.pour))
        context.wash(pool.applying(layout.toView), color: shade, theme: theme, scale: layout.scale, seed: spec.seed ^ 0x5AD0,
                     strength: night ? 0.55 : 0.4, edge: 0.3, lift: 0, detail: 0.5)
        // Light through the drink lands as a small coloured pool inside the shadow.
        let caustic = Path(ellipseIn: CGRect(x: (minX + maxX) / 2 - half * 0.4 + 6, y: ground - 2.2, width: half * 0.9, height: 3.2))
        context.wash(caustic.applying(layout.toView), color: layout.signature.vivid, theme: theme, scale: layout.scale, seed: spec.seed ^ 0xCA05,
                     strength: (night ? 0.25 : 0.3) * Double(layout.pour), edge: 0, lift: 0, detail: 0.5)
    }

    /// The thick glass under a tumbler's floor, catching a little of the drink's colour.
    private func paintGlassBase(in context: inout GraphicsContext, layout: DrinkLayout, detail: Double) {
        guard let slab = layout.glassBase else { return }
        let glass = night ? RGB(hex: "#8E9AA0") : RGB(hex: "#B4C0C5").mix(layout.signature, 0.3 * Double(layout.pour))
        context.wash(slab, color: glass, theme: theme, scale: layout.scale, seed: spec.seed ^ 0xBA5E,
                     strength: 0.55, edge: 0.7, lift: 0.5, detail: detail)
    }

    // MARK: Liquid

    private func paintLiquid(in context: inout GraphicsContext, shape: Path, layout: DrinkLayout, detail: Double) {
        let scale = layout.scale
        let strength = 0.5 + 0.5 * spec.look.opacity
        // Pale drinks still read as a drink: their colour is nudged towards a visible tint.
        func pigment(_ color: RGB) -> RGB { color.saturation < 0.12 && !night ? color.mix(color.vivid, 0.18) : color }
        let pigments = layout.colors.map(pigment)
        let bands = layout.bands
        if !bands.isEmpty {
            for (index, band) in bands.enumerated() {
                context.wash(band.path, color: pigment(band.color), theme: theme, scale: scale, seed: spec.seed &+ UInt64(index),
                             strength: strength, edge: 0.55, lift: index == bands.count - 1 ? 0.3 : 0.1, detail: detail)
            }
        } else {
            context.wash(shape, colors: pigments.reversed(), theme: theme, scale: scale, seed: spec.seed ^ 0x11C0,
                         strength: strength, edge: 0.6, lift: 0.4, detail: detail)
        }
        for boundary in layout.layerSurfaces {
            context.fill(boundary.ellipse.path.applying(layout.toView), with: .color(boundary.color.color.opacity(0.42)))
        }
        // Volume: each colour deepens toward the walls and the floor; light passes through left of centre.
        let bounds = shape.boundingRect
        let top = CGPoint(x: bounds.midX, y: bounds.minY), bottom = CGPoint(x: bounds.midX, y: bounds.maxY)
        let deep = night ? [RGB(hex: "#0B0A09")] : pigments.reversed().map { $0.glazed(1) }
        let depth = (night ? 0.6 : 1) * strength
        var shade = context
        shade.clip(to: shape)
        shade.blendMode = night ? .normal : .multiply
        shade.drawLayer { layer in
            layer.fill(Path(bounds), with: deep.count > 1
                ? .linearGradient(Gradient(colors: deep.map(\.color)), startPoint: top, endPoint: bottom)
                : .color(deep[0].color))
            layer.blendMode = .destinationIn
            layer.fill(Path(bounds), with: .linearGradient(Gradient(stops: [
                .init(color: .black.opacity(0.26 * depth), location: 0),
                .init(color: .black.opacity(0), location: 0.3),
                .init(color: .black.opacity(0), location: 0.6),
                .init(color: .black.opacity(0.32 * depth), location: 1),
            ]), startPoint: CGPoint(x: bounds.minX, y: bounds.midY), endPoint: CGPoint(x: bounds.maxX, y: bounds.midY)))
        }
        let floor = (night ? deep[0] : pigments[0].glazed(1)).color
        shade.fill(Path(bounds), with: .linearGradient(
            Gradient(colors: [floor.opacity(0), floor.opacity(0.18 * depth)]),
            startPoint: CGPoint(x: bounds.midX, y: bounds.minY + bounds.height * 0.4), endPoint: bottom))
        guard detail >= 1 else { return }
        var light = context
        light.clip(to: shape)
        let paper = night ? RGB(r: 1, g: 1, b: 1) : theme.illustrationPaper.mix(RGB(r: 1, g: 1, b: 1), 0.6)
        light.fill(Path(bounds), with: .linearGradient(Gradient(stops: [
            .init(color: paper.color.opacity(0), location: 0.16),
            .init(color: paper.color.opacity(night ? 0.12 : 0.34), location: 0.28),
            .init(color: paper.color.opacity(0), location: 0.42),
        ]), startPoint: CGPoint(x: bounds.minX, y: bounds.midY), endPoint: CGPoint(x: bounds.maxX, y: bounds.midY)))
    }

    // MARK: Ice

    private func paintIce(in context: inout GraphicsContext, layout: DrinkLayout) {
        let (toView, scale) = (layout.toView, layout.scale)
        var random = InkRandom(seed: spec.seed ^ 0x1CE5)
        var steam = Pen.hairline.scaled(scale)
        steam.width *= 1.4
        steam.taper *= 2.5
        var vapor = context
        vapor.opacity *= layout.liquidVisibility
        for wisp in layout.steam { vapor.ink(wisp, pen: steam, color: theme.inkSoft.opacity(0.55), seed: random.next()) }
        DrinkIce.drawEntrance(spec: spec, geometry: layout.geometry, in: &context, transform: toView,
                              scale: scale, theme: theme, color: layout.colors.last ?? RGB(hex: "#EEEEEE"))
    }

    private func paintSurfaceBase(in context: inout GraphicsContext, surface: Ellipse, layout: DrinkLayout, detail: Double) {
        let (toView, scale) = (layout.toView, layout.scale)
        var random = InkRandom(seed: spec.seed ^ 0x50F)
        let top = layout.colors.last ?? RGB(hex: "#EEEEEE")
        let hair = Pen.hairline.scaled(scale, minimumWidth: 0.35)
        let shape = surface.path.applying(toView)
        let topPaint = theme.illustrationPaper.mix(top, 0.45 + 0.5 * spec.look.opacity)
        context.fill(shape, with: .color(topPaint.mix(whiteRGB, spec.look.foam ? 0.65 : 0.3).color.opacity(0.92)))
        if let foam = layout.foam {
            var layer = context
            if !layout.opaque { layer.clip(to: layout.bowl) }
            let cream = top.mix(RGB(hex: night ? "#E9DCC4" : "#F3E6CB"), 0.72)
            layer.wash(foam, color: cream, theme: theme, scale: scale, seed: random.next(), strength: 1, edge: 0.45, lift: 0.5, detail: detail)
            context.fill(shape, with: .color(cream.mix(whiteRGB, 0.45).color))
            for _ in 0..<Int(surface.rx * 0.5) {
                let p = CGPoint(x: surface.center.x + random.value(-surface.rx * 0.75...surface.rx * 0.75),
                                y: surface.center.y + random.value(-surface.ry * 0.5...DrinkLayout.foamDepth * 0.7))
                let r = random.value(0.35...0.8)
                layer.ink(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)).applying(toView),
                          pen: hair, color: inkColor.opacity(0.25), seed: random.next())
            }
        }
    }

    private func paintSurfaceDetails(in context: inout GraphicsContext, surface: Ellipse, layout: DrinkLayout) {
        let toView = layout.toView
        let hair = Pen.hairline.scaled(layout.scale, minimumWidth: 0.35)
        let shape = surface.path.applying(toView)
        var random = InkRandom(seed: spec.seed ^ 0x50F)
        DrinkBubbles.draw(in: &context, layout: layout, theme: theme, random: &random)
        context.ink(shape, pen: hair, color: inkColor.opacity(0.35), seed: random.next())
    }

    // MARK: Glass

    /// Diamond facets cut into the lower half of a crystal tumbler.
    private func paintCutCrystal(in context: inout GraphicsContext, geometry: GlassGeometry, toView: CGAffineTransform, pen: Pen) {
        let band = CGRect(x: 0, y: geometry.liquidBottom - 30, width: 100, height: 40)
        var layer = context
        layer.clip(to: Path(band.applying(toView)))
        layer.clip(to: geometry.bowl.applying(toView))
        var random = InkRandom(seed: spec.seed ^ 0xC2)
        let step: CGFloat = 7
        var x: CGFloat = -40
        while x < 140 {
            var down = Path()
            down.move(to: CGPoint(x: x, y: band.minY))
            down.addLine(to: CGPoint(x: x + band.height * 0.9, y: band.maxY))
            var up = Path()
            up.move(to: CGPoint(x: x, y: band.maxY))
            up.addLine(to: CGPoint(x: x + band.height * 0.9, y: band.minY))
            layer.ink(down.applying(toView), pen: pen, color: inkColor.opacity(0.28), seed: random.next())
            layer.ink(up.applying(toView), pen: pen, color: inkColor.opacity(0.28), seed: random.next())
            x += step
        }
    }

    private func paintHighlights(in context: inout GraphicsContext, geometry: GlassGeometry,
                                 toView: CGAffineTransform, scale: CGFloat) {
        var random = InkRandom(seed: spec.seed ^ 0x5417)
        var bold = Pen.nib.scaled(scale, minimumWidth: 0.6)
        bold.width *= 2.4
        bold.taper *= 1.4
        let white = whiteRGB.color.opacity(0.95)
        let rim = geometry.rim
        // A short bright arc on the near lip.
        var lip = Path()
        lip.addArc(center: .zero, radius: 1, startAngle: .degrees(118), endAngle: .degrees(150), clockwise: false)
        lip = lip.applying(CGAffineTransform(scaleX: rim.rx, y: rim.ry).concatenating(CGAffineTransform(translationX: rim.center.x, y: rim.center.y)))
        var lipPen = bold
        let softenLip = !night && geometry.opaqueBody == nil
        if softenLip { lipPen.width *= 0.55 }
        context.ink(lip.applying(toView), pen: lipPen, color: white.opacity(softenLip ? 0.6 : 1), seed: random.next())
        guard geometry.opaqueBody == nil else {
            var line = Path()
            line.move(to: CGPoint(x: rim.center.x - rim.rx * 0.62, y: rim.center.y + 12))
            line.addLine(to: CGPoint(x: rim.center.x - rim.rx * 0.6, y: rim.center.y + 36))
            context.ink(line.applying(toView), pen: bold, color: white.opacity(0.8), seed: random.next())
            return
        }
        let y0 = geometry.liquidTop + 6
        let y1 = min(y0 + (geometry.liquidBottom - y0) * 0.5, y0 + 30)
        guard y1 > y0 + 4, let span = geometry.width(at: (y0 + y1) / 2) else { return }
        var long = Path()
        long.move(to: CGPoint(x: span.minX + 4.2, y: y0))
        long.addLine(to: CGPoint(x: span.minX + 4.2 + (y1 - y0) * 0.04, y: y1))
        var short = Path()
        short.move(to: CGPoint(x: span.minX + 7.6, y: y0 + 2))
        short.addLine(to: CGPoint(x: span.minX + 7.8, y: y0 + 7))
        context.ink(long.applying(toView), pen: bold, color: white, seed: random.next())
        context.ink(short.applying(toView), pen: bold, color: white, seed: random.next())
    }
}
