import Foundation
import Ink
import SwiftUI

/// Exports app assets: `swift run --package-path Kit Gallery --assets <dir>`.
@MainActor
enum AssetExport {
    static func run(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for glyph in InkGlyph.allCases {
            let name = "Tab" + glyph.rawValue.prefix(1).uppercased() + glyph.rawValue.dropFirst()
            for scale in [2, 3] {
                let view = InkGlyphView(glyph, lineWidth: 1.6)
                    .frame(width: 25, height: 25)
                    .environment(\.inkTheme, .day)
                try write(view, scale: CGFloat(scale), to: directory.appendingPathComponent("\(name)@\(scale)x.png"))
            }
        }
        try AppIconDocument.write(to: directory.appendingPathComponent("AppIcon.icon"))
    }

    static func write(_ view: some View, scale: CGFloat, to url: URL) throws {
        let renderer = ImageRenderer(content: view.environment(\.isStaticRender, true))
        renderer.scale = scale
        guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
        let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        print(url.path)
    }
}

/// The app icon as an Icon Composer document. The paper is the document's fill; the glass (ink line and drink) and the
/// lime are separate layers, each drawn for the light, dark and tinted home screens, so iOS can light, tint and clear
/// them for every appearance.
@MainActor
enum AppIconDocument {
    static func write(to bundle: URL) throws {
        let assets = bundle.appendingPathComponent("Assets")
        try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
        for layer in AppIconArt.Layer.allCases {
            for variant in AppIconArt.Variant.allCases {
                try AssetExport.write(AppIconArt(layer: layer, variant: variant), scale: 1, to: assets.appendingPathComponent(fileName(layer, variant)))
            }
        }
        // Icon Composer lists groups front to back.
        let groups = AppIconArt.Layer.allCases.reversed().map { layer -> [String: Any] in
            [
                "name": layer.rawValue,
                "layers": [[
                    "name": layer.rawValue,
                    "image-name-specializations": AppIconArt.Variant.allCases.map { variant -> [String: String] in
                        variant == .light ? ["value": fileName(layer, variant)] : ["appearance": variant.rawValue, "value": fileName(layer, variant)]
                    },
                ]],
                "shadow": ["kind": "neutral", "opacity": 0.25],
                "specular": false,
                "translucency": ["enabled": false, "value": 0.5],
            ]
        }
        let document: [String: Any] = [
            "fill-specializations": [
                ["value": ["solid": color(InkTheme.day.paper)]],
                ["appearance": "dark", "value": ["solid": color(InkTheme.night.paper)]],
            ],
            "groups": groups,
            "supported-platforms": ["squares": "shared"],
        ]
        let data = try JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: bundle.appendingPathComponent("icon.json"))
        print(bundle.appendingPathComponent("icon.json").path)
    }

    private static func fileName(_ layer: AppIconArt.Layer, _ variant: AppIconArt.Variant) -> String {
        "\(layer.rawValue)-\(variant.rawValue).png"
    }

    /// Icon Composer's colour notation: `srgb:r,g,b,a`.
    private static func color(_ color: Color) -> String {
        let resolved = color.resolve(in: EnvironmentValues())
        return "srgb:" + [resolved.red, resolved.green, resolved.blue, 1].map { String(format: "%.5f", Double($0)) }.joined(separator: ",")
    }
}

/// One layer of the app icon on Icon Composer's 1024 pt canvas: a coupe nearly full of a coral drink, with a lime wheel
/// on the rim. The bowl spans about 70% of the width and the ink outlines are 44 pt (never under 40), so the glass still
/// reads at 29 pt; the stem is short, so the drawing sits in the middle instead of standing on a long leg.
struct AppIconArt: View {
    enum Layer: String, CaseIterable { case glass, lime }
    /// Paper by day, chalkboard at night, and white on clear for the tinted home screen, which iOS colours itself.
    enum Variant: String, CaseIterable { case light, dark, tinted }
    let layer: Layer
    let variant: Variant

    private static let rim = CGRect(x: 512 - 356, y: 358 - 58, width: 712, height: 116)
    private static let surface: CGFloat = 396
    private static let bowlBottom: CGFloat = 632
    private static let stemBottom: CGFloat = 790
    private static let lime = (center: CGPoint(x: 784, y: 288), radius: CGFloat(100))
    private static let pen = Pen(width: 44, wobble: 3, wavelength: 420, taper: 30, overshoot: 10, pressure: 0.08)

    var body: some View {
        Canvas { context, _ in
            var random = InkRandom(seed: 20261012)
            switch layer {
            case .glass: drawGlass(in: &context, palette: palette, random: &random)
            case .lime: drawLime(in: &context, palette: palette, random: &random)
            }
        }
        .frame(width: 1024, height: 1024)
    }

    // MARK: Glass

    private func drawGlass(in context: inout GraphicsContext, palette: Palette, random: inout InkRandom) {
        let rim = Self.rim
        // The drink, printed slightly off the ink line like a risograph.
        var drink = context
        drink.translateBy(x: 12, y: 10)
        drink.clip(to: bowl(closed: true))
        let liquid = CGRect(x: rim.minX, y: Self.surface, width: rim.width, height: Self.bowlBottom - Self.surface + 40)
        drink.fill(Path(liquid), with: .linearGradient(Gradient(colors: [palette.drinkTop, palette.drinkBottom]),
                                                       startPoint: CGPoint(x: 0, y: liquid.minY), endPoint: CGPoint(x: 0, y: liquid.maxY)))
        let surface = CGRect(x: rim.minX + 22, y: Self.surface - 40, width: rim.width - 44, height: 80)
        drink.fill(Path(ellipseIn: surface), with: .color(palette.surface))
        if variant != .tinted { drink.grain(in: Path(liquid), bounds: liquid, strength: 0.45, night: variant == .dark) }

        if let color = palette.shine {
            var shine = Self.pen
            shine.width = 22
            for (top, bottom) in [(CGPoint(x: 228, y: 468), CGPoint(x: 244, y: 560)), (CGPoint(x: 270, y: 474), CGPoint(x: 273, y: 510))] {
                var line = Path()
                line.move(to: top)
                line.addLine(to: bottom)
                context.ink(line, pen: shine, color: color, seed: random.next())
            }
        }

        var stem = Path()
        stem.move(to: CGPoint(x: rim.midX, y: Self.bowlBottom - 4))
        stem.addLine(to: CGPoint(x: rim.midX + 2, y: Self.stemBottom))
        var foot = Path()
        foot.move(to: CGPoint(x: rim.midX - 156, y: Self.stemBottom + 26))
        foot.addQuadCurve(to: CGPoint(x: rim.midX + 156, y: Self.stemBottom + 26), control: CGPoint(x: rim.midX, y: Self.stemBottom - 16))
        // Drawn like a hand would: the rim in two halves, the bowl, then stem and foot.
        for path in [rimHalf(rim.minY), rimHalf(rim.maxY), bowl(closed: false), stem, foot] {
            context.ink(path, pen: Self.pen, color: palette.ink, seed: random.next())
        }
    }

    /// Half of the rim, left to right, over its back (`y` = top) or under its front (`y` = bottom).
    private func rimHalf(_ y: CGFloat) -> Path {
        let rim = Self.rim, dx = rim.width / 2 * 0.5523, dy = (y - rim.midY) * 0.5523
        var path = Path()
        path.move(to: CGPoint(x: rim.minX, y: rim.midY))
        path.addCurve(to: CGPoint(x: rim.midX, y: y), control1: CGPoint(x: rim.minX, y: rim.midY + dy), control2: CGPoint(x: rim.midX - dx, y: y))
        path.addCurve(to: CGPoint(x: rim.maxX, y: rim.midY), control1: CGPoint(x: rim.midX + dx, y: y), control2: CGPoint(x: rim.maxX, y: rim.midY + dy))
        return path
    }

    private func bowl(closed: Bool) -> Path {
        let rim = Self.rim, bottom = Self.bowlBottom
        var path = Path()
        path.move(to: CGPoint(x: rim.minX, y: rim.midY))
        path.addCurve(to: CGPoint(x: rim.midX, y: bottom), control1: CGPoint(x: rim.minX + 18, y: rim.midY + 180),
                      control2: CGPoint(x: rim.midX - 170, y: bottom))
        path.addCurve(to: CGPoint(x: rim.maxX, y: rim.midY), control1: CGPoint(x: rim.midX + 170, y: bottom),
                      control2: CGPoint(x: rim.maxX - 18, y: rim.midY + 180))
        if closed { path.closeSubpath() }
        return path
    }

    // MARK: Lime

    private func drawLime(in context: inout GraphicsContext, palette: Palette, random: inout InkRandom) {
        let (center, r) = Self.lime
        func circle(_ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        var fill = context
        fill.translateBy(x: 10, y: 8)
        fill.fill(circle(r), with: .color(palette.rind))
        fill.fill(circle(r * 0.74), with: .color(palette.flesh))
        if variant != .tinted { fill.grain(in: circle(r), bounds: circle(r).boundingRect, strength: 0.45, night: variant == .dark) }
        var segment = Self.pen
        segment.width = 18
        segment.taper = 10
        for index in 0..<6 {
            let angle = CGFloat(index) * .pi / 3 + 0.3
            var spoke = Path()
            spoke.move(to: CGPoint(x: center.x + cos(angle) * r * 0.14, y: center.y + sin(angle) * r * 0.14))
            spoke.addLine(to: CGPoint(x: center.x + cos(angle) * r * 0.62, y: center.y + sin(angle) * r * 0.62))
            fill.ink(spoke, pen: segment, color: palette.rind, seed: random.next())
        }
        context.ink(circle(r), pen: Self.pen, color: palette.ink, seed: random.next())
    }

    // MARK: Colours

    private struct Palette {
        var ink, drinkTop, drinkBottom, surface, rind, flesh: Color
        var shine: Color?
    }

    private var palette: Palette {
        switch variant {
        case .light, .dark:
            let theme: InkTheme = variant == .dark ? .night : .day
            // Liquid as the drink illustrations print it: mixed into the paper, a touch lighter at night.
            func paint(_ hex: String) -> RGB {
                let liquid = RGB(hex: hex)
                return theme.illustrationPaper.mix(theme.isNight ? liquid.mix(RGB(r: 1, g: 1, b: 1), 0.1) : liquid, 0.97)
            }
            return Palette(ink: theme.ink, drinkTop: paint("#E0683F").color, drinkBottom: paint("#D24E37").color,
                           surface: paint("#E0683F").mix(RGB(hex: "#FFFDF8"), 0.3).color, rind: Color(hex: "#5F9A2E"), flesh: Color(hex: "#B8D46A"),
                           shine: theme.shine.opacity(0.9))
        case .tinted:
            // iOS tints by brightness: the line, rind and segments at full strength, the drink as a softer wash. The flesh
            // is opaque grey, not a wash, so the lime still hides the rim behind it as the coloured lime does.
            return Palette(ink: .white, drinkTop: .white.opacity(0.5), drinkBottom: .white.opacity(0.42),
                           surface: .white.opacity(0.62), rind: .white, flesh: Color(white: 0.4))
        }
    }
}
