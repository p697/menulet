import SwiftUI

extension ColorWash {
    /// The most characterful colour of a drink: the most saturated of its liquid colours.
    public nonisolated static func signature(of colors: [String]) -> String {
        colors.max { RGB(hex: $0).saturation < RGB(hex: $1).saturation } ?? "#E8D5A8"
    }
}

/// Soft organic blob of colour behind an illustration, like a watercolour wash. A `flecked` one has a few flecks thrown
/// past its edge, most toward its foot, like paint shaken off a brush.
public struct ColorWash: View {
    let hex: String
    let seed: UInt64
    let flecked: Bool
    @Environment(\.inkTheme) private var theme

    /// How far past the wash a fleck may land, in points.
    private static let reach: CGFloat = 22

    public init(hex: String, seed: UInt64, flecked: Bool = false) {
        self.hex = hex
        self.seed = seed
        self.flecked = flecked
    }

    public var body: some View {
        Canvas { context, size in
            let blob = Self.blob(in: CGRect(origin: .zero, size: size), seed: seed)
            context.fill(blob, with: .color(paint(theme.isNight ? 0.22 : 0.3)))
            context.grain(in: blob, bounds: CGRect(origin: .zero, size: size), strength: 0.35, night: theme.isNight)
        }
        .background {
            if flecked {
                Canvas { context, size in
                    var random = InkRandom(seed: seed &+ 0xF1EC)
                    // The wash fills the middle, inside the margin this canvas reaches past it.
                    let c = CGPoint(x: size.width / 2, y: size.height / 2), r = (size.width - Self.reach * 2) * 0.45
                    var flecks = Path()
                    for _ in 0..<7 {
                        let angle = random.value(-0.4...2.3), reach = min(r * random.value(1.12...1.42), r + Self.reach - 4)
                        let radius = random.value(0.7...2.4)
                        flecks.addEllipse(in: CGRect(x: c.x + cos(angle) * reach - radius, y: c.y + sin(angle) * reach - radius,
                                                     width: radius * 2, height: radius * 2))
                    }
                    context.fill(flecks, with: .color(paint(theme.isNight ? 0.42 : 0.6)))
                }
                .padding(-Self.reach)
            }
        }
        .accessibilityHidden(true)
    }

    /// The wash's colour laid `strength` of the way over the paper.
    private func paint(_ strength: Double) -> Color {
        let paper = RGB(hex: theme.isNight ? InkTheme.boardHex : InkTheme.ivoryHex)
        return paper.mix(RGB(hex: hex).vivid, strength).color
    }

    /// A round, slightly lumpy blob filling `rect`, like a drop of paint.
    static func blob(in rect: CGRect, seed: UInt64) -> Path {
        var random = InkRandom(seed: seed)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let count = 9
        var points: [CGPoint] = []
        for i in 0..<count {
            let a = CGFloat(i) / CGFloat(count) * 2 * .pi
            let rr = r * random.value(0.82...1.0)
            points.append(CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr))
        }
        var blob = Path()
        blob.move(to: lerp(points[count - 1], points[0], 0.5))
        for i in 0..<count {
            let next = points[(i + 1) % count]
            blob.addQuadCurve(to: lerp(points[i], next, 0.5), control: points[i])
        }
        blob.closeSubpath()
        return blob
    }
}

/// A dab of liquid colour, as the drink prints it, with a light pen line so pale ones still show on the paper. Several
/// colours dab side by side, overlapping, like paints about to be mixed.
public struct InkSwatch: View {
    let colors: [String]
    let seed: UInt64
    @Environment(\.inkTheme) private var theme

    public init(_ colors: [String], seed: UInt64) {
        self.colors = colors
        self.seed = seed
    }

    public var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let dabs = Array(colors.prefix(3))
            // One colour fills the badge; two or three shrink and fan out around the centre.
            let radius = dabs.count > 1 ? side * 0.31 : side * 0.5
            let spread = dabs.count > 1 ? side * 0.19 : 0
            let renderer = DrinkRenderer(spec: DrinkSpec(glass: .rocks, look: .clear, ice: .none, garnish: [], seed: seed), theme: theme)
            for (index, hex) in dabs.enumerated() {
                let angle = -CGFloat.pi / 2 + CGFloat(index) / CGFloat(max(dabs.count, 1)) * 2 * .pi
                let center = CGPoint(x: size.width / 2 + cos(angle) * spread, y: size.height / 2 + sin(angle) * spread)
                let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                let blob = ColorWash.blob(in: rect, seed: seed &+ UInt64(index))
                context.fill(blob, with: .color(renderer.paint(hex, opacity: 1).opacity(dabs.count > 1 ? 0.92 : 1)))
                context.grain(in: blob, bounds: rect, strength: 0.4, night: theme.isNight)
                context.ink(blob, pen: Pen.fine, color: theme.ink.opacity(0.3), seed: seed &+ UInt64(index))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Icon + title label tuned for ink buttons. The icon leads, or trails for a "go on" arrow.
public struct InkLabelStyle: LabelStyle {
    let iconTrailing: Bool

    public init(iconTrailing: Bool = false) { self.iconTrailing = iconTrailing }

    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            if !iconTrailing { configuration.icon.font(.system(size: 14, weight: .medium)) }
            configuration.title
            if iconTrailing { configuration.icon.font(.system(size: 14, weight: .medium)) }
        }
    }
}
