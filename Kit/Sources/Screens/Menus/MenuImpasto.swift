import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 一笔. One stroke of a dry brush for every drink, in the one colour of that drink, swept across cream paper; the glass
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
        let group = shape.crowd ? Group(month: drinks, cups, top: top, bottom: bottom) : Group(drinks, cups, cups.map(CupOutline.init), top: top, bottom: bottom)
        let glasses = shape.mirrored ? group.glasses.map(\.turned) : group.glasses, slips = shape.mirrored ? group.slips.map(\.turned) : group.slips
        let easel = shape.easel
        if let easel {
            let paint = ThickPaint(on: easel), colors = drinks.map(colors)
            // In two full rows the strokes meet, so the middle ones go down last and are not lost under both neighbours.
            let seats = shape.crowd ? MenuPigments.Crowd.seats(n) : []
            for i in n == 6 ? [0, 2, 1, 3, 5, 4] : shape.crowd ? (0..<n).sorted(by: { seats[$0] < seats[$1] }) : Array(0..<n) {
                sweep(paint, shape.crowd ? drinks[i].seed % 997 : i, n, glasses[i], colors[i], top: top, bottom: bottom, mirrored: shape.mirrored)
            }
            paint.dry(on: easel, paper: ground)
            for (i, glass) in glasses.enumerated() {
                let picture = glass.picture(of: cups[i])
                PigmentEasel.silhouette(cups[i].image, RGB(hex: "#2E1A12")).map { PigmentEasel.put($0, in: picture.offsetBy(dx: 7, dy: 9), on: easel.page, alpha: 0.2) }
                PigmentEasel.put(cups[i].image, in: picture, on: easel.page)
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
            paint.lay(.init(path: bends.map { CGPoint(x: side($0 * 1080), y: top + half + 8 + $1 * run) }, half: half, thick: 15, colors: colors, full: 0.35, seed: 5))
            return
        }
        // Two or three strokes cross the whole page, more of them stay around their own glass.
        let few = n < 4, half = few ? min(190, glass.height * 0.25) : min(185, glass.height * 0.32)
        let wide = few ? 510 : n > 6 ? glass.width * 0.5 + glass.height * 0.34 : min(350, glass.width * 0.5 + (n == 6 ? 118 : 140)), high = glass.height * (few ? 0.3 : 0.42), x = few ? 540 : side(glass.midX)
        let y = max(top + half + high * 0.6, glass.minY + glass.height * (n == 2 ? 0.45 : few ? 0.4 : 0.42)), sweep = sweeps[(n > 6 ? i : i + n) % 6]
        paint.lay(.init(path: sweep.map { CGPoint(x: side(x + $0 * wide), y: y + $1 * high) }, half: half, thick: half * 0.075 + 1, colors: colors, seed: i * 7 + min(n, 7) * 3 + 1))
        var dice = PigmentDice(i * 13 + min(n, 7) * 5 + 2)
        let end = sweep[4], before = sweep[3]
        for k in 0..<(n > 6 ? 4 : 9) {
            let away = 20 + dice.next() * 90, radius = 2 + pow(dice.next(), 3) * (n > 6 ? 7 : 11)
            let spot = CGPoint(x: side(x + end.0 * wide + (end.0 - before.0) * away * 0.9 + (dice.next() - 0.5) * half * 1.7), y: y + end.1 * high + (end.1 - before.1) * away + (dice.next() - 0.5) * half * 1.7)
            // One that the edge of the page would cut in half fell beside it.
            guard (radius * 1.5 + 6...1074 - radius * 1.5).contains(spot.x) else { continue }
            paint.drip(x: spot.x, y: spot.y, radius: radius, color: [colors.0, colors.1, colors.2][k % 3], seed: i * 31 + k)
        }
    }

    // MARK: Colour

    nonisolated private static let taste = DrinkVoice.Taste(light: 0.47...0.78, lift: 0.05, strength: 0.14...0.21, gain: 1.2, dark: (0.34, 0.06))

    /// One pigment for each drink, as thick or as thin as the brush left it.
    nonisolated private static func colors(_ drink: PrintDrink) -> (RGB, RGB, RGB) {
        let own = drink.voice.painted(taste)
        return (own.rgb, DrinkVoice(own.light - 0.07, own.strength * 1.04, own.hue).rgb, DrinkVoice(min(0.97, own.light + 0.07), own.strength * 0.8, own.hue).rgb)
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
            for (shrink, least) in [(1.0, 380.0), (0.9, 360), (0.8, 220), (0.66, 110)] {
                type = [84, 68, 58, 54, 46, 46][min(n, 6) - 1] * shrink
                let sizes = Self.sizes(drinks, type: type)
                // Names wider than their glasses may need the columns further apart; with four that is only so where nothing else fits.
                for ways in n < 4 ? [[false]] : n == 4 ? [[false], [true]] : [[false, true]] {
                    var scale = 1100.0
                    while scale > least {
                        scale *= 0.985
                        let cups = statures.map { CGSize(width: $0.width * scale, height: $0.height * scale) }
                        if ways.contains(where: { stand(columns, cups, sizes, outlines, spread: $0, top: top, bottom: bottom) }) { return }
                    }
                }
            }
            // Rather a slip over the edge of a glass than glasses too small to see.
            let cups = statures.map { CGSize(width: $0.width * 220, height: $0.height * 220) }
            _ = stand(columns, cups, Self.sizes(drinks, type: type), outlines, spread: n > 3, loose: true, top: top, bottom: bottom)
        }

        /// A month with more than a page of drinks: in rows, and once the names stay away, where there is room.
        init(month drinks: [PrintDrink], _ cups: [CupCutout], top: Double, bottom: Double) {
            let named = drinks.count <= MenuPigments.Crowd.named
            type = 38
            var rows = MenuPigments.Rows(top: top + 14, bottom: bottom + 8, sides: [(34, 1046)], caption: 0, fill: 0.88, crowd: true)
            rows.loose = true
            let tall = type * (rows.wraps(drinks, type: type, margin: 40) ? 2.6 : 1.4) + 10
            rows.caption = named ? tall + 12 : 10
            let places = rows.stand(drinks, cups, mirrored: false)
            glasses = places.map(\.body)
            slips = named ? places.map { CGRect(x: $0.x - $0.cell / 2 + 4, y: $0.foot + 6, width: $0.cell - 8, height: tall) } : []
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
        private mutating func stand(_ columns: [(drinks: [Int], drop: Double)], _ sizes: [CGSize], _ names: [CGSize], _ outlines: [CupOutline], spread: Bool, loose: Bool = false, top: Double, bottom: Double) -> Bool {
            let n = sizes.count, margin = 24.0, gap = 12.0, beside = n == 2 || n == 3
            let widths = columns.map { $0.drinks.map { spread ? max(sizes[$0].width, names[$0].width) : sizes[$0].width }.max() ?? 0 }, spare = 1080 - margin * 2 - widths.reduce(0, +)
            guard loose || (spare >= 0 || columns.count > 2) && (columns.count > 1 || widths[0] < 830) else { return false }
            glasses = .init(repeating: .zero, count: n)
            slips = glasses
            let first = margin + widths[0] / 2, last = 1080 - margin - widths[columns.count - 1] / 2
            var x = margin, fits = true
            for (c, column) in columns.enumerated() {
                let middle: Double
                if spread {
                    middle = c == 0 ? first : c == columns.count - 1 ? last : (1080 + widths[0] - widths[c + 1]) / 2
                } else if spare > 0 {
                    middle = x + spare / Double(columns.count + 1) + widths[c] / 2
                } else {
                    // Three wide columns may reach into each other: their glasses do not stand side by side.
                    middle = first + (last - first) * Double(c) / Double(max(1, columns.count - 1))
                }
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
            guard fits || loose else { return false }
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
                if loose { middle.y = min(middle.y, bottom + 6 - size.height / 2) }
                slips[i] = CGRect(x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)
            }
            guard !loose else { return true }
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
        let hairs: [(String, CGFloat)] = [("#B8301F", 58), ("#D2402B", 72), ("#C93824", 64), ("#D2402B", 75), ("#E0604A", 52), ("#C93824", 68), ("#B8301F", 56), ("#D2402B", 73), ("#E0604A", 60), ("#B8301F", 70)]
        for (i, (hex, end)) in hairs.enumerated() {
            let y = CGFloat(i) * 3.4 - 15.5
            pen.stroke(Path {
                $0.move(to: CGPoint(x: 8 + abs(y) * 0.35, y: 64 + y))
                $0.addCurve(to: CGPoint(x: end, y: 46 + y * 1.1), control1: CGPoint(x: 26, y: 36 + y), control2: CGPoint(x: 46, y: 64 + y))
            }, hex, 2.3)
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

/// How far a glass reaches to either side at every height, from a small copy of its picture.
struct CupOutline {
    /// From the top of the painted part to its foot, in shares of its width.
    private var sides: [ClosedRange<Double>?] = []

    init(_ cup: CupCutout) {
        let box = cup.bounds, shape = Double(cup.image.height) / Double(max(1, cup.image.width))
        guard let small = PigmentEasel(width: 144, tall: shape) else { return }
        PigmentEasel.put(cup.image, in: CGRect(x: 0, y: 0, width: 1080, height: 1080 * shape), on: small.page)
        guard let film = PigmentEasel.pixels(small.page) else { return }
        let left = max(0, Int(box.minX * Double(film.width))), right = min(film.width, Int((box.maxX * Double(film.width)).rounded(.up)))
        sides = (0..<48).map { row in
            let from = Int((box.minY + box.height * Double(row) / 48) * Double(film.height)), to = Int((box.minY + box.height * Double(row + 1) / 48) * Double(film.height))
            var low = Int.max, high = -1
            for y in from..<max(from + 1, to) where y < film.height {
                for x in left..<max(left, right) {
                    let i = (y * film.width + x) * 4
                    if film.bytes[i + 3] > 50 { (low, high) = (min(low, x), max(high, x)) }
                }
            }
            guard high >= low else { return nil }
            func share(_ x: Int) -> Double { (Double(x) / Double(film.width) - box.minX) / box.width }
            return share(low)...share(high + 1)
        }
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
