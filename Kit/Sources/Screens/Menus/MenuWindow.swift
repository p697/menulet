import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 彩窗. The one painting that is made from the pictures of the drinks: light falls through each glass and colours the panes
// around it. The title and the names stand on plates of lead, so any wording can be read on any colour.

/// The plate over the window, set before the glass is cut: a longer title makes a taller page and never smaller drinks.
@MainActor struct WindowSign {
    let title: String, subtitle: String, titleSize: CGFloat, subtitleSize: CGFloat, titleHeight: CGFloat, subtitleHeight: CGFloat
    static let width: CGFloat = 350, top: CGFloat = 14
    static let lead = Color(hex: "#17151B"), edge = Color(hex: "#55505E"), pale = Color(hex: "#FFE9B0")

    init?(_ credit: MenuCredit?) {
        guard let credit else { return nil }
        (title, subtitle) = (credit.title, credit.subtitle)
        let most = 43 * credit.scale, least = 25 * credit.scale, across = InkFont.signExtent(of: title, size: most).width
        titleSize = max(least, min(most, most * Self.width / max(1, across)))
        titleHeight = InkFont.signExtent(of: title, size: titleSize, width: Self.width).height + 2 - InkFont.signSlack(titleSize)
        let small = 14.5 * credit.scale, line = subtitle.isEmpty ? 0 : InkFont.signExtent(of: subtitle, size: small).width
        subtitleSize = max(small * 0.8, min(small, small * Self.width / max(1, line)))
        subtitleHeight = subtitle.isEmpty ? 0 : InkFont.signExtent(of: subtitle, size: subtitleSize, width: Self.width).height + 2 - InkFont.signSlack(subtitleSize)
    }

    var height: CGFloat { titleHeight + (subtitle.isEmpty ? 0 : subtitleHeight + 6) + 20 }
    /// Where the plate ends, from the top of the page.
    var foot: CGFloat { Self.top + height }

    var plate: some View {
        VStack(spacing: 6) {
            Text(verbatim: title).font(InkFont.sign(titleSize)).fixedSize(horizontal: false, vertical: true).frame(width: Self.width + 14, height: titleHeight)
            if !subtitle.isEmpty {
                Text(verbatim: subtitle).font(InkFont.sign(subtitleSize)).fixedSize(horizontal: false, vertical: true).opacity(0.88).frame(width: Self.width + 14, height: subtitleHeight)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Self.pale)
        .frame(width: 392, height: height)
        .modifier(LeadPlate())
        .menuLine(.title)
        .position(x: 220, y: Self.top + height / 2)
    }
}

private struct LeadPlate: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(WindowSign.lead, in: RoundedRectangle(cornerRadius: 3))
            .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(WindowSign.edge, lineWidth: 1.2) }
    }
}

extension MenuCompositionScene {
    var sign: WindowSign? { style == .window ? WindowSign(credit) : nil }
    /// The painted part of the page.
    var height: Double {
        style.paintedHeight + (sign.map { max(0, $0.foot - 98) } ?? 0) + (heading.map { max(0, $0.height - $0.usual) } ?? 0)
    }

    var window: some View {
        painting { print in
            ForEach(print.marks, id: \.drink) { mark in
                plainWash(print, mark)
                let entry = entries[mark.drink], size = mark.type * 440, most = mark.size.width * 440
                let wide = InkFont.signExtent(of: entry.name, size: size * type.scale).width
                title(entry, size: size, font: InkFont.sign(size * type.scale), alignment: .center)
                    .foregroundStyle(WindowSign.pale)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 5)
                    .frame(width: min(most, max(min(70, most), wide + 20)), height: mark.size.height * 440)
                    .modifier(LeadPlate())
                    .position(x: mark.center.x * 440, y: mark.center.y * 440)
            }
        }
        // The frame and its title are there from the start; the glass lights up in them.
        .background { LinearGradient(colors: [Color(hex: "#22338F"), Color(hex: "#3B2A8C")], startPoint: .top, endPoint: .bottom) }
        .overlay {
            ZStack {
                sign?.plate
                Rectangle().strokeBorder(WindowSign.lead, lineWidth: 9)
            }
            .allowsHitTesting(false)
        }
    }
}

extension MenuPigments {
    private static let panes = ["#2A4FC4", "#7B1FA0", "#0E8A7D", "#C2185B", "#1E6BD6", "#5A2FC0"].map { RGB(hex: $0) }
    private static let rows = [1: [1], 2: [2], 3: [1, 2], 4: [2, 2], 5: [2, 3], 6: [3, 3]]

    /// Louder by `amount`. A pale yellow would only turn greenish, so it goes to gold instead.
    static func rich(_ color: RGB, _ amount: Double) -> RGB {
        let grey = (color.r + color.g + color.b) / 3
        func one(_ v: Double) -> Double { min(1, max(0, grey + (v - grey) * amount)) }
        let c = RGB(r: one(color.r), g: one(color.g), b: one(color.b)), light = c.r * 0.3 + c.g * 0.59 + c.b * 0.11
        return light > 0.7 && c.r > c.b + 0.235 && c.g > c.b + 0.196 ? c.mix(RGB(hex: "#F0A400"), 0.42) : c
    }

    /// `stills` are the drinks without a print of their own, by their place on the page.
    static func window(_ drinks: [PrintDrink], _ shape: Shape, stills: [Int: CupCutout]) -> MenuPrint {
        let n = drinks.count, H = shape.height, px = 1 / 1080.0
        var whole = true
        let cups = drinks.enumerated().map { i, drink -> CupCutout? in
            if let cup = drink.plate.flatMap({ CupCutout.print($0, glass: drink.glass, small: shape.crowd) }) ?? stills[i] { return cup }
            whole = false
            return tumbler(drink)
        }
        let nameless = shape.nameless, top = shape.head + 24 * px, bottom = H - 44 * px
        var marks: [MenuPrint.Mark] = [], glows: [PigmentPress.Glow] = [], pictures: [(image: CGImage, frame: CGRect)] = [], plates: [CGRect] = []
        func stand(_ i: Int, x: Double, foot: Double, size: CGSize, cell: Double, plate: Double) {
            let w = size.width, h = size.height
            if let cup = cups[i] {
                let full = CGSize(width: w / cup.bounds.width, height: h / cup.bounds.height)
                plates.append(CGRect(x: x - w / 2 - cup.bounds.minX * full.width, y: foot - h - cup.bounds.minY * full.height, width: full.width, height: full.height))
                pictures.append((cup.image, plates[plates.count - 1]))
            }
            let light = rich(drinks[i].colors[0].mix(drinks[i].colors[drinks[i].colors.count - 1], 0.4), 1.9).mix(RGB(hex: (shape.crowd ? drinks[i].seed : i) % 2 == 1 ? "#FFD45E" : "#FFE9A0"), 0.45)
            glows.append(.init(x: x, y: foot - h / 2, r: max(h, cell) * 0.82, color: light))
            if !nameless { marks.append(.init(drink: i, center: CGPoint(x: x, y: foot + 8 * px + plate / 2), size: CGSize(width: cell - 24 * px, height: plate), type: 42 * px)) }
        }
        if shape.crowd {
            // A denser window: the same glasses and panes, cut smaller.
            var crowd = Rows(top: top * 1080, bottom: bottom * 1080 + (nameless ? 16 : 0), sides: [(34, 1046)], caption: 0, fill: 0.9, crowd: true)
            func plated(_ cells: [Double]) -> Double { zip(drinks, cells).contains { $0.ems * 42 > ($1 - 46) * 1.3 } ? 96 : 62 }
            let whole = cups.map { $0 ?? CupCutout(image: blank, bounds: CGRect(x: 0, y: 0, width: 0.6, height: 1), body: 1) }
            var plate = 62.0
            if nameless { (crowd.caption, crowd.loose) = (10, true) } else {
                crowd.caption = plate + 16
                plate = plated(crowd.stand(drinks, whole, mirrored: false).map(\.cell))
                crowd.caption = plate + 16
            }
            let places = crowd.stand(drinks, whole, mirrored: shape.mirrored)
            for p in places { stand(p.drink, x: p.x * px, foot: p.foot * px, size: CGSize(width: p.width * px, height: p.height * px), cell: p.cell * px, plate: plate * px) }
        } else {
            // One scale for the whole page: a coupe is a coupe beside a highball, whatever hangs on its rim.
            let sizes = zip(drinks, cups).map { drink, cup -> CGSize in
                let tall = stature(drink.glass) / (cup?.body ?? 1)
                return CGSize(width: tall * (cup?.aspect ?? 0.6), height: tall)
            }
            let shapeOfRows = rows[n] ?? stride(from: 0, to: n, by: 3).map { min(3, n - $0) }
            var start = 0
            let lines = shapeOfRows.map { count -> Range<Int> in defer { start += count }; return start..<(start + count) }
            let sides = lines.indices.map { n == 5 && $0 == 0 ? (110 * px, 970 * px) : (30 * px, 1050 * px) }
            func cell(_ line: Int) -> Double { (sides[line].1 - sides[line].0) / Double(lines[line].count) }
            // A name too long for one line gets a taller plate, and so does every other on the page.
            let two = lines.indices.contains { line in lines[line].contains { drinks[$0].ems * 42 * px > (cell(line) - 46 * px) * 1.3 } }
            let plate = (two ? 96 : 62) * px, cap = plate + 16 * px
            let highest = lines.map { line in line.map { sizes[$0].height }.max() ?? 1 }
            var scale = min(0.66, (bottom - top - cap * Double(lines.count)) / highest.reduce(0, +))
            for line in lines.indices { for i in lines[line] { scale = min(scale, cell(line) * 0.84 / sizes[i].width) } }
            let air = max(0, bottom - top - highest.reduce(0) { $0 + $1 * scale + cap }) / Double(lines.count)

            var y = top
            for line in lines.indices {
                y += air * (lines.count > 1 ? 0.5 : 0.7)
                let foot = y + highest[line] * scale
                for (place, i) in lines[line].enumerated() {
                    let along = sides[line].0 + cell(line) * (Double(place) + 0.5), x = shape.mirrored ? 1 - along : along
                    stand(i, x: x, foot: foot, size: CGSize(width: sizes[i].width * scale, height: sizes[i].height * scale), cell: cell(line), plate: plate)
                }
                y = foot + cap + air * (lines.count > 1 ? 0.5 : 0.3)
            }
        }
        let corners = [(0.083, 0.292), (0.926, 0.264), (0.056, 0.694), (0.963, 0.736), (0.5, 0.556), (0.278, 0.958), (0.759, 0.972)]
        let walls = corners.enumerated().map { i, at in PigmentPress.Glow(x: at.0, y: at.1 * H, r: 0.389, color: panes[i % panes.count]) }
        // Pieces and lead keep their measure to the glasses they are cut for, and stay as they are until a row is added.
        let lines = Crowd.shape(n).count, small = !shape.crowd ? 1 : lines < 4 ? 0.82 : lines < 5 ? 0.68 : 0.56
        let coarse = (n > 3 ? 104.0 : 124) * (0.4 + 0.6 * small), fine = (n > 3 ? 46.0 : 60) * small, lead = 0.35 + 0.65 * small
        let sheet = shape.bare ? nil : PigmentPress.shared?.window(ground: RGB(hex: "#22338F"), glows: walls + glows, cups: pictures, coarse: coarse * px,
                                                fine: fine * px, lead: lead, seed: shape.seed, width: shape.width, height: H)
        return MenuPrint(sheet: sheet, marks: marks, plates: plates, whole: whole)
    }

    /// Stands in until the counter has made its still: a plain tumbler filled with the drink's own colours.
    static func tumbler(_ drink: PrintDrink) -> CupCutout? {
        guard let page = CGContext(data: nil, width: 120, height: 150, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        func fill(_ color: RGB, _ alpha: Double, upTo row: Double) {
            page.setFillColor(red: color.r, green: color.g, blue: color.b, alpha: alpha)
            page.addLines(between: [CGPoint(x: 12, y: 0), CGPoint(x: 108, y: 0), CGPoint(x: 108 + row * 0.08, y: row), CGPoint(x: 12 - row * 0.08, y: row)])
            page.closePath()
            page.fillPath()
        }
        fill(RGB(hex: "#F4F1E6"), 0.7, upTo: 150)
        for (i, color) in drink.colors.reversed().enumerated() { fill(color, 1, upTo: 118 * Double(drink.colors.count - i) / Double(drink.colors.count)) }
        return page.makeImage().map { CupCutout(image: $0, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), body: 1) }
    }
}
