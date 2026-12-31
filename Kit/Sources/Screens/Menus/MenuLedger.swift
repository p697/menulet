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
        let echo = subtitle(credit, small), line = credit.subtitle.isEmpty ? 0 : slanted.extent(of: credit.subtitle, size: echo, width: measure).height + 4
        // Whole points, or the page would end in half a row of pixels.
        return PictureHeading(height: (22 + tall - loose + line + 12).rounded(.up), usual: 107, beside: 0.4, view: AnyView(
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size)).foregroundStyle(ink.color)
                    .frame(maxWidth: even(credit.title, size, face), alignment: .leading).padding(.vertical, -loose / 2)
                if !credit.subtitle.isEmpty {
                    Text(verbatim: credit.subtitle).font(slanted.font(for: credit.subtitle, size: echo)).foregroundStyle(rust.color)
                        .frame(maxWidth: even(credit.subtitle, echo, slanted), alignment: .leading).padding(.top, 4)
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

    /// How wide the words may run so that no single one is left over in the last line.
    private static func even(_ text: String, _ size: CGFloat, _ face: MenuFace) -> CGFloat {
        let tall = face.extent(of: text, size: size, width: measure).height
        guard text.contains(" "), face.extent(of: text, size: size).width > measure else { return measure }
        return stride(from: measure * 0.6, to: measure, by: 6).first { face.extent(of: text, size: size, width: $0).height <= tall } ?? measure
    }

    /// Some faces keep a lot of air over and under their lines. How much of it, for the first line of `text`.
    private static func loose(_ text: String, _ size: CGFloat, _ face: MenuFace) -> CGFloat {
        max(0, face.extent(of: String(text.prefix { $0 != "\n" }), size: size).height - size * 1.2)
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        let boxes = print.marks.map { CGRect(x: $0.center.x - $0.size.width / 2, y: $0.center.y - $0.size.height / 2, width: $0.size.width, height: $0.size.height) }
        let room = boxes.reduce(boxes.first ?? .zero) { $0.union($1) }.applying(.init(scaleX: 440, y: 440))
        return LedgerList(scene: scene, entries: print.marks.map { scene.entries[$0.drink] }, room: room.height, brief: scene.month != nil)
            .frame(width: room.width, height: room.height, alignment: .top)
            .environment(\.layoutDirection, scene.direction)
            .position(x: room.midX, y: room.midY)
    }

    /// The list, set as large as the column takes: roomy settings are tried first, and one with everything on fewer lines last.
    private struct LedgerList: View {
        let scene: MenuCompositionScene, entries: [MenuEntry], room: CGFloat
        /// A month of names only: what is in each drink is a tap away.
        let brief: Bool

        /// A drink on its own beside a tall glass says its words at the foot of the page, and the title keeps the head.
        private var atFoot: Bool { entries.count == 1 && room > 300 }

        /// `stacked` gives every ingredient a line, and `under` the original name one.
        private struct Setting { let name: CGFloat, echo: CGFloat, small: CGFloat, stacked: Bool, under: Bool }
        private struct Broken { var done = "", line: String; var whole: String { done + line } }
        private struct Row { let parts: String, name: CGFloat, echo: CGFloat, small: CGFloat, beside: Bool; var tall: CGFloat { name + (beside ? 0 : echo) + 3 + small } }

        /// `u` runs from the smallest type to the largest. A long name makes all of them a little smaller rather than break.
        private func setting(_ u: CGFloat, stacked: Bool, under: Bool) -> Setting {
            let k = min(entries.count, 5) - 1, scale = scene.type.scale
            func size(_ least: CGFloat, _ most: [CGFloat]) -> CGFloat { (least + (most[k] - least) * u) * scale }
            let name = size(19, [44, 42, 31, 27, 26]), whole = entries.map { (measure - 3) * 100 / max(1, face.extent(of: $0.name, size: 100).width) }.min() ?? name
            return Setting(name: whole >= max(name * 0.76, 19 * scale) ? min(name, whole) : name, echo: size(13.5, [25, 24, 19.5, 17.5, 17]),
                           small: size(12.2, [20, 20, 16, 14.5, 14.5]), stacked: stacked, under: under)
        }

        /// Lines break between two ingredients, and a dot that would end a line goes.
        private static func lines(of entry: MenuEntry, size: CGFloat) -> String {
            let parts = entry.composition.components(separatedBy: " · "), dotted = entry.composition.unicodeScalars.contains { $0.value >= 0x2E80 }
            let between = dotted ? " · " : L10n.listSeparator
            return parts.dropFirst().reduce(into: Broken(line: parts[0])) { text, part in
                let longer = text.line + between + part
                if plain.extent(of: longer, size: size).width < measure - 3 { text.line = longer } else {
                    text.done += text.line + (dotted ? "" : between.trimmingCharacters(in: .whitespaces)) + "\n"
                    text.line = part
                }
            }.whole
        }

        /// What is put between two lines of ingredients. Some faces bring enough of it.
        private func leading(_ parts: String, _ set: Setting) -> CGFloat { set.small * (set.stacked ? 0.34 : loose(parts, set.small, plain) > 0 ? 0 : 0.14) }

        private func row(_ entry: MenuEntry, _ set: Setting) -> Row {
            let parts = set.stacked ? entry.composition.replacingOccurrences(of: " · ", with: "\n") : Self.lines(of: entry, size: set.small)
            let name = face.extent(of: entry.name, size: set.name, width: measure - 2).height - loose(entry.name, set.name, face)
            let spread: CGFloat = leading(parts, set) * CGFloat(parts.components(separatedBy: "\n").count - 1)
            let small: CGFloat = plain.extent(of: parts, size: set.small, width: measure - 1).height + spread - loose(parts, set.small, plain)
            guard let english = entry.english else { return Row(parts: parts, name: name, echo: 0, small: small, beside: true) }
            let beside = !set.under && face.extent(of: entry.name, size: set.name).width + slanted.extent(of: english, size: set.echo).width + 11 < measure
            return Row(parts: parts, name: name, echo: slanted.extent(of: english, size: set.echo, width: measure - 2).height, small: small, beside: beside)
        }

        private func fit() -> (set: Setting, rows: [Row], gap: CGFloat) {
            // `alike`: the original names stand beside all the names, or under all of them.
            typealias Try = (u: CGFloat, stacked: Bool, under: Bool, alike: Bool)
            let n = entries.count, steps: [CGFloat] = [1, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2, 0.1, 0]
            var tries: [Try] = []
            if n == 2 || n == 3 || atFoot { for u in steps.prefix(7) { tries.append((u, true, true, false)) } }
            for u in steps.prefix(7) { tries.append((u, false, true, false)) }
            for u in steps { tries.append((u, false, false, true)) }
            // Only a list too long for any page is set smaller than it should be.
            for u in steps + [-0.15, -0.3, -0.5] { tries.append((u, false, false, false)) }
            var set = setting(1, stacked: false, under: true), rows: [Row] = [], gap: CGFloat = 0
            for next in tries {
                set = setting(next.u, stacked: next.stacked, under: next.under)
                rows = entries.map { row($0, set) }
                let taken: CGFloat = rows.reduce(0) { $0 + $1.tall }
                gap = (room - taken) / CGFloat(max(1, n))
                if gap >= (next.under ? 20 : next.u > 0.3 ? 17 : next.u > 0 ? 12 : 7), !next.alike || rows.allSatisfy(\.beside) { break }
            }
            return (set, rows, max(3, min(gap, atFoot ? 24 : n < 3 ? 130 : 46)))
        }

        var body: some View { if brief { names } else { list } }

        /// One line for every evening's drink, all of one size, ruled off, and its original name where there is room beside it.
        private var names: some View {
            let line = room / CGFloat(max(1, entries.count)), size = min(25, line * 0.60)
            return VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                    let own = min(size, face.size(fitting: entry.name, width: measure - 4, most: size, least: 9)), small = max(10.5, size * 0.66)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        scene.title(entry, size: own, lines: 1, font: face.font(for: entry.name, size: own)).foregroundStyle(ink.color).fixedSize()
                        if let english = entry.english, face.extent(of: entry.name, size: own).width + slanted.extent(of: english, size: small).width + 12 < measure {
                            Spacer(minLength: 0)
                            Text(verbatim: english).font(slanted.font(for: english, size: small)).foregroundStyle(rust.color).fixedSize()
                        }
                    }
                    .frame(width: measure, height: line, alignment: .leading)
                    .overlay(alignment: .top) { ink.color.opacity(index > 0 ? 0.22 : 0).frame(height: 0.7) }
                }
            }
        }

        @ViewBuilder private var list: some View {
            let (set, rows, gap) = fit()
            VStack(alignment: .leading, spacing: 0) {
                if atFoot { Spacer(minLength: 0) }
                ForEach(Array(zip(entries, rows).enumerated()), id: \.offset) { index, pair in
                    let (entry, row) = pair
                    // The title brings the first rule with it.
                    ink.color.opacity(index > 0 ? 0.22 : scene.heading == nil && !atFoot ? 1 : 0).frame(height: index > 0 ? 0.7 : 1.6)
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
                            .lineSpacing(leading(row.parts, set))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(height: row.small, alignment: .topLeading)
                            .padding(.top, 3)
                    }
                    .padding(.top, min(gap * 0.4, 24)).padding(.bottom, max(gap * 0.6, gap - 24) - 0.7)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: atFoot ? .infinity : nil, alignment: .leading)
        }

        private func echo(_ english: String, _ set: Setting) -> some View {
            Text(verbatim: english).font(slanted.font(for: english, size: set.echo)).foregroundStyle(rust.color)
        }
    }

    // MARK: Paint

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        let n = drinks.count, tall = shape.height * 1080, top = max(shape.head * 1080 + 4, 50), foot = tall - 6, x = (column + measure / 2) * point
        func across(_ x: Double) -> Double { shape.mirrored ? 1080 - x : x }
        // What a single drink has to say takes the upper part of the page, and the rest is the drink's, unless the drink is so
        // tall and slender that it is larger beside its words.
        let above = top + 156 * point, alone = n == 1 ? portrait(drinks[0], cups[0], under: above, tall: tall) : nil, broad = alone.map { $0.foot - $0.height >= above } ?? false
        let high = broad ? above - top : (foot - top) / Double(max(1, n))
        let marks = drinks.indices.map {
            MenuPigments.mark($0, x: across(x), y: top + high * (Double($0) + 0.5), width: measure * point, height: high, type: 20 * point, color: ink)
        }
        let places = alone.map { [$0] } ?? row(drinks, cups, tall: tall)
        guard n > 0, let easel = PigmentEasel(width: shape.width, tall: shape.height) else { return MenuPrint(sheet: nil, marks: marks) }
        let page = easel.page
        page.ink(ground)
        page.fill(CGRect(x: 0, y: 0, width: 1080, height: tall))
        let stood = places.map { p in
            MenuPigments.Place(drink: p.drink, row: p.row, column: 0, count: 1, x: across(p.x), foot: p.foot, width: p.width, height: p.height, cell: p.cell)
        }
        guard !shape.bare else { return MenuPrint(marks: marks, plates: stood.map { $0.plate(cups[$0.drink]) }, chosen: stood.map(\.drink)) }
        for (i, p) in stood.enumerated() {
            // Behind the drink itself, drying just inside the edge of the page, and ending before the words begin.
            let middle: Double = broad ? 330 : i % 2 == 0 ? 176 : 150, wide: Double = broad ? 480 : (412 - middle) / 1.1, color = WashStain.color(of: cups[p.drink])
            // One alone keeps below its words, and more of its colour runs down beside them from the corner.
            if broad { WashStain(middle: CGPoint(x: across(92), y: above * 0.66), wide: 240, high: above * 0.72, color: color, seed: 5).soak(into: easel) }
            let deep: Double = broad ? (tall - 20 - above) / 2.5 : max(wide * 0.88, p.height * 0.47)
            let y: Double = min(p.foot - p.height * (stem(drinks[p.drink]) ? 0.56 : 0.5), tall - 20 - deep * 1.24)
            WashStain(middle: CGPoint(x: across(middle), y: y), wide: wide, high: deep, color: color, seed: i * 3 + 2).soak(into: easel)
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

    /// One drink has the whole page under its words, or all of the column beside them: whichever makes it larger.
    nonisolated private static func portrait(_ drink: PrintDrink, _ cup: CupCutout, under: Double, tall: Double) -> MenuPigments.Place {
        let size = size(drink, cup), scale = min((tall - 44 - under) / size.height, 860 / size.width), slender = min((tall - 96) / size.height, 404 / size.width)
        let beside = slender > scale * 1.1, wide = size.width * (beside ? slender : scale), high = wide * size.height / size.width
        return .init(drink: 0, row: 0, column: 0, count: 1, x: beside ? max(16 + wide / 2, min(424 - wide / 2, 212)) : max(60 + wide / 2, 430), foot: tall - (beside ? 48 : 36), width: wide, height: high, cell: wide)
    }

    /// The scale at which `sizes` stand over one another beside the list, whole.
    nonisolated private static func column(for sizes: [CGSize], tall: Double) -> Double {
        let high = sizes.reduce(0) { $0 + $1.height }, wide = sizes.map(\.width).max() ?? 1
        let room: Double = tall - 80 - 22 * Double(sizes.count - 1)
        return min(room / high, 404 / wide, 760)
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
            let x = max(16 + wide / 2, min(424 - wide / 2, i % 2 == 0 ? 226 : 178))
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
