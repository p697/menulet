import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 一笔. One loaded stroke of thick paint for every drink, in the colours of that drink, swept across cream paper; the glass
// stands in front of it and the name is on a black slip pasted askew.

enum ImpastoSheet: PictureSheet {
    static let ground = RGB(hex: "#F3EDE1"), night = false
    nonisolated private static let ink = RGB(hex: "#141416"), pale = RGB(hex: "#FFF8EA")
    nonisolated private static let face = MenuFace(han: .init("PingFangSC-Semibold"), latin: .init("AvenirNext-Heavy"))
    /// Between a slip's edge and its name, in points.
    private static let inset: CGFloat = 11

    // MARK: Words

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let width: CGFloat = 398, size = face.size(fitting: credit.title, width: width, most: 66 * credit.scale, least: 33 * credit.scale)
        let small = face.size(fitting: credit.subtitle, width: width, most: 16 * credit.scale, least: 14.5 * credit.scale)
        let tall = face.extent(of: credit.title, size: size, width: width).height, line = credit.subtitle.isEmpty ? 0 : face.extent(of: credit.subtitle, size: small, width: width).height + 2
        // Some faces keep a lot of air over and under their lines.
        let loose = max(0, face.extent(of: credit.title, size: size).height - size * 1.12)
        return PictureHeading(height: (15 + tall - loose + line + 7).rounded(.up), usual: 114, view: AnyView(
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size))
                    // No Chinese face here is as heavy as the paint, so the title is printed a little wider than it is cut.
                    .shadow(color: ink.color, radius: 0, x: size * 0.014, y: 0).shadow(color: ink.color, radius: 0, x: -size * 0.014, y: 0)
                    .shadow(color: ink.color, radius: 0, x: 0, y: size * 0.007)
                    .padding(.vertical, -loose / 2)
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(face.font(for: credit.subtitle, size: small)) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(ink.color)
            .frame(width: width, alignment: .leading)
            .padding(.top, 15)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        ))
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ForEach(print.marks, id: \.drink) { mark in
            let entry = scene.entries[mark.drink], most = mark.size.width * 440, tall = mark.size.height * 440
            let size = face.size(of: entry.name, in: CGSize(width: most - inset * 2, height: tall - 4), most: mark.type * 440 * scene.type.scale)
            let words = face.extent(of: entry.name, size: size, width: most - inset * 2), width = min(most, words.width + inset * 2 + 2), height = min(tall, words.height + 4)
            scene.title(entry, size: size, font: face.font(for: entry.name, size: size), alignment: .center)
                .foregroundStyle(mark.color.color)
                .padding(.horizontal, inset)
                .frame(width: width, height: height)
                .background { Scrap(seed: mark.drink).fill(ink.color).shadow(color: .black.opacity(0.35), radius: 1.5, x: 1, y: 2) }
                .rotationEffect(.degrees(mark.angle))
                .position(x: mark.center.x * 440, y: mark.center.y * 440 - (tall - height) / 2)
        }
    }

    /// A strip torn off by hand: no two sides quite parallel.
    private struct Scrap: Shape {
        let seed: Int
        func path(in rect: CGRect) -> Path {
            var dice = PigmentDice(seed + 7)
            func off(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x + (dice.next() - 0.5) * 3, y: y + (dice.next() - 0.5) * 2.4) }
            let corners = [off(rect.minX, rect.minY), off(rect.maxX, rect.minY), off(rect.maxX, rect.maxY), off(rect.minX, rect.maxY)]
            return Path { $0.addLines(corners); $0.closeSubpath() }
        }
    }

    // MARK: Paint

    /// The ways a brush can go, first to last, around the middle of a glass.
    nonisolated private static let sweeps: [[(Double, Double)]] = [
        [(-1, 0.42), (-0.62, -0.28), (0, -0.58), (0.6, -0.3), (1, 0.34)], [(1, -0.5), (0.55, -0.42), (0, 0.05), (-0.5, 0.42), (-1, 0.36)],
        [(-1, -0.42), (-0.5, 0.32), (0.1, 0.5), (0.62, 0.2), (1, -0.42)], [(-1, 0.55), (-0.45, 0.3), (0.05, -0.12), (0.5, -0.42), (1, -0.5)],
        [(1, 0.45), (0.55, -0.3), (0, -0.5), (-0.55, -0.2), (-1, 0.42)], [(-1, -0.3), (-0.5, -0.5), (0, -0.05), (0.5, 0.45), (1, 0.3)]
    ]
    /// One drink has the whole page to itself: down in two great bends, in shares of the page below the title.
    nonisolated private static let bends: [(Double, Double)] = [
        (0.065, 0.06), (0.39, -0.03), (0.79, 0.03), (0.833, 0.24), (0.52, 0.36), (0.185, 0.48), (0.176, 0.76), (0.52, 0.95), (0.954, 0.8)
    ]

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        guard !drinks.isEmpty else { return MenuPrint() }
        let n = drinks.count, top = shape.head * 1080 + 8, bottom = (shape.height - shape.tail) * 1080 - 26
        let outlines = cups.map(CupOutline.init), group = Group(drinks, cups, outlines, top: top, bottom: bottom)
        let glasses = shape.mirrored ? group.glasses.map(\.turned) : group.glasses, slips = shape.mirrored ? group.slips.map(\.turned) : group.slips
        let easel = PigmentEasel(width: shape.width, tall: shape.height)
        if let easel {
            let paint = ThickPaint(on: easel), colors = colors(drinks, outlines)
            // In two full rows the strokes meet, so the middle ones go down last and are not lost under both neighbours.
            for i in n == 6 ? [0, 2, 1, 3, 5, 4] : Array(0..<n) { sweep(paint, i, n, glasses[i], colors[i], top: top, bottom: bottom, mirrored: shape.mirrored) }
            paint.dry(on: easel, paper: ground)
            for (i, glass) in glasses.enumerated() {
                let picture = glass.picture(of: cups[i])
                PigmentEasel.silhouette(cups[i].image, RGB(hex: "#2E1A12")).map { PigmentEasel.put($0, in: picture.offsetBy(dx: 7, dy: 9), on: easel.page, alpha: 0.2) }
                easel.stand(.init(image: cups[i].image, picture: picture, body: glass, color: ground), veil: 0.42)
            }
        }
        return MenuPrint(sheet: easel?.finish(), marks: slips.enumerated().map { i, slip in
            MenuPigments.mark(i, x: slip.midX, y: slip.midY, width: slip.width, height: slip.height, type: group.type, angle: [-2, 2.4, -1.6, 1.8, -2.2, 1.4][i % 6], color: pale)
        }, plates: zip(glasses, cups).map { $0.picture(of: $1).applying(.init(scaleX: 1 / 1080, y: 1 / 1080)) })
    }

    /// The stroke behind one glass, and what flew off the brush at the end of it.
    nonisolated private static func sweep(_ paint: ThickPaint, _ i: Int, _ n: Int, _ glass: CGRect, _ colors: (RGB, RGB, RGB), top: Double, bottom: Double, mirrored: Bool) {
        func side(_ x: Double) -> Double { mirrored ? 1080 - x : x }
        guard n > 1 else {
            let half = 172.0, run = bottom - top - half * 2 - 16
            paint.lay(.init(path: bends.map { CGPoint(x: side($0 * 1080), y: top + half + 8 + $1 * run) }, half: half, thick: 15, colors: colors, full: 0.74, seed: 5))
            return
        }
        // Two or three strokes cross the whole page, more of them stay around their own glass.
        let few = n < 4, half = few ? min(190, glass.height * 0.25) : min(185, glass.height * 0.32)
        let wide = few ? 510 : min(350, glass.width * 0.5 + (n == 6 ? 118 : 140)), high = glass.height * (few ? 0.3 : 0.42), x = few ? 540 : side(glass.midX)
        let y = max(top + half + high * 0.6, glass.minY + glass.height * (n == 2 ? 0.45 : few ? 0.4 : 0.42)), sweep = sweeps[(i + n) % 6]
        paint.lay(.init(path: sweep.map { CGPoint(x: side(x + $0 * wide), y: y + $1 * high) }, half: half, thick: half * 0.075 + 1, colors: colors, seed: i * 7 + n * 3 + 1))
        var dice = PigmentDice(i * 13 + n * 5 + 2)
        let end = sweep[4], before = sweep[3]
        for k in 0..<9 {
            let away = 20 + dice.next() * 90, radius = 2 + pow(dice.next(), 3) * 11
            let spot = CGPoint(x: side(x + end.0 * wide + (end.0 - before.0) * away * 0.9 + (dice.next() - 0.5) * half * 1.7), y: y + end.1 * high + (end.1 - before.1) * away + (dice.next() - 0.5) * half * 1.7)
            // One that the edge of the page would cut in half fell beside it.
            guard (radius * 1.5 + 6...1074 - radius * 1.5).contains(spot.x) else { continue }
            paint.drip(x: spot.x, y: spot.y, radius: radius, color: [colors.0, colors.1, colors.2][k % 3], seed: i * 31 + k)
        }
    }

    // MARK: Colour

    nonisolated private static let taste = DrinkVoice.Taste(light: 0.47...0.78, lift: 0.07, strength: 0.14...0.21, gain: 1.25, turn: 15, apart: 0.084, coffee: .init(0.70, 0.145, 62), pale: [
        .lemon: .init(0.90, 0.15, 101), .lime: .init(0.81, 0.165, 122), .sky: .init(0.76, 0.095, 232), .mint: .init(0.80, 0.11, 162),
        .apricot: .init(0.82, 0.12, 66), .lilac: .init(0.73, 0.10, 305), .blush: .init(0.77, 0.12, 18)
    ])
    /// What a pale drink's own colour is streaked with.
    nonisolated private static let streaks: [DrinkVoice.Pale: DrinkVoice] = [
        .lemon: .init(0.83, 0.155, 84), .lime: .init(0.90, 0.15, 104), .mint: .init(0.89, 0.13, 110),
        .apricot: .init(0.72, 0.15, 32), .lilac: .init(0.82, 0.08, 20), .blush: .init(0.88, 0.11, 80)
    ]

    /// Each drink's own colour, a second one out of its glass, and a third that is lighter or deeper.
    nonisolated private static func colors(_ drinks: [PrintDrink], _ outlines: [CupOutline]) -> [(RGB, RGB, RGB)] {
        zip(DrinkVoice.of(drinks, taste), outlines).map { drink, outline in
            let own = drink.voice
            switch drink.kind {
            case .coffee: return (own.rgb, DrinkVoice(0.32, 0.085, 38).rgb, DrinkVoice(0.93, 0.055, 84).rgb)
            // The peel on a clear drink is all the colour it has.
            case .pale(.sky): return (own.rgb, DrinkVoice(0.89, 0.14, min(118, max(98, outline.colors.first?.hue ?? 118))).rgb, DrinkVoice(0.955, 0.04, own.hue).rgb)
            case .pale(let kind): return (own.rgb, streaks[kind, default: own].rgb, DrinkVoice(0.955, 0.04, own.hue).rgb)
            case .strong:
                let other = outline.colors.filter { DrinkVoice.turn($0.hue, own.hue) > 24 }.min { DrinkVoice.turn($0.hue, own.hue) < DrinkVoice.turn($1.hue, own.hue) }
                let second = other.map { DrinkVoice(min(0.82, max(0.6, $0.light)), max(0.155, $0.strength * 1.1), $0.hue) } ?? DrinkVoice(min(0.86, own.light + 0.16), 0.155, own.hue + (own.hue < 100 ? 30 : -30))
                return (own.rgb, second.rgb, own.light > 0.66 ? DrinkVoice(0.90, 0.095, own.hue + 8).rgb : DrinkVoice(own.light - 0.16, 0.12, own.hue - 14).rgb)
            }
        }
    }

    // MARK: Where they stand

    /// Glasses as large as they can be without touching each other, the page's edge or a name.
    private struct Group {
        private(set) var glasses: [CGRect] = [], slips: [CGRect] = []
        private(set) var type = 0.0

        /// The drinks of each column, and how far down the page each column hangs, of 1.
        private static let columns: [[(drinks: [Int], drop: Double)]] = [
            [([0], 0.4)], [([0], 0), ([1], 1)], [([0, 2], 0), ([1], 0.42)], [([0, 2], 0), ([1, 3], 1)], [([0, 3], 0), ([2], 0.5), ([1, 4], 1)], [([0, 3], 0), ([1, 4], 1), ([2, 5], 0)]
        ]

        init(_ drinks: [PrintDrink], _ cups: [CupCutout], _ outlines: [CupOutline], top: Double, bottom: Double) {
            let n = drinks.count, columns = Self.columns[min(n, 6) - 1]
            let statures = zip(drinks, cups).map { drink, cup -> CGSize in
                let tall = MenuPigments.stature(drink.glass) / cup.body
                return CGSize(width: tall * cup.aspect, height: tall)
            }
            // The largest glasses the names leave room for; names so long that glasses would get small are set smaller.
            for (shrink, least) in [(1.0, 380.0), (0.9, 360), (0.8, 110)] {
                type = [84, 68, 58, 54, 46, 46][min(n, 6) - 1] * shrink
                let sizes = Self.sizes(drinks, type: type)
                var scale = 1100.0
                while scale > least {
                    scale *= 0.985
                    let cups = statures.map { CGSize(width: $0.width * scale, height: $0.height * scale) }
                    // Names wider than their glasses may need the columns further apart.
                    if stand(columns, cups, sizes, outlines, spread: false, top: top, bottom: bottom) || n > 4 && stand(columns, cups, sizes, outlines, spread: true, top: top, bottom: bottom) { return }
                }
            }
        }

        private static func sizes(_ drinks: [PrintDrink], type: Double) -> [CGSize] {
            let n = drinks.count
            return drinks.map { drink -> CGSize in
                let most: Double = n < 4 ? 560 : n == 4 ? 440 : 336, long = drink.ems * type * (drink.latin ? 1.27 : 1.05)
                // A single word is set a little smaller rather than broken.
                let folds = long * (drink.name.contains { " ・-".contains($0) } ? 1 : 0.83) > most - 54
                return CGSize(width: (folds ? min(most, max(long * 0.62 + 54, most * 0.8)) : min(most, long + 54)), height: type * (folds ? 2.7 : 1.4) + 14)
            }
        }

        /// Puts everything in its place, and says whether all of it has room there.
        private mutating func stand(_ columns: [(drinks: [Int], drop: Double)], _ sizes: [CGSize], _ names: [CGSize], _ outlines: [CupOutline], spread: Bool, top: Double, bottom: Double) -> Bool {
            let n = sizes.count, margin = 24.0, gap = 12.0, beside = n == 2 || n == 3
            let widths = columns.map { $0.drinks.map { spread ? max(sizes[$0].width, names[$0].width) : sizes[$0].width }.max() ?? 0 }, spare = 1080 - margin * 2 - widths.reduce(0, +)
            guard spare >= 0 || columns.count > 2, columns.count > 1 || widths[0] < 830 else { return false }
            glasses = .init(repeating: .zero, count: n)
            slips = glasses
            var x = margin, fits = true
            for (c, column) in columns.enumerated() {
                // Three wide columns may reach into each other: their glasses do not stand side by side.
                let middle = spread ? [margin + widths[0] / 2, (1080 + widths[0] - widths[2]) / 2, 1080 - margin - widths[2] / 2][c] : spare > 0 ? x + spare / Double(columns.count + 1) + widths[c] / 2
                    : margin + widths[0] / 2 + (1080 - margin * 2 - (widths[0] + widths[columns.count - 1]) / 2) * Double(c) / Double(columns.count - 1)
                x += spare / Double(columns.count + 1) + widths[c]
                let taken = column.drinks.reduce(0) { $0 + sizes[$1].height + (beside ? 0 : names[$1].height + gap) }, room = bottom - top - taken
                let step = n > 3 ? 26.0 : 0, several = Double(column.drinks.count - 1)
                if room < (n > 3 ? step + 10 * several : 0) { fits = false }
                var y = top + (several == 0 ? room : min(room, step)) * column.drop
                for i in column.drinks {
                    glasses[i] = CGRect(x: middle - sizes[i].width / 2, y: y, width: sizes[i].width, height: sizes[i].height)
                    y += sizes[i].height + (beside ? 0 : names[i].height + gap) + (several > 0 ? (room - min(room, step)) / several : 0)
                }
            }
            guard fits else { return false }
            for i in 0..<n {
                let glass = glasses[i], size = names[i]
                var middle = CGPoint(x: glass.midX, y: glass.maxY + gap + size.height / 2)
                if beside {
                    // Out in the free corner across from its glass, on its own stroke.
                    let ends = outlines[i].reach(in: glass, from: glass.minY, to: glass.maxY) ?? glass.minX...glass.maxX
                    let across = glass.midX < 540 ? (ends.upperBound + 1080 - margin) / 2 : (margin + ends.lowerBound) / 2
                    switch (n, i) {
                    case (2, 0): middle = CGPoint(x: across, y: top + (glasses[1].minY - top) * 0.42)
                    case (2, _): middle = CGPoint(x: across, y: glass.maxY - (glass.maxY - glasses[0].maxY) * 0.42)
                    case (_, 0): middle = CGPoint(x: across, y: top + (glasses[1].minY - top) * 0.5)
                    case (_, 1): break
                    default:
                        // Close beside its foot: the name above it belongs to the other glass.
                        let y = bottom - size.height / 2 - 10, foot = outlines[i].reach(in: glass, from: y - size.height / 2, to: glass.maxY) ?? ends
                        middle = CGPoint(x: glass.midX < 540 ? foot.upperBound + 28 + size.width / 2 : foot.lowerBound - 28 - size.width / 2, y: y)
                    }
                    middle.y = max(top + size.height / 2 + 6, middle.y)
                }
                middle.x = max(margin + size.width / 2, min(1080 - margin - size.width / 2, middle.x))
                slips[i] = CGRect(x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)
            }
            for i in 0..<n {
                guard slips[i].maxY <= bottom + 6 else { return false }
                for j in 0..<n {
                    if i < j, slips[i].insetBy(dx: -8, dy: beside ? -20 : -8).intersects(slips[j]) || outlines[i].touches(outlines[j], glasses[i], glasses[j], gap: 14) { return false }
                    if let ends = outlines[i].reach(in: glasses[i], from: slips[j].minY - 4, to: slips[j].maxY + 4), ends.lowerBound < slips[j].maxX + 6, ends.upperBound > slips[j].minX - 6 { return false }
                }
            }
            return true
        }
    }

    // MARK: A sign of it

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.fill(pen.page, "#F3EDE1")
        pen.fill(Path(CGRect(x: 8, y: 8, width: 46, height: 8)), "#141416")
        // Hair by hair, each running dry in its own place.
        let hairs: [(String, CGFloat)] = [("#B3261C", 63), ("#D93A26", 72), ("#F0742A", 66), ("#D93A26", 75), ("#F6A95A", 69), ("#C92E22", 62), ("#D93A26", 73), ("#8E1220", 65), ("#F0742A", 71), ("#B3261C", 60)]
        for (i, (hex, end)) in hairs.enumerated() {
            let y = CGFloat(i) * 2.9 - 13
            pen.stroke(Path {
                $0.move(to: CGPoint(x: 8 + abs(y) * 0.35, y: 64 + y))
                $0.addCurve(to: CGPoint(x: end, y: 46 + y * 1.1), control1: CGPoint(x: 26, y: 36 + y), control2: CGPoint(x: 46, y: 64 + y))
            }, hex, 3.5)
        }
        pen.fill(pen.bowl(37, 38, 2), "#FFF3E2", 0.92)
        pen.glass(37, 38, 2, "#F6C05A", line: "#141416", 1.3)
        pen.fill(Path { $0.addLines([CGPoint(x: 21, y: 81), CGPoint(x: 55, y: 79), CGPoint(x: 55.5, y: 88), CGPoint(x: 21.5, y: 90)]) }, "#141416")
    }
}

// MARK: What both painted pages ask of a glass, a name and a colour

extension CGRect {
    /// The same place on a page that reads from the right.
    var turned: CGRect { CGRect(x: 1080 - maxX, y: minY, width: width, height: height) }
    /// Where the whole picture of a glass lies when its painted part fills this.
    func picture(of cup: CupCutout) -> CGRect {
        let w = width / cup.bounds.width, h = height / cup.bounds.height
        return CGRect(x: minX - cup.bounds.minX * w, y: minY - cup.bounds.minY * h, width: w, height: h)
    }
}

extension MenuFace {
    /// How wide a name is, in its own size, broken in two where the lines come out most alike; nil for a single word.
    func half(of name: String) -> Double? {
        func ems(_ text: Substring) -> Double { extent(of: String(text), size: 100).width / 100 }
        return name.indices.filter { name[$0] == " " }.map { max(ems(name[..<$0]), ems(name[$0...].dropFirst())) }.min()
    }
    /// As large as one line allows; a name that has to break takes the size at which its longest piece and two lines fit.
    func size(of name: String, in room: CGSize, most: CGFloat) -> CGFloat {
        let width = room.width - 2, one = size(fitting: name, width: width, most: most, least: min(most, 15))
        // Two lines are worth it where they can be much larger.
        let fits = extent(of: name, size: one).width <= width
        guard !fits || one < most * 0.8 && name.contains(" ") else { return one }
        // A dot stays at the end of its line.
        var pieces = name.replacing("・", with: "・ ").split { " ·-".contains($0) }.map(String.init)
        if pieces.count == 1, !name.utf8.allSatisfy({ $0 < 128 }) { pieces = [String(name.prefix(name.count / 2 + 1))] }
        var size = pieces.map { self.size(fitting: $0, width: width, most: most, least: 10) }.min() ?? one
        while size > 11, extent(of: name, size: size, width: width).height > min(room.height, extent(of: name, size: size).height * 2.9) { size -= 0.5 }
        return max(one, size)
    }
}

/// How far a glass reaches to either side at every height, and the clear colours in it; both from a small copy of its picture.
struct CupOutline {
    /// From the top of the painted part to its foot, in shares of its width.
    private var sides: [ClosedRange<Double>?] = []
    /// The most of it first.
    private(set) var colors: [DrinkVoice] = []

    init(_ cup: CupCutout) {
        let box = cup.bounds, shape = Double(cup.image.height) / Double(max(1, cup.image.width))
        guard let small = PigmentEasel(width: 144, tall: shape) else { return }
        PigmentEasel.put(cup.image, in: CGRect(x: 0, y: 0, width: 1080, height: 1080 * shape), on: small.page)
        guard let film = PigmentEasel.pixels(small.page) else { return }
        let left = max(0, Int(box.minX * Double(film.width))), right = min(film.width, Int((box.maxX * Double(film.width)).rounded(.up)))
        var bins = [(weight: Double, sum: SIMD3<Double>)](repeating: (0, .zero), count: 18), count = 0.0
        sides = (0..<48).map { row in
            let from = Int((box.minY + box.height * Double(row) / 48) * Double(film.height)), to = Int((box.minY + box.height * Double(row + 1) / 48) * Double(film.height))
            var low = Int.max, high = -1
            for y in from..<max(from + 1, to) where y < film.height {
                for x in left..<max(left, right) {
                    let i = (y * film.width + x) * 4
                    if film.bytes[i + 3] > 50 { (low, high) = (min(low, x), max(high, x)) }
                    guard film.bytes[i + 3] > 245 else { continue }
                    count += 1
                    let color = RGB(r: Double(film.bytes[i]) / 255, g: Double(film.bytes[i + 1]) / 255, b: Double(film.bytes[i + 2]) / 255), voice = DrinkVoice(color)
                    guard voice.strength > 0.09 else { continue }
                    bins[min(17, Int(voice.hue / 20))].weight += voice.strength
                    bins[min(17, Int(voice.hue / 20))].sum += color.lab * voice.strength
                }
            }
            guard high >= low else { return nil }
            func share(_ x: Int) -> Double { (Double(x) / Double(film.width) - box.minX) / box.width }
            return share(low)...share(high + 1)
        }
        colors = bins.filter { $0.weight > max(0.001, count * 0.0035) }.sorted { $0.weight > $1.weight }.map { DrinkVoice(lab: $0.sum / $0.weight) }
    }

    /// Its left and right ends between two heights, when it stands in `box`.
    func reach(in box: CGRect, from: Double, to: Double) -> ClosedRange<Double>? {
        var ends: ClosedRange<Double>?
        let step = box.height / 48, first = max(0, Int(((from - box.minY) / step - 1).rounded(.up))), last = min(sides.count - 1, Int(((to - box.minY) / step).rounded(.down)))
        guard first <= last else { return nil }
        for row in first...last {
            guard let side = sides[row] else { continue }
            let here = (box.minX + box.width * side.lowerBound)...(box.minX + box.width * side.upperBound)
            ends = ends.map { min($0.lowerBound, here.lowerBound)...max($0.upperBound, here.upperBound) } ?? here
        }
        return ends
    }

    func touches(_ other: CupOutline, _ box: CGRect, _ otherBox: CGRect, gap: Double) -> Bool {
        guard box.insetBy(dx: -gap, dy: -gap).intersects(otherBox) else { return false }
        return sides.enumerated().contains { row, side in
            let top = box.minY + box.height * Double(row) / 48
            guard let side, let ends = other.reach(in: otherBox, from: top - gap, to: top + box.height / 48 + gap) else { return false }
            return box.minX + box.width * side.lowerBound < ends.upperBound + gap && box.minX + box.width * side.upperBound > ends.lowerBound - gap
        }
    }
}

/// A colour by how light it is, how strong, and its hue in degrees.
struct DrinkVoice: Sendable {
    var light: Double, strength: Double, hue: Double
    init(_ light: Double, _ strength: Double, _ hue: Double) { (self.light, self.strength, self.hue) = (light, strength, (hue + 720).truncatingRemainder(dividingBy: 360)) }
    init(lab c: SIMD3<Double>) { self.init(c.x, hypot(c.y, c.z), atan2(c.z, c.y) * 180 / .pi) }
    init(_ color: RGB) { self.init(lab: color.lab) }

    var lab: SIMD3<Double> { [light, strength * cos(hue * .pi / 180), strength * sin(hue * .pi / 180)] }
    var rgb: RGB { RGB(lab: lab) }
    func apart(_ other: DrinkVoice) -> Double { let d = lab - other.lab; return (d * d).sum().squareRoot() }
    static func turn(_ a: Double, _ b: Double) -> Double { abs((a - b + 540).truncatingRemainder(dividingBy: 360) - 180) }

    /// What a drink with hardly a colour of its own is painted in.
    enum Pale { case lemon, lime, sky, mint, apricot, lilac, blush }
    enum Kind { case strong, coffee, pale(Pale) }
    /// How a page turns the colour of a drink into paint.
    struct Taste: Sendable {
        let light: ClosedRange<Double>, lift: Double, strength: ClosedRange<Double>, gain: Double
        /// How far a hue may turn at a time, and how different two drinks have to be.
        let turn: Double, apart: Double
        let coffee: DrinkVoice, pale: [Pale: DrinkVoice]
    }

    /// One colour for each drink, and never the same twice: strong ones keep theirs, pale ones take the nearest that is left,
    /// and a second dark one leans to rust.
    static func of(_ drinks: [PrintDrink], _ taste: Taste) -> [(voice: DrinkVoice, kind: Kind)] {
        var found = [(voice: DrinkVoice, kind: Kind)?](repeating: nil, count: drinks.count)
        func lonely(_ voice: DrinkVoice) -> Double { found.compactMap { $0?.voice.apart(voice) }.min() ?? 1 }
        for (i, drink) in drinks.enumerated() {
            guard let own = drink.colors.map({ DrinkVoice($0) }).max(by: { $0.strength < $1.strength }), own.strength >= 0.075 || own.light <= 0.8 else { continue }
            if own.light < 0.42, own.strength < 0.07 {
                let coffee = taste.coffee
                found[i] = (lonely(coffee) > 0.01 ? coffee : DrinkVoice(coffee.light + 0.07, coffee.strength, coffee.hue + (coffee.hue > 40 ? -26 : 26)), .coffee)
                continue
            }
            let light = min(taste.light.upperBound, max(taste.light.lowerBound, own.light + taste.lift)), strength = min(taste.strength.upperBound, max(taste.strength.lowerBound, own.strength * taste.gain))
            let choices = [0, -1, 1, -2, 2].map { DrinkVoice(light, strength, own.hue + $0 * taste.turn) }
            guard let voice = choices.first(where: { lonely($0) > taste.apart }) ?? choices.max(by: { lonely($0) < lonely($1) }) else { continue }
            found[i] = (voice, .strong)
        }
        // Clear drinks choose first, then greenish ones, then creamy ones.
        let orders: [[Pale]] = [[.sky, .mint, .lemon, .lime, .lilac, .apricot, .blush], [.lime, .lemon, .mint, .sky, .apricot, .lilac, .blush], [.lemon, .apricot, .lime, .blush, .mint, .sky, .lilac]]
        for (turn, order) in orders.enumerated() {
            for (i, drink) in drinks.enumerated() where found[i] == nil {
                let color = drink.colors[0], group = DrinkVoice(color).strength < 0.026 ? 0 : color.g >= color.r ? 1 : 2
                guard group == turn, let kind = order.first(where: { taste.pale[$0].map(lonely) ?? 0 > taste.apart * 0.62 }) ?? order.first, let voice = taste.pale[kind] else { continue }
                found[i] = (voice, .pale(kind))
            }
        }
        return found.map { $0 ?? (taste.coffee, .coffee) }
    }
}
