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
    public static func arranged(_ drops: [ColourDrop], on grid: ColourGrid) -> [ColourDrop] {
        guard grid.count == drops.count else { return drops }
        let turned = drops.map { ($0, $0.tone) }.sorted { ($0.1.turn, $0.0.id) < ($1.1.turn, $1.0.id) }
        return stride(from: 0, to: grid.rows, by: 2).flatMap { row in
            let upper = grid.drops(inRow: row), lower = row + 1 < grid.rows ? grid.drops(inRow: row + 1) : upper.upperBound..<upper.upperBound
            let step = turned[upper.lowerBound..<lower.upperBound].sorted { ($1.1.light, $0.0.id) < ($0.1.light, $1.0.id) }.map(\.0)
            guard !lower.isEmpty else { return step }
            // By turns into the two rows, the longer one first.
            let first = upper.count < lower.count ? 1 : 0
            return step.indices.filter { $0 % 2 == first }.map { step[$0] } + step.indices.filter { $0 % 2 != first }.map { step[$0] }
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

/// How a card of drops fills a page: as many columns as make them largest while all still fit. Any number makes a whole sheet: what
/// the last row would lack is shared out, a row here and there holding one drop less and spacing the rest a little wider.
///
/// Folded, the same sheet is half as tall and as wide as before: the two rows that share a step of the turn slide into one, each
/// drop into the gap beside its neighbour, so nothing crosses and the colours still fall from top to bottom.
public struct ColourGrid: Equatable, Sendable {
    public let count: Int
    /// Of the sheet lying flat.
    public let rows: Int
    /// The room of one drop, and all of them together.
    public private(set) var cell: CGFloat
    public private(set) var bounds: CGRect
    /// How far the sheet is folded, 0–1.
    public private(set) var fold: CGFloat

    public init(count: Int, in area: CGRect) {
        var best = (rows: 1, cell: CGFloat(0))
        // The rows of a large sheet are even in number, so that each has its partner.
        for rows in stride(from: count < 100 ? 1 : 2, through: max(1, count), by: count < 100 ? 1 : 2) {
            let cell = min(area.width / CGFloat((count + rows - 1) / rows), area.height / CGFloat(rows))
            if cell > best.cell { best = (rows, cell) }
        }
        self.init(count: count, in: area, rows: best.rows)
    }

    /// The same arrangement in another area: every drop keeps its neighbours, and the sheet comes nearer or steps back as one.
    public init(count: Int, in area: CGRect, rows: Int, folded: Bool = false) {
        let rows = max(1, rows), lines = folded ? (rows + 1) / 2 : rows
        (self.count, self.rows, fold) = (count, rows, folded ? 1 : 0)
        let columns = max(1, (0..<lines).map { line in
            let first = folded ? line * 2 : line, last = min(rows, folded ? first + 2 : first + 1)
            return last * count / rows - first * count / rows
        }.max() ?? 1)
        cell = min(area.width / CGFloat(columns), area.height / CGFloat(lines))
        let size = CGSize(width: CGFloat(columns) * cell, height: CGFloat(lines) * cell)
        bounds = CGRect(x: area.midX - size.width / 2, y: area.minY + max(0, area.height - size.height) / 2, width: size.width, height: size.height)
    }

    /// On the way from one place to another, 0–1.
    public func moved(to other: ColourGrid, by part: CGFloat) -> ColourGrid {
        var grid = self
        grid.place.scale(by: 1 - part)
        var rest = other.place
        rest.scale(by: part)
        grid.place += rest
        return grid
    }

    /// Where the sheet lies, for moving it from one place to the next.
    var place: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGRect.AnimatableData> {
        get { .init(.init(cell, fold), bounds.animatableData) }
        set { (cell, fold, bounds.animatableData) = (newValue.first.first, newValue.first.second, newValue.second) }
    }

    /// The same card on a sheet that starts further up and left.
    public func moved(by shift: CGPoint) -> ColourGrid {
        var grid = self
        grid.bounds = bounds.offsetBy(dx: shift.x, dy: shift.y)
        return grid
    }

    /// Metal counterpart of these three: `paintColours`.
    public func drops(inRow row: Int) -> Range<Int> { row * count / rows..<(row + 1) * count / rows }

    public func row(of index: Int) -> Int { count > 0 ? ((index + 1) * rows - 1) / count : 0 }

    public func center(of index: Int) -> CGPoint {
        let row = row(of: index), drops = drops(inRow: row), place = CGFloat(index - drops.lowerBound), own = CGFloat(max(drops.count, 1))
        let partner = row ^ 1, other = partner < rows ? CGFloat(self.drops(inRow: partner).count) : 0
        let flat = (place + 0.5) / own
        // The longer row begins, as in `arranged`.
        let begins = own > other || own == other && row < partner
        let folded = other > 0 ? (place * 2 + (begins ? 0.5 : 1.5)) / (own + other) : flat
        let step = self.step, middle = (CGFloat(row / 2) + 0.5) * step
        return CGPoint(x: bounds.minX + bounds.width * (flat + (folded - flat) * fold),
                       y: bounds.minY + middle + (row < partner ? -1 : 1) * (1 - fold) * step / 4)
    }

    /// Two rows together.
    var step: CGFloat { bounds.height / (CGFloat(rows) / 2 + (rows % 2 == 0 ? 0 : fold / 2)) }

    /// The drop a finger means: the nearest one that can be chosen. Past the edge it is still the outermost one, until the
    /// finger is `slack` away and has left the card, or `over` above and below, where the title and the tabs are the
    /// way to give up. The drop already held keeps a little more than its share, so a finger resting on a border does not
    /// flicker between two.
    public func drop(at point: CGPoint, holding held: Int? = nil, slack: CGFloat, over: CGFloat? = nil, count: Int, lit: (Int) -> Bool = { _ in true }) -> Int? {
        guard cell > 0, count > 0, bounds.insetBy(dx: -slack, dy: -(over ?? slack)).contains(point) else { return nil }
        let middles = bounds.insetBy(dx: cell / 2, dy: cell / 2)
        let x = min(max(point.x, middles.minX), middles.maxX), y = min(max(point.y, middles.minY), middles.maxY)
        var best: Int?, nearest = cell * 2.2
        for index in 0..<count where lit(index) {
            let center = center(of: index), distance = hypot(center.x - x, center.y - y) - (index == held ? cell * 0.18 : 0)
            if distance < nearest { (best, nearest) = (index, distance) }
        }
        return best
    }

    /// Where the glass looks while a finger holds a drop: inside that drop, slow around its middle and quick across its rim,
    /// so the sheet goes from one to the next in soft steps without ever trailing the finger.
    public func gaze(_ point: CGPoint, on index: Int) -> CGPoint {
        let center = center(of: index), half = cell / 2
        func eased(_ away: CGFloat) -> CGFloat {
            let part = min(max(away / half, -1), 1)
            return half * part * (0.4 + 0.6 * part * part)
        }
        return CGPoint(x: center.x + eased(point.x - center.x), y: center.y + eased(point.y - center.y))
    }

    /// How many times over its own size the held drop swells: about a fingertip across, however small the card.
    public var swell: CGFloat { min(2.4, max(0.78, 50 / max(cell, 1) - 1)) }

    /// Where on the page the swollen part stands: a little above the finger, and further in along the edges, so the outermost
    /// drops open as wide as any other.
    public func lens(for gaze: CGPoint) -> CGPoint {
        let room = cell * (1 + swell) / 2, raised = gaze.y - min(12, cell * 0.7)
        func push(_ gap: CGFloat) -> CGFloat { let gap = max(0, gap); return hypot(gap, room) - gap }
        func inward(_ at: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            high - low < room * 2 ? at : min(high - room, max(low + room, at + push(at - low) - push(high - at)))
        }
        return CGPoint(x: inward(gaze.x, bounds.minX, bounds.maxX), y: inward(raised, bounds.minY, bounds.maxY))
    }
}

/// The drop a finger has settled on. A fingertip rolls as it leaves the glass; the drop it slips onto in that last instant is
/// not the one that was meant.
public struct ColourAim: Equatable, Sendable {
    public private(set) var index: Int?
    private var since = 0.0
    private var before: Int?
    public init() {}

    public mutating func move(to new: Int?, at time: Double) {
        guard new != index else { return }
        before = time - since > 0.15 ? index : nil
        (index, since) = (new, time)
    }

    public func released(at time: Double) -> Int? {
        guard index != nil else { return nil }
        return time - since < 0.06 ? before ?? index : index
    }
}

/// The card itself, painted edge to edge.
public struct ColourCard: View {
    /// What a finger is doing to it.
    public struct Touch: Equatable, Sendable {
        /// Where on the flat sheet the glass looks; see `ColourGrid.gaze`.
        public var point = CGPoint.zero
        public var chosen: Int?
        public init() {}

        public func moved(by shift: CGPoint) -> Touch {
            var touch = self
            touch.point = CGPoint(x: point.x + shift.x, y: point.y + shift.y)
            return touch
        }
    }

    private let drops: [ColourDrop]
    private let grid: ColourGrid
    private let touch: Touch
    private let lift, mine, bloom: Double
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.displayScale) private var scale

    /// `lift` 0–1 is how far the sheet has swollen under the finger, `mine` how much only the drinks already had keep their
    /// paint, `bloom` how far the chosen one has run.
    public init(_ drops: [ColourDrop], grid: ColourGrid, touch: Touch, lift: Double, mine: Double, bloom: Double) {
        self.drops = drops
        self.grid = grid
        self.touch = touch
        self.lift = lift
        self.mine = mine
        self.bloom = bloom
    }

    public var body: some View {
        if PaintCanvas.paints, !isStatic, let picture = Self.picture(drops) {
            Film(picture: picture, count: drops.count, grid: grid, night: theme.isNight, scale: scale,
                 chosen: touch.chosen, gaze: touch.point, lift: lift, mine: mine, bloom: bloom)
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
        var grid: ColourGrid
        let night: Bool
        let scale: CGFloat
        let chosen: Int?
        var gaze: CGPoint
        var lift, mine, bloom: Double

        nonisolated var animatableData: AnimatablePair<AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, CGPoint.AnimatableData>>,
                                                       AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGRect.AnimatableData>> {
            get { .init(.init(.init(lift, mine), .init(bloom, gaze.animatableData)), grid.place) }
            set {
                let paint = newValue.first
                lift = paint.first.first; mine = paint.first.second; bloom = paint.second.first; gaze.animatableData = paint.second.second
                grid.place = newValue.second
            }
        }

        var body: some View {
            GeometryReader { page in
                Rectangle().fill(.white).colorEffect(ShaderLibrary.default.paintColours(.floatArray(uniforms(page.size)), .image(Image(decorative: picture, scale: 1))))
            }
        }

        private func uniforms(_ size: CGSize) -> [Float] {
            let sky = PaintStage.Light.daylight(at: Calendar.current.component(.hour, from: .now)).sky
            let lens = grid.lens(for: gaze)
            let a: [Double] = [size.width, size.height, grid.bounds.minX, grid.bounds.minY, grid.cell, Double(grid.rows), Double(count),
                               gaze.x, gaze.y, lift, mine, night ? 1 : 0, scale, Double(chosen ?? -1), bloom,
                               sky.r, sky.g, sky.b, lens.x, lens.y, grid.swell, grid.fold, grid.bounds.width, grid.step]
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
