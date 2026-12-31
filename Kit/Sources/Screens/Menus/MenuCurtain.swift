import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 色幕. A length of dyed paper for every drink, hung side by side from the top of the page down to a cream foot with the title.
// Each is dipped a second time, darker, up to where its glass stands, and carries the name from the top down.

enum CurtainSheet: PictureSheet {
    static let ground = RGB(hex: "#F7F1E4"), night = false
    nonisolated private static let ink = RGB(hex: "#1D2A26")
    nonisolated private static let face = MenuFace(han: .init("LXGWMarkerGothic-Regular"), latin: .init("Futura-Medium", 0.92))

    // MARK: The foot

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let width: CGFloat = 392, size = face.size(fitting: credit.title, width: width, most: 54 * credit.scale, least: 31 * credit.scale)
        let small = face.size(fitting: credit.subtitle, width: width, most: 17 * credit.scale, least: 15 * credit.scale)
        let tall = face.extent(of: credit.title, size: size, width: width).height
        let line = credit.subtitle.isEmpty ? 0 : face.extent(of: credit.subtitle, size: small, width: width).height + 4
        return PictureHeading(height: 10 + tall + line + 9, usual: 107, atFoot: true, view: AnyView(
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size))
                    // Chinese letters are drawn a little inside their squares.
                    .padding(.leading, letters(credit.title.prefix(1).description) == nil ? 0 : -size * 0.05)
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(face.font(for: credit.subtitle, size: small)).opacity(0.78) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(ink.color)
            .frame(width: width, alignment: .leading)
            .padding(.bottom, 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        ))
    }

    static func backdrop(_ height: CGFloat) -> some View {
        LinearGradient(stops: [.init(color: Color(hex: "#EBDAB9"), location: 0), .init(color: Color(hex: "#EFE2C9"), location: 0.6), .init(color: ground.color, location: 0.8)],
                       startPoint: .top, endPoint: .bottom)
    }

    // MARK: Names

    /// Chinese and Japanese names stand upright, letter under letter, with a short number set across in the place of one letter.
    /// Nil for any other name: that is turned whole, so that it begins at the top.
    nonisolated private static func letters(_ name: String) -> [String]? {
        var cells: [String] = [], number = ""
        for letter in name {
            let wide = "・·•".contains(letter) || letter.unicodeScalars.allSatisfy { (0x2E80...0xABFF).contains($0.value) || (0xF900...0xFAFF).contains($0.value) || (0xFF00...0xFFEF).contains($0.value) || $0.value >= 0x20000 }
            if letter.isASCII, letter.isLetter || letter.isNumber { number.append(letter); continue }
            guard wide || letter == " ", number.count <= 3 else { return nil }
            if !number.isEmpty { cells.append(number) }
            if wide { cells.append(String(letter)) }
            number = ""
        }
        guard number.count <= 3, cells.contains(where: { !$0.allSatisfy(\.isASCII) }) else { return nil }
        return number.isEmpty ? cells : cells + [number]
    }
    /// Two lines part at a dot between two words, which then falls away, or else in the middle.
    nonisolated private static func split(_ letters: [String]) -> [[String]] {
        let middle = (letters.count + 1) / 2, dots = letters.indices.dropLast().filter { "・·•".contains(letters[$0]) }
        guard let dot = dots.min(by: { abs($0 + 1 - middle) < abs($1 + 1 - middle) }) else { return [Array(letters[..<middle]), Array(letters[middle...])] }
        return [Array(letters[..<dot]), Array(letters[(dot + 1)...])]
    }
    nonisolated private static func rightToLeft(_ name: String) -> Bool { name.unicodeScalars.contains { (0x590...0x8FF).contains($0.value) || (0xFB1D...0xFEFC).contains($0.value) } }
    /// From one upright letter to the next, and from one line of a name to its second, in its type size.
    nonisolated private static let step = 1.09, turn = 1.15

    /// How long a name runs and how broad it is, in its own type size, on one line and on two.
    nonisolated private static func runs(_ name: String) -> [(length: Double, breadth: Double)] {
        if let letters = letters(name) {
            let one = (Double(letters.count) * step - 0.09, 1.0)
            return letters.count < 6 ? [one] : [one, (Double(split(letters).map(\.count).max() ?? 1) * step - 0.09, 1 + turn)]
        }
        let whole = face.extent(of: name, size: 100), breadth = rightToLeft(name) ? 1.0 : 0.8, one = (Double(whole.width) / 100 + 0.04, breadth)
        guard name.contains(" ") else { return [one] }
        let part = stride(from: 0.52, to: 0.9, by: 0.04).first { face.extent(of: name, size: 100, width: whole.width * $0).height < whole.height * 2.3 }
        return part.map { [one, (one.0 * $0 + 0.04, breadth + turn)] } ?? [one]
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ForEach(print.marks, id: \.drink) { mark in
            let entry = scene.entries[mark.drink], length = mark.size.height * 440, lines = mark.size.width > mark.type * 1.6 ? 2 : 1
            Group {
                if let letters = letters(entry.name) {
                    let columns = lines == 2 ? split(letters) : [letters], longest = Double(columns.map(\.count).max() ?? 1)
                    let size = min(mark.type * 440 * scene.type.scale, length / (longest * step))
                    tapped(entry, scene.type.select) {
                        HStack(alignment: .top, spacing: size * (turn - 1)) {
                            // The second stands to the left of the first.
                            ForEach(columns.indices.reversed(), id: \.self) { column in
                                VStack(spacing: 0) {
                                    ForEach(columns[column].indices, id: \.self) { cell(columns[column][$0], size) }
                                }
                            }
                        }
                        .environment(\.layoutDirection, .leftToRight)
                    }
                    .frame(width: mark.size.width * 440, height: length, alignment: .top)
                } else {
                    let arabic = rightToLeft(entry.name)
                    scene.title(entry, size: mark.type * 440, lines: lines, font: face.font(for: entry.name, size: mark.type * 440 * scene.type.scale))
                        .frame(width: length, height: mark.type * 440 * (lines == 2 ? 2.9 : 1.6), alignment: .leading)
                        .environment(\.layoutDirection, arabic ? .rightToLeft : .leftToRight)
                        .rotationEffect(.degrees(arabic ? -90 : 90))
                }
            }
            .foregroundStyle(mark.color.color)
            .position(x: mark.center.x * 440, y: mark.center.y * 440)
        }
    }

    /// One upright letter; what is written as a line along the text lies down with it.
    private static func cell(_ letter: String, _ size: Double) -> some View {
        let fit = letter.count > 1 ? min(1, size / max(1, face.extent(of: letter, size: size).width)) : 1
        return Text(verbatim: letter).font(face.font(for: letter, size: size * fit)).fixedSize()
            .rotationEffect(.degrees("ー〜～（）「」『』".contains(letter) ? 90 : 0))
            .frame(width: size, height: size * step)
    }

    /// Letters set one by one are still one name, to read out and to tap.
    @ViewBuilder private static func tapped(_ entry: MenuEntry, _ select: ((UUID) -> Void)?, @ViewBuilder _ letters: () -> some View) -> some View {
        let name = letters().contentShape(.rect)
            .anchorPreference(key: MenuNameFrames.self, value: .bounds) { [entry.id: $0] }
            .accessibilityElement(children: .ignore).accessibilityLabel(entry.name)
        if let select {
            name.onTapGesture { select(entry.id) }.accessibilityAddTraits(.isButton).accessibilityAction { select(entry.id) }
        } else { name }
    }

    // MARK: Paint

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        guard !drinks.isEmpty, let easel = PigmentEasel(width: shape.width, tall: shape.height) else { return MenuPrint(sheet: nil) }
        if shape.crowd { return quilt(drinks, cups, shape, easel) }
        // From the left; on a mirrored page the first drink hangs on the right.
        let order = shape.mirrored ? Array(drinks.indices.reversed()) : Array(drinks.indices)
        let glasses = order.map { Glass(drinks[$0], cups[$0]) }, floor = (shape.height - shape.tail) * 1080
        let rail = Rail(glasses, runs: order.map { runs(drinks[$0].name) }, top: shape.head * 1080 + 36, floor: floor, mirrored: shape.mirrored).best()
        let dyes = Dye.choose(zip(order, glasses).map { i, glass in
            let colors = drinks[i].colors
            return colors[0].mix(colors[colors.count - 1], 0.4).lab * 0.4 + glass.cup.color.lab * 0.6
        })
        if !shape.bare {
            easel.hang(glasses.indices.map { k in
                CurtainHanging(left: rail.edges[k], right: rail.edges[k + 1], up: dyes[k].up, deep: dyes[k].deep, cup: glasses[k].cup, axis: rail.axes[k], foot: rail.feet[k],
                               width: glasses[k].width * rail.scale, height: glasses[k].height * rail.scale)
            }, paper: ground, floor: floor)
        }
        var plates = [CGRect](repeating: .zero, count: drinks.count)
        for (k, i) in order.enumerated() {
            let glass = glasses[k], width = glass.width * rail.scale, height = glass.height * rail.scale
            let place = MenuPigments.Place(drink: i, row: 0, column: k, count: order.count, x: rail.axes[k] + (0.5 - glass.cup.axis) * width, foot: rail.feet[k],
                                           width: width, height: height, cell: rail.edges[k + 1] - rail.edges[k])
            PigmentEasel.put(cups[i].image, in: place.picture(cups[i]), on: easel.page)
            plates[i] = place.plate(cups[i])
        }
        return MenuPrint(sheet: easel.finish(), marks: order.enumerated().map { k, i in
            let name = rail.names[k], deep = dyes[k].deep
            return MenuPigments.mark(i, x: name.box.midX, y: name.box.midY, width: name.box.width, height: name.box.height, type: name.type,
                                     color: RGB(r: deep.r * 0.225 + 0.022, g: deep.g * 0.225 + 0.025, b: deep.b * 0.225 + 0.03))
        }, plates: plates)
    }

    /// A month hangs in rows, like dyed cloths over one another on their lines, each with its glass.
    nonisolated private static func quilt(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape, _ easel: PigmentEasel) -> MenuPrint {
        let rows = MenuPigments.Crowd.shape(drinks.count), seats = MenuPigments.Crowd.seats(drinks.count), floor = (shape.height - shape.tail) * 1080, high = floor / Double(rows.count)
        let glasses = zip(drinks, cups).map(Glass.init), dyes = Dye.choose(month: zip(drinks, glasses).map { drink, glass in
            drink.colors[0].mix(drink.colors[drink.colors.count - 1], 0.4).lab * 0.4 + glass.cup.color.lab * 0.6
        }, seats: seats, lines: rows.count)
        var start = 0
        let sets = rows.map { count -> [Int] in defer { start += count }; let row = Array(start..<(start + count)); return shape.mirrored ? row.reversed() : row }
        var scale = high * 0.86 / (glasses.map(\.height).max() ?? 1)
        for row in sets { scale = min(scale, 1080 * 0.9 / row.reduce(0) { $0 + glasses[$1].width }) }
        easel.page.ink(ground)
        easel.page.fill(CGRect(x: 0, y: 0, width: 1080, height: easel.tall))
        var plates = [CGRect](repeating: .zero, count: drinks.count)
        for (r, row) in sets.enumerated() {
            let top = high * Double(r), wide = row.reduce(0) { $0 + glasses[$1].width }, mean = wide / Double(row.count)
            // A broad glass gets a broader cloth, but not in full.
            let shares = row.map { (glasses[$0].width + mean * 0.55) / (wide * 1.55) * 1080 }
            var x = 0.0, hangings: [CurtainHanging] = [], places: [MenuPigments.Place] = []
            for (i, share) in zip(row, shares) {
                let glass = glasses[i], width = glass.width * scale, height = glass.height * scale, foot = high - 30 - Double(drinks[i].seed % 4) * 9 * min(1, (high * 0.9 - height) / 60)
                let left = x + share / 2 - width / 2
                hangings.append(CurtainHanging(left: x, right: x + share, up: dyes[i].up, deep: dyes[i].deep, cup: glass.cup, axis: left + glass.cup.axis * width, foot: foot, width: width, height: height))
                places.append(.init(drink: i, row: r, column: 0, count: row.count, x: left + width / 2, foot: top + foot, width: width, height: height, cell: share))
                x += share
            }
            if !shape.bare, let cloth = PigmentEasel(width: shape.width, tall: (high + 2) / 1080) {
                cloth.hang(hangings, paper: ground, floor: high - 3)
                if let image = cloth.page.makeImage() { PigmentEasel.put(image, in: CGRect(x: 0, y: top, width: 1080, height: cloth.tall), on: easel.page) }
            }
            for place in places {
                if !shape.bare { PigmentEasel.put(cups[place.drink].image, in: place.picture(cups[place.drink]), on: easel.page) }
                plates[place.drink] = place.plate(cups[place.drink])
            }
        }
        return MenuPrint(sheet: easel.finish(), plates: plates)
    }

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.fill(pen.page, "#F7F1E4")
        for (i, dye) in [("#F4E79C", "#DFC546", 62.0), ("#F2836C", "#CF4634", 44), ("#9BD0B8", "#4B997F", 58)].enumerated() {
            let x = CGFloat(i) * 26.3
            pen.fill(Path(CGRect(x: x, y: 0, width: 25.4, height: 80)), dye.0)
            pen.fill(Path(CGRect(x: x, y: dye.2, width: 25.4, height: 80 - dye.2)), dye.1)
            pen.line(x + 12.7, 7, x + 12.7, i == 1 ? 15 : 21, "#2B2320", 3)
        }
        pen.glass(39, 26, 1.35, "#C7301F", line: "#FFFBF1", 1.2)
        pen.line(8, 90, 42, 90, "#1D2A26", 4)
    }
}

/// A glass in the height of a highball: the whole of its picture, garnish and all.
private struct Glass {
    let cup: CurtainCup, width: Double, height: Double
    init(_ drink: PrintDrink, _ cut: CupCutout) {
        cup = CurtainCup(cut)
        height = MenuPigments.stature(drink.glass) / cut.body
        width = height * cut.aspect
    }
    /// Half of what has to stand on its own colour: most of the foot.
    var stand: Double { width * cup.stance / 2 * 0.82 }
}

/// Where everything hangs and stands. The glasses go up and down in turn, so each can be wider than its hanging and reach
/// before its neighbours'; the search is for the largest glasses that still leave their names large.
private struct Rail {
    struct Name { var box: CGRect, type: Double }
    struct Plan { var scale = 1.0, axes: [Double] = [], feet: [Double] = [], edges: [Double] = [], names: [Name] = [] }

    let glasses: [Glass], runs: [[(length: Double, breadth: Double)]], top: Double, floor: Double, mirrored: Bool
    private var n: Int { glasses.count }
    private let page = 1080.0
    /// The largest a name is set; the least one that is easy to read on a phone.
    private var most: Double { [206, 206, 156, 120, 104, 92, 80][min(n, 6)] }
    private let least = 37.0

    init(_ glasses: [Glass], runs: [[(length: Double, breadth: Double)]], top: Double, floor: Double, mirrored: Bool) {
        (self.glasses, self.runs, self.top, self.floor, self.mirrored) = (glasses, runs, top, floor, mirrored)
    }

    func best() -> Plan { n == 1 ? portrait() : several() }

    /// One drink: the glass as large as the page, and the name beside it from the top.
    private func portrait() -> Plan {
        let glass = glasses[0], foot = floor - 112
        var best = -Double.infinity, plan = Plan(edges: [0, page])
        for run in runs[0] {
            for type in stride(from: most, through: 20, by: -6) where run.length * type < (floor - top) * 0.68 || type < 27 {
                let broad = run.breadth * type, room = page - 72 - broad - 74, scale = min(880 / glass.height, (foot - top - 40) / glass.height, room / glass.width)
                let worth = log(scale) + 0.5 * log(type)
                guard worth > best else { continue }
                best = worth
                let left = 44 + (room - glass.width * scale) / 2, x = mirrored ? page - left - glass.width * (1 - glass.cup.axis) * scale : left + glass.width * glass.cup.axis * scale
                let high = min(floor - top - 60, run.length * type * 1.2)
                (plan.scale, plan.axes, plan.feet) = (scale, [x], [foot])
                plan.names = [Name(box: CGRect(x: mirrored ? 72 : page - 72 - broad, y: top, width: broad, height: high), type: type)]
            }
        }
        return plan
    }

    private func several() -> Plan {
        var best = -Double.infinity, plan = Plan()
        let low = floor - (n == 2 ? 100 : 84), play = n > 3 ? 34.0 : n == 3 ? 50 : 0
        for up in [1, 0] {
            for rise in stride(from: 0.0, through: 560, by: 40) {
                let feet = glasses.indices.map { i in
                    i % 2 == up ? low - rise - [0.35, 0, 0.9][i / 2 % 3] * play : low - [0, 0.9, 0.35][i / 2 % 3] * play
                }
                var scale = 1100.0
                while scale > 120 {
                    defer { scale *= 0.97 }
                    // Even with every name at its largest this would be no better, and smaller glasses less so.
                    guard log(scale) + (n == 2 ? 0.55 : 0.51) * log(most) - (rise < 150 ? 0.22 * (1 - rise / 150) : 0) > best else { break }
                    guard glasses.indices.allSatisfy({ feet[$0] - glasses[$0].height * scale > top + 70 }), let axes = axes(feet, scale) else { continue }
                    let edges = edges(axes, scale), centres = glasses.indices.map { (edges[$0] + edges[$0 + 1]) / 2 }
                    let found = glasses.indices.map { largest($0, centres[$0], edges[$0 + 1] - edges[$0], axes, feet, scale) }
                    let smallest = found.map(\.type).min() ?? 1, even = min(most, smallest / 0.86), types = found.map { min($0.type, even) }
                    let aside = zip(axes, centres).reduce(0) { $0 + abs($1.0 - $1.1) } / page
                    // A name that runs down in one line is the finer one.
                    let broken = found.count { $0.line > 0 }
                    let worth = log(scale) + (n == 2 ? 0.4 : 0.36) * log(types.reduce(0, +) / Double(n)) + 0.15 * log(smallest) - 0.5 * aside - 0.06 * Double(broken)
                        - (rise < 150 ? 0.22 * (1 - rise / 150) : 0) - max(0, least - smallest) * 0.1
                    guard worth > best else { continue }
                    best = worth
                    plan = Plan(scale: scale, axes: axes, feet: feet, edges: edges, names: glasses.indices.map { i in
                        let run = runs[i][found[i].line], broad = run.breadth * types[i], end = end(i, centres[i], broad, axes, feet, scale)
                        // Some air for a reader who has asked for larger type.
                        return Name(box: CGRect(x: centres[i] - broad / 2, y: top, width: broad, height: max(30, min(end - top, run.length * types[i] * 1.2))), type: types[i])
                    })
                }
            }
        }
        return plan
    }

    /// As near to an even spacing as the outlines of the glasses allow, or nil where they do not fit the page.
    private func axes(_ feet: [Double], _ scale: Double) -> [Double]? {
        let share = page / Double(n), fine = Double(glasses[0].cup.rows.count), margin = 16.0
        var gaps: [(Int, Int, Double)] = []
        for j in 1..<n { for i in 0..<j {
            let a = glasses[i], b = glasses[j], high = a.height * scale, other = b.height * scale
            var gap = j == i + 1 ? max(0.66 * share, (a.stand + b.stand) * scale + 22) : 0.3 * share * Double(j - i)
            for (k, row) in a.cup.rows.enumerated() {
                guard let row else { continue }
                let y = feet[i] - high * (1 - (Double(k) + 0.5) / fine), at = Int(((1 - (feet[j] - y) / other) * fine).rounded(.down))
                for q in (at - 1)...(at + 1) where b.cup.rows.indices.contains(q) {
                    if let near = b.cup.rows[q] { gap = max(gap, (row.right * a.width + near.left * b.width) * scale + 14) }
                }
            }
            gaps.append((i, j, gap))
        } }
        let sides = glasses.map { glass in (left: glass.cup.axis * glass.width * scale, right: (1 - glass.cup.axis) * glass.width * scale) }
        var first = sides.map { margin + $0.left }, last = sides.map { page - margin - $0.right }
        for j in 0..<n { for (a, b, gap) in gaps where b == j { first[j] = max(first[j], first[a] + gap) } }
        for i in (0..<n).reversed() { for (a, b, gap) in gaps where a == i { last[i] = min(last[i], last[b] - gap) } }
        guard zip(first, last).allSatisfy({ $0 <= $1 }) else { return nil }
        var axes = (0..<n).map { (Double($0) + 0.5) * share }
        for _ in 0..<100 {
            var moved = 0.0
            for (a, b, gap) in gaps where axes[b] - axes[a] < gap {
                let push = (gap - axes[b] + axes[a]) / 2
                axes[a] -= push
                axes[b] += push
                moved = max(moved, push)
            }
            for i in 0..<n { axes[i] = min(last[i], max(first[i], axes[i])) }
            if moved < 0.1 { break }
        }
        return axes
    }

    /// Hangings of about one width, each with its glass near the middle and the whole of its stand on it.
    private func edges(_ axes: [Double], _ scale: Double) -> [Double] {
        var edges = [0.0] + (1..<n).map { (axes[$0 - 1] + axes[$0]) / 2 } + [page]
        for _ in 0..<40 { for i in 1..<n {
            let left = edges[i - 1], right = edges[i + 1], wish = (0.25 * (2 * (axes[i - 1] + axes[i]) - left - right) + 0.7 * (left + right)) / 1.9
            edges[i] = max(axes[i - 1] + glasses[i - 1].stand * scale + 10, min(axes[i] - glasses[i].stand * scale - 10, wish))
        } }
        return edges
    }

    /// How far down a name of this breadth may run before it comes to a glass.
    private func end(_ i: Int, _ centre: Double, _ broad: Double, _ axes: [Double], _ feet: [Double], _ scale: Double) -> Double {
        var end = floor - 40
        for (j, glass) in glasses.enumerated() {
            let high = glass.height * scale, wide = glass.width * scale, air = i == j ? 0.0 : 10, fine = Double(glass.cup.rows.count)
            for (k, row) in glass.cup.rows.enumerated() {
                guard let row, axes[j] - row.left * wide < centre + broad / 2 + air, axes[j] + row.right * wide > centre - broad / 2 - air else { continue }
                end = min(end, feet[j] - high * (1 - Double(k) / fine) - (i == j ? 34 : 18))
                break
            }
        }
        return end
    }

    /// The largest type a name can have on its hanging, on one line, or on two where that helps a lot.
    private func largest(_ i: Int, _ centre: Double, _ share: Double, _ axes: [Double], _ feet: [Double], _ scale: Double) -> (type: Double, line: Int) {
        var best = (type: 12.0, line: 0)
        for (line, run) in runs[i].enumerated() {
            var type = min(most, (share - (n > 4 ? 16 : 28)) / run.breadth)
            while type > 12, top + run.length * type > end(i, centre, run.breadth * type, axes, feet, scale) { type -= 1.5 }
            if type > best.type * (best.type < 52 ? 1.25 : 1.8) || (line == 0 && type > 12) { best = (type, line) }
        }
        return best
    }
}

/// The paint cards: the colour of a hanging, and what it turns to when it is dipped again.
private struct Dye {
    let up: RGB, deep: RGB
    /// For a drink with next to no colour: how gladly it takes this one.
    let clear: Double
    private init(_ up: String, _ deep: String, clear: Double = 0.3) { (self.up, self.deep, self.clear) = (RGB(hex: up), RGB(hex: deep), clear) }

    private static let cards = [
        Dye("#F2836C", "#CF4634"), Dye("#F2A3AC", "#D25F7C"), Dye("#F5C6BE", "#DE8B86"), Dye("#F9BC8F", "#E3814C"), Dye("#F79B52", "#D9641F"),
        Dye("#F5B94F", "#EC9C2E"), Dye("#F7D76E", "#EAB431"), Dye("#F4E79C", "#DFC546"), Dye("#CFDB88", "#90A64A"), Dye("#BBD5A6", "#74A36C"),
        Dye("#9BD0B8", "#4B997F", clear: 0.14), Dye("#82C8D0", "#2B8A9B"), Dye("#A2C7E6", "#4A80BD", clear: 0.07), Dye("#C4AFDF", "#7F62AC", clear: 0.12),
        Dye("#D793B4", "#9A4675"), Dye("#E0B48A", "#AB6F41"), Dye("#D3A686", "#8A523B"), Dye("#EDDDBE", "#D2B27E", clear: 0.06), Dye("#C5D6DB", "#84A3AE", clear: 0)
    ]

    /// The same for a month, evening by evening: there are more drinks than cards, so a card may come back, but not beside or under itself.
    static func choose(month drinks: [SIMD3<Double>], seats: [Int], lines: Int) -> [Dye] {
        let means = cards.map { ($0.up.lab + $0.deep.lab) / 2 }
        var taken: [Int: Int] = [:], chosen = [Int](repeating: 0, count: drinks.count)
        for i in seats.indices.sorted(by: { seats[$0] < seats[$1] }) {
            let c = drinks[i], loud = hypot(c.y, c.z), pale = c.x > 0.8 ? PigmentEasel.smooth(-0.06, -0.035, -loud) : 0, evening = seats[i]
            func cost(_ k: Int) -> Double {
                let m = means[k], own = hypot(m.y, m.z), hue = loud > 1e-6 ? hypot(c.y / loud - m.y / own, c.z / loud - m.z / own) * min(1, loud / 0.05) : 0
                let wish = pale * cards[k].clear + (1 - pale) * (hue * 0.5 + abs(loud - own) * 1.1 + abs(c.x - m.x - 0.03) * 0.75)
                return (1...(lines * 2)).reduce(wish) { all, back in
                    guard let other = taken[evening - back] else { return all }
                    let d = means[other] - m
                    return all + max(0, 0.09 - (d * d).sum().squareRoot()) * (back <= lines + 1 ? 5 : 1.5)
                }
            }
            chosen[i] = cards.indices.min { cost($0) < cost($1) } ?? 0
            taken[evening] = chosen[i]
        }
        return chosen.map { cards[$0] }
    }

    /// One card for every drink, from the left: near its own colour, never the same twice, and clearly another than the one beside it.
    static func choose(_ drinks: [SIMD3<Double>]) -> [Dye] {
        let ups = cards.map(\.up.lab), means = cards.map { ($0.up.lab + $0.deep.lab) / 2 }
        func length(_ c: SIMD3<Double>) -> Double { (c * c).sum().squareRoot() }
        let wishes = drinks.map { c -> [(cost: Double, card: Int)] in
            let loud = hypot(c.y, c.z), pale = c.x > 0.8 ? PigmentEasel.smooth(-0.06, -0.035, -loud) : 0
            return cards.indices.map { k in
                let m = means[k], own = hypot(m.y, m.z), hue = loud > 1e-6 ? hypot(c.y / loud - m.y / own, c.z / loud - m.z / own) * min(1, loud / 0.05) : 0
                return (pale * cards[k].clear + (1 - pale) * (hue * 0.5 + abs(loud - own) * 1.1 + abs(c.x - m.x - 0.03) * 0.75), k)
            }.sorted { $0.cost < $1.cost }.prefix(9).map { $0 }
        }
        var best = Double.infinity, chosen: [Int] = []
        func pick(_ taken: [Int], _ sum: Double) {
            guard sum < best else { return }
            guard taken.count < drinks.count else { (best, chosen) = (sum, taken); return }
            for (cost, card) in wishes[taken.count] {
                let clash = taken.enumerated().reduce(0.0) { all, other in
                    let far = length(ups[other.element] - ups[card]), beside = other.offset == taken.count - 1
                    return all + max(0, (beside ? 0.1 : 0.06) - far) * (beside ? 5 : 4) + (other.element == card ? 1 : 0)
                }
                pick(taken + [card], sum + cost + clash)
            }
        }
        pick([], 0)
        return chosen.map { cards[$0] }
    }
}
