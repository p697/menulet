import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 铜版. A plate from an old herbal: light and dark are only thinner and thicker lines, coloured by hand afterwards, with fruit and
// herbs all round. The ribbon at the top carries the subtitle when it is short, and otherwise says which figures are on the plate.

enum EngravingSheet: PictureSheet {
    static let ground = RGB(hex: "#EFE2C4"), night = false
    static let apron: CGFloat = 34
    nonisolated private static let ink = RGB(hex: "#2A1C12")
    private static let face = MenuFace(han: .init("NotoSerifSC-Bold"), latin: .init("HoeflerText-Regular", 1.08))
    private static let headline = MenuFace(han: .init("NotoSerifSC-Bold"), latin: .init("HoeflerText-Regular", 1.12))
    private static let aside = MenuFace(han: .init("NotoSerifSC-Bold", 0.92), latin: .init("HoeflerText-Italic", 1.08))

    // MARK: The title

    /// The subtitle's size if the ribbon can hold it.
    private static func ribbon(_ credit: MenuCredit) -> CGFloat? {
        guard !credit.subtitle.isEmpty, !credit.subtitle.contains(where: \.isNewline) else { return nil }
        let size = aside.size(fitting: credit.subtitle, width: 112, most: 14.5 * credit.scale, least: 12)
        return aside.extent(of: credit.subtitle, size: size).width <= 114 ? size : nil
    }

    /// The largest type that keeps `text` to a few lines, and the narrowest measure that keeps it there, so no line is left with one word.
    /// A single line may run a little wider than `width`: only the ends of a second one would meet the leaves.
    private static func setting(_ text: String, _ face: MenuFace, width: CGFloat, sizes: [CGFloat]) -> (size: CGFloat, box: CGSize) {
        func lines(_ size: CGFloat) -> CGFloat { (face.extent(of: text, size: size, width: width).height / face.extent(of: text, size: size).height).rounded() }
        if let size = sizes.prefix(3).first(where: { face.extent(of: text, size: $0).width <= width + 16 }) { return (size, face.extent(of: text, size: size)) }
        let size = sizes.enumerated().first { lines($1) <= CGFloat($0 / 2 + 1) }?.element ?? sizes[sizes.count - 1]
        let whole = face.extent(of: text, size: size, width: width)
        var narrow = width
        while narrow > width * 0.5, face.extent(of: text, size: size, width: narrow - 6).height <= whole.height { narrow -= 6 }
        return (size, CGSize(width: narrow, height: whole.height))
    }

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let title = setting(credit.title, headline, width: 212, sizes: [38, 33, 30, 27, 27, 24.5, 24.5, 24].map { $0 * credit.scale })
        let below = credit.subtitle.isEmpty || ribbon(credit) != nil ? nil : setting(credit.subtitle, aside, width: 224, sizes: [15.5, 15, 14.5, 14].map { $0 * credit.scale })
        return PictureHeading(height: 74 + title.box.height + (below.map { $0.box.height + 4 } ?? 0), usual: 109, view: AnyView(
            VStack(spacing: 4) {
                Text(verbatim: credit.title).font(headline.font(for: credit.title, size: title.size))
                    .fixedSize(horizontal: false, vertical: true).frame(width: title.box.width + 4)
                if let below {
                    Text(verbatim: credit.subtitle).font(aside.font(for: credit.subtitle, size: below.size))
                        .fixedSize(horizontal: false, vertical: true).frame(width: below.box.width + 4)
                }
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(ink.color)
            .padding(.top, 72)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        ))
    }

    // MARK: The plate

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        let n = drinks.count, line = n > 6 ? 37.0 : [62, 52, 46, 46, 42, 42][n - 1], label = n > 6 ? 27.0 : 31
        // One or two drinks leave the border whole; more of them need its room.
        let foot = n < 3 ? 40.0 : n < 7 ? 90 : 150
        var rows = MenuPigments.Rows(top: max(shape.head * 1080 + 12, 186), bottom: shape.height * 1080 - (n < 3 ? 322 : 304) + foot, caption: 0, fill: 1)
        rows.sides = switch n { case 4: [(140, 940)]; case 5: [(160, 920), (118, 962)]; default: [(118, 962)] }
        if n == 1 { (rows.fill, rows.tallest) = (0.68, 1000) }
        // Two stand on a diagonal.
        if n == 2 { rows.step = { _, column, _ in column == 0 ? 0 : 70 } }
        let shapes = MenuPigments.Rows.shape(n)
        /// How wide a name may run. In the last row the leaves in the corners come close.
        func room(_ row: Int, _ column: Int) -> Double {
            let count = shapes[row], cell = rows.cell(row, of: count)
            guard row == shapes.count - 1, count == 2 || column != 1 else { return cell - 14 }
            return min(cell - 14, count == 3 ? 206 : count == 2 ? 330 : 560)
        }
        /// A name that is only just too long is set a little smaller instead.
        func wraps(_ drink: Int, _ room: Double) -> Bool { drinks[drink].ems * line * 1.03 > room * 1.1 }
        var start = 0
        let long = shapes.enumerated().map { row, count in
            defer { start += count }
            return (0..<count).contains { wraps(start + $0, room(row, $0)) }
        }
        // A second line under the last row alone costs the rows above it nothing.
        let one = line * 1.2, two = line * 2.36, most = long.dropLast().contains(true) ? two : one, last = long[long.count - 1] ? two : one
        rows.caption = most + label + (n > 6 ? 26 : 34)
        rows.bottom -= max(0, last - most) + rows.step(0, 1, 2)
        var places = rows.stand(drinks, cups, mirrored: shape.mirrored), rooms = places.map { room($0.row, $0.column) }
        if n == 3 {
            let caption = two + label + 34, group = trio(drinks, cups, top: rows.top, bottom: rows.bottom + rows.caption - caption - 20, mirrored: shape.mirrored)
            if group[0].height > places[0].height * 1.08, group[0].foot - group[1].foot > caption {
                places = group
                rooms = group.map { $0.column == 1 ? $0.cell - 12 : min(330, 2 * min($0.x < 540 ? $0.x - 90 : 990 - $0.x, abs(540 - $0.x) - 10)) }
            }
        }
        let glasses = places.map { PigmentEasel.Cup(image: cups[$0.drink].image, picture: $0.picture(cups[$0.drink]), body: $0.body, color: ink) }
        let texts = places.map { place -> (mark: MenuPrint.Mark, wide: Double) in
            let name = drinks[place.drink], room = rooms[place.drink], wraps = wraps(place.drink, room)
            // Letters that run on without spaces are parted at a dot, or in the middle; for them the leaves make a little more room.
            let parts = name.name.split(separator: "・"), longest = parts.count > 1 ? (parts.map(\.count).max() ?? 0) + 1 : (name.name.count + 1) / 2
            let parted = wraps && !name.latin && !name.name.contains(" "), wide = parted ? max(room, min(268, place.cell - 14)) : room
            // Words are parted into two lines of about the same length.
            let word = name.name.split(separator: " ").map(\.count).max() ?? 0, even = wraps ? max(Double(word) * (name.latin ? 0.62 : 1.06), name.ems * 0.62) * line : room
            let type = parted ? min(line, wide / (Double(longest) * 1.05)) : line
            return (MenuPigments.mark(place.drink, x: place.x, y: place.foot + (n > 6 ? 14 : 18) + label + (wraps ? two : one) / 2, width: min(wide, parted ? Double(longest) * line * 1.06 : even),
                                     height: wraps ? two : one, type: type, color: ink),
                    min(room, parted ? Double(longest) * type : wraps ? even : name.ems * type))
        }
        let words = texts.map { mark, wide in CGRect(x: mark.center.x * 1080 - wide / 2, y: (mark.center.y - mark.size.height / 2) * 1080, width: wide, height: mark.size.height * 1080) }
        let sheet = PigmentEngraving.plate(PigmentEasel.scene("engraving"), glasses, words: words, foot: foot, pitch: n < 3 ? 8.6 : n < 7 ? 7.2 : 6.4, width: shape.width, tall: shape.height)
        return MenuPrint(sheet: sheet, marks: texts.map(\.mark), plates: places.map { $0.plate(cups[$0.drink]) })
    }

    /// Three stand as a group, the second between the others and higher up, where each can be larger than in two rows. `bottom` is
    /// where the outer two may stand.
    nonisolated private static func trio(_ drinks: [PrintDrink], _ cups: [CupCutout], top: Double, bottom: Double, mirrored: Bool) -> [MenuPigments.Place] {
        let air = 26.0, sizes = zip(drinks, cups).map { drink, cup -> CGSize in
            let tall = MenuPigments.stature(drink.glass) / cup.body
            return CGSize(width: tall * cup.aspect, height: tall)
        }
        let room = bottom - top, middle = sizes[1].height, outer = max(sizes[0].height, sizes[2].height)
        let scale = min((850 - air * 2) / sizes.reduce(0) { $0 + $1.width }, room / max(outer, middle * 1.3))
        let drop = min(room - middle * scale, middle * scale * 0.75), high = max(outer * scale, middle * scale + drop), foot = top + high + (room - high) * 0.25
        var x = (1080 - sizes.reduce(0) { $0 + $1.width * scale } - air * 2) / 2
        return sizes.enumerated().map { i, size in
            let wide = size.width * scale, along = x + wide / 2
            x += wide + air
            return .init(drink: i, row: 0, column: i, count: 3, x: mirrored ? 1080 - along : along, foot: foot - (i == 1 ? drop : 0), width: wide, height: size.height * scale, cell: wide + air * 2)
        }
    }

    // MARK: Lettering

    private static let numerals = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"]

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ZStack {
            ForEach(print.marks, id: \.drink) { mark in
                scene.name(mark, face)
                figure("Fig. \(numerals[mark.drink % 9]).", print.marks.count > 6 ? 12 : 13)
                    .position(x: mark.center.x * 440, y: (mark.center.y - mark.size.height / 2) * 440 - 5.5)
            }
            Group {
                if let credit = scene.credit, let size = ribbon(credit) {
                    Text(verbatim: credit.subtitle).font(aside.font(for: credit.subtitle, size: size)).foregroundStyle(ink.color)
                } else {
                    figure(print.marks.count > 1 ? "Fig. I – \(numerals[(print.marks.count - 1) % 9])." : "Tab. I.", 14.5)
                }
            }
            .lineLimit(1).fixedSize()
            .textRenderer(OnRibbon())
            .position(x: 219, y: 23.5)
        }
    }

    private static func figure(_ text: String, _ size: CGFloat) -> some View {
        Text(verbatim: text).font(.custom("HoeflerText-Italic", fixedSize: size)).foregroundStyle(ink.color).accessibilityHidden(true)
    }

    // MARK: Before the paint, and in the row of styles

    static func backdrop(_ height: CGFloat) -> some View {
        ground.color.overlay {
            RadialGradient(colors: [Color(hex: "#F6E9CD"), ground.color], center: .center, startRadius: 0, endRadius: 280)
        }
    }

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.fill(pen.page, "#EFE2C4")
        // Leaves in the corners and a lemon, inside the rule of the plate.
        for (x, y, across, down) in [(3.0, 3.0, 1.0, 1.0), (75, 3, -1, 1), (3, 97, 1, -1), (75, 97, -1, -1)] {
            for (dx, dy, bend) in [(24.0, 3.0, 9.0), (17, 14, 2), (4, 27, -7)] {
                let leaf = Path {
                    $0.move(to: CGPoint(x: x, y: y))
                    $0.addQuadCurve(to: CGPoint(x: x + dx * across, y: y + dy * down), control: CGPoint(x: x + (dx * 0.5 + bend) * across, y: y + (dy * 0.5 + 6) * down))
                    $0.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x + (dx * 0.5 - 3) * across, y: y + (dy * 0.5 - 5) * down))
                }
                pen.fill(leaf, "#B9C390")
                pen.stroke(leaf, "#4A3A28", 0.7)
                pen.line(x, y, x + dx * 0.8 * across, y + dy * 0.8 * down, "#4A3A28", 0.5)
            }
        }
        for (x, y) in [(10.0, 11.0), (68, 89)] {
            let lemon = Path(ellipseIn: CGRect(x: x - 6, y: y - 6, width: 12, height: 12))
            pen.fill(lemon, "#F0CD72")
            pen.stroke(lemon, "#4A3A28", 0.8)
        }
        pen.stroke(Path(CGRect(x: 2.5, y: 2.5, width: 73, height: 95)), "#4A3A28", 0.7)
        pen.fill(pen.bowl(39, 31, 2.9), "#E2563A")
        for row in stride(from: 34.0, to: 51, by: 2.4) {
            let half = 20.3 * (1 - (row - 31) / 21.75).squareRoot()
            pen.stroke(Path { $0.move(to: CGPoint(x: 39 - half, y: row - 1)); $0.addQuadCurve(to: CGPoint(x: 39 + half, y: row - 1), control: CGPoint(x: 39, y: row + 1.8)) }, "#2A1C12", 0.8)
        }
        pen.stroke(pen.bowl(39, 31, 2.9), "#2A1C12", 1.3)
        pen.line(39, 53, 39, 76, "#2A1C12", 1.6)
        pen.stroke(Path(ellipseIn: CGRect(x: 28, y: 75, width: 22, height: 4)), "#2A1C12", 1.1)
    }
}

/// Letters follow the ribbon, which bows upwards.
private struct OnRibbon: TextRenderer {
    var displayPadding: EdgeInsets { EdgeInsets(top: 4, leading: 8, bottom: 14, trailing: 8) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            let middle = line.typographicBounds.rect.midX
            for run in line {
                for letter in run {
                    let box = letter.typographicBounds.rect, away = box.midX - middle
                    var copy = context
                    copy.translateBy(x: box.midX, y: box.midY + away * away * 0.0024)
                    copy.rotate(by: .radians(atan(away * 0.0048)))
                    copy.translateBy(x: -box.midX, y: -box.midY)
                    copy.draw(letter)
                }
            }
        }
    }
}
