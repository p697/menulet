import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 蜡笔. Pressed hard, over the edge, and the paper still shows through: a big scribble of colour for every drink, the glass
// coloured in on the bare paper it leaves, a thick dark line around it, and small drawings wherever there is room left.

enum CrayonSheet: PictureSheet {
    static let ground = RGB(hex: "#FBF6EA"), night = false
    nonisolated private static let ink = RGB(hex: "#26242E"), face = MenuFace(han: .init("LXGWMarkerGothic-Regular"), latin: .init("ChalkboardSE-Bold"))
    /// For the scribbles and the small drawings: softer than the drinks, so the drinks stay in front.
    nonisolated private static let patches = ["#58B7F2", "#FF8DB8", "#6FCB74", "#FFCB2E", "#B596EA", "#FF8763", "#45CDC1"].map { RGB(hex: $0) }

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let size = face.size(fitting: credit.title, width: 392, most: 68 * credit.scale, least: 28 * credit.scale)
        let tall = face.extent(of: credit.title, size: size, width: 392).height
        let line = credit.subtitle.isEmpty ? 0 : face.extent(of: credit.subtitle, size: 15, width: 392).height
        // Chinese letters keep a little air to their left; without it the title and the line under it start on one edge.
        let aside = credit.title.unicodeScalars.first?.properties.isIdeographic == true ? size * 0.07 : 0
        return PictureHeading(height: 18 + tall + max(8, line), usual: 98, view: AnyView(
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size))
                    .foregroundStyle(stick.map { AnyShapeStyle(ImagePaint(image: Image(decorative: $0, scale: 150 / size))) } ?? AnyShapeStyle(ink.color)).offset(x: -aside)
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(face.font(for: credit.subtitle, size: 15)) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(ink.color)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 24).padding(.top, 18)
        ))
    }

    /// The ink of the title: dark wax with a few bare spots.
    private static let stick = PigmentCrayon.swatch(ink, side: 384)

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        let table = CrayonTable(drinks, cups, face, from: shape.head * 1080 + 46, to: (shape.height - shape.tail) * 1080 - 4, crowd: shape.crowd, mirrored: shape.mirrored)
        let places = table.places
        let marks = shape.nameless ? [] : places.map { MenuPigments.mark($0.drink, x: $0.x, y: $0.foot + 14 + table.name / 2, width: $0.cell - 12, height: table.name, type: table.type, color: ink) }
        guard !shape.bare else { return MenuPrint(marks: marks, plates: places.map { $0.plate(cups[$0.drink]) }) }
        /// In a month everything about a glass goes by its own drink, and the colours are picked in the order of the evenings.
        func lot(_ i: Int) -> Int { shape.crowd ? drinks[places[i].drink].seed : i }
        let seats = shape.crowd ? MenuPigments.Crowd.seats(drinks.count) : [], turns = shape.crowd ? places.indices.sorted { seats[places[$0].drink] < seats[places[$1].drink] } : Array(places.indices)
        var crayon = PigmentCrayon(width: shape.width, tall: shape.height)
        let studies = places.enumerated().map { i, place in
            // None stands quite straight, and those at the sides lean inwards, away from the edge.
            let cup = cups[place.drink], lean = [2.4, 1.8, 2.2, 1.6, 2.6, 2][lot(i) % 6]
            return CrayonStudy(.init(image: cup.image, picture: place.picture(cup), body: place.body, color: ink, degrees: place.x < 500 ? lean : -lean, plate: drinks[place.drink].plate))
        }
        crayon.keep(studies.compactMap(\.self), air: 5)

        var left = Array(patches.indices), room = CrayonRoom(tall: shape.height * 1080, from: shape.head * 1080 + 24)
        // Behind four rows and more a scribble for every glass would be a tangle: a few large ones stand still behind them all.
        let shared = shape.crowd && MenuPigments.Crowd.rows(drinks.count) > 3, sky = (from: shape.head * 1080 + 24, to: (shape.height - shape.tail) * 1080 - 40)
        if shared {
            for (k, at) in [(0.22, 0.17), (0.75, 0.15), (0.49, 0.50), (0.19, 0.83), (0.80, 0.81)].enumerated() {
                let half = CGSize(width: k == 2 ? 236 : 204, height: (sky.to - sky.from) * (k == 2 ? 0.17 : 0.155))
                let scribble = CrayonScribble(middle: .init(at.0 * 1080, sky.from + (sky.to - sky.from) * at.1), half: half)
                scribble.lay([1, 5, 0, 4, 1][k], patches[(shape.seed + k * 3) % patches.count], thick: 30, on: &crayon)
            }
        }
        for i in turns {
            let place = places[i]
            if shared { room.take(place.body.insetBy(dx: -8, dy: -8), round: false); continue }
            // The colour furthest from the drink's own, and every one of them once before any comes back.
            let chief = studies[i]?.chief ?? [], own = (chief.isEmpty ? [MenuPigments.voice(drinks[place.drink])] : chief).map(\.lab)
            func apart(_ k: Int) -> Double { own.map { far(patches[k].lab, $0) }.min() ?? 0 }
            let pick = left.max { apart($0) < apart($1) } ?? 0
            left.removeAll { $0 == pick }
            if left.isEmpty { left = Array(patches.indices) }
            let tallest = places.filter { $0.row == place.row }.map(\.height).max() ?? place.height
            // Whole on the page, off the name under it and, in a month's crowd, off the title too.
            let high = min(max(place.height, tallest * 0.9) + 10 + table.air * 0.8, shape.crowd ? place.foot - 26 - shape.head * 1080 : .infinity)
            let half = CGSize(width: min(place.cell * 0.49, high * 0.7, place.x - 34, 1046 - place.x), height: high / 2)
            let scribble = CrayonScribble(middle: .init(place.x, place.foot - 16 - high / 2), half: half)
            scribble.lay(lot(i), patches[pick], thick: shape.crowd ? max(13, min(24, half.height * 0.17)) : 27, on: &crayon)
            room.take(CGRect(x: scribble.middle.x - half.width, y: scribble.middle.y - half.height, width: half.width * 2, height: high).insetBy(dx: -14, dy: -10), round: true)
            room.take(place.body.insetBy(dx: -8, dy: -8), round: false)
            guard !shape.nameless else { continue }
            let wide = min(place.cell, face.extent(of: drinks[place.drink].name, size: table.type).width + 16)
            room.take(CGRect(x: place.x - wide / 2 - 38, y: place.foot, width: wide + 76, height: table.name + 40), round: false)
        }
        for (i, study) in studies.enumerated() { if let study { crayon.draw(study, ink: ink, bold: (shape.crowd ? 4 : 9) + (shape.crowd ? 14 : 9) * min(1, places[i].height / 1000), seed: 40 + lot(i)) } }
        var dice = PigmentDice(91)
        for k in 0..<7 {
            guard let (at, size) = room.next(most: shape.crowd ? 38 : 54, least: shape.crowd ? 22 : 28) else { break }
            let doodle = CrayonDoodle.allCases[(k * 3 + (shape.crowd ? 0 : drinks.count)) % CrayonDoodle.allCases.count]
            doodle.lay(at, size, patches[(k * 3 + 1) % patches.count], patches[(k * 3 + 4) % patches.count], &dice, on: &crayon)
        }
        return MenuPrint(sheet: crayon.finish(), marks: marks, plates: places.map { $0.plate(cups[$0.drink]) })
    }

    nonisolated private static func far(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { let d = a - b; return d.x * d.x * 0.1 + d.y * d.y + d.z * d.z }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ForEach(print.marks, id: \.drink) { scene.name($0, face) }
    }

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.fill(pen.page, "#FBF6EA")
        pen.stroke(zigzag([(8, 34), (34, 12), (10, 52), (56, 14), (10, 72), (70, 22), (14, 88), (72, 42), (34, 90), (72, 62), (56, 88)]), "#FF8DB8", 7)
        pen.fill(pen.bowl(39, 28, 3.1), "#FBF6EA")
        pen.fill(Path(ellipseIn: CGRect(x: 25, y: 74, width: 28, height: 8)), "#FBF6EA")
        pen.stroke(zigzag([(22, 34), (30, 40), (30, 34), (37, 48), (38, 34), (44, 47), (46, 34), (50, 41), (54, 34)]), "#FFBE1C", 5)
        pen.stroke(pen.bowl(39, 28, 3.1), "#26242E", 3)
        pen.line(39, 52, 39, 76, "#26242E", 3)
        pen.stroke(Path(ellipseIn: CGRect(x: 25, y: 74, width: 28, height: 8)), "#26242E", 3)
    }

    private static func zigzag(_ points: [(Double, Double)]) -> Path { Path { $0.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }) } }
}

/// Where everything stands: as large as the page allows, each glass with as much of its row as its own width asks for.
private struct CrayonTable {
    var places: [MenuPigments.Place] = []
    /// The size of the names, and the room one takes.
    var type = 0.0, name = 0.0
    /// The paper left over above every row, for the scribbles to run up into.
    var air = 0.0

    init(_ drinks: [PrintDrink], _ cups: [CupCutout], _ face: MenuFace, from top: Double, to bottom: Double, crowd: Bool, mirrored: Bool) {
        if crowd { gather(drinks, cups, from: top, to: bottom, mirrored: mirrored); return }
        let heights = zip(drinks, cups).map { drink, cup -> Double in MenuPigments.stature(drink.glass) / cup.body }
        let widths = zip(heights, cups).map { tall, cup -> Double in tall * cup.aspect }
        var start = 0
        let rows = MenuPigments.Rows.shape(drinks.count).map { count -> Range<Int> in defer { start += count }; return start..<(start + count) }
        let across = 1036.0, gap = [200.0, 80, 40][max(0, min(2, drinks.count - 1))]
        let highest = rows.map { row -> Double in heights[row].max() ?? 1 }
        var scale = rows.map { row -> Double in (across - gap * Double(row.count)) / widths[row].reduce(0, +) }.min() ?? 1
        // A long name takes room from its neighbours. One line each while they stay large enough to read, two when they do not.
        let long = drinks.map { Double(face.extent(of: $0.name, size: 54).width) / 54 }, most = [84.0, 70, 58][max(0, min(2, drinks.count - 1))]
        func shares(_ row: Range<Int>, _ type: Double, _ part: Double) -> [Double] { row.map { max(widths[$0] * scale + 18, long[$0] * part * type + 56) } }
        let one = stride(from: most, through: 40, by: -1).map { ($0, 1.0) }, two = stride(from: 46.0, through: 28, by: -1).map { ($0, 0.62) }
        let (size, part) = (one + two).first { size, part in rows.allSatisfy { shares($0, size, part).reduce(0, +) <= across } } ?? (28, 0.62)
        type = size
        name = type * (part < 1 ? 2.45 : 1.25)
        let caption = name + 56, band = bottom + 26 - top - caption * Double(rows.count)
        scale = min(scale, band / highest.reduce(0, +))
        air = max(0, band - highest.reduce(0, +) * scale) / (Double(rows.count) + 0.4)
        var y = top
        for (r, row) in rows.enumerated() {
            y += air
            let foot = y + highest[r] * scale
            var x = (1080 - across) / 2
            let own = shares(row, type, part), spare = (across - own.reduce(0, +)) / Double(row.count)
            for (c, i) in row.enumerated() {
                let cell = own[c] + spare
                places.append(.init(drink: i, row: r, column: c, count: row.count, x: mirrored ? 1080 - x - cell / 2 : x + cell / 2, foot: foot,
                                    width: widths[i] * scale, height: heights[i] * scale, cell: cell))
                x += cell
            }
            y = foot + caption
        }
    }
}

extension CrayonTable {
    /// The same for a month with more than a page of drinks.
    private mutating func gather(_ drinks: [PrintDrink], _ cups: [CupCutout], from top: Double, to bottom: Double, mirrored: Bool) {
        let named = drinks.count <= MenuPigments.Crowd.named
        var rows = MenuPigments.Rows(top: top, bottom: bottom + (named ? 10 : -14), sides: [(30, 1050)], caption: 0, fill: 0.86, crowd: true)
        rows.loose = true
        type = 40
        name = named ? type * (rows.wraps(drinks, type: type, margin: 14) ? 2.45 : 1.25) : 0
        rows.caption = named ? name + 26 : 20
        places = rows.stand(drinks, cups, mirrored: mirrored)
        air = 24
    }
}

/// The empty paper that is left, and the largest round piece of it.
private struct CrayonRoom {
    private static let cell = 15.0, across = Int(1080 / cell)
    private var free: [Bool]

    init(tall: Double, from top: Double) {
        let high = Int(tall / Self.cell)
        free = (0..<(high * Self.across)).map { k in
            let x = k % Self.across, y = k / Self.across
            return x > 0 && x < Self.across - 1 && y < high && Double(y) * Self.cell > top
        }
    }
    mutating func take(_ box: CGRect, round: Bool) {
        for k in free.indices {
            let u = (Double(k % Self.across) + 0.5) * Self.cell - box.midX, v = (Double(k / Self.across) + 0.5) * Self.cell - box.midY
            let p = abs(u) / (box.width / 2), q = abs(v) / (box.height / 2)
            if round ? p * p * p + q * q * q < 1.15 : p < 1 && q < 1 { free[k] = false }
        }
    }
    /// The middle of it, and how far it reaches; taken as soon as it is found.
    mutating func next(most: Double, least: Double) -> (PigmentCrayon.Spot, Double)? {
        let w = Self.across, h = free.count / w
        var far = free.map { $0 ? 999.0 : 0 }
        for k in far.indices {
            let x = k % w
            if x == 0 || x == w - 1 || k < w || k >= w * (h - 1) { far[k] = min(far[k], 1); continue }
            far[k] = min(far[k], far[k - 1] + 1, far[k - w] + 1, far[k - w - 1] + 1.4, far[k - w + 1] + 1.4)
        }
        for k in far.indices.reversed() where k < w * (h - 1) && k % w > 0 && k % w < w - 1 {
            far[k] = min(far[k], far[k + 1] + 1, far[k + w] + 1, far[k + w + 1] + 1.4, far[k + w - 1] + 1.4)
        }
        guard let k = far.indices.max(by: { min(far[$0], 7) < min(far[$1], 7) }) else { return nil }
        let size = min(most, far[k] * Self.cell * 0.76), at = PigmentCrayon.Spot((Double(k % w) + 0.5) * Self.cell, (Double(k / w) + 0.5) * Self.cell)
        guard size >= least else { return nil }
        let block = size + 120
        take(CGRect(x: at.x - block, y: at.y - block, width: block * 2, height: block * 2), round: true)
        return (at, size)
    }
}

/// What a hand draws while it thinks about the next glass.
private enum CrayonDoodle: CaseIterable {
    case star, squiggle, heart, sun, swirl, flower, drop, spark, slice, bolt

    func lay(_ at: PigmentCrayon.Spot, _ size: Double, _ color: RGB, _ other: RGB, _ dice: inout PigmentDice, on crayon: inout PigmentCrayon) {
        typealias Spot = PigmentCrayon.Spot
        let turn = (dice.next() - 0.5) * 0.6, thick = 6 + size * 0.13
        func place(_ p: Spot) -> Spot { at + Spot(p.x * cos(turn) - p.y * sin(turn), p.x * sin(turn) + p.y * cos(turn)) * size }
        func line(_ path: [Spot], _ color: RGB, _ thick: Double) {
            crayon.stroke(PigmentCrayon.shaky(path.map(place), size * 0.03, &dice), width: thick, color, press: 0.86, clear: true)
        }
        func way(_ t: Double) -> Spot { Spot(cos(t), sin(t)) }
        func round(_ from: Double, _ to: Double, _ r: (Double) -> Double) -> [Spot] { stride(from: from, through: to, by: 0.12).map { way($0) * r($0) } }
        switch self {
        case .star: line((0...5).map { k in let t = (Double(k) * 0.8 - 0.5) * .pi; return way(t) }, color, thick)
        case .squiggle: line(stride(from: 0, through: 8 * .pi, by: 0.25).map { Spot(-1 + $0 / (4 * .pi) + cos($0) * 0.2, sin($0) * 0.42) * 0.82 }, color, thick)
        case .heart:
            let edge = stride(from: 0, through: 2 * .pi + 0.2, by: 0.16).map { t -> Spot in
                let dip: Double = 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)
                return Spot(pow(sin(t), 3), dip / -16) * 0.92
            }
            line(edge, color, thick)
            line(edge.map { $0 * 0.52 }, color, thick * 1.5)
        case .sun:
            line(round(0, 6 * .pi) { 0.5 * (1 - $0 / (6.6 * .pi)) }, color, thick * 1.1)
            for k in 0..<9 { let ray = way(Double(k) / 9 * 2 * .pi); line([ray * 0.72, ray * 1.04], color, thick) }
        case .swirl: line(round(0, 5.4 * .pi) { 0.95 - $0 / (6 * .pi) }, color, thick)
        case .flower:
            line(round(0, 2 * .pi + 0.1) { 0.68 + 0.30 * cos(5 * $0) }, color, thick)
            line(round(0, 4 * .pi) { 0.16 - $0 * 0.008 }, other, thick)
        case .drop: line(stride(from: 0, through: 2 * .pi + 0.1, by: 0.16).map { Spot(0.62 * sin($0) * sin($0 / 2), -0.95 * cos($0)) }, color, thick)
        case .spark: for k in 0..<4 { let ray = way(Double(k) / 4 * .pi) * (k % 2 == 0 ? 0.95 : 0.55); line([ray, -ray], color, thick) }
        case .slice:
            line(round(0, .pi) { _ in 0.98 } + [way(.pi), way(0)], color, thick)
            for t in [0.25, 0.5, 0.75] { line([way(t * .pi) * 0.12, way(t * .pi) * 0.74], other, thick * 0.8) }
        case .bolt: line([Spot(-1, 0.3), Spot(-0.6, -0.35), Spot(-0.2, 0.35), Spot(0.2, -0.35), Spot(0.6, 0.35), Spot(1, -0.3)], color, thick)
        }
    }
}

/// The patch of colour behind a glass, scribbled a different way for each.
private struct CrayonScribble {
    typealias Spot = PigmentCrayon.Spot
    let middle: Spot, half: CGSize

    func lay(_ i: Int, _ color: RGB, thick: Double, on crayon: inout PigmentCrayon) {
        var dice = PigmentDice(700 + i)
        let paths: [[Spot]] = switch i % 6 {
        case 0: zigzag(-38, gap: thick * 26 / 27, &dice)
        case 1: [spiral(gap: thick * 34 / 27)]
        case 2: coils(&dice)
        case 3: [burst(&dice)]
        case 4: waves(&dice)
        default: zigzag(28, gap: thick * 40 / 27, &dice) + zigzag(-62, gap: thick * 40 / 27, &dice)
        }
        for path in paths { crayon.stroke(PigmentCrayon.shaky(path, 3, &dice), width: thick, color, press: 0.88, clear: true) }
    }

    private func zigzag(_ degrees: Double, gap: Double, _ dice: inout PigmentDice) -> [[Spot]] {
        let box = CGRect(x: middle.x - half.width, y: middle.y - half.height, width: half.width * 2, height: half.height * 2)
        return PigmentCrayon.hatch(in: box, degrees: degrees, gap: gap, over: 34, dice: &dice) { spot in
            let u = abs(spot.x - middle.x) / half.width, v = abs(spot.y - middle.y) / half.height
            return u * u * u + v * v * v < 0.86
        }
    }
    private func spiral(gap: Double) -> [Spot] {
        let turns = min(half.width, half.height) / gap
        return stride(from: 0, through: turns * 2 * .pi, by: 0.12).map { t in
            let r = 1 - t / (turns * 2 * .pi)
            return middle + Spot(cos(t - 2) * half.width, sin(t - 2) * half.height) * r
        }
    }
    private func coils(_ dice: inout PigmentDice) -> [[Spot]] {
        let r = min(54, half.width * 0.3), rows = max(1, Int(((half.height * 2 - r) / (r * 1.8)).rounded()))
        return (0..<rows).map { row in
            let y = middle.y - half.height + r + (half.height * 2 - 2 * r) * Double(row) / Double(max(1, rows - 1))
            let wide = half.width - r - dice.next() * 26, way = row % 2 == 0 ? 1.0 : -1
            return stride(from: 0, through: wide * 2 / r * 2 * .pi, by: 0.24).map { t in Spot(middle.x + way * (-wide + t / (2 * .pi) * r) + cos(t) * r * 0.8, y + sin(t) * r) }
        }
    }
    private func burst(_ dice: inout PigmentDice) -> [Spot] {
        let rays = Int(2 * .pi * (half.width + half.height) / 2 / 42)
        return (0...(rays * 2)).map { k in
            let t = Double(k) / Double(rays * 2) * 2 * .pi, r = k % 2 == 0 ? 0.24 : 0.88 + dice.next() * 0.2
            return middle + Spot(cos(t) * half.width, sin(t) * half.height) * r
        }
    }
    private func waves(_ dice: inout PigmentDice) -> [[Spot]] {
        let rows = Int(half.height * 2 / 36)
        return (0..<rows).map { row in
            let y = middle.y - half.height + 14 + 36 * Double(row), v = (y - middle.y) / half.height
            let wide = half.width * (0.80 + 0.2 * (1 - v * v)) - dice.next() * 22
            return stride(from: -wide, through: wide, by: 8).map { Spot(middle.x + $0, y + sin($0 / 22 + Double(row) * 0.6) * 11) }
        }
    }
}
