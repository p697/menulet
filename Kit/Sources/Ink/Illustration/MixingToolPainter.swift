import SwiftUI

/// The moving bar tools, in the hand of `BarToolIllustration`: the regular pen, flat colour printed a little off
/// register, paper grain. Rigid tools are inked once; the shared Hawthorne drawing is projected
/// onto the cup as it settles, with a narrow side wall under its spring.
struct MixingToolPainter {
    let theme: InkTheme

    // MARK: Geometry shared with the choreography

    /// The jigger's open top, in its local space: the waist at the origin, the rim 24.8 above it.
    static let jiggerOpening = Path(ellipseIn: CGRect(x: -10.6, y: -26.4, width: 21.2, height: 3.2))
    /// From its hook to the hanging strainer's plate centre.
    static let strainerHang = (121.0 - 62) * 1.35
    /// The reference Hawthorne, centred on its plate and turned handle-up to hang by its slot.
    static let strainerTransform = CGAffineTransform(translationX: -50, y: -62)
        .concatenating(CGAffineTransform(scaleX: -1.35, y: -1.35))
    /// The bar spoon from its knob to its bowl, and the muddler from end to end.
    static let spoonLength = 157.0
    static let muddlerLength = 155.0
    /// How far the tin's base is from its origin, below it when the tin stands mouth up.
    static let tinBase = 80.0

    /// Only this front wall occludes the scoop and the ice; its curved top follows the front half of the rim.
    static var bucketFront: Path {
        Path { p in
            p.move(to: CGPoint(x: -34, y: -25))
            p.addQuadCurve(to: CGPoint(x: 34, y: -25), control: CGPoint(x: 0, y: -11))
            p.addLine(to: CGPoint(x: 26, y: 28))
            p.addQuadCurve(to: CGPoint(x: -26, y: 28), control: CGPoint(x: 0, y: 38))
            p.closeSubpath()
        }
    }

    // MARK: Printing

    /// A tool's fills, and its outlines inked once in its local space at the pen width it is shown at.
    private struct Print {
        let fills: [(path: Path, material: BarToolRenderer.Material)]
        let details: Path
        let outline: Path
        let watercolorOutline: Path
        let shines: [Path]

        /// `local` places the sketch in the tool's local space, shown at about `scale` scene points per local unit.
        init(_ sketch: BarToolRenderer.Sketch, local: CGAffineTransform = .identity, scale: CGFloat, seed: UInt64) {
            fills = sketch.fills.map { ($0.path.applying(local), $0.material) }
            shines = sketch.shines.map { $0.applying(local) }
            func ink(_ paths: [Path], pen: Pen, seed: UInt64) -> Path {
                var output = Path()
                var random = InkRandom(seed: seed)
                for path in paths {
                    for part in InkGeometry.polylines(of: path.applying(local)) {
                        output.addPath(InkGeometry.stroke(part.points, closed: part.closed, pen: pen, seed: random.next()))
                    }
                }
                return output
            }
            details = ink(sketch.details, pen: Pen.fine.scaled(1 / scale, minimumWidth: 0.6 / scale), seed: seed)
            outline = ink(sketch.strokes, pen: Pen.regular.scaled(1 / scale), seed: seed + 1)
            watercolorOutline = ink(sketch.strokes, pen: Pen.nib.scaled(1 / scale), seed: seed + 1)
        }
    }

    private func printFills(_ art: Print, in c: inout GraphicsContext) {
        for fill in art.fills {
            let path = fill.path.offsetBy(dx: 1.1, dy: 0.9)
            c.fill(path, with: .color(BarToolRenderer.color(fill.material, theme: theme)))
            if case .clear = fill.material { continue }
            if theme.artStyle == .watercolor {
                var pigment = c; pigment.clip(to: path)
                pigment.blendMode = theme.isNight ? .screen : .multiply; pigment.opacity = 0.6
                pigment.tile(theme.isNight ? Watercolor.granulationDark : Watercolor.granulation, scale: 1, over: path.boundingRect)
            } else { c.grain(in: path, bounds: path.boundingRect.insetBy(dx: -2, dy: -2), strength: 0.5, night: theme.isNight) }
        }
    }
    private func printLines(_ art: Print, shineOpacity: Double = 0.85, shineWidth: CGFloat = 1.6, in c: inout GraphicsContext) {
        c.fill(art.details, with: .color(theme.ink.opacity(0.55)))
        c.fill(theme.artStyle == .watercolor ? art.watercolorOutline : art.outline, with: .color(theme.ink))
        for shine in art.shines {
            c.stroke(shine, with: .color(theme.shine.opacity(shineOpacity)), style: StrokeStyle(lineWidth: shineWidth, lineCap: .round))
        }
    }
    private func printed(_ art: Print, in c: inout GraphicsContext) {
        printFills(art, in: &c)
        printLines(art, in: &c)
    }
    private static func line(_ a: CGPoint, _ b: CGPoint) -> Path { BarToolRenderer.line(a, b) }

    // MARK: Jigger

    /// The illustration's double jigger, its waist moved to the origin.
    private static let jiggerArt = Print(
        BarToolRenderer.jigger,
        local: CGAffineTransform(translationX: -50, y: -98).concatenating(CGAffineTransform(scaleX: 0.62, y: 0.62)),
        scale: MixingStage.jiggerScale, seed: 840)

    func jigger(amount: Double, angle: Double, color: RGB, in c: inout GraphicsContext) {
        printFills(Self.jiggerArt, in: &c)
        c.fill(Self.jiggerOpening, with: .color(theme.inkSoft.opacity(0.38)))
        let visibility = MixingJigger.surfaceVisibility(amount: amount, angle: angle)
        if visibility > 0 {
            // Project the gravity plane only while the pool is visible through the mouth.
            // Inversion must not turn a tiny remaining film into a fully coloured aperture.
            var liquid = c
            liquid.opacity *= visibility
            liquid.clip(to: Self.jiggerOpening)
            liquid.rotate(by: .degrees(-angle))
            let surface = MixingLiquidSurface(polygon: MixingJigger.interior, angle: angle,
                                              fraction: min(0.94, amount * 0.94))
            liquid.fill(Path(CGRect(x: -45, y: surface.level, width: 90, height: 80)),
                        with: .color(theme.illustrationPaper.mix(color, 0.78).color))
            liquid.stroke(Path { $0.addLines([CGPoint(x: -40, y: surface.level), CGPoint(x: 40, y: surface.level)]) },
                          with: .color(theme.shine.opacity(0.8)), lineWidth: 0.8)
        }
        printLines(Self.jiggerArt, shineOpacity: 0.48, shineWidth: 1, in: &c)
    }

    // MARK: Tin

    /// A Boston shaker's tin. Its origin is where the glass's rim sits inside it when it caps the glass: the mouth is
    /// 16 below that and the base 80 above. Whichever end faces up shows as a whole ellipse.
    private static func tinSketch(mouthUp: Bool) -> BarToolRenderer.Sketch {
        var sketch = BarToolRenderer.Sketch()
        let mouth = Ellipse(center: CGPoint(x: 0, y: 16), rx: 37, ry: 4.5)
        let base = Ellipse(center: CGPoint(x: 0, y: -tinBase), rx: 29, ry: 4)
        // The lower end on screen shows its front arc: the mouth's underside capped, the base's upper side standing.
        let wall = Path { p in
            if mouthUp {
                p.move(to: CGPoint(x: -37, y: 16))
                p.addLine(to: CGPoint(x: -29, y: -tinBase))
                p.addQuadCurve(to: CGPoint(x: 29, y: -tinBase), control: CGPoint(x: 0, y: -tinBase - 8))
                p.addLine(to: CGPoint(x: 37, y: 16))
            } else {
                p.move(to: CGPoint(x: -29, y: -tinBase))
                p.addLine(to: CGPoint(x: -37, y: 16))
                p.addQuadCurve(to: CGPoint(x: 37, y: 16), control: CGPoint(x: 0, y: 25))
                p.addLine(to: CGPoint(x: 29, y: -tinBase))
            }
        }
        var body = wall
        body.closeSubpath()
        let top = mouthUp ? mouth : base
        sketch.fills = [(body, .steel), (top.path, mouthUp ? .paint("#6E777B") : .steel)]
        sketch.strokes = [wall, top.path]
        // A rolled band a little way in from the mouth.
        var band = Path()
        band.move(to: CGPoint(x: -36, y: 7))
        band.addQuadCurve(to: CGPoint(x: 36, y: 7), control: CGPoint(x: 0, y: mouthUp ? 2.5 : 11.5))
        sketch.details = [band]
        sketch.shines = [line(CGPoint(x: -27, y: -66), CGPoint(x: -31, y: -6))]
        return sketch
    }
    private static let tinArt = (up: Print(tinSketch(mouthUp: true), scale: 1, seed: 825),
                                 down: Print(tinSketch(mouthUp: false), scale: 1, seed: 830))

    private static let tinMasks = (up: tinSketch(mouthUp: true).fills[0].path,
                                   down: tinSketch(mouthUp: false).fills[0].path)
    static func tinMask(angle: Double) -> Path {
        let turned = abs(angle.truncatingRemainder(dividingBy: 360))
        return turned > 90 && turned < 270 ? tinMasks.up : tinMasks.down
    }

    /// `angle` is the tin's turn on screen, in degrees; past a right angle it stands mouth up.
    func tin(angle: Double, in c: inout GraphicsContext) {
        let turned = abs(angle.truncatingRemainder(dividingBy: 360))
        printed(turned > 90 && turned < 270 ? Self.tinArt.up : Self.tinArt.down, in: &c)
    }

    // MARK: Strainer

    private static let strainerArt: (face: Print, spring: Print) = {
        var face = BarToolRenderer.strainer
        // The reference sketch's last detail is its face-on spring. It gives way to compressed,
        // vertical turns when seated; the disc, holes, ears and handle remain the same drawing.
        var spring = BarToolRenderer.Sketch()
        spring.details = [face.details.removeLast()]
        return (Print(face, local: strainerTransform, scale: 1, seed: 2810),
                Print(spring, local: strainerTransform, scale: 1, seed: 2814))
    }()

    /// The perforated face is raised above the cup. Draw the near metal edge and vertical spring
    /// turns after the face, so its opaque fill cannot cover their thickness.
    func strainer(openness: Double, mouthRadius: CGFloat, mouthDepth: CGFloat, in c: inout GraphicsContext) {
        let shape = MixingStrainerGeometry(openness: openness, mouthRadius: mouthRadius, mouthDepth: mouthDepth)
        var face = c
        face.concatenate(shape.faceTransform)
        printed(Self.strainerArt.face, in: &face)
        var spring = face
        spring.opacity *= min(1, max(0, openness))
        printLines(Self.strainerArt.spring, in: &spring)
        guard shape.springHeight > 0.01 else { return }

        c.stroke(shape.contactEdge, with: .color(theme.ink.opacity(0.18)),
                 style: StrokeStyle(lineWidth: 2, lineCap: .round))
        let steel = BarToolRenderer.color(.steel, theme: theme)
        c.fill(shape.springWall, with: .color(steel))
        c.fill(shape.springWall, with: .color(theme.ink.opacity(0.10)))
        c.ink(shape.springWall, pen: .fine, color: theme.inkSoft, seed: 2811)
        c.ink(shape.coils, pen: .fine.scaled(0.8), color: theme.inkSoft, seed: 2812)
        c.fill(shape.plateEdge, with: .color(steel))
        c.ink(shape.plateEdge, pen: .fine, color: theme.ink, seed: 2813)
    }

    // MARK: Spoon and muddler

    static let spoonTransform = CGAffineTransform(translationX: -50, y: -128)
        .concatenating(CGAffineTransform(scaleX: 1, y: 1.28))
    private static let spoonArt = Print(
        BarToolRenderer.barSpoon, local: spoonTransform,
        scale: 0.82, seed: 2870)
    private static let muddlerArt = Print(
        BarToolRenderer.muddler,
        local: CGAffineTransform(translationX: -50, y: -131).concatenating(CGAffineTransform(scaleX: 1.3, y: 1.3)),
        scale: 0.72, seed: 864)

    func spoon(in c: inout GraphicsContext) { printed(Self.spoonArt, in: &c) }
    func muddler(in c: inout GraphicsContext) { printed(Self.muddlerArt, in: &c) }

    // MARK: Ice bucket and scoop

    /// The bucket's near wall and its rim's front edge; the far half of the rim is drawn behind the ice.
    private static let bucketArt: Print = {
        var sketch = BarToolRenderer.Sketch()
        sketch.fills = [(bucketFront, .steel)]
        var lip = Path()
        lip.move(to: CGPoint(x: -33, y: -22.8))
        lip.addQuadCurve(to: CGPoint(x: 33, y: -22.8), control: CGPoint(x: 0, y: -9.7))
        var bands = Path()
        for y in [-6.0, 21] {
            let inset = (y + 25) * 8 / 53
            bands.move(to: CGPoint(x: -34 + inset, y: y))
            bands.addQuadCurve(to: CGPoint(x: 34 - inset, y: y), control: CGPoint(x: 0, y: y + 12))
        }
        sketch.details = [lip, bands]
        var ears = Path()
        for x in [-36.0, 36] { ears.addEllipse(in: CGRect(x: x - 3.5, y: -17, width: 7, height: 7)) }
        sketch.strokes = [bucketFront, ears]
        sketch.shines = [line(CGPoint(x: -24, y: -12), CGPoint(x: -20, y: 20))]
        return Print(sketch, scale: MixingStage.bucket.scale, seed: 847)
    }()
    private static let bucketRim: Path = {
        var far = Path()
        far.move(to: CGPoint(x: -34, y: -25))
        far.addQuadCurve(to: CGPoint(x: 34, y: -25), control: CGPoint(x: 0, y: -39))
        var outline = Path()
        for part in InkGeometry.polylines(of: far) {
            outline.addPath(InkGeometry.stroke(part.points, closed: false, pen: Pen.regular.scaled(1 / MixingStage.bucket.scale),
                                               seed: 848))
        }
        return outline
    }()

    /// Behind the bucket's ice and front wall: the dark inside of its opening and the far half of its rim.
    func bucketInside(in c: inout GraphicsContext) {
        c.fill(Path(ellipseIn: CGRect(x: -34, y: -32, width: 68, height: 14)).offsetBy(dx: 1.1, dy: 0.9),
               with: .color(BarToolRenderer.color(.dark, theme: theme).opacity(0.55)))
        c.fill(Self.bucketRim, with: .color(theme.ink))
    }
    /// The front wall, over the ice and the scoop's bowl.
    func bucket(in c: inout GraphicsContext) { printed(Self.bucketArt, in: &c) }

    /// A shallow steel scoop: an open lip, rounded heel and a narrow handle joined behind the bowl.
    /// The mouth remains at MixingMotion.scoopMouth so carried ice leaves through the open end.
    static var scoopSketch: BarToolRenderer.Sketch {
        var sketch = BarToolRenderer.Sketch()
        let handle = Path { p in
            // The flared neck grows out of the heel rather than ending in a square tab.
            p.move(to: CGPoint(x: 16, y: -7))
            p.addQuadCurve(to: CGPoint(x: 34, y: -3), control: CGPoint(x: 25, y: -2))
            p.addLine(to: CGPoint(x: 68, y: -4))
            p.addQuadCurve(to: CGPoint(x: 74, y: 0), control: CGPoint(x: 77, y: -4))
            p.addQuadCurve(to: CGPoint(x: 68, y: 4), control: CGPoint(x: 77, y: 4))
            p.addLine(to: CGPoint(x: 34, y: 3))
            p.addQuadCurve(to: CGPoint(x: 16, y: 8), control: CGPoint(x: 25, y: 3))
            p.closeSubpath()
        }
        let bowl = Path { p in
            p.move(to: CGPoint(x: -38, y: -12))
            p.addQuadCurve(to: CGPoint(x: 8, y: -21), control: CGPoint(x: -15, y: -21))
            p.addCurve(to: CGPoint(x: 10, y: 20), control1: CGPoint(x: 34, y: -18), control2: CGPoint(x: 33, y: 15))
            p.addQuadCurve(to: CGPoint(x: -38, y: 13), control: CGPoint(x: -12, y: 22))
            p.addQuadCurve(to: CGPoint(x: -38, y: -12), control: CGPoint(x: -36, y: 0))
            p.closeSubpath()
        }
        let well = Path { p in
            // Almost flush at the open lip; increasingly deep below the rounded rear wall.
            p.move(to: CGPoint(x: -38, y: -11))
            p.addQuadCurve(to: CGPoint(x: 5, y: -11), control: CGPoint(x: -16, y: -13))
            p.addCurve(to: CGPoint(x: 6, y: 10), control1: CGPoint(x: 22, y: -10), control2: CGPoint(x: 23, y: 8))
            p.addQuadCurve(to: CGPoint(x: -38, y: 12), control: CGPoint(x: -15, y: 15))
            p.closeSubpath()
        }
        let rearWall = Path { p in
            p.move(to: CGPoint(x: -30, y: -14))
            p.addQuadCurve(to: CGPoint(x: 8, y: -19), control: CGPoint(x: -10, y: -21))
            p.addCurve(to: CGPoint(x: 10, y: 16), control1: CGPoint(x: 30, y: -17), control2: CGPoint(x: 29, y: 12))
        }
        let slot = Path(roundedRect: CGRect(x: 63, y: -1.4, width: 7, height: 2.8), cornerRadius: 1.4)
        sketch.fills = [(handle, .steel), (bowl, .paint("#87969B")), (well, .paint("#C3CED0"))]
        sketch.details = [rearWall, slot]
        sketch.strokes = [handle, bowl]
        sketch.shines = [line(CGPoint(x: -35, y: 12), CGPoint(x: -12, y: 16)),
                         line(CGPoint(x: -26, y: -17), CGPoint(x: -5, y: -20)),
                         line(CGPoint(x: 32, y: -1), CGPoint(x: 54, y: -2))]
        return sketch
    }
    private static let scoopArt = Print(scoopSketch, scale: MixingStage.scoopScale, seed: 851)

    func scoop(in c: inout GraphicsContext) { printed(Self.scoopArt, in: &c) }
}
