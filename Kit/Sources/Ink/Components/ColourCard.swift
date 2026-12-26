import SwiftUI

/// A drink on the colour card: what it looks like at its foot and at its head, and whether the reader has had it.
public struct ColourDrop: Identifiable, Hashable, Sendable {
    public let id: String
    let low, high: RGB
    public let had: Bool

    public init(id: String, colors: [RGB], had: Bool) {
        self.id = id
        low = colors.first ?? RGB(hex: "#E9E4D6")
        high = colors.last ?? low
        self.had = had
    }

    /// The empty ring at the end of the card, for a drink nobody has made yet.
    public static let blank = ColourDrop(id: "", colors: [], had: false)

    /// Down the card the colours turn: clear, blue, green, yellow, amber, red, pink. Across it they deepen. Two rows share
    /// one step of the turn, so neighbours stay close both ways.
    public static func arranged(_ drops: [ColourDrop], columns: Int) -> [ColourDrop] {
        guard columns > 0 else { return drops }
        let turned = drops.map { ($0, $0.tone) }.sorted { ($0.1.turn, $0.0.id) < ($1.1.turn, $1.0.id) }
        return stride(from: 0, to: turned.count, by: columns * 2).flatMap { start in
            let step = turned[start..<min(start + columns * 2, turned.count)].sorted { ($1.1.light, $0.0.id) < ($0.1.light, $1.0.id) }.map(\.0)
            return step.indices.filter { $0 % 2 == 0 }.map { step[$0] } + step.indices.filter { $0 % 2 == 1 }.map { step[$0] }
        }
    }

    /// Hue and lightness as the eye spaces them (OKLab); `turn` runs from blue round to violet, with the clear ones first.
    private var tone: (turn: Double, light: Double) {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let mean = low.mix(high, 0.5), r = linear(mean.r), g = linear(mean.g), b = linear(mean.b)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let light = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let x = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, y = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        guard hypot(x, y) >= 0.035 else { return (light > 0.6 ? -1 : 2, light) }
        let hue = (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        return ((290 - hue + 360).truncatingRemainder(dividingBy: 360) / 360, light)
    }
}

/// How a card of drops fills a page: as many columns as make them largest while all still fit.
public struct ColourGrid: Equatable, Sendable {
    public let columns: Int
    public let rows: Int
    public let cell: CGFloat
    public let origin: CGPoint

    public init(count: Int, in area: CGRect) {
        var best = (columns: 1, cell: CGFloat(0))
        for columns in 1...max(1, min(64, count)) {
            let rows = (count + columns - 1) / columns
            let cell = min(area.width / CGFloat(columns), area.height / CGFloat(max(rows, 1)))
            if cell > best.cell { best = (columns, cell) }
        }
        columns = best.columns
        rows = (count + best.columns - 1) / max(best.columns, 1)
        cell = best.cell
        origin = CGPoint(x: area.midX - CGFloat(best.columns) * best.cell / 2, y: area.minY + max(0, area.height - CGFloat(rows) * best.cell) / 2)
    }

    private init(_ other: ColourGrid, origin: CGPoint) {
        (columns, rows, cell) = (other.columns, other.rows, other.cell)
        self.origin = origin
    }

    /// The same card on a sheet that starts further up and left.
    public func moved(by shift: CGPoint) -> ColourGrid { ColourGrid(self, origin: CGPoint(x: origin.x + shift.x, y: origin.y + shift.y)) }

    public func center(of index: Int) -> CGPoint {
        CGPoint(x: origin.x + (CGFloat(index % columns) + 0.5) * cell, y: origin.y + (CGFloat(index / columns) + 0.5) * cell)
    }

    /// The drop under a finger, or the nearest one along the ragged last row.
    public func index(at point: CGPoint, count: Int) -> Int? {
        guard cell > 0, count > 0 else { return nil }
        let x = Int(((point.x - origin.x) / cell).rounded(.down)), y = Int(((point.y - origin.y) / cell).rounded(.down))
        guard count > 0, x >= -1, x <= columns, y >= -1, y <= rows else { return nil }
        return min(count - 1, min(max(y, 0), rows - 1) * columns + min(max(x, 0), columns - 1))
    }
}

/// The card itself, painted edge to edge.
public struct ColourCard: View {
    /// What a finger is doing to it.
    public struct Touch: Equatable, Sendable {
        public var point = CGPoint.zero
        public var chosen: Int?
        public init() {}

        public func moved(by shift: CGPoint) -> Touch {
            var touch = self
            touch.point = CGPoint(x: point.x + shift.x, y: point.y + shift.y)
            return touch
        }

        /// Where a point on the swollen sheet lies on the flat one. The same swelling as in `paintColours`.
        public func flat(_ position: CGPoint, lift: Double, cell: CGFloat) -> CGPoint {
            let x = position.x - point.x, y = position.y - point.y, reach = cell * 4.6
            let near = max(0, 1 - (x * x + y * y) / (reach * reach)), swell = 1 + lift * 1.7 * near * near
            return CGPoint(x: point.x + x / swell, y: point.y + y / swell)
        }
    }

    private let drops: [ColourDrop]
    private let grid: ColourGrid
    private let touch: Touch
    private let lift, mine, bloom: Double
    private let clearing: CGRect?
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.displayScale) private var scale

    /// `lift` 0–1 is how far the sheet has swollen under the finger, `mine` how much only the drinks already had keep their
    /// paint, `bloom` how far the chosen one has run.
    public init(_ drops: [ColourDrop], grid: ColourGrid, touch: Touch, lift: Double, mine: Double, bloom: Double, clearing: CGRect? = nil) {
        self.drops = drops
        self.grid = grid
        self.touch = touch
        self.lift = lift
        self.mine = mine
        self.bloom = bloom
        self.clearing = clearing
    }

    public var body: some View {
        if PaintCanvas.paints, !isStatic, let picture = Self.picture(drops) {
            Film(picture: picture, count: drops.count, grid: grid, touch: touch, night: theme.isNight, scale: scale,
                 focus: clearing.map { CGPoint(x: $0.midX, y: $0.midY) } ?? .zero,
                 lift: lift, mine: mine, bloom: bloom, radius: (clearing?.width ?? 0) * 0.48)
                .accessibilityHidden(true)
        } else {
            Canvas { context, _ in
                for (index, drop) in drops.enumerated() {
                    let middle = grid.center(of: index), radius = grid.cell * 0.38
                    let spot = Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2))
                    if drop != .blank, mine < 0.5 || drop.had {
                        context.fill(spot, with: .linearGradient(Gradient(colors: [drop.high.color, drop.low.color]),
                                                                startPoint: CGPoint(x: middle.x, y: middle.y - radius), endPoint: CGPoint(x: middle.x, y: middle.y + radius)))
                    }
                    context.stroke(spot, with: .color(theme.inkFaint.opacity(0.6)), lineWidth: 0.6)
                }
            }
            .accessibilityHidden(true)
        }
    }

    private struct Film: View, Animatable {
        let picture: CGImage
        let count: Int
        let grid: ColourGrid
        let touch: Touch
        let night: Bool
        let scale: CGFloat
        let focus: CGPoint
        var lift, mine, bloom, radius: Double

        nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
            get { .init(.init(lift, radius), .init(mine, bloom)) }
            set { lift = newValue.first.first; radius = newValue.first.second; mine = newValue.second.first; bloom = newValue.second.second }
        }

        var body: some View {
            GeometryReader { page in
                Rectangle().fill(.white).colorEffect(ShaderLibrary.default.paintColours(.floatArray(uniforms(page.size)), .image(Image(decorative: picture, scale: 1))))
            }
        }

        private func uniforms(_ size: CGSize) -> [Float] {
            let sky = PaintStage.Light.daylight(at: Calendar.current.component(.hour, from: .now)).sky
            let a: [Double] = [size.width, size.height, grid.origin.x, grid.origin.y, grid.cell, Double(grid.columns), Double(count),
                               touch.point.x, touch.point.y, lift, mine, night ? 1 : 0, scale, Double(touch.chosen ?? -1), bloom,
                               sky.r, sky.g, sky.b, focus.x, focus.y, radius]
            return a.map(Float.init)
        }
    }

    @MainActor private static var last: (drops: [ColourDrop], picture: CGImage)?

    /// One texel per drink; see `paintColours`.
    @MainActor private static func picture(_ drops: [ColourDrop]) -> CGImage? {
        if let last, last.drops == drops { return last.picture }
        let width = 64, band = max(1, (drops.count + width - 1) / width), height = band * 3
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        func put(_ color: RGB, _ index: Int, _ layer: Int) {
            let at = ((layer * band + index / width) * width + index % width) * 4
            for (offset, value) in [color.r, color.g, color.b].enumerated() { bytes[at + offset] = UInt8(max(0, min(255, value * 255))) }
        }
        for (index, drop) in drops.enumerated() {
            put(drop.low, index, 0)
            put(drop.high, index, 1)
            let had = drop.had ? 1.0 : 0
            put(RGB(r: had, g: drop == .blank ? 0 : 1, b: 0), index, 2)
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let data = CGDataProvider(data: Data(bytes) as CFData),
              let picture = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil,
                                    shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        last = (drops, picture)
        return picture
    }
}
