import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 夜场. The end of the evening: the drinks stand together on the counter for one photograph, tall ones at the back, with the
// last lamp behind them. Their names are its caption, row for row as they stand.

enum NightSheet: PictureSheet {
    static let ground = RGB(hex: "#081A16"), night = true
    nonisolated private static let ivory = RGB(hex: "#F6EBD2"), gold = RGB(hex: "#DDBF85")
    nonisolated private static let face = MenuFace(han: .init("LXGWWenKaiGB-Medium"), latin: .init("HoeflerText-Regular", 1.04))
    nonisolated private static let slanted = MenuFace(han: .init("LXGWWenKaiGB-Regular"), latin: .init("HoeflerText-Italic", 1.04))
    /// One point of a page 440 wide, and the width its words keep to.
    nonisolated private static let point = 1080 / 440.0, measure = 392.0

    // MARK: Words

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        // Chinese is set a little apart, which its measured width does not know.
        let apart = credit.title.unicodeScalars.contains(where: \.properties.isIdeographic) ? 0.07 : 0
        let size = face.size(fitting: credit.title, width: measure / (1 + apart), most: 50 * credit.scale, least: 30 * credit.scale), room = measure / (1 + apart)
        let small = slanted.size(fitting: credit.subtitle, width: measure, most: 18 * credit.scale, least: 14.5 * credit.scale)
        // Latin letters come without the air that Chinese brings over its lines.
        let tall = face.extent(of: credit.title, size: size, width: room).height, air: CGFloat = credit.title.unicodeScalars.allSatisfy { $0.value < 0x250 } ? 26 : 16
        let line = credit.subtitle.isEmpty ? 0 : slanted.extent(of: credit.subtitle, size: small, width: measure).height + 3
        return PictureHeading(height: (air + tall + line + 11).rounded(.up), usual: 112, view: AnyView(
            VStack(spacing: 3) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size)).tracking(size * apart).padding(.leading, size * apart)
                    .foregroundStyle(ivory.color)
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(slanted.font(for: credit.subtitle, size: small)).foregroundStyle(gold.color) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.center)
            .frame(width: measure + 8)
            .padding(.top, air)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        ))
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        let echo = slantedSize(scene, print), rows = Set(print.marks.map { $0.center.y - $0.size.height / 2 }).sorted()
        return ZStack(alignment: .topLeading) {
            // Without a title there is nothing to rule off above the first names.
            ForEach(rows.dropFirst(scene.heading == nil ? 1 : 0), id: \.self) { y in
                gold.color.opacity(0.42).frame(width: measure, height: 0.7).position(x: 220, y: y * 440 - 3)
            }
            // And upright ones between two names in a row, which would read on from one to the next.
            ForEach(rows, id: \.self) { y in
                let row = print.marks.filter { $0.center.y - $0.size.height / 2 == y }.sorted { $0.center.x < $1.center.x }
                ForEach(row.dropFirst(), id: \.drink) { mark in
                    gold.color.opacity(0.42).frame(width: 0.7, height: mark.size.height * 440 * 0.56)
                        .position(x: (mark.center.x - mark.size.width / 2) * 440 - 4, y: mark.center.y * 440)
                }
            }
            ForEach(print.marks, id: \.drink) { mark in
                let entry = scene.entries[mark.drink], size = mark.type * 440
                VStack(spacing: 1) {
                    scene.title(entry, size: size, font: face.font(for: entry.name, size: size * scene.type.scale), alignment: .center).foregroundStyle(ivory.color)
                        .frame(minHeight: size * 1.2)
                    if let echo, let english = entry.english {
                        Text(verbatim: english).font(slanted.font(for: english, size: echo)).foregroundStyle(gold.color).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .frame(width: mark.size.width * 440, height: mark.size.height * 440)
                .position(x: mark.center.x * 440, y: mark.center.y * 440)
            }
        }
    }

    /// The original names share one size, or all stay away where the captions have no room for them.
    private static func slantedSize(_ scene: MenuCompositionScene, _ print: MenuPrint) -> CGFloat? {
        guard let first = print.marks.first else { return nil }
        let type = first.type * 440, size = max(13, type * 0.66)
        return first.size.height * 440 > type * 1.2 + size * 1.1 ? size : nil
    }

    // MARK: The photograph

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        let n = drinks.count, tall = shape.height * 1080
        let rows = shape.crowd ? ranks(drinks.count) : lineup(drinks), first = max(shape.head * 1080 + 7, 40)
        let caption = shape.nameless ? (marks: [], foot: first - 20) : captions(drinks, rows, top: first, mirrored: shape.mirrored)
        let seats = shape.crowd ? crowd(drinks, cups, top: caption.foot + 44, foot: tall - 88, mirrored: shape.mirrored)
            : seats(drinks, cups, rows, top: caption.foot + (n > 6 ? 34 : 44), foot: tall - 88, mirrored: shape.mirrored)
        let plates = seats.sorted { $0.place.drink < $1.place.drink }.map { $0.place.plate(cups[$0.place.drink]) }
        guard let far = seats.first, let easel = shape.easel else { return MenuPrint(sheet: nil, marks: caption.marks, plates: plates) }
        let crown: Double = seats.map { $0.place.foot - $0.place.height }.min() ?? caption.foot, edge: Double = far.place.foot - far.scale * 0.1
        // The arc rises over the tallest of them, but never into the names.
        let radius = min(500, max(390, (edge - crown) * 1.04)), summit = max(caption.foot + 16, min(crown - 14, edge - radius * 1.2))
        let room = NightRoom(ground: ground, edge: edge, crown: summit, radius: radius, lamp: edge - (edge - crown) * 0.42, glasses: seats.map { seat in
            let drink = drinks[seat.place.drink], cup = cups[seat.place.drink], light = 1 - (shape.crowd ? 0.07 : 0.1) * Double(seat.depth)
            return .init(image: drink.plate.flatMap { NightRoom.lit($0, crushed: drink.ice == .crushed, solid: [Glassware.teacup, .julep, .copperMug, .tiki].contains(drink.glass), light: light) } ?? cup.image, outline: cup.image,
                         picture: seat.place.picture(cup), body: seat.place.body, color: MenuPigments.voice(drink), light: light)
        })
        return MenuPrint(sheet: room.paint(on: easel), marks: caption.marks, plates: plates)
    }

    /// A month fills the counter from the back wall to its edge, row after row, each looking over the shoulders of the next.
    nonisolated private static func crowd(_ drinks: [PrintDrink], _ cups: [CupCutout], top: Double, foot: Double, mirrored: Bool) -> [Seat] {
        var rows = MenuPigments.Rows(top: top, bottom: foot, sides: [(28, 1052)], caption: 0, fill: 1.06, crowd: true)
        rows.lap = 0.46
        let places = rows.stand(drinks, cups, mirrored: mirrored), last = places.map(\.row).max() ?? 0
        return places.map { Seat(place: $0, depth: last - $0.row, scale: 300) }.sorted { $0.place.foot < $1.place.foot }
    }
    nonisolated private static func ranks(_ n: Int) -> [[Int]] {
        var start = 0
        return MenuPigments.Crowd.shape(n).map { count in defer { start += count }; return Array(start..<(start + count)) }
    }

    /// Who stands in which row, the back one first. The tall ones go to the back; otherwise everyone keeps the menu's order.
    nonisolated private static func lineup(_ drinks: [PrintDrink]) -> [[Int]] {
        guard drinks.count > 3 else { return [Array(drinks.indices)] }
        let tall = drinks.map { MenuPigments.stature($0.glass) }, order = drinks.indices.sorted { tall[$0] == tall[$1] ? $0 < $1 : tall[$0] > tall[$1] }
        var start = 0
        return MenuPigments.Rows.shape(drinks.count).map { count in
            defer { start += count }
            return order[start..<min(order.count, start + count)].sorted()
        }
    }

    /// One line of names for every row of glasses, each name in the same place in its line as the glass in its row.
    nonisolated private static func captions(_ drinks: [PrintDrink], _ rows: [[Int]], top: Double, mirrored: Bool) -> (marks: [MenuPrint.Mark], foot: Double) {
        let n = drinks.count, sizes: [Double] = [34, 28, 23, 24, 20.5, 20.5], type: Double = n > 0 && n <= sizes.count ? sizes[n - 1] : 18.5, least: Double = max(16, type * 0.78)
        // Names that are the original ones already need no second line for them.
        let plain = drinks.allSatisfy { $0.name.unicodeScalars.allSatisfy { $0.value < 0x250 || (0x2000...0x20CF).contains($0.value) } }
        let echo: Double = plain ? 0 : max(13, type * 0.66) * 1.22, pad: Double = n > 6 ? 10 : 13
        var y = top, marks: [MenuPrint.Mark] = []
        for row in rows {
            let ems = row.map { Double(face.extent(of: drinks[$0].name, size: 100).width) / 100 }, count = Double(row.count)
            let cell: Double = measure / count, longest: Double = ems.max() ?? 1, sum: Double = ems.reduce(0, +)
            // Even places while the longest name fits its own; then each as wide as its name needs, a little smaller if it must be;
            // and only then two lines.
            var size = type, wides = ems.map { _ in cell }
            if longest * type > cell - 14 {
                size = min(type, (measure - 22 * count) / sum)
                if size >= least { wides = ems.map { $0 * size + (measure - sum * size) / count } } else { size = max(least, min(type, (cell - 14) / longest)) }
            }
            let wraps = longest * size > (wides.max() ?? cell) - 8, high: Double = (size * (wraps ? 2.36 : 1.26) + echo + pad) * point
            var along = 24.0
            for (drink, wide) in zip(row, wides) {
                let x: Double = (along + wide / 2) * point
                marks.append(MenuPigments.mark(drink, x: mirrored ? 1080 - x : x, y: y + high / 2, width: (wide - 8) * point, height: high - 6, type: size * point, color: ivory))
                along += wide
            }
            y += high
        }
        return (marks, y)
    }

    private struct Seat { let place: MenuPigments.Place, depth: Int, scale: Double }

    /// From the back to the front, all on one scale but for what distance takes off it.
    nonisolated private static func seats(_ drinks: [PrintDrink], _ cups: [CupCutout], _ rows: [[Int]], top: Double, foot: Double, mirrored: Bool) -> [Seat] {
        let sizes = zip(drinks, cups).map { drink, cup -> CGSize in
            let tall = MenuPigments.stature(drink.glass) / cup.body
            return CGSize(width: tall * cup.aspect, height: tall)
        }
        let n = drinks.count, last = rows.count - 1, room = foot - top
        func near(_ depth: Int) -> Double { pow(0.94, Double(depth)) }
        /// Two or three stand in one line, some of them half a step back.
        func back(_ i: Int) -> Double {
            switch n {
            case 2: return i == (sizes[0].height >= sizes[1].height ? 0 : 1) ? 0.13 : 0
            case 3: return (i == 1) == (sizes[1].height > min(sizes[0].height, sizes[2].height) * 0.85) ? 0.24 : 0
            default: return 0
            }
        }
        // A row is raised until it looks over the shoulders of the one before it.
        var lift = 0.0
        for r in 0..<last {
            let low = rows[r].map { MenuPigments.stature(drinks[$0].glass) }.min() ?? 1, high = rows[r + 1].map { MenuPigments.stature(drinks[$0].glass) }.max() ?? 1
            lift = max(lift, high * near(last - r - 1) - low * near(last - r) * (last > 1 ? 0.74 : 0.6))
        }
        lift = min(0.52, max(0.28, lift))
        func height(_ lift: Double) -> Double {
            var most = 0.0
            for (r, row) in rows.enumerated() {
                let raised: Double = lift * Double(last - r)
                for i in row { most = max(most, back(i) + raised + near(last - r) * sizes[i].height) }
            }
            return most
        }
        // Rows of the same length stand in each other's gaps.
        let staggered = rows.indices.map { r -> Bool in (r > 0 && rows[r - 1].count == rows[r].count) || (r < last && rows[r + 1].count == rows[r].count) }
        let lap = n == 3 ? 0.84 : n == 2 ? 0.97 : 0.92
        let spans = rows.indices.map { r -> Double in
            let count = rows[r].count
            if count == 1 { return 800 }
            return staggered[r] ? (count == 2 ? 880 : 920) : count == 2 && last > 0 ? 880 : 1016
        }
        var scale = min(1050, room / height(lift))
        for (r, row) in rows.enumerated() {
            let wide: Double = row.reduce(0) { $0 + sizes[$1].width } * near(last - r)
            scale = min(scale, spans[r] / (row.count > 2 || last == 0 ? wide * lap : wide))
        }
        while lift > 0, lift < 0.56, height(lift + 0.02) * scale < room { lift += 0.02 }
        // A lower group stands a little further into the room.
        let floor = foot - min(60, (room - height(lift) * scale) * 0.4)
        return rows.enumerated().flatMap { r, row -> [Seat] in
            let depth = last - r, size = scale * near(depth), widths = row.map { sizes[$0].width * size }, sum = widths.reduce(0, +)
            // Two between rows of three look through their gaps.
            let span = row.count == 1 ? sum : row.count == 2 && last > 1 ? sum / 2 + max(350, sum * 0.52) : min(spans[r], sum * (last > 1 ? 1.3 : 1.12)), gap = row.count > 1 ? (span - sum) / Double(row.count - 1) : 0
            let step: Double = min((1040 - span) / 2, span / Double(row.count) * (row.count == 2 ? 0.16 : 0.22)), aside: Double = !staggered[r] ? 0 : depth % 2 == 0 ? -step : step
            var x = 540 - span / 2 + aside
            return row.enumerated().map { column, i -> Seat in
                let along = x + widths[column] / 2
                x += widths[column] + gap
                let raised: Double = (lift * Double(depth) + back(i)) * scale
                let place = MenuPigments.Place(drink: i, row: r, column: column, count: row.count, x: mirrored ? 1080 - along : along, foot: floor - raised, width: widths[column], height: sizes[i].height * size,
                                               cell: span / Double(row.count))
                return Seat(place: place, depth: depth, scale: size)
            }
        }
        .sorted { $0.place.foot < $1.place.foot }
    }

    // MARK: Before the paint

    static func backdrop(_ height: CGFloat) -> some View {
        ZStack {
            LinearGradient(stops: [.init(color: Color(hex: "#081F19"), location: 0), .init(color: Color(hex: "#0C2A22"), location: 0.6), .init(color: ground.color, location: 1)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hex: "#8A6A34").opacity(0.5), .clear], center: UnitPoint(x: 0.5, y: 0.62), startRadius: 0, endRadius: 230)
        }
    }

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.context.fill(pen.page, with: .linearGradient(Gradient(colors: ["#0A2A22", "#0C2A22", "#061410"].map { Color(hex: $0) }), startPoint: .zero, endPoint: CGPoint(x: 0, y: 100)))
        pen.context.fill(pen.page, with: .radialGradient(Gradient(colors: [Color(hex: "#C08A3C").opacity(0.55), .clear]), center: CGPoint(x: 39, y: 58), startRadius: 0, endRadius: 40))
        pen.stroke(Path { $0.addArc(center: CGPoint(x: 39, y: 60), radius: 31, startAngle: .degrees(158), endAngle: .degrees(22), clockwise: false) }, "#DDBF85", 0.8)
        for y in [10.0, 17] as [CGFloat] { pen.line(24, y, 54, y, y == 10 ? "#F6EBD2" : "#DDBF85", y == 10 ? 2.6 : 1) }
        pen.fill(Path(CGRect(x: 0, y: 72, width: 78, height: 28)), "#061410", 0.75)
        pen.glass(27, 41, 1.75, "#C9D27A", line: "#F6EBD2", 0.8)
        pen.glass(54, 41, 1.75, "#8E4A1E", line: "#F6EBD2", 0.8)
        let tumbler = Path(CGRect(x: 31, y: 61, width: 17, height: 20)), drink = Path(CGRect(x: 32, y: 66, width: 15, height: 12))
        pen.fill(tumbler, "#143029")
        pen.fill(drink, "#E04A22")
        pen.stroke(tumbler, "#F6EBD2", 0.8)
    }
}
