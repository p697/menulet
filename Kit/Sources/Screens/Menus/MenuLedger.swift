import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 长单. The page for reading: every drink with its original name and what is in it, ruled off like a good bar's list. Down the
// leading edge stand the few that differ most, painted on stains of their own colours.

enum LedgerSheet: PictureSheet {
    static let ground = RGB(hex: "#F7F3E9"), night = false
    nonisolated private static let ink = RGB(hex: "#1B2430"), rust = RGB(hex: "#8C4F35"), slate = RGB(hex: "#505865")
    nonisolated private static let face = MenuFace(han: .init("NotoSerifSC-Bold"), latin: .init("Baskerville-SemiBold", 1.06))
    nonisolated private static let slanted = MenuFace(han: .init("NotoSerifSC-Bold"), latin: .init("Baskerville-Italic", 1.06))
    nonisolated private static let plain = MenuFace(han: .init("NotoSerifSC-Bold"), latin: .init("Baskerville", 1.08))
    /// Where the reading column begins and how wide it is, in points of a page 440 wide; and one of those in units of the paint.
    nonisolated private static let column = 182.0, measure = 236.0, point = 1080 / 440.0

    // MARK: Words

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let size = size(credit), small = 17 * credit.scale
        let tall = face.extent(of: credit.title, size: size, width: measure).height, loose = loose(credit.title, size, face)
        let line = credit.subtitle.isEmpty ? 0 : slanted.extent(of: credit.subtitle, size: subtitle(credit, small), width: measure).height + 4
        return PictureHeading(height: 22 + tall - loose + line + 12, usual: 102, beside: 0.4, view: AnyView(
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size)).foregroundStyle(ink.color)
                    .padding(.vertical, -loose / 2)
                if !credit.subtitle.isEmpty {
                    Text(verbatim: credit.subtitle).font(slanted.font(for: credit.subtitle, size: subtitle(credit, small))).foregroundStyle(rust.color).padding(.top, 4)
                }
                ink.color.frame(height: 1.6).padding(.top, 10)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: measure, alignment: .leading)
            .padding(.leading, column).padding(.top, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        ))
    }

    /// One line if it can be a large one; two large ones before a single small one.
    private static func size(_ credit: MenuCredit) -> CGFloat {
        let least = 29 * credit.scale, single = face.size(fitting: credit.title, width: measure, most: 40 * credit.scale, least: least)
        guard single == least else { return single }
        let words = credit.title.split(separator: " ").map(String.init), latin = words.count > 1
        return [39, 36, 33].map { $0 * credit.scale }.first { size in
            let line = face.extent(of: credit.title, size: size).height
            return latin && words.allSatisfy { face.extent(of: $0, size: size).width < measure } && face.extent(of: credit.title, size: size, width: measure).height < line * 2.3
        } ?? least
    }

    /// Chinese at the size of an italic line looks a size larger.
    private static func subtitle(_ credit: MenuCredit, _ size: CGFloat) -> CGFloat {
        credit.subtitle.unicodeScalars.contains(where: \.properties.isIdeographic) ? size * 0.8 : size
    }

    /// Some faces keep a lot of air over and under their lines. How much of it, for the first line of `text`.
    private static func loose(_ text: String, _ size: CGFloat, _ face: MenuFace) -> CGFloat {
        max(0, face.extent(of: String(text.prefix { $0 != "\n" }), size: size).height - size * 1.2)
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        let boxes = print.marks.map { CGRect(x: $0.center.x - $0.size.width / 2, y: $0.center.y - $0.size.height / 2, width: $0.size.width, height: $0.size.height) }
        let room = boxes.reduce(boxes.first ?? .zero) { $0.union($1) }.applying(.init(scaleX: 440, y: 440))
        return LedgerList(scene: scene, entries: print.marks.map { scene.entries[$0.drink] }, room: room.height)
            .frame(width: room.width, height: room.height, alignment: .top)
            .environment(\.layoutDirection, scene.direction)
            .position(x: room.midX, y: room.midY)
    }

    /// The list, set as large as the column takes: roomy settings are tried first, and one with everything on fewer lines last.
    private struct LedgerList: View {
        let scene: MenuCompositionScene, entries: [MenuEntry], room: CGFloat

        /// `stacked` gives every ingredient a line, and `under` the original name one.
        private struct Setting { let name: CGFloat, echo: CGFloat, small: CGFloat, stacked: Bool, under: Bool }
        private struct Row { let parts: String, name: CGFloat, echo: CGFloat, small: CGFloat, beside: Bool; var tall: CGFloat { name + (beside ? 0 : echo) + 3 + small } }

        private static func setting(_ n: Int, _ u: CGFloat, stacked: Bool, under: Bool, scale: CGFloat) -> Setting {
            let k = min(n, 5) - 1
            func size(_ least: CGFloat, _ most: [CGFloat]) -> CGFloat { (least + (most[k] - least) * u) * scale }
            return Setting(name: size(19, [38, 33, 29, 27, 26]), echo: size(13.5, [23, 20.5, 18.5, 17.5, 17]), small: size(12.2, [18, 16.5, 15, 14.5, 14.5]), stacked: stacked, under: under)
        }

        /// A line breaks between two ingredients, after the dot or the comma, and not within a short one.
        private static func line(of entry: MenuEntry) -> String {
            let parts = entry.composition(separator: "\n").components(separatedBy: "\n").map { $0.count < 17 ? $0.replacingOccurrences(of: " ", with: "\u{00A0}") : $0 }
            guard entry.composition.unicodeScalars.contains(where: { $0.value >= 0x2E80 }) else { return parts.joined(separator: L10n.listSeparator) }
            return parts.map { $0.count > 12 ? $0 : $0.map(String.init).joined(separator: "\u{2060}") }.joined(separator: "\u{00A0}· ")
        }

        private func row(_ entry: MenuEntry, _ set: Setting) -> Row {
            let parts = set.stacked ? entry.composition.replacingOccurrences(of: " · ", with: "\n") : Self.line(of: entry)
            let name = face.extent(of: entry.name, size: set.name, width: measure - 2).height - loose(entry.name, set.name, face)
            let spread: CGFloat = set.stacked ? set.small * 0.34 * CGFloat(parts.components(separatedBy: "\n").count - 1) : 0
            let small: CGFloat = plain.extent(of: parts, size: set.small, width: measure - 3).height + spread - loose(parts, set.small, plain)
            guard let english = entry.english else { return Row(parts: parts, name: name, echo: 0, small: small, beside: true) }
            let beside = !set.under && face.extent(of: entry.name, size: set.name).width + slanted.extent(of: english, size: set.echo).width + 11 < measure
            return Row(parts: parts, name: name, echo: slanted.extent(of: english, size: set.echo, width: measure - 2).height, small: small, beside: beside)
        }

        private func fit() -> (set: Setting, rows: [Row], gap: CGFloat) {
            typealias Try = (u: CGFloat, stacked: Bool, under: Bool)
            let n = entries.count, scale = scene.type.scale, steps: [CGFloat] = [1, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2, 0.1, 0]
            var tries: [Try] = []
            if n == 2 || n == 3 { for u in steps.prefix(7) { tries.append((u, true, true)) } }
            for u in steps.prefix(8) { tries.append((u, false, true)) }
            // Only a list too long for any page is set smaller than it should be.
            for u in steps + [-0.15, -0.3, -0.5] { tries.append((u, false, false)) }
            var set = Self.setting(n, 1, stacked: false, under: true, scale: scale), rows: [Row] = [], gap: CGFloat = 0
            for next in tries {
                set = Self.setting(n, next.u, stacked: next.stacked, under: next.under, scale: scale)
                rows = entries.map { row($0, set) }
                let taken: CGFloat = rows.reduce(0) { $0 + $1.tall }
                gap = (room - taken) / CGFloat(max(1, n))
                if gap >= (next.u > 0.3 ? 17 : next.u > 0 ? 11 : 7) { break }
            }
            return (set, rows, max(3, min(gap, n < 3 ? 130 : 46)))
        }

        var body: some View {
            let (set, rows, gap) = fit()
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(zip(entries, rows).enumerated()), id: \.offset) { index, pair in
                    let (entry, row) = pair
                    // The title brings the first rule with it.
                    ink.color.opacity(index > 0 ? 0.22 : scene.heading == nil ? 1 : 0).frame(height: index > 0 ? 0.7 : 1.6)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 9) {
                            // `title` scales with the menu's type, and so has the setting already.
                            scene.title(entry, size: set.name, font: face.font(for: entry.name, size: set.name)).foregroundStyle(ink.color)
                                // Or it would shrink to keep the air of its face inside the frame.
                                .fixedSize(horizontal: false, vertical: true)
                            if row.beside, let english = entry.english { echo(english, set).fixedSize() }
                        }
                        .frame(height: row.name, alignment: .leading)
                        if !row.beside, let english = entry.english { echo(english, set).frame(height: row.echo, alignment: .leading) }
                        Text(verbatim: row.parts).font(plain.font(for: row.parts, size: set.small)).foregroundStyle(slate.color)
                            .lineSpacing(set.stacked ? set.small * 0.34 : 0)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(height: row.small, alignment: .topLeading)
                            .padding(.top, 3)
                    }
                    .padding(.top, min(gap * 0.44, 24)).padding(.bottom, max(gap * 0.56, gap - 24) - 0.7)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        private func echo(_ english: String, _ set: Setting) -> some View {
            Text(verbatim: english).font(slanted.font(for: english, size: set.echo)).foregroundStyle(rust.color)
        }
    }

    // MARK: Paint

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        let n = drinks.count, tall = shape.height * 1080, top = max(shape.head * 1080 + 4, 50), foot = tall - 6, x = (column + measure / 2) * point
        func across(_ x: Double) -> Double { shape.mirrored ? 1080 - x : x }
        // What a single drink has to say takes the upper part of the page, and the rest is the drink's.
        let high = n == 1 ? 156 * point : (foot - top) / Double(max(1, n))
        let marks = drinks.indices.map {
            MenuPigments.mark($0, x: across(x), y: top + high * (Double($0) + 0.5), width: measure * point, height: high, type: 20 * point, color: ink)
        }
        let places = n == 1 ? [portrait(drinks[0], cups[0], under: top + high, tall: tall)] : row(drinks, cups, tall: tall)
        guard let easel = PigmentEasel(width: shape.width, tall: shape.height) else { return MenuPrint(sheet: nil, marks: marks) }
        let page = easel.page
        page.ink(ground)
        page.fill(CGRect(x: 0, y: 0, width: 1080, height: tall))
        let stood = places.map { p in
            MenuPigments.Place(drink: p.drink, row: p.row, column: 0, count: 1, x: across(p.x), foot: p.foot, width: p.width, height: p.height, cell: p.cell)
        }
        for (i, p) in stood.enumerated() {
            // Behind the drink itself, running off the edge of the page, and ending before the words begin.
            let middle: Double = n == 1 ? 330 : i % 2 == 0 ? 176 : 150, wide: Double = n == 1 ? 480 : (412 - middle) / 1.1
            // One alone keeps below its words.
            let deep: Double = n == 1 ? (tall - 20 - top - high) / 2.5 : max(wide * 0.88, p.height * 0.47)
            let y: Double = min(p.foot - p.height * (stem(drinks[p.drink]) ? 0.56 : 0.5), tall - 20 - deep * 1.24)
            WashStain(middle: CGPoint(x: across(middle), y: y), wide: wide, high: deep, color: WashStain.color(of: cups[p.drink]), seed: i * 3 + 2).soak(into: easel)
        }
        for p in stood {
            shadow(p, stem: stem(drinks[p.drink]), on: page)
            // What is under a glass shows through it, but only faintly: the drink keeps its own colour.
            if let clean = PigmentEasel.silhouette(cups[p.drink].image, ground) { PigmentEasel.put(clean, in: p.picture(cups[p.drink]), on: page, alpha: 0.8) }
            page.saveGState()
            page.setBlendMode(.multiply)
            PigmentEasel.put(cups[p.drink].image, in: p.picture(cups[p.drink]), on: page)
            page.restoreGState()
        }
        return MenuPrint(sheet: easel.finish(), marks: marks, plates: stood.map { $0.plate(cups[$0.drink]) })
    }

    nonisolated private static func stem(_ drink: PrintDrink) -> Bool { [Glassware.coupe, .martini, .wine, .nickAndNora, .margarita].contains(drink.glass) }

    nonisolated private static func shadow(_ p: MenuPigments.Place, stem: Bool, on page: CGContext) {
        guard let fade = CGGradient(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colorComponents: [0.32, 0.31, 0.36, 0.34, 0.32, 0.31, 0.36, 0.12, 0.32, 0.31, 0.36, 0], locations: nil, count: 3) else { return }
        page.saveGState()
        page.setBlendMode(.multiply)
        page.translateBy(x: p.x + p.width * 0.03, y: p.foot - 3)
        page.scaleBy(x: p.width * (stem ? 0.4 : 0.52), y: p.width * 0.055)
        page.drawRadialGradient(fade, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        page.restoreGState()
    }

    // MARK: Which glasses, and where

    nonisolated private static func size(_ drink: PrintDrink, _ cup: CupCutout) -> CGSize {
        let tall = MenuPigments.stature(drink.glass) / cup.body
        return CGSize(width: tall * cup.aspect, height: tall)
    }

    /// One drink has the whole page under its words.
    nonisolated private static func portrait(_ drink: PrintDrink, _ cup: CupCutout, under: Double, tall: Double) -> MenuPigments.Place {
        let size = size(drink, cup), scale = min((tall - 44 - under) / size.height, 860 / size.width), wide = size.width * scale
        return .init(drink: 0, row: 0, column: 0, count: 1, x: max(60 + wide / 2, 430), foot: tall - 36, width: wide, height: size.height * scale, cell: wide)
    }

    /// The scale at which `sizes` stand over one another beside the list. The widest may lose a little over the edge.
    nonisolated private static func column(for sizes: [CGSize], tall: Double) -> Double {
        let high = sizes.reduce(0) { $0 + $1.height }, wide = sizes.map(\.width).max() ?? 1
        let room: Double = tall - 80 - 22 * Double(sizes.count - 1)
        return min(room / high, 468 / wide, 760)
    }

    nonisolated private static func row(_ drinks: [PrintDrink], _ cups: [CupCutout], tall: Double) -> [MenuPigments.Place] {
        // Three glasses, or four on a page made taller by its title; fewer of them only when they are very tall.
        var chosen = [0], scale = 0.0
        for count in stride(from: min(4, drinks.count), through: 1, by: -1) {
            chosen = choose(count, of: drinks)
            scale = column(for: chosen.map { size(drinks[$0], cups[$0]) }, tall: tall)
            if scale > (count == 4 ? 430 : 330) { break }
        }
        let sizes = chosen.map { size(drinks[$0], cups[$0]) }, taken: Double = sizes.reduce(0) { $0 + $1.height } * scale
        let air: Double = (tall - 80 - taken) / Double(max(1, chosen.count - 1))
        var y = 44.0
        return chosen.enumerated().map { i, drink in
            let wide = sizes[i].width * scale, high = sizes[i].height * scale
            // Every other one steps back towards the edge of the page.
            let x = min(424 - wide / 2, i % 2 == 0 ? 226 : 178)
            defer { y += high + air }
            return .init(drink: drink, row: i, column: 0, count: 1, x: x, foot: y + high, width: wide, height: high, cell: 432)
        }
    }

    /// The first drink and those least like the ones already chosen, in colour and in glass, in the order of the list.
    nonisolated private static func choose(_ count: Int, of drinks: [PrintDrink]) -> [Int] {
        let colors = drinks.map { MenuPigments.voice($0).lab }
        func apart(_ a: Int, _ b: Int) -> Double {
            let d = colors[a] - colors[b]
            return (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot() + (drinks[a].glass == drinks[b].glass ? 0 : 0.12)
        }
        var chosen = [0]
        while chosen.count < count {
            let gaps = drinks.indices.map { i in chosen.map { $0 == i ? -1 : apart(i, $0) }.min() ?? 0 }
            chosen.append(gaps.indices.max { gaps[$0] < gaps[$1] } ?? 0)
        }
        return chosen.sorted()
    }

    // MARK: Before the paint

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.fill(pen.page, "#F7F3E9")
        pen.fill(Path(ellipseIn: CGRect(x: -6, y: 7, width: 38, height: 36)), "#E0563A", 0.24)
        pen.fill(Path(ellipseIn: CGRect(x: -8, y: 52, width: 39, height: 38)), "#B9C24A", 0.3)
        let tumbler = Path { $0.addLines([CGPoint(x: 3, y: 13), CGPoint(x: 27, y: 13), CGPoint(x: 25, y: 42), CGPoint(x: 5, y: 42)]); $0.closeSubpath() }
        let drink = Path { $0.addLines([CGPoint(x: 3.6, y: 21), CGPoint(x: 26.4, y: 21), CGPoint(x: 25.3, y: 37), CGPoint(x: 4.7, y: 37)]); $0.closeSubpath() }
        pen.fill(drink, "#D8402C")
        pen.stroke(tumbler, "#1B2430", 1)
        pen.glass(15, 54, 2, "#C7CE5E", line: "#1B2430", 1)
        pen.line(39, 14, 66, 14, "#1B2430", 4)
        pen.line(38, 22, 72, 22, "#1B2430", 1)
        for i in 0..<4 {
            let y = 32 + CGFloat(i) * 17
            pen.line(39, y, 56 + CGFloat(i % 2) * 6, y, "#1B2430", 2.4)
            pen.line(39, y + 5.5, 68 - CGFloat(i % 2) * 7, y + 5.5, "#8A8E96", 1)
        }
    }
}
