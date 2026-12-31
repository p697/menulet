import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 几何. A poster of flat tiles, each with one large cut of a second colour, and in each a glass built from circles and straight
// lines, half in the light and half in the shade. The only page that does not use the pictures of the drinks.

enum ShapeSheet: PictureSheet {
    static let ground = RGB(hex: "#F1E7D3"), night = false
    nonisolated private static let ink = RGB(hex: "#15161B")
    nonisolated private static let face = MenuFace(han: .init("PingFangSC-Semibold"), latin: .init("Futura-Bold")), light = MenuFace(han: .init("PingFangSC-Medium"), latin: .init("Futura-Medium"))

    // MARK: The head

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let width: CGFloat = 400, small = 16.5 * credit.scale
        var size = face.size(fitting: credit.title, width: width, most: 72 * credit.scale, least: 35 * credit.scale)
        // One that has to break is as large as its lines allow.
        let lines = (face.extent(of: credit.title, size: size, width: width).height / face.extent(of: credit.title, size: size).height).rounded()
        while lines > 1, size < 46 * credit.scale, face.extent(of: credit.title, size: size + 1, width: width).height < face.extent(of: credit.title, size: size + 1).height * (lines + 0.5) { size += 1 }
        let title = even(credit.title, face, size, width), subtitle = even(credit.subtitle, light, small, width), gap: CGFloat = title.height > size * 2 ? 9 : 4
        let line = credit.subtitle.isEmpty ? 0 : subtitle.height + gap
        // Some faces keep a lot of air over and under their lines.
        let loose = max(0, face.extent(of: credit.title, size: size).height - size * 1.12)
        return PictureHeading(height: (15 + title.height - loose + line + 13).rounded(.up), usual: 120, view: AnyView(
            VStack(alignment: .leading, spacing: gap) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size)).modifier(Heavy(text: credit.title, size: size, color: ink))
                    .frame(width: title.width, alignment: .leading).padding(.vertical, -loose / 2)
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(light.font(for: credit.subtitle, size: small)).frame(width: subtitle.width, alignment: .leading) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(ink.color)
            .frame(width: width, alignment: .leading)
            .padding(.top, 15)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        ))
    }

    /// The narrowest measure that needs no more lines than the full one: the lines come out alike, and no word is left alone.
    private static func even(_ text: String, _ face: MenuFace, _ size: CGFloat, _ width: CGFloat) -> CGSize {
        let full = face.extent(of: text, size: size, width: width), one = face.extent(of: text, size: size)
        guard one.width > width else { return CGSize(width: width, height: full.height) }
        var narrow = width
        while narrow > width / 2, face.extent(of: text, size: size, width: narrow - 14).height <= full.height + 1 { narrow -= 6 }
        return CGSize(width: narrow, height: full.height)
    }

    /// No Chinese face here is as heavy as the shapes, so Chinese is printed a little wider than it is cut.
    private struct Heavy: ViewModifier {
        let text: String, size: CGFloat, color: RGB
        func body(content: Content) -> some View {
            let more = text.unicodeScalars.contains(where: \.properties.isIdeographic) ? min(0.8, size * 0.012) : 0
            content.shadow(color: color.color, radius: 0, x: more / 2).shadow(color: color.color, radius: 0, x: -more)
        }
    }

    // MARK: The page

    private struct Tile {
        let drink: Int, cup: ShapeCup, box: CGRect
        /// The middle of the glass, and the line it stands on. Under that is the name's.
        let axis: Double, foot: Double, type: Double, measure: Double
        var cut = CGMutablePath(), colors = Pair(cream, cream), stepped = false
        /// What is above the line.
        var wall: CGRect { CGRect(x: box.minX, y: box.minY, width: box.width, height: foot - box.minY) }
    }

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        guard !drinks.isEmpty, let easel = PigmentEasel(width: shape.width, tall: shape.height) else { return MenuPrint(sheet: nil) }
        // Without a title the tiles start at the very top.
        let top = shape.head * 440 < 12 ? 0 : shape.head * 1080, glasses = drinks.map(glass)
        let (size, plain) = tiles(drinks, glasses, CGRect(x: 0, y: top, width: 1080, height: easel.tall - top), grid: easel.scale, crowd: shape.crowd, mirrored: shape.mirrored)
        let lots = shape.crowd ? drinks.map(\.seed) : nil, tiles = colored(cut(plain, size, lots), seed: shape.seed, lots)

        let page = easel.page
        page.ink(ground)
        page.fill(CGRect(x: 0, y: 0, width: 1080, height: easel.tall))
        for tile in tiles {
            page.ink(tile.colors.ground)
            page.fill(tile.box)
            func within(_ draw: () -> Void) {
                page.saveGState()
                page.clip(to: tile.wall)
                page.addPath(tile.cut)
                page.clip(using: .evenOdd)
                // As one layer, or the edge of the cut would show through the drink as a hairline.
                page.beginTransparencyLayer(auxiliaryInfo: nil)
                draw()
                page.endTransparencyLayer()
                page.restoreGState()
            }
            within { page.ink(tile.colors.cut); page.fill(tile.wall) }
            tile.cup.draw(on: page, x: tile.axis, foot: tile.foot, size: size, ground: tile.colors.ground)
            // Across the cut every line changes from ink to cream or back.
            within { tile.cup.draw(on: page, x: tile.axis, foot: tile.foot, size: size, ground: tile.colors.cut) }
            if tile.stepped {
                page.ink(ink)
                page.fill(CGRect(x: tile.box.minX, y: tile.foot, width: tile.box.width, height: tile.box.maxY - tile.foot))
            }
        }
        return MenuPrint(sheet: easel.finish(), marks: (shape.nameless ? [] : tiles).map { tile in
            let under = tile.box.maxY - tile.foot
            return MenuPigments.mark(tile.drink, x: tile.box.midX, y: tile.foot + under / 2 - 2, width: tile.measure, height: under - 10, type: tile.type,
                                     color: ShapeCup.line(on: tile.stepped ? ink : tile.colors.ground))
        }, plates: tiles.map { tile in
            let cup = cups[tile.drink], tall = min(tile.cup.tall * size / cup.body, tile.foot - tile.box.minY)
            return MenuPigments.Place(drink: tile.drink, row: 0, column: 0, count: 1, x: tile.axis, foot: tile.foot, width: tall * cup.aspect, height: tall, cell: tile.box.width).plate(cup)
        })
    }

    /// The drink as its recipe has it. The recipe behind a painted drink is the one its picture was made for.
    private nonisolated static func glass(_ drink: PrintDrink) -> ShapeCup {
        let recipe = drink.plate.flatMap { Catalog.shared.recipe($0) }, look = drink.spec?.look ?? recipe?.look
        return ShapeCup(glass: drink.glass, ice: drink.ice, garnish: drink.spec?.garnish ?? recipe?.garnish ?? [], colors: drink.colors, foam: look?.foam ?? false,
                        bubbles: look?.bubbles ?? false, opacity: look?.opacity ?? 0.8, fill: look?.fill ?? 0.8)
    }

    // MARK: Where the tiles lie

    /// Tiles from edge to edge: rows as tall as their glasses need, and in a row a wide glass has a wider tile. All on one scale.
    private nonisolated static func tiles(_ drinks: [PrintDrink], _ cups: [ShapeCup], _ page: CGRect, grid: Double, crowd: Bool, mirrored: Bool) -> (Double, [Tile]) {
        let n = drinks.count, shape = n == 3 ? [3] : MenuPigments.Rows.shape(n, crowd: crowd), nameless = crowd && n > MenuPigments.Crowd.named
        let (type, air, side): (Double, Double, Double) = switch n {
        case 1: (104, 60, 90)
        case 2: (74, 60, 30)
        case 3: (54, 60, 22)
        case 4: (60, 44, 34)
        case 5: (52, 42, 22)
        case 6: (46, 36, 18)
        default: (36, 26, 9)
        }
        var start = 0
        let rows = shape.map { count -> Range<Int> in defer { start += count }; return start..<(start + count) }
        func left(_ i: Int) -> Double { cups[i].half + cups[i].beyond.left }
        func right(_ i: Int) -> Double { cups[i].half + cups[i].beyond.right }
        func tall(_ i: Int) -> Double { cups[i].tall + cups[i].beyond.top }
        /// Tiles wide enough for their glasses, what is left over shared out, and none too narrow for a name.
        func widths(_ row: Range<Int>, _ size: Double) -> [Double] {
            let least = nameless ? 0.0 : crowd ? 214 : row.count == 3 ? 306 : 400
            var wide = row.map { (left($0) + right($0)) * size + side * 2 }
            for _ in 0..<4 {
                let spare = (1080 - wide.reduce(0, +)) / Double(row.count)
                wide = wide.map { max(least, $0 + spare) }
            }
            let sum = wide.reduce(0, +)
            return row.count == 1 ? [1080] : wide.map { $0 * 1080 / sum }
        }
        /// One line where the name fits, a little smaller if need be; else two, broken where they come out most alike.
        func set(_ i: Int, _ wide: Double) -> (type: Double, lines: Int, measure: Double) {
            func em(_ text: some StringProtocol) -> Double { max(0.1, Double(face.extent(of: String(text), size: 100).width) / 100) }
            let name = drinks[i].name, room = wide - (crowd ? 28 : 56), one = room / em(name)
            if one >= type * 0.8 { return (min(type, one), 1, wide - (crowd ? 14 : 28)) }
            let gaps = name.indices.filter { name[$0] == " " || $0 > name.startIndex && name[name.index(before: $0)] == "・" }, breaks = gaps.isEmpty ? [name.index(name.startIndex, offsetBy: (name.count + 1) / 2)] : gaps
            let half = breaks.map { max(em(name[..<$0]), em(name[$0...].drop { $0 == " " })) }.min() ?? em(name), size = max(crowd ? 26 : 37, min(type, room / half))
            return (size, 2, min(wide - 28, half * size * 1.06 + 12))
        }
        func captions(_ size: Double) -> [Double] {
            if nameless { return rows.map { _ in 22 } }
            return named(size)
        }
        func named(_ size: Double) -> [Double] {
            rows.map { row in zip(row, widths(row, size)).map { set($0, $1).lines == 1 ? type * 1.2 + 40 : type * 2.3 + 44 }.max() ?? 0 }
        }
        var size = 1120.0
        while size > (crowd ? 90 : 200), rows.contains(where: { row in row.reduce(0) { $0 + (left($1) + right($1)) * size + side * 2 } > 1080 })
                || zip(rows, captions(size)).reduce(0, { $0 + ($1.0.map(tall).max() ?? 0) * size + $1.1 + air }) > page.height { size -= 4 }

        func snap(_ v: Double) -> Double { (v * grid).rounded() / grid }
        let under = captions(size), needs = zip(rows, under).map { ($0.map(tall).max() ?? 0) * size + $1 + air }, spare = (page.height - needs.reduce(0, +)) / Double(rows.count)
        var y = Double(page.minY), laid: [Tile] = []
        for (r, row) in rows.enumerated() {
            let end = r == rows.count - 1 ? page.maxY : snap(y + needs[r] + spare)
            var x = 0.0
            for (c, (i, wide)) in zip(row, widths(row, size)).enumerated() {
                let next = c == row.count - 1 ? 1080 : snap(x + wide)
                let box = CGRect(x: mirrored ? 1080 - next : x, y: y, width: next - x, height: end - y), words = set(i, next - x)
                // Two and three stand on steps, the shorter ones higher; two steps are the same or clearly not.
                let room = max(0, box.height - under[r] - tall(i) * size - air), rise = n == 2 ? room * [0.3, 0.55][c] : n == 3 ? room * [0.3, 0.62, 0.42][c] : 0, step = (rise / 72).rounded(.down) * 72
                laid.append(Tile(drink: i, cup: cups[i], box: box, axis: snap(box.midX - (right(i) - left(i)) * size * 0.4), foot: snap(end - under[r] - step), type: words.type, measure: words.measure))
                x = next
            }
            y = end
        }
        return (size, laid)
    }

    // MARK: The cuts

    private enum Cut { case split, seam, niche, sun, slope, quarter, dome, corner }

    private nonisolated static func cut(_ tiles: [Tile], _ size: Double, _ lots: [Int]?) -> [Tile] {
        let n = tiles.count, cuts: [Cut] = switch n {
        case 1: [.split]
        case 2: [.seam, .seam]
        case 3: [.slope, .sun, .niche]
        case 4: [.quarter, .slope, .sun, .corner]
        case 5: [.slope, .sun, .dome, .corner, .slope]
        default: [.corner, .sun, .slope, .niche, .quarter, .dome]
        }
        return tiles.enumerated().map { i, tile in
            let wall = tile.wall, path = CGMutablePath(), wide = Double(wall.width), high = Double(wall.height), heart = tile.foot - tile.cup.tall * size * 0.6
            // The outer side of the row, where nothing stops a shape.
            let lot = lots?[tile.drink] ?? i, left = lots == nil ? (tile.box.midX < 540) != (i % 2 == 1 && n > 4) : lot / 6 % 2 == 0
            func disc(_ x: Double, _ y: Double, _ r: Double) { path.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
            switch cuts[lot % cuts.count] {
            case .split:
                path.addRect(CGRect(x: tile.axis, y: wall.minY, width: wall.maxX - tile.axis, height: high))
                disc(tile.axis, tile.foot - min(high * 0.5, 490), 455)
            case .seam:
                // One disc over both tiles, each half in the other's colour.
                disc(tile.box.midX < 540 ? wall.maxX : wall.minX, tiles.map(\.box.midY).reduce(0, +) / Double(n) - 60, 430)
            case .niche:
                let r = wide * 0.42, x = Double(wall.midX), y = max(Double(wall.minY) + r + 40, tile.foot - max(tile.cup.tall * size * 0.72, r))
                path.move(to: CGPoint(x: x - r, y: tile.foot))
                path.addLine(to: CGPoint(x: x - r, y: y))
                path.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .pi, endAngle: 0, clockwise: false)
                path.addLine(to: CGPoint(x: x + r, y: tile.foot))
                path.closeSubpath()
            case .sun:
                // Behind the drink and to one side; in a narrow tile it comes up over the rim.
                let r = min(wide * (n == 3 ? 0.44 : 0.42), high * 0.44)
                if n == 3 { disc(wall.midX, tile.foot - tile.cup.tall * size - r * 0.1, r) } else { disc(tile.axis + (left ? 1 : -1) * r * 0.42, heart, r) }
            case .slope:
                let near = left ? wall.minX : wall.maxX, far = left ? wall.maxX : wall.minX
                path.addLines(between: [CGPoint(x: near + (far - near) * 0.16, y: wall.minY), CGPoint(x: far, y: wall.minY), CGPoint(x: far, y: tile.foot)])
                path.closeSubpath()
            case .quarter: disc(left ? wall.maxX : wall.minX, tile.foot, min(wide * 0.92, high * 0.94))
            case .corner: disc(left ? wall.minX : wall.maxX, wall.minY, min(wide * 0.86, high * 0.9))
            case .dome: disc(tile.axis, tile.foot, min(wide * 0.47, high * 0.8))
            }
            var tile = tile
            tile.cut = path
            return tile
        }
    }

    // MARK: The colours

    private struct Pair: Sendable { let ground: RGB, cut: RGB; init(_ ground: RGB, _ cut: RGB) { (self.ground, self.cut) = (ground, cut) } }

    nonisolated private static let cream = RGB(hex: "#F1E7D3"), sand = RGB(hex: "#E6CF9F"), yellow = RGB(hex: "#F4B728"), red = RGB(hex: "#DB3823"), pink = RGB(hex: "#F0A3B5")
    nonisolated private static let sky = RGB(hex: "#B7DAE1"), blue = RGB(hex: "#1D4FB8"), green = RGB(hex: "#0E7560")
    /// The pairs that sing together: a tile, and what is cut into it.
    nonisolated private static let pairs = [Pair(red, sand), Pair(red, pink), Pair(ink, sky), Pair(ink, red), Pair(ink, yellow), Pair(blue, pink), Pair(blue, yellow), Pair(blue, sky), Pair(green, sky), Pair(green, yellow), Pair(green, pink),
                                            Pair(yellow, cream), Pair(yellow, red), Pair(yellow, blue), Pair(pink, red), Pair(pink, cream), Pair(pink, blue), Pair(sky, blue), Pair(sky, yellow), Pair(sky, red), Pair(sand, red), Pair(sand, green), Pair(sand, ink)]

    private nonisolated static func far(_ a: RGB, _ b: RGB) -> Double { let d = a.lab - b.lab; return (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot() }

    /// Every drink before the colours that show it best, no ground twice, and neighbours that differ.
    private nonisolated static func colored(_ tiles: [Tile], seed: Int, _ lots: [Int]?) -> [Tile] {
        let n = tiles.count
        // On a black step nothing else is black, and two show their drinks before each other's colours as well.
        let open = pairs.indices.filter { n > 3 || (pairs[$0].ground != ink && pairs[$0].cut != ink) }
        func worth(_ tile: Tile, _ pair: Pair) -> Double {
            let voices = tile.cup.voices, behind = voices.map { far($0, pair.cut) }.min() ?? 0, around = voices.map { far($0, pair.ground) }.min() ?? 0
            return min(0.3, behind) + min(0.3, around) + min(behind, around, 0.2) + far(pair.ground, pair.cut) * 0.2
        }
        if let lots {
            // Evening by evening: what shows the drink best, unlike the tiles that were there around it.
            let seats = MenuPigments.Crowd.seats(n), lines = MenuPigments.Crowd.shape(n).count
            var taken: [Int: Pair] = [:], tiles = tiles
            for i in tiles.indices.sorted(by: { seats[$0] < seats[$1] }) {
                let evening = seats[i], near = (1...(lines + 1)).compactMap { taken[evening - $0] }
                var best = -9.0
                for (k, pair) in pairs.enumerated() {
                    let clash = near.reduce(0.0) { $0 + ($1.ground == pair.ground ? 0.3 : 0) + ($1.ground == pair.cut || $1.cut == pair.ground ? 0.06 : 0) }
                    let worth = worth(tiles[i], pair) - clash + Double((lots[tiles[i].drink] >> (k % 9)) % 4) * 0.03
                    if worth > best { (best, tiles[i].colors) = (worth, pair) }
                }
                taken[evening] = tiles[i].colors
            }
            return tiles
        }
        // One or two drinks alone would always get the same few colours, so there chance has a say.
        var dice = PigmentDice(seed % 9973)
        let whim = pairs.map { _ in n < 3 ? dice.next() * 0.16 : 0 }
        // What each tile likes, best first. The best cut or two for every ground: with more, the search would take too long.
        let liked = tiles.map { tile -> [(pair: Int, worth: Double)] in
            var seen: [RGB: Int] = [:]
            return open.map { i in (pair: i, worth: worth(tile, pairs[i]) + whim[i] + (n == 2 ? worth(tiles[1 - tile.drink], pairs[i]) : 0)) }.sorted { $0.worth > $1.worth }.filter {
                seen[pairs[$0.pair].ground, default: 0] += 1
                return seen[pairs[$0.pair].ground, default: 0] <= (n > 5 ? 1 : 2)
            }
        }
        /// Along an edge, not only at a corner.
        func touch(_ a: CGRect, _ b: CGRect) -> Bool { let both = a.insetBy(dx: -3, dy: -3).intersection(b); return max(both.width, both.height) > 20 }
        let beside = tiles.indices.map { i in (0..<i).filter { touch(tiles[i].box, tiles[$0].box) } }
        var best = -9.0, chosen: [Int] = []
        func pick(_ taken: [Int], _ sum: Double) {
            let i = taken.count
            guard i < n else {
                if sum > best { (best, chosen) = (sum, taken) }
                return
            }
            guard sum + liked[i...].reduce(0, { $0 + $1[0].worth }) > best else { return }
            for (k, worth) in liked[i] {
                let mine = pairs[k]
                guard !taken.contains(where: { pairs[$0].ground == mine.ground }) else { continue }
                var cost = 0.0
                for other in taken where pairs[other].cut == mine.cut { cost += 0.08 }
                for j in beside[i] {
                    let other = pairs[taken[j]]
                    if other.cut == mine.ground || other.ground == mine.cut { cost += 0.35 }
                    if (other.ground.lab.x < 0.66) == (mine.ground.lab.x < 0.66) { cost += 0.07 }
                }
                pick(taken + [k], sum + worth - cost)
            }
        }
        pick([], 0)
        return tiles.enumerated().map { i, tile in
            var tile = tile
            let own = pairs[chosen[i]]
            // Two share their colours, the other way round.
            tile.colors = n == 2 && i == 1 ? Pair(pairs[chosen[0]].cut, pairs[chosen[0]].ground) : own
            tile.stepped = n < 4
            return tile
        }
    }

    // MARK: Over the paint

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ForEach(print.marks, id: \.drink) { mark in
            scene.name(mark, face, inset: 2).modifier(Heavy(text: scene.entries[mark.drink].name, size: mark.type * 440, color: mark.color))
        }
    }

    static func thumbnail(_ pen: PictureThumbnail) {
        func block(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ hex: String) { pen.fill(Path(CGRect(x: x, y: y, width: w, height: h)), hex) }
        pen.fill(pen.page, "#F1E7D3")
        block(7, 6, 40, 6, "#15161B")
        block(0, 18, 78, 56, "#DB3823")
        pen.fill(Path { $0.addLines([CGPoint(x: 14, y: 18), CGPoint(x: 78, y: 18), CGPoint(x: 78, y: 74)]) }, "#E6CF9F")
        pen.glass(39, 29, 2.5, "#FFD65A", line: "#F6EBD6", 1.6)
        pen.fill(Path {
            $0.move(to: CGPoint(x: 39, y: 29)); $0.addLine(to: CGPoint(x: 55.7, y: 29))
            $0.addQuadCurve(to: CGPoint(x: 39, y: 47), control: CGPoint(x: 47.8, y: 47))
        }, "#EFA21C")
        block(0, 74, 26, 26, "#1D4FB8"); block(26, 74, 26, 26, "#F4B728"); block(52, 74, 26, 26, "#15161B")
        pen.fill(Path(ellipseIn: CGRect(x: 5, y: 79, width: 16, height: 16)), "#F0A3B5")
        pen.fill(Path { $0.addLines([CGPoint(x: 26, y: 74), CGPoint(x: 52, y: 100), CGPoint(x: 26, y: 100)]) }, "#F1E7D3")
        pen.fill(Path { $0.move(to: CGPoint(x: 52, y: 100)); $0.addArc(center: CGPoint(x: 65, y: 100), radius: 13, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false) }, "#B7DAE1")
    }
}
