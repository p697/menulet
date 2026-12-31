import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 孟菲斯. A loud flat shape behind every glass, a plinth of mismatched blocks under it, and the glass itself printed in
// a few flat inks with a black line round it.

enum MemphisSheet: PictureSheet {
    static let ground = RGB(hex: "#FCE4E0"), night = false
    nonisolated private static let ink = RGB(hex: "#14121A"), white = RGB(hex: "#FFFDF8"), yellow = RGB(hex: "#FFC93C")
    nonisolated private static let coral = RGB(hex: "#FF5A4E"), teal = RGB(hex: "#14B5A5"), blue = RGB(hex: "#3D5AF1"), pink = RGB(hex: "#FF7FB1"), mint = RGB(hex: "#7FDFC4")
    nonisolated private static let face = MenuFace(han: .init("PingFangSC-Semibold"), latin: .init("Futura-Bold"))

    // MARK: The head

    /// How far the teeth of the head hang down, in points.
    private nonisolated static let teeth = 11.0

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let width: CGFloat = 396, size = face.size(fitting: credit.title, width: width, most: 66 * credit.scale, least: 33 * credit.scale), small = 16 * credit.scale
        let tall = face.extent(of: credit.title, size: size, width: width).height, line = credit.subtitle.isEmpty ? 0 : face.extent(of: credit.subtitle, size: small, width: width).height
        // Some faces keep a lot of air over and under their lines.
        let loose = max(0, face.extent(of: credit.title, size: size).height - size * 1.14), height = (14 + tall - loose + line + (line > 0 ? 3 : 0) + 9).rounded(.up)
        return PictureHeading(height: height + teeth, usual: 116, view: AnyView(
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size))
                    // No Chinese face here is as heavy as the shapes, so the title is printed a little wider than it is cut.
                    .shadow(color: ink.color, radius: 0, x: size * 0.013, y: 0).shadow(color: ink.color, radius: 0, x: -size * 0.013, y: 0)
                    .padding(.vertical, -loose / 2)
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(face.font(for: credit.subtitle, size: small)) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(ink.color)
            .frame(width: width, alignment: .leading)
            .padding(.top, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { Awning(height: height) }
        ))
    }

    /// The yellow head with its saw-toothed edge, and a black one looking out from under it.
    private struct Awning: View {
        let height: CGFloat
        var body: some View {
            ZStack {
                Path(edge(width: 440, y: height + 5)).fill(ink.color)
                Path(edge(width: 440, y: height)).fill(yellow.color)
            }
        }
    }

    /// The outline of a head that ends at `y`, before its teeth.
    private nonisolated static func edge(width: Double, y: Double) -> CGPath {
        let path = CGMutablePath(), step = width / 14
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: 0, y: y))
        for i in 0..<14 {
            path.addLine(to: CGPoint(x: (Double(i) + 0.5) * step, y: y + teeth * width / 440))
            path.addLine(to: CGPoint(x: Double(i + 1) * step, y: y))
        }
        path.addLine(to: CGPoint(x: width, y: 0))
        path.closeSubpath()
        return path
    }

    /// A page without a title still has the edge of a head.
    private nonisolated static let hem = 6.0

    static func backdrop(_ height: CGFloat) -> some View { ground.color.overlay { Awning(height: hem) } }

    // MARK: The page

    /// The measures of a page, by how many stand in its widest row.
    private struct Look: Sendable {
        /// The largest a name is set, how wide it may be, and the least height of a plinth.
        let type: Double, plate: Double, low: Double
        /// How much of its share a glass fills, how tall a highball gets, and how far a shape reaches into its neighbour's share.
        let fill: Double, tallest: Double, reach: Double
        /// The size of the patterns, and how much taller a plinth may grow where there is room.
        let grain: Double, spare: Double

        init(_ drinks: Int, crowd: Bool) {
            if crowd {
                let lines = Double(MenuPigments.Crowd.shape(drinks).count), named = drinks <= MenuPigments.Crowd.named
                (type, plate, low, fill, tallest, reach, grain, spare) = (37, 250, named ? 46 : 170 / lines, 0.8, 520, 0.6, 66 / lines, 30)
                return
            }
            switch drinks {
            case 1: (type, plate, low, fill, tallest, reach, grain, spare) = (88, 680, 180, 0.8, 1040, 0.5, 54, 120)
            case 2: (type, plate, low, fill, tallest, reach, grain, spare) = (64, 450, 120, 0.95, 860, 0.55, 40, 200)
            case 4: (type, plate, low, fill, tallest, reach, grain, spare) = (58, 440, 80, 0.88, 760, 0.52, 36, 160)
            default: (type, plate, low, fill, tallest, reach, grain, spare) = (50, 400, 92, 0.88, 700, 0.5, 32, 150)
            }
        }
    }

    /// One drink: its glass, the middle and the width of its foot, half the width of the shape behind it, and the room for the name under its plinth.
    private struct Stand: Sendable { let place: MenuPigments.Place, x: Double, stance: Double, reach: Double, plate: CGRect }

    private nonisolated static let gap = 26.0

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        guard !drinks.isEmpty, let easel = PigmentEasel(width: shape.width, tall: shape.height) else { return MenuPrint(sheet: nil) }
        let n = drinks.count, look = Look(n, crowd: shape.crowd), counts = MenuPigments.Rows.shape(n, crowd: shape.crowd)
        let rows = MenuPigments.Rows(top: shape.head * 1080 + 22, bottom: shape.height * 1080 - 8, sides: [(30, 1050)], caption: 0, fill: look.fill, tallest: look.tallest, crowd: shape.crowd)
        let plates: [Double] = n == 3 ? [300, 340, 340] : counts.enumerated().flatMap { row, count -> [Double] in
            Array(repeating: min(look.plate, rows.cell(row, of: count) - gap), count: count)
        }
        // One size for all names; a long one is set a little smaller, and only then on two lines.
        let least = shape.crowd ? 30 : max(38, look.type * 0.72)
        let wanted = zip(drinks, plates).map { drink, plate -> Double in
            let wide = Double(face.extent(of: drink.name, size: 100).width) / 100
            return min(look.type, (plate - 32) / max(0.1, wide))
        }
        // The plates of one row are alike; only a row with a name on two lines has tall ones.
        var start = 0
        let types = wanted.map { max(least, $0) }, talls = counts.map { count -> Double in
            defer { start += count }
            if shape.nameless { return 0 }
            return look.type * (wanted[start..<(start + count)].contains { $0 < least } ? 2.2 : 1.55)
        }
        let stands = n == 3 ? trio(drinks, cups, rows, look, plates, talls.max() ?? 0, shape.mirrored) : lines(drinks, cups, rows, look, plates, talls, shape.mirrored)

        let marks = shape.nameless ? [] : stands.map { s in
            MenuPigments.mark(s.place.drink, x: s.plate.midX, y: s.plate.midY, width: s.plate.width, height: s.plate.height, type: types[s.place.drink], color: ink)
        }, glasses = stands.map { $0.place.plate(cups[$0.place.drink]) }
        guard !shape.bare else { return MenuPrint(marks: marks, plates: glasses) }
        let colors = shape.crowd ? colors(month: drinks) : colors(drinks, reach: stands.map(\.reach)), forms = forms(n)
        /// In a month the shape and the plinth go by the drink, or every new one would hand them round again.
        func lot(_ i: Int) -> Int { shape.crowd ? drinks[i].seed : i }
        func draw(_ page: CGContext) {
            let brush = MemphisBrush(page)
            for piece in scenery(stands, colors, mirrored: shape.mirrored) { brush.lay(piece.0, piece.1) }
            for (i, s) in stands.enumerated() {
                // Behind the drink itself, not behind the stem; a triangle turns over to hold a bowl.
                let p = s.place, stem = s.stance < p.width * 0.7, form = forms[lot(i) % forms.count]
                func shape(_ reach: Double) -> CGPath {
                    let middle = p.foot - max(p.height * (stem ? 0.64 : 0.56), reach * 0.86)
                    return MemphisBrush.shape(form == .triangle && stem ? .funnel : form, at: CGPoint(x: s.x, y: middle), r: reach, top: p.foot - p.height * 1.08, foot: p.foot, tilt: lot(i) % 2 == 0 ? -1 : 1)
                }
                // As large as it can be without running into a name of the row above.
                var reach = s.reach
                while reach > 100, stands.contains(where: { $0.place.row < p.row && shape(reach).boundingBoxOfPath.intersects($0.plate.insetBy(dx: 0, dy: 8)) }) { reach *= 0.96 }
                brush.lay(shape(reach), .flat(colors[i]))
            }
            var cap = ground
            for (i, s) in stands.enumerated() {
                // A cap keeps clear of the colours beside it.
                let near = shape.crowd ? [colors[i]] : colors[max(0, i - 1)...min(n - 1, i + 1)] + [cap], others = hues.filter { !near.contains($0) }
                cap = others[(shape.crowd ? lot(i) / 6 : i * 2 + 1) % others.count]
                let p = s.place, second = [blue, coral, teal].first { $0 != cap && $0 != colors[i] } ?? pink
                let plinths = plinths(n, grain: look.grain, second, colors[i]), plinth = plinths[(shape.crowd ? lot(i) / 36 : i) % plinths.count]
                let wide = min(max(s.stance * 1.3, p.cell * 0.56), s.plate.width - (shape.crowd ? 0 : 24))
                brush.plinth(plinth.0, x: s.x, foot: p.foot, floor: s.plate.minY - 8, width: wide, stance: s.stance, cap: cap, fills: plinth.1)
            }
        }
        easel.page.ink(ground)
        easel.page.fill(CGRect(x: 0, y: 0, width: 1080, height: easel.tall))
        let taken = easel.draft(scale: 0.25, cups: []) { page in
            draw(page)
            for s in stands {
                PigmentEasel.put(cups[s.place.drink].image, in: s.place.picture(cups[s.place.drink]), on: page)
                page.fill(s.plate.insetBy(dx: -20, dy: -20))
            }
        }
        if let taken { strew(easel, clear: taken, from: shape.head * 1080 + 24) }
        draw(easel.page)
        for s in stands { easel.poster(.init(image: cups[s.place.drink].image, picture: s.place.picture(cups[s.place.drink]), body: s.place.body, color: ground), ink: ink) }
        if shape.head * 440 < hem + teeth {
            let brush = MemphisBrush(easel.page), point = 1080 / 440.0
            brush.lay(edge(width: 1080, y: (hem + 5) * point), .flat(ink))
            brush.lay(edge(width: 1080, y: hem * point), .flat(yellow))
        }
        return MenuPrint(sheet: easel.finish(), marks: marks, plates: glasses)
    }

    /// A glass at `foot`, moved so that it stands on the middle of its share, whatever hangs over its rim.
    private nonisolated static func stand(_ p: MenuPigments.Place, _ cup: CupCutout, foot: Double, reach: Double, plate: CGRect) -> Stand {
        let stance = MemphisBrush.stance(cup), aside = (stance.middle - 0.5) * p.width, room = max(0, (p.cell - p.width) / 2 - 4), x = p.x - max(-room, min(room, aside))
        return Stand(place: .init(drink: p.drink, row: p.row, column: p.column, count: p.count, x: x, foot: foot, width: p.width, height: p.height, cell: p.cell),
                     x: x + aside, stance: stance.width * p.width, reach: reach, plate: plate)
    }

    /// Rows of glasses. Their plates lie on one line, and a short glass gets a taller plinth.
    private nonisolated static func lines(_ drinks: [PrintDrink], _ cups: [CupCutout], _ band: MenuPigments.Rows, _ look: Look, _ plates: [Double], _ talls: [Double], _ mirrored: Bool) -> [Stand] {
        var rows = band
        rows.caption = look.low + (talls.max() ?? 0) + gap
        let first = rows.stand(drinks, cups, mirrored: false), count = (first.last?.row ?? 0) + 1
        let high = (0..<count).map { row in first.filter { $0.row == row }.map(\.height).max() ?? 0 }
        // What the glasses leave of the height goes into the plinths.
        let spare = (rows.bottom - rows.top - high.reduce(0, +)) / Double(count) - rows.caption
        rows.caption += min(look.spare, max(0, spare) * 0.7)
        return rows.stand(drinks, cups, mirrored: mirrored).map { p in
            let wide = plates[p.drink], tall = talls[p.row]
            return stand(p, cups[p.drink], foot: p.foot - min(150, (high[p.row] - p.height) * 0.42), reach: min(p.cell * look.reach, high[p.row] * 0.72),
                         plate: CGRect(x: p.x - wide / 2, y: p.foot + rows.caption - gap - tall, width: wide, height: tall))
        }
    }

    /// Three: the first on a tower between the other two, high enough to clear them, so all of them can be larger than in rows.
    private nonisolated static func trio(_ drinks: [PrintDrink], _ cups: [CupCutout], _ band: MenuPigments.Rows, _ look: Look, _ plates: [Double], _ tall: Double, _ mirrored: Bool) -> [Stand] {
        let sizes = zip(drinks, cups).map { drink, cup -> CGSize in
            let height = MenuPigments.stature(drink.glass) / cup.body
            return CGSize(width: height * cup.aspect, height: height)
        }
        let sides = max(sizes[1].height, sizes[2].height), room = band.bottom - band.top - look.low - tall
        let scale = min(look.tallest, room / (sizes[0].height + sides), 560 / sizes[0].width, 376 / max(sizes[1].width, sizes[2].width))
        let spare = max(0, room - scale * (sizes[0].height + sides)), low = look.low + min(look.spare, spare * 0.5), floor = band.bottom - tall - max(0, spare - look.spare) * 0.3
        return drinks.indices.map { i in
            let along = [540.0, 200, 880][i], x = mirrored ? 1080 - along : along, width = sizes[i].width * scale, height = sizes[i].height * scale
            let foot = i == 0 ? floor - low - sides * scale : floor - low - (sides * scale - height) * 0.42
            let place = MenuPigments.Place(drink: i, row: i == 0 ? 0 : 1, column: max(0, i - 1), count: i == 0 ? 1 : 2, x: x, foot: foot, width: width, height: height, cell: i == 0 ? 400 : 392)
            return stand(place, cups[i], foot: foot, reach: i == 0 ? min(300, height * 0.72) : min(206, height * 0.6), plate: CGRect(x: x - plates[i] / 2, y: floor, width: plates[i], height: tall))
        }
    }

    /// Black squiggles and a few scraps of colour where the page is still bare, well away from everything that stands on it.
    private nonisolated static func strew(_ easel: PigmentEasel, clear draft: PigmentEasel.Draft, from top: Double) {
        let brush = MemphisBrush(easel.page), step = 108.0
        var dice = PigmentDice(77), laid: [CGPoint] = []
        for row in 0..<Int((easel.tall - top) / step + 1) {
            for column in 0..<9 {
                // Three tries for each spot.
                var line: [CGPoint] = [], at = CGPoint.zero, bare = false
                for _ in 0..<3 where !bare {
                    at = CGPoint(x: (Double(column) + (row % 2 == 0 ? 0.4 : 0.9) + dice.next() * 0.4 - 0.2) * step, y: top + (Double(row) + 0.3 + dice.next() * 0.4) * step)
                    line = brush.squiggle(at, length: 58, turn: dice.next() * 6.28)
                    bare = laid.allSatisfy { hypot($0.x - at.x, $0.y - at.y) > 98 } && line.allSatisfy { p in
                        p.x > 14 && p.x < 1066 && p.y > top && p.y < easel.tall - 14 && (0..<8).allSatisfy { k in
                            let a = Double(k) * .pi / 4
                            return draft.color(p.x + cos(a) * 21, p.y + sin(a) * 21).w < 8
                        }
                    }
                }
                guard bare else { continue }
                laid.append(at)
                if laid.count % 5 == 3 {
                    let r = 17.0, scrap = CGMutablePath()
                    if laid.count % 2 == 0 { scrap.addEllipse(in: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)) } else {
                        let turn = dice.next() * 6.28
                        scrap.addLines(between: (0..<3).map { CGPoint(x: at.x + cos(turn + Double($0) * 2.094) * r * 1.4, y: at.y + sin(turn + Double($0) * 2.094) * r * 1.4) })
                        scrap.closeSubpath()
                    }
                    brush.lay(scrap, .flat([coral, blue, teal][laid.count / 5 % 3]))
                } else {
                    easel.page.ink(ink)
                    brush.stroke(line, 9.5)
                }
            }
        }
    }

    // MARK: Colours and shapes

    private nonisolated static let hues = [coral, yellow, teal, pink, blue, mint]

    /// Every glass before the colour that is furthest from its own, and no colour twice.
    private nonisolated static func colors(_ drinks: [PrintDrink], reach: [Double]) -> [RGB] {
        func far(_ a: RGB, _ b: RGB) -> Double {
            let d = a.lab - b.lab
            return (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot()
        }
        // Far from the page as well, the largest shapes most of all: a clear glass shows best against something deep.
        let worth = zip(drinks, reach).map { drink, reach in hues.map { min(0.4, far($0, MenuPigments.voice(drink))) + far($0, ground) * reach / 480 } }
        var best = -1.0, chosen: [Int] = []
        func pick(_ taken: [Int], _ sum: Double) {
            guard taken.count < min(hues.count, drinks.count) else {
                if sum > best { (best, chosen) = (sum, taken) }
                return
            }
            for c in hues.indices where !taken.contains(c) { pick(taken + [c], sum + worth[taken.count][c]) }
        }
        pick([], 0)
        return drinks.indices.map { hues[chosen[$0 % chosen.count]] }
    }

    /// For a month, evening by evening: the colour that shows the drink best and that neither the glass before it nor the last
    /// one of its row has.
    private nonisolated static func colors(month drinks: [PrintDrink]) -> [RGB] {
        let seats = MenuPigments.Crowd.seats(drinks.count), lines = MenuPigments.Crowd.shape(drinks.count).count
        var taken: [Int: Int] = [:], colors = [RGB](repeating: yellow, count: drinks.count)
        for i in seats.indices.sorted(by: { seats[$0] < seats[$1] }) {
            let voice = MenuPigments.voice(drinks[i]).lab, evening = seats[i]
            let worth = hues.map { hue -> Double in let d = hue.lab - voice; return min(0.3, (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot()) }
            let pick = hues.indices.filter { $0 != taken[evening - 1] && $0 != taken[evening - lines] }
                .max { worth[$0] + Double((drinks[i].seed >> $0) % 5) * 0.03 < worth[$1] + Double((drinks[i].seed >> $1) % 5) * 0.03 } ?? 0
            (taken[evening], colors[i]) = (pick, hues[pick])
        }
        return colors
    }

    private nonisolated static func forms(_ n: Int) -> [MemphisBrush.Form] {
        switch n {
        case 1: [.disc]
        case 2: [.triangle, .disc]
        case 3: [.burst, .disc, .arch]
        case 4: [.disc, .triangle, .square, .arch]
        case 5: [.disc, .triangle, .square, .arch, .burst]
        default: [.arch, .disc, .square, .burst, .diamond, .bloom]
        }
    }

    private typealias Block = (MemphisBrush.Plinth, [MemphisBrush.Fill])

    /// Different blocks under every glass. Black and white carry the patterns; `one` and `two` are the colours between them.
    private nonisolated static func plinths(_ n: Int, grain: Double, _ one: RGB, _ two: RGB) -> [Block] {
        let plain: Block = (.drum, [.flat(one)]), stripes: Block = (.drum, [.stripes(white, ink, grain * 0.8)])
        let checks: Block = (.box, [.checks(white, ink, grain)])
        if n == 3 { return [(.tower, [.stripes(white, ink, grain), .flat(one), .dots(white, ink, grain * 1.3), .flat(two), .flat(yellow)]), plain, checks] }
        let foot: Block = (.foot, [.dots(one, white, grain * 1.2)])
        return [stripes, n == 4 ? plain : (.bowl, [.flat(one)]), checks, n == 4 ? foot : (.box, [.squiggles(yellow, ink, grain * 1.5)]), (.steps, [.flat(two), .flat(one)]), foot]
    }

    /// What fills the page around one, two or three drinks: large pieces in the colours no glass took, running off its sides.
    private nonisolated static func scenery(_ stands: [Stand], _ taken: [RGB], mirrored: Bool) -> [(CGPath, MemphisBrush.Fill)] {
        let free = hues.filter { !taken.contains($0) }, tops = stands.map { $0.place.foot - $0.place.height }, floor = stands[stands.count - 1].plate.minY
        // They stand on one line with the plinths, so no name lies half on a colour.
        let ground = floor - 8
        func across(_ x: Double) -> Double { mirrored ? 1080 - x : x }
        func disc(_ x: Double, _ y: Double, _ r: Double) -> CGPath { CGPath(ellipseIn: CGRect(x: across(x) - r, y: y - r, width: r * 2, height: r * 2), transform: nil) }
        func wedge(_ points: [(Double, Double)]) -> CGPath {
            let path = CGMutablePath()
            path.addLines(between: points.map { CGPoint(x: across($0.0), y: $0.1) })
            path.closeSubpath()
            return path
        }
        switch stands.count {
        case 1:
            return [(disc(1040, tops[0] + 40, 210), .dots(white, ink, 52)), (wedge([(-40, floor - 420), (430, ground), (-40, ground)]), .flat(free[0])),
                    (disc(1050, min(floor, ground - 170), 170), .flat(free[1]))]
        case 2:
            // One looks out over the shorter glass, where there is most room, and stays clear of what hangs on its rim.
            let short = tops[0] > tops[1] ? 0 : 1, x = across(stands[short].x)
            return [(disc(x + (x > 540 ? 90 : -90), tops[short] - 200, 190), .dots(white, ink, 44)),
                    (disc(20, min(floor, ground - 170), 170), .flat(free[0])), (wedge([(1100, ground - 390), (1100, ground), (820, ground)]), .flat(free[1]))]
        case 3:
            let y = stands[0].place.foot - stands[0].place.height * 0.6
            return [(disc(10, y, 180), .dots(white, ink, 44)), (wedge([(1100, y - 190), (1100, y + 170), (850, y + 170)]), .flat(free[0]))]
        default: return []
        }
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ForEach(print.marks, id: \.drink) { scene.name($0, face, inset: 6) }
    }

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.fill(pen.page, "#FCE4E0")
        pen.fill(Path(ellipseIn: CGRect(x: 13, y: 20, width: 52, height: 52)), "#3D5AF1")
        pen.fill(Path { path in
            path.move(to: .zero)
            for i in 0...6 { path.addLine(to: CGPoint(x: CGFloat(i) * 13, y: i % 2 == 0 ? 14 : 22)) }
            path.addLine(to: CGPoint(x: 78, y: 0))
        }, "#FFC93C")
        for (x, y) in [(8.0, 34.0), (69, 30), (6, 78), (71, 74)] as [(CGFloat, CGFloat)] {
            pen.stroke(Path { $0.move(to: CGPoint(x: x - 3, y: y - 5)); $0.addLine(to: CGPoint(x: x + 2, y: y - 2)); $0.addLine(to: CGPoint(x: x - 2, y: y + 2)); $0.addLine(to: CGPoint(x: x + 3, y: y + 5)) }, "#14121A", 1.8)
        }
        pen.glass(39, 34, 2, "#F6E27A", line: "#14121A", 1.4)
        pen.fill(Path(CGRect(x: 24, y: 66, width: 30, height: 4)), "#FF5A4E")
        pen.fill(Path(CGRect(x: 27, y: 70, width: 24, height: 10)), "#FFFDF8")
        for i in 0..<4 { pen.fill(Path(CGRect(x: 27 + CGFloat(i) * 7, y: 70, width: 3, height: 10)), "#14121A") }
        pen.line(26, 87, 52, 87, "#14121A", 3)
    }
}
