import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 叠罗汉. A pile of glasses that ought to fall: each stands on the rim of the one below, a little to one side, before a great pale
// moon. The title runs down the leading edge, and the names stand where the glasses leave room for them.

enum TowerSheet: PictureSheet {
    static let ground = RGB(hex: "#1B45B0"), night = true
    nonisolated private static let moon = RGB(hex: "#F7EBD2"), dust = RGB(hex: "#EBD5AB"), ink = RGB(hex: "#11183A")
    nonisolated private static let face = MenuFace(han: .init("NotoSerifSC-Bold"), latin: .init("BodoniSvtyTwoITCTT-Bold", 1.08))

    /// The column the title stands in, and the ground under the pile when nothing is written on it, in points.
    nonisolated private static let column: CGFloat = 106, bare: CGFloat = 22

    /// This Latin face is cut so tight that its words run together at the size of a name; a script whose letters join is left alone.
    nonisolated private static func air(_ text: String) -> Double { text.unicodeScalars.allSatisfy { $0.value < 0x250 } ? 0.04 : 0 }

    // MARK: The title

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let small = 15.5 * credit.scale, width = 440 - column - 22
        let line = credit.subtitle.isEmpty ? 0 : face.extent(of: credit.subtitle, size: small, width: width * 0.94).height, height = max(bare, line > 0 ? 13 + line : 0)
        return PictureHeading(height: height, usual: bare, atFoot: true, view: AnyView(
            ZStack(alignment: .topLeading) {
                Color.clear
                TowerTitle(text: credit.title, face: face, room: CGSize(width: column - 16, height: 587 + height - bare - 34), color: moon.color)
                    .frame(width: column, height: 587 + height - bare)
                if line > 0 {
                    Text(verbatim: credit.subtitle).tracking(small * air(credit.subtitle)).font(face.font(for: credit.subtitle, size: small))
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(moon.color)
                        .frame(width: width, alignment: .trailing)
                        .padding(.trailing, 22)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }
        ))
    }

    // MARK: The pile

    /// One glass where it stands. Everything in 1/1080 of the page's width.
    private struct Stand: Sendable {
        let drink: Int, foot: CGPoint, degrees: Double, tall: Double, body: Double, flipped: Bool
        /// Its outline, row by row, and what holds all of it.
        let rows: [CGRect], bounds: CGRect
        /// The side its neighbours leave free: -1 left, 1 right.
        let free: Double

        func touches(_ box: CGRect) -> Bool { bounds.intersects(box) && rows.contains { $0.intersects(box) } }
        func touches(_ other: Stand) -> Bool {
            bounds.insetBy(dx: -18, dy: -18).intersects(other.bounds) && rows.contains { other.touches($0.insetBy(dx: -18, dy: -18)) }
        }
    }

    /// Room for one name.
    private struct Label: Sendable { let drink: Int, box: CGRect, type: Double, color: RGB }

    /// A name at a type size of 100: how much room it takes on one, two or three lines.
    private struct Setting: Sendable { let shapes: [CGSize] }

    /// The room for glasses and names, and the moon behind them.
    private struct Stage: Sendable {
        let titled: Bool, left: Double, right: Double, top: Double, horizon: Double, middle: CGPoint, radius: Double

        /// `raised` lifts the ground, for a name written on it.
        init(_ shape: MenuPigments.Shape, raised: Double = 0) {
            let point = 1080 / 440.0
            titled = shape.tail > 0
            horizon = (shape.height - max(shape.tail, bare / 440)) * 1080 - raised
            (left, right, top) = (titled ? column * point + 6 : 26, 1058, 26)
            radius = titled ? max(800, horizon * 0.58) : max(630, (horizon + raised) * 0.46)
            middle = CGPoint(x: titled ? column * point + 10 + radius : 540, y: (horizon + raised) * 0.5)
        }

        /// The colour to write in, or nil where the edge of the moon would run through the words.
        func ink(on box: CGRect) -> RGB? {
            func far(_ x: Double, _ y: Double) -> Double { hypot(x - middle.x, y - middle.y) }
            guard box.maxY < horizon - 6 else { return nil }
            let corners = [far(box.minX, box.minY), far(box.maxX, box.minY), far(box.minX, box.maxY), far(box.maxX, box.maxY)]
            if corners.allSatisfy({ $0 < radius - 8 }) { return TowerSheet.ink }
            let nearest = far(max(box.minX, min(middle.x, box.maxX)), max(box.minY, min(middle.y, box.maxY)))
            return nearest > radius + 8 ? moon : nil
        }
    }

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        guard !drinks.isEmpty, let easel = PigmentEasel(width: shape.width, tall: shape.height) else { return MenuPrint(sheet: nil) }
        if shape.crowd { return tiers(drinks, cups, shape, easel) }
        let glasses = cups.map { TowerGlass($0) }, bodies = drinks.map { MenuPigments.stature($0.glass) }, names = drinks.map { setting($0.name) }
        let alone = drinks.count == 1 ? monument(glasses[0], bodies[0], names[0], shape) : nil
        let (stage, stands, labels) = alone.map { ($0.stage, [$0.stand], [$0.label]) } ?? piled(glasses, bodies, names, shape)
        func across(_ x: Double) -> Double { shape.mirrored ? 1080 - x : x }
        if !shape.bare {
            easel.moon(stage.middle, radius: stage.radius, horizon: stage.horizon, sky: ground, pale: moon, dust: dust, mirrored: shape.mirrored)
            // From the ground up: a glass stands on the rim of the one below, never behind it.
            for s in stands.reversed() {
                easel.stand(cups[s.drink], axis: glasses[s.drink].axis, tall: s.tall, on: CGPoint(x: across(s.foot.x), y: s.foot.y),
                            degrees: shape.mirrored ? -s.degrees : s.degrees, flipped: s.flipped != shape.mirrored)
            }
        }
        let plates = stands.sorted { $0.drink < $1.drink }.map { s -> CGRect in
            let cup = cups[s.drink], w: Double = s.tall * cup.aspect / cup.bounds.width, h: Double = s.tall / cup.bounds.height
            let axis: Double = (cup.bounds.minX + glasses[s.drink].axis * cup.bounds.width) * w, start = s.flipped != shape.mirrored ? w - axis : axis
            return CGRect(x: across(s.foot.x) - start, y: s.foot.y - cup.bounds.maxY * h, width: w, height: h).applying(.init(scaleX: 1 / 1080, y: 1 / 1080))
        }
        // The names are printed on the moon, and wait for it.
        guard !shape.bare else { return MenuPrint(plates: plates) }
        return MenuPrint(sheet: easel.finish(), marks: labels.sorted { $0.drink < $1.drink }.map {
            MenuPigments.mark($0.drink, x: across($0.box.midX), y: $0.box.midY, width: $0.box.width, height: $0.box.height, type: $0.type, color: $0.color)
        }, plates: plates)
    }

    /// More of them than could stand on each other's rims: trays, carried on the heads of the tallest, and the whole of it a
    /// little out of true. The higher a tray, the shorter.
    nonisolated private static func tiers(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape, _ easel: PigmentEasel) -> MenuPrint {
        let stage = Stage(shape), rows = MenuPigments.Crowd.shape(drinks.count, tall: true), glasses = cups.map { TowerGlass($0) }, last = rows.count - 1
        func across(_ x: Double) -> Double { shape.mirrored ? 1080 - x : x }
        var start = 0
        let sets = rows.map { count -> Range<Int> in defer { start += count }; return start..<(start + count) }
        let sizes = zip(drinks, cups).map { drink, cup -> CGSize in
            let tall = MenuPigments.stature(drink.glass) / cup.body
            return CGSize(width: tall * cup.aspect, height: tall)
        }
        let bodies = drinks.map { MenuPigments.stature($0.glass) }, tray = 13.0, wide = stage.right - stage.left - 24, middle = (stage.left + stage.right) / 2
        let spans = sets.indices.map { wide * (0.66 + 0.34 * Double($0) / Double(max(1, last))) }
        // Only the tip of what hangs on a rim stands up past the tray over it, and not into the foot of the next glass.
        let reaches: [Double] = drinks.indices.map { bodies[$0] * 0.25 + Double(sizes[$0].height) * 0.75 }
        let highs: [Double] = sets.map { row in row.map { reaches[$0] }.max() ?? 1 }, crown: Double = sets[0].map { sizes[$0].height }.max() ?? 1
        var scale = (stage.horizon - stage.top - 34 - tray * Double(last)) / (highs.dropFirst().reduce(0, +) + crown)
        for (r, row) in sets.enumerated() { scale = min(scale, spans[r] * 0.97 / row.reduce(0) { $0 + sizes[$1].width }) }
        // Where the glasses are low the trays stand further apart than their glasses are high: none of them, then, but the ground comes up.
        var foot = stage.horizon + 13, stands: [(drink: Int, foot: CGPoint, degrees: Double, tall: Double)] = [], trays: [(left: CGPoint, right: CGPoint)] = []
        for r in sets.indices.reversed() {
            let row = sets[r], sway = r == last ? 0 : (r % 2 == 0 ? -1.0 : 1) * (10 + 5 * Double(last - r)), tilt = r == last ? 0 : (r % 2 == 0 ? 1.0 : -1) * 0.011
            let left = middle + sway - spans[r] / 2, air = (spans[r] - row.reduce(0) { $0 + sizes[$1].width } * scale) / Double(row.count)
            func floor(_ x: Double) -> Double { foot + (x - middle) * tilt }
            if r != last { trays.append((CGPoint(x: left - 6, y: floor(left - 6)), CGPoint(x: left + spans[r] + 6, y: floor(left + spans[r] + 6)))) }
            var x = left + air / 2
            for i in row {
                let size = CGSize(width: sizes[i].width * scale, height: sizes[i].height * scale), lean = Double(drinks[i].seed % 5 - 2) * 0.7
                stands.append((i, CGPoint(x: x + glasses[i].axis * size.width, y: floor(x + size.width / 2) + 2), lean + tilt * 57.3, size.height))
                x += size.width + air
            }
            foot -= highs[r] * scale + tray
        }
        let plates = stands.sorted { $0.drink < $1.drink }.map { s -> CGRect in
            let cup = cups[s.drink], w: Double = s.tall * cup.aspect / cup.bounds.width, h: Double = s.tall / cup.bounds.height
            let axis: Double = (cup.bounds.minX + glasses[s.drink].axis * cup.bounds.width) * w
            return CGRect(x: across(s.foot.x) - (shape.mirrored ? w - axis : axis), y: s.foot.y - cup.bounds.maxY * h, width: w, height: h).applying(.init(scaleX: 1 / 1080, y: 1 / 1080))
        }
        guard !shape.bare else { return MenuPrint(plates: plates) }
        easel.moon(stage.middle, radius: stage.radius, horizon: stage.horizon, sky: ground, pale: moon, dust: dust, mirrored: shape.mirrored)
        for tray in trays {
            let page = easel.page
            page.setLineCap(.round)
            for (width, color, down) in [(13.0, ink, 0.0), (5.0, RGB(hex: "#E24A2B"), -1.5)] {
                page.setLineWidth(width)
                page.setStrokeColor(red: color.r, green: color.g, blue: color.b, alpha: 1)
                page.addLines(between: [CGPoint(x: across(tray.left.x), y: tray.left.y + 7 + down), CGPoint(x: across(tray.right.x), y: tray.right.y + 7 + down)])
                page.strokePath()
            }
        }
        for s in stands { easel.stand(cups[s.drink], axis: glasses[s.drink].axis, tall: s.tall, on: CGPoint(x: across(s.foot.x), y: s.foot.y), degrees: shape.mirrored ? -s.degrees : s.degrees, flipped: shape.mirrored) }
        return MenuPrint(sheet: easel.finish(), plates: plates)
    }

    /// One glass alone gets a monument: the ground rises under it, with its name written there as large as it goes.
    private nonisolated static func monument(_ glass: TowerGlass, _ body: Double, _ name: Setting, _ shape: MenuPigments.Shape) -> (stage: Stage, stand: Stand, label: Label) {
        let low = Stage(shape), edge = 1026.0, room = edge - low.left - 18, x = (low.left + low.right) / 2
        let one = min(126, room / name.shapes[0].width * 100), whole = one > 84 ? name.shapes[0] : name.shapes[1], type = one > 84 ? one : min(104, room / whole.width * 100)
        let words = CGSize(width: room, height: whole.height * type / 100), stage = Stage(shape, raised: words.height + 14)
        let widest: Double = glass.rows.compactMap { row in row.map { $0.upperBound - $0.lowerBound } }.max() ?? 1
        let tall: Double = min(stage.horizon - stage.top - 50, (stage.right - stage.left - 70) / widest, 1080 * body / glass.body)
        func lean(_ tall: Double, _ x: Double) -> Stand { stand(0, glass, tall: tall, body: tall * glass.rim, foot: CGPoint(x: x, y: stage.horizon + 16), degrees: 6, side: 1) }
        // Leaning, a tall stem carries its bowl far over to one side: the whole of it is brought back to the middle.
        let first = lean(tall, x), fit = min(1, (stage.right - stage.left - 40) / first.bounds.width)
        return (stage, lean(tall * fit, x - (first.bounds.midX - x) * fit * 0.9), Label(drink: 0, box: CGRect(x: edge - room, y: stage.horizon + 10, width: room, height: words.height), type: type, color: moon))
    }

    /// `side` is where it is shoved: what hangs on its rim hangs over there, away from the next foot and from its own name.
    private nonisolated static func stand(_ drink: Int, _ glass: TowerGlass, tall: Double, body: Double, foot: CGPoint, degrees: Double, side: Double) -> Stand {
        let flipped = glass.dressedRight != (side > 0), turn = degrees * .pi / 180, n = Double(glass.rows.count)
        let rows = glass.rows.enumerated().compactMap { i, row -> CGRect? in
            guard let row else { return nil }
            let up: Double = -(1 - (Double(i) + 0.5) / n) * tall
            let low = (flipped ? -row.upperBound : row.lowerBound) * tall, high = (flipped ? -row.lowerBound : row.upperBound) * tall
            let x: Double = foot.x + low - sin(turn) * up, y: Double = foot.y + up * cos(turn) + (low + high) / 2 * sin(turn)
            return CGRect(x: x, y: y - tall / n / 2 - 2, width: high - low, height: tall / n + 4)
        }
        return Stand(drink: drink, foot: foot, degrees: degrees, tall: tall, body: body, flipped: flipped, rows: rows, bounds: rows.reduce(CGRect.null) { $0.union($1) }, free: -side)
    }

    /// Glasses from the top down, one on the other around `x`. Nil when they do not fit the stage.
    private nonisolated static func stack(_ order: [Int], _ glasses: [TowerGlass], _ bodies: [Double], scale: Double, x: Double, first: Double, _ stage: Stage) -> [Stand]? {
        var stands: [Stand] = [], foot = CGPoint(x: x, y: stage.horizon + 13)
        for (level, i) in order.reversed().enumerated() {
            let glass = glasses[i], tall = bodies[i] * scale / glass.body, body = tall * glass.rim, side = level % 2 == 0 ? first : -first
            var dice = PigmentDice(i * 7 + level)
            let degrees = side * (level == 0 ? 2.2 : 4 + dice.next() * 2)
            if let below = stands.last {
                let under = glasses[below.drink], mouth = under.mouth * below.tall, turn = below.degrees * .pi / 180
                // As far over the edge as it can go and still seem to stand.
                let want = x + side * (22 + mouth * 0.34), rim = below.foot.x + sin(turn) * below.body
                let off = max(-mouth * 0.54, min(mouth * 0.54, want - rim)), up = below.body - mouth * 0.17
                foot = CGPoint(x: rim + off * cos(turn), y: below.foot.y - up * cos(turn) + off * sin(turn))
            } else { foot.x = x + side * 12 }
            let stand = stand(i, glass, tall: tall, body: body, foot: foot, degrees: degrees, side: side)
            guard stand.bounds.minX > stage.left, stand.bounds.maxX < stage.right, stand.bounds.minY > stage.top else { return nil }
            stands.append(stand)
        }
        return stands.reversed()
    }

    /// The pile and its stage. Where low glasses leave a lot of sky, the ground comes up to meet them.
    private nonisolated static func piled(_ glasses: [TowerGlass], _ bodies: [Double], _ names: [Setting], _ shape: MenuPigments.Shape) -> (Stage, [Stand], [Label]) {
        let stage = Stage(shape), (stands, labels) = pile(glasses, bodies, names, stage)
        let sky = (stands.map(\.bounds.minY).min() ?? 0) - stage.top
        guard sky > 160 else { return (stage, stands, labels) }
        let high = Stage(shape, raised: (sky - 60) * 0.45), again = pile(glasses, bodies, names, high)
        return again.0.isEmpty ? (stage, stands, labels) : (high, again.0, again.1)
    }

    /// The largest glasses that leave every name its room, in one pile or, where that would get thin, in two.
    private nonisolated static func pile(_ glasses: [TowerGlass], _ bodies: [Double], _ names: [Setting], _ stage: Stage) -> ([Stand], [Label]) {
        let n = glasses.count, all = Array(0..<n), wide = stage.right - stage.left, most: Double = n == 2 ? 92 : n == 3 ? 80 : n == 4 ? 70 : n == 5 ? 64 : 56
        var ways: [([[Int]], [Double])] = (n == 2 ? [0.54, 0.46, 0.62, 0.38, 0.68, 0.32] : [0.54, 0.5, 0.58, 0.45, 0.62, 0.38]).map { ([all], [$0]) }
        if n > 3 {
            let halves = halves(n, bodies)
            for a in [0.28, 0.24, 0.32, 0.2, 0.36] { for b in [0.74, 0.7, 0.78, 0.66, 0.62] { ways.append((halves, [a, b])) } }
        }
        var best: ([Stand], [Label]) = ([], []), worth = -Double.infinity
        func search(_ types: [Double], _ names: [Setting]) {
            for (orders, places) in ways {
                // A single pile, near the middle, is what this page is about, until its glasses would get too small for the page.
                // Between two piles there is less room, so there the size of the names counts for more.
                func value(_ scale: Double, _ type: Double) -> Double {
                    if orders.count > 1 { return log(scale) + 1.9 * log(type) - 4.45 }
                    return log(scale) + (n < 4 ? 0.9 : 0.8) * log(type) + (scale > (stage.titled ? 330 : 420) ? 0.1 : -0.8) - abs(places[0] - (stage.titled ? 0.54 : 0.5)) * 0.14
                }
                for turn in 0..<(1 << orders.count) {
                    var scale = 1000.0
                    while scale > 120, value(scale, types[0]) > worth {
                        defer { scale *= 0.97 }
                        let piles = orders.enumerated().compactMap { k, order in
                            stack(order, glasses, bodies, scale: scale, x: stage.left + wide * places[k], first: turn >> k & 1 == 0 ? 1 : -1, stage)
                        }
                        guard piles.count == orders.count, piles.count == 1 || !piles[0].contains(where: { a in piles[1].contains { a.touches($0) } }) else { continue }
                        let stands = piles.flatMap { $0 }
                        for type in types where value(scale, type) > worth {
                            guard let found = label(stands, names, type: type, stage) else { continue }
                            let value = value(scale, type) - found.cost * 0.045
                            if value > worth { (best, worth) = ((stands, found.labels), value) }
                            break
                        }
                    }
                }
            }
        }
        search(Array(stride(from: most, to: 42, by: -3)) + [42], names)
        // Names so long that nothing fits are set smaller, and the longest of them cut to size.
        if best.0.isEmpty { search([36, 30], names) }
        if best.0.isEmpty { search([24], names.map { Setting(shapes: $0.shapes.map { CGSize(width: min($0.width, 700), height: min($0.height, 420)) }) }) }
        return best
    }

    /// Two piles of the same drinks, as even in height as they can be, each in the order of the menu.
    private nonisolated static func halves(_ n: Int, _ bodies: [Double]) -> [[Int]] {
        let picks = (0..<(1 << n)).filter { $0.nonzeroBitCount == (n + 1) / 2 && $0 & 1 == 1 }
        func split(_ pick: Int) -> [[Int]] { [(0..<n).filter { pick >> $0 & 1 == 1 }, (0..<n).filter { pick >> $0 & 1 == 0 }] }
        func high(_ pick: Int) -> Double { split(pick).map { half in half.reduce(0.0) { $0 + bodies[$1] } }.max() ?? 0 }
        return split(picks.min { high($0) < high($1) } ?? 1)
    }

    // MARK: The names

    private nonisolated static func setting(_ name: String) -> Setting {
        func extent(_ text: String, _ width: CGFloat = .greatestFiniteMagnitude) -> CGSize { face.extent(of: text, size: 100, width: width) }
        let one = extent(name), loose = 5 + air(name) * 100 * Double(name.count), pieces = name.replacing("・", with: "・ ").split(separator: " ").map(String.init)
        var shapes = [CGSize(width: one.width + loose, height: one.height)]
        if pieces.count > 1 {
            let longest = pieces.map { extent($0).width }.max() ?? one.width
            for lines in 2...3 {
                var width = max(longest, one.width / Double(lines))
                while width < one.width, extent(name, width).height > one.height * (Double(lines) + 0.4) { width += 8 }
                if width < one.width * 0.9 { shapes.append(CGSize(width: width + loose, height: extent(name, width).height)) }
            }
        } else if name.unicodeScalars.contains(where: { $0.value >= 0x2E80 }) {
            // Chinese breaks only after a word, never leaves one letter alone and never tears a name of four; so does Japanese,
            // when it is long. A long name without words breaks in the middle.
            let ends = words(name), n = name.count, breaks = n > 7 || name.unicodeScalars.contains(where: \.properties.isIdeographic)
            var parts = (2..<max(3, n)).filter { part in
                breaks && n > 4 && n <= part * 3 && n % part != 1 && stride(from: part, to: n, by: part).allSatisfy(ends.contains)
            }
            if parts.isEmpty, n > 6 { parts = [(n + 1) / 2] }
            for part in parts.reversed() {
                let width = extent(String(name.prefix(part))).width + 5
                shapes.append(CGSize(width: width, height: extent(name, width).height))
            }
        }
        if shapes.count == 1 { shapes.append(shapes[0]) }
        return Setting(shapes: shapes)
    }

    /// After how many letters a word ends, in a script that puts no space there.
    private nonisolated static func words(_ name: String) -> Set<Int> {
        let all = CFRange(location: 0, length: name.utf16.count), reader = CFStringTokenizerCreate(nil, name as CFString, all, kCFStringTokenizerUnitWordBoundary, nil)
        var ends: Set<Int> = []
        while CFStringTokenizerAdvanceToNextToken(reader) != [] {
            let word = CFStringTokenizerGetCurrentTokenRange(reader)
            ends.insert(word.location + word.length)
        }
        return ends
    }

    /// Every name beside its own glass, clear of all glasses and of the edge of the moon. Nil when one finds no room.
    private nonisolated static func label(_ stands: [Stand], _ names: [Setting], type: Double, _ stage: Stage) -> (labels: [Label], cost: Double)? {
        // Much closer to its own glass than to any other, so there is no doubt whose name it is.
        let gap = 20.0
        var choices: [[(cost: Double, label: Label)]] = []
        for s in stands {
            var found: [(cost: Double, label: Label)] = []
            let shapes = names[s.drink].shapes, least = shapes[0].width > 520 ? min(type, max(38, type * 0.84)) : type
            for (at, shape) in (least < type ? shapes + shapes : shapes).enumerated() {
                // A long name may be a little smaller than the others.
                let small = at >= shapes.count, lines = (shape.height / shapes[0].height).rounded(), type = small ? least : type
                let size = CGSize(width: shape.width * type / 100, height: shape.height * type / 100)
                for side in [s.free, -s.free] {
                    for up in stride(from: 0.2, through: 0.84, by: 0.08) {
                        let y = s.foot.y - s.body * up, beside = s.rows.filter { $0.maxY > y - size.height / 2 && $0.minY < y + size.height / 2 }
                        guard let edge = side > 0 ? beside.map(\.maxX).max() : beside.map(\.minX).min() else { continue }
                        let box = CGRect(x: side > 0 ? edge + gap : edge - gap - size.width, y: y - size.height / 2, width: size.width, height: size.height)
                        guard box.minX > stage.left + 6, box.maxX < stage.right, box.minY > stage.top, let ink = stage.ink(on: box),
                              !stands.contains(where: { $0.drink != s.drink && $0.touches(box.insetBy(dx: -46, dy: -14)) }) else { continue }
                        let cost = abs(up - 0.52) + (lines - 1) * 0.35 + (small ? 0.45 : 0) + (side == s.free ? 0 : 0.6)
                        found.append((cost, Label(drink: s.drink, box: box, type: type, color: ink)))
                    }
                }
            }
            guard !found.isEmpty else { return nil }
            choices.append(Array(found.sorted { $0.cost < $1.cost }.prefix(10)))
        }
        func settle(_ taken: [Label], _ cost: Double) -> (labels: [Label], cost: Double)? {
            guard taken.count < choices.count else { return (taken, cost) }
            // Two names never stand close above each other unless their glasses do.
            let own = stands[taken.count]
            for choice in choices[taken.count] where !taken.enumerated().contains(where: { i, other in
                let apart = abs(stands[i].foot.x - own.foot.x) > 200
                return other.box.insetBy(dx: -30, dy: apart ? -90 : -24).intersects(choice.label.box)
            }) {
                if let all = settle(taken + [choice.label], cost + choice.cost) { return all }
            }
            return nil
        }
        return settle([], 0)
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ForEach(print.marks, id: \.drink) { mark in
            // Set towards its own glass; the name of a single one under it, or in line with what is written below.
            let entry = scene.entries[mark.drink], size = mark.type * 440, right = mark.center.x > print.plates[mark.drink].midX
            let side: (text: TextAlignment, frame: Alignment) = print.marks.count > 1 ? (right ? (.leading, .leading) : (.trailing, .trailing))
                : scene.credit == nil ? (.center, .center) : scene.direction == .rightToLeft ? (.leading, .leading) : (.trailing, .trailing)
            scene.title(entry, size: size, lines: 3, font: face.font(for: entry.name, size: size * scene.type.scale), alignment: side.text)
                .tracking(size * scene.type.scale * air(entry.name))
                .foregroundStyle(mark.color.color)
                .frame(width: mark.size.width * 440, height: mark.size.height * 440, alignment: side.frame)
                .position(x: mark.center.x * 440, y: mark.center.y * 440)
        }
    }

    // MARK: Before the paint, and in the row of styles

    static func backdrop(_ height: CGFloat) -> some View { ground.color }

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.fill(pen.page, "#1B45B0")
        pen.fill(Path(ellipseIn: CGRect(x: 21, y: 8, width: 84, height: 84)), "#F7EBD2")
        pen.fill(Path(CGRect(x: 7, y: 11, width: 8, height: 62)), "#F7EBD2")
        for (i, hex) in ["#F2C230", "#D8402C", "#E98A2B"].enumerated() { pen.glass(i == 1 ? 58 : 50, 13 + CGFloat(i) * 25, 1.56, hex, line: "#11183A", 1.4) }
    }
}

/// A title down the side of the page: Chinese and Japanese one letter under another, any other script whole and turned a quarter.
private struct TowerTitle: View {
    let text: String, face: MenuFace, room: CGSize, color: Color

    private var upright: Bool { text.unicodeScalars.contains { $0.properties.isIdeographic || (0x3040...0x30FF).contains($0.value) } }
    private var rightToLeft: Bool { text.unicodeScalars.contains { (0x0590...0x08FF).contains($0.value) } }

    var body: some View {
        Group { if upright { columns } else { turned } }
            .foregroundStyle(color)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }

    // MARK: Upright

    /// One letter, or a word or number of another script that is turned within the column.
    private struct Piece { let text: String, turned: Bool, length: CGFloat }

    /// Everything at a type size of 100.
    private var pieces: [Piece] {
        var pieces: [Piece] = [], word = ""
        func close() {
            if !word.isEmpty { pieces.append(Piece(text: word, turned: true, length: face.extent(of: word, size: 100).width)) }
            word = ""
        }
        for letter in text {
            let value = letter.unicodeScalars.first?.value ?? 0
            if letter.isWhitespace {
                close()
                pieces.append(Piece(text: "", turned: false, length: 34))
            } else if value < 0x250 { word.append(letter) } else {
                close()
                pieces.append(Piece(text: String(letter), turned: "ー〜～—…（）「」『』《》〈〉".contains(letter), length: 100))
            }
        }
        close()
        return pieces
    }

    private func split(_ pieces: [Piece], _ count: Int) -> [[Piece]] {
        let share = pieces.reduce(0) { $0 + $1.length } / CGFloat(count)
        var columns: [[Piece]] = [[]], run: CGFloat = 0
        for piece in pieces {
            if run + piece.length > share * CGFloat(columns.count) + 50, columns.count < count, !columns[columns.count - 1].isEmpty { columns.append([]) }
            columns[columns.count - 1].append(piece)
            run += piece.length
        }
        return columns
    }

    /// As few columns as give the largest letters.
    private var columns: some View {
        let pieces = pieces, lead: CGFloat = 1.1
        let ways = (1...6).map { count -> (columns: [[Piece]], size: CGFloat) in
            let columns = split(pieces, count), longest = columns.map { $0.reduce(0) { $0 + $1.length } }.max() ?? 1
            return (columns, min(room.width / (1 + CGFloat(columns.count - 1) * lead), room.height / longest * 100))
        }
        let way = ways.max { $0.size < $1.size } ?? ways[0], size = way.size
        // The first column is the one on the right.
        return HStack(alignment: .top, spacing: size * (lead - 1)) {
            ForEach(way.columns.indices.reversed(), id: \.self) { c in
                VStack(spacing: 0) {
                    ForEach(way.columns[c].indices, id: \.self) { i in
                        let piece = way.columns[c][i]
                        Text(verbatim: piece.text).font(face.font(for: piece.text, size: size)).fixedSize()
                            .fattened(size * 0.0035, color)
                            .rotationEffect(.degrees(piece.turned ? 90 : 0))
                            .frame(width: size, height: size * piece.length / 100)
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(height: room.height, alignment: .top)
    }

    // MARK: Turned

    /// The words in `count` lines of about the same length.
    private func lines(_ count: Int) -> [String] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init), share = CGFloat(text.count) / CGFloat(count)
        var lines = [""], run = 0
        for word in words {
            if !lines[lines.count - 1].isEmpty {
                if lines.count < count, CGFloat(run) + CGFloat(word.count) / 2 > share * CGFloat(lines.count) { lines.append("") } else { lines[lines.count - 1] += " " }
            }
            lines[lines.count - 1] += word
            run += word.count + 1
        }
        return lines
    }

    private var turned: some View {
        let lead: CGFloat = 0.94, latin = text.unicodeScalars.allSatisfy { $0.value < 0x2100 && !(0x0590...0x08FF).contains($0.value) }
        let ways = (1...5).map { count -> (lines: [String], size: CGFloat) in
            let lines = lines(count), longest = lines.map { face.extent(of: $0, size: 100).width + (latin ? CGFloat($0.count) * 3.5 : 0) }.max() ?? 1
            return (lines, min((room.width - (count > 1 ? 8 : 0)) / (lead * CGFloat(lines.count)), room.height / longest * 100))
        }
        let way = ways.max { $0.size < $1.size } ?? ways[0], size = way.size
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(way.lines.indices, id: \.self) { i in
                Text(verbatim: way.lines[i]).tracking(latin ? size * 0.035 : 0).font(face.font(for: way.lines[i], size: size)).fixedSize()
                    .fattened(size * (latin ? 0.0065 : 0.004), color)
                    .frame(height: size * lead)
            }
        }
        .frame(width: room.height, alignment: .leading)
        .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
        // What hangs below the last line needs some room at the edge of the page.
        .offset(y: rightToLeft ? 0 : -size * 0.1)
        .rotationEffect(.degrees(rightToLeft ? -90 : 90))
        .frame(width: room.width, height: room.height)
        .environment(\.layoutDirection, .leftToRight)
    }
}

private extension View {
    /// No face that both phones and Macs have is as heavy as a poster wants, so its upright strokes are printed wider than they
    /// are cut: seven times, each a `step` further.
    func fattened(_ step: CGFloat, _ color: Color) -> some View {
        shadow(color: color, radius: 0, x: step).shadow(color: color, radius: 0, x: -step)
            .shadow(color: color, radius: 0, x: step * 2).shadow(color: color, radius: 0, x: -step * 2)
    }
}
