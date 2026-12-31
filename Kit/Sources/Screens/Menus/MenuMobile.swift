import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 悬. A mobile of bent black wire: every glass hangs from a small yoke, a few painted leaves hold the balance, and each arm hangs
// from a point on the arm above it. The rest is air, and the title in red at the foot.

enum MobileSheet: PictureSheet {
    static let ground = RGB(hex: "#F3ECDD"), night = false
    nonisolated fileprivate static let ink = RGB(hex: "#17171A"), red = RGB(hex: "#E0301E"), yellow = RGB(hex: "#F5B31B")
    nonisolated fileprivate static let face = MenuFace(han: .init("PingFangSC-Semibold"), latin: .init("Futura-Bold", 0.94))
    nonisolated private static let light = MenuFace(han: .init("PingFangSC-Medium"), latin: .init("Futura-Medium"))

    // MARK: Words

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let width: CGFloat = 402, size = settle(face, credit.title, width, most: 66 * credit.scale, least: 35 * credit.scale)
        let small = settle(light, credit.subtitle, width, most: 17 * credit.scale, least: 16.5 * credit.scale)
        let tall = face.extent(of: credit.title, size: size, width: width).height, line = credit.subtitle.isEmpty ? 0 : light.extent(of: credit.subtitle, size: small, width: width).height + 5
        // Some faces keep a lot of air over and under their lines.
        let loose = max(0, face.extent(of: credit.title, size: size).height - size * 1.12), bold = size * 0.008
        return PictureHeading(height: (tall - loose + line + 6).rounded(.up), usual: 62, atFoot: true, view: AnyView(
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size))
                    // No Chinese face here is as heavy as the leaves, so the title is printed a little fatter than it is cut.
                    .shadow(color: red.color, radius: 0, x: bold, y: 0).shadow(color: red.color, radius: 0, x: -bold / 2, y: 0)
                    .foregroundStyle(red.color)
                    .padding(.vertical, -loose / 2)
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(light.font(for: credit.subtitle, size: small)).foregroundStyle(ink.color) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: width, alignment: .leading)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        ))
    }

    /// As large as one line allows. A text that has to break is set a little smaller where that saves it a last line of its own.
    private static func settle(_ face: MenuFace, _ text: String, _ width: CGFloat, most: CGFloat, least: CGFloat) -> CGFloat {
        let size = face.size(fitting: text, width: width, most: most, least: least)
        func lines(_ size: CGFloat) -> CGFloat { (face.extent(of: text, size: size, width: width).height / face.extent(of: text, size: size).height).rounded() }
        guard !text.isEmpty, lines(size) > 1 else { return size }
        let fewest = lines(size * 0.88)
        return stride(from: size, to: size * 0.88, by: -0.5).first { lines($0) <= fewest } ?? size * 0.88
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ForEach(print.marks, id: \.drink) { scene.name($0, face) }
    }

    // MARK: Paint

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        guard !drinks.isEmpty, let easel = PigmentEasel(width: shape.width, tall: shape.height) else { return MenuPrint(sheet: nil) }
        var hanging = Mobile(drinks, cups, floor: easel.tall - shape.tail * 1080 - 26, mirrored: shape.mirrored)
        let mobile = shape.crowd ? hanging.full() : hanging.hung()
        let page = easel.page
        page.ink(ground)
        page.fill(CGRect(x: 0, y: 0, width: 1080, height: easel.tall))
        flecks(easel)
        page.saveGState()
        if shape.mirrored { page.translateBy(x: 1080, y: 0); page.scaleBy(x: -1, y: 1) }
        let wire = MobileWire(page, ink: ink)
        for piece in mobile.pieces { piece.draw(wire, page) }
        page.restoreGState()
        for glass in shape.crowd ? mobile.glasses.sorted(by: { $0.box.maxY < $1.box.maxY }) : mobile.glasses {
            let body = glass.body(shape.mirrored)
            PigmentEasel.put(cups[glass.drink].image, in: Self.picture(cups[glass.drink], body), on: page)
        }
        return MenuPrint(sheet: easel.finish(), marks: shape.nameless ? [] : mobile.glasses.map { g in
            MenuPigments.mark(g.drink, x: shape.mirrored ? 1080 - g.x : g.x, y: g.name.midY, width: g.name.width, height: g.name.height, type: mobile.type, color: ink)
        }, plates: mobile.glasses.map { Self.picture(cups[$0.drink], $0.body(shape.mirrored)).applying(.init(scaleX: 1 / 1080, y: 1 / 1080)) })
    }

    /// Bits of straw in the paper, fewer towards the foot, where the page goes on without them.
    nonisolated private static func flecks(_ easel: PigmentEasel) {
        var dice = PigmentDice(61)
        easel.page.setLineWidth(1.7)
        for _ in 0..<300 {
            let x = dice.next() * 1080, y = dice.next() * easel.tall, turn = dice.next() * 6.28, long = 2 + dice.next() * 9, pale = dice.next() < 0.4
            let faint = min(1, (easel.tall - y) / 300) * (0.1 + dice.next() * 0.16)
            easel.page.ink(RGB(hex: pale ? "#FFFFFF" : "#A98F63"), pale ? faint * 2.4 : faint)
            easel.page.addLines(between: [CGPoint(x: x, y: y), CGPoint(x: x + cos(turn) * long, y: y + sin(turn) * long)])
            easel.page.strokePath()
        }
    }

    nonisolated private static func picture(_ cup: CupCutout, _ body: CGRect) -> CGRect {
        let w = body.width / cup.bounds.width, h = body.height / cup.bounds.height
        return CGRect(x: body.minX - cup.bounds.minX * w, y: body.minY - cup.bounds.minY * h, width: w, height: h)
    }

    // MARK: Before the paint

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.fill(pen.page, "#F3ECDD")
        let ink = "#17171A"
        func bow(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ top: CGFloat, _ width: CGFloat) {
            pen.stroke(Path { $0.move(to: CGPoint(x: x0, y: y0)); $0.addQuadCurve(to: CGPoint(x: x1, y: y1), control: CGPoint(x: (x0 + x1) / 2 - 3, y: top)) }, ink, width)
        }
        func leaf(_ form: MobileLeaf, _ x: CGFloat, _ y: CGFloat, _ long: Double, _ degrees: Double, _ hex: String) {
            pen.fill(Path(form.path(at: CGPoint(x: x, y: y), long: long, degrees: degrees)), hex)
        }
        pen.line(34, 0, 34, 9, ink, 0.8)
        bow(20, 17, 56, 15, 2, 1.7)
        bow(40, 29, 66, 27, 11, 1.4)
        pen.line(56, 15, 55, 19, ink, 0.8)
        leaf(.fin, 58, 9, 18, 4, "#E0301E")
        for (x, top, rim, half, hex) in [(20, 17, 34, 11, "#D8402C"), (66, 27, 50, 8.5, "#E9A13B")] as [(CGFloat, CGFloat, CGFloat, CGFloat, String)] {
            pen.line(x, top, x, rim - 6, ink, 0.8)
            pen.line(x - half, rim, x, rim - 6, ink, 0.8)
            pen.line(x + half, rim, x, rim - 6, ink, 0.8)
            pen.glass(x, rim, half / 7, hex, line: ink, 1)
        }
        pen.line(40, 29, 40, 50, ink, 0.8)
        leaf(.pebble, 40, 49, 17, 94, ink)
        leaf(.petal, 21, 66, 9, 172, "#F5B31B")
        pen.stroke(Path { $0.move(to: CGPoint(x: 31, y: 9)); $0.addCurve(to: CGPoint(x: 20, y: 66), control1: CGPoint(x: 34, y: 42), control2: CGPoint(x: 34, y: 66)) }, ink, 0.8)
        pen.fill(Path(CGRect(x: 7, y: 83, width: 47, height: 9)), "#E0301E")
    }
}

/// Where everything hangs, in 1/1080 of the page's width. It is laid out for a page read from the left and turned around as a
/// whole for the other.
private struct Mobile {
    /// One drink and its measures, for a highball one unit high.
    struct Glass {
        let drink: Int, tall: Double, wide: Double, left: Double, right: Double, half: Double, rim: Double, crown: Double
        /// The name at size 1: how wide it runs, how wide at best on two lines, and how high a line is.
        let run: Double, longest: Double, leading: Double
        let outline: [(left: Double, right: Double)]

        init(_ index: Int, _ drink: PrintDrink, _ cup: CupCutout, mirrored: Bool) {
            let grip = MobileGrip(cup), middle = mirrored ? 1 - grip.middle : grip.middle
            self.drink = index
            tall = MenuPigments.stature(drink.glass) / cup.body
            wide = tall * cup.aspect
            (left, right, half) = (middle * wide, (1 - middle) * wide, grip.half * wide)
            outline = grip.outline.map { mirrored ? (1 - $0.right, 1 - $0.left) : $0 }
            (rim, crown) = (grip.rim * tall, grip.crown * tall)
            func measure(_ text: String) -> Double { Double(MobileSheet.face.extent(of: text, size: 100).width) / 100 }
            run = measure(drink.name)
            let words = drink.name.split(separator: " ")
            leading = Double(MobileSheet.face.extent(of: drink.name, size: 100).height) / 100
            longest = words.indices.dropFirst().map { i in max(measure(words[..<i].joined(separator: " ")), measure(words[i...].joined(separator: " "))) }.min() ?? run * Double((drink.name.count + 1) / 2) / Double(max(1, drink.name.count))
        }
        /// What a name takes of the room it has.
        func width(_ type: Double, in room: Double) -> Double { run * type > room ? min(room, longest * type) : run * type }
        func yoke(_ scale: Double) -> Double { max(half * scale * 0.42, (rim - crown) * scale + 14, 34) }
        /// From the thread's end to the foot.
        func drop(_ scale: Double) -> Double { yoke(scale) + (tall - rim) * scale }
    }
    /// A glass where it hangs.
    struct Hung {
        let drink: Int, x: Double, end: Double, rim: Double, half: Double
        let box: CGRect
        var name: CGRect
        func body(_ mirrored: Bool) -> CGRect { mirrored ? CGRect(x: 1080 - box.maxX, y: box.minY, width: box.width, height: box.height) : box }
    }
    enum Piece {
        case arm(MobileArm, Double), knot(CGPoint, Double), ring(CGPoint, Double), limb(CGPoint, CGPoint, CGPoint, CGPoint, Double), thread(CGPoint, CGPoint)
        case leaf(MobileLeaf, CGPoint, Double, Double, Bool, RGB)

        func draw(_ wire: MobileWire, _ page: CGContext) {
            switch self {
            case .arm(let arm, let weight): wire.arm(arm, weight)
            case .knot(let at, let weight): wire.knot(at, weight)
            case .ring(let at, let weight): wire.ring(at, weight)
            case .limb(let a, let b, let c, let d, let weight): wire.limb(a, b, c, d, weight)
            case .thread(let a, let b): wire.thread(a, b)
            case .leaf(let leaf, let at, let long, let degrees, let flipped, let color):
                page.addPath(leaf.path(at: at, long: long, degrees: degrees, flipped: flipped))
                page.ink(color)
                page.fillPath()
            }
        }
    }
    /// Everything that hangs, at one scale.
    struct Plan { var type: Double, glasses: [Hung] = [], pieces: [Piece] = [] }

    let glasses: [Glass], floor: Double
    /// What a column keeps for its names at most.
    private var berth = 172.0
    init(_ drinks: [PrintDrink], _ cups: [CupCutout], floor: Double, mirrored: Bool) {
        glasses = zip(drinks, cups).enumerated().map { Glass($0, $1.0, $1.1, mirrored: mirrored) }
        self.floor = floor
    }

    /// As large as it can hang.
    mutating func hung() -> Plan {
        var low = 120.0, high = 1000.0, found: Plan?
        // Several very long names have to make do with less room, or nothing would hang at all.
        for width in [172.0, 150, 124, 100] where found == nil {
            berth = width
            found = plan(low)
        }
        while found == nil, low > 1 {
            low *= 0.8
            found = plan(low)
        }
        guard var best = found else { return Plan(type: 46) }
        for _ in 0..<22 {
            let middle = (low + high) / 2
            if let plan = plan(middle) { (low, best) = (middle, plan) } else { high = middle }
        }
        // A name that takes two lines gets just the width for them, or its last letter would stand on the second alone.
        for (i, hung) in best.glasses.enumerated() {
            let glass = glasses[hung.drink], spare = hung.name.width - (glass.longest + 1) * best.type
            if spare > 0, glass.run * best.type > hung.name.width { best.glasses[i].name = hung.name.insetBy(dx: spare / 2, dy: 0) }
        }
        return best
    }

    /// A month: one long arm under the other, each held by a thread from the one above, with a whole row of glasses along it.
    /// No names, and the threads are of different lengths, so a small glass hangs in the gap between two tall ones.
    func full() -> Plan {
        let rows = MenuPigments.Crowd.shape(glasses.count), last = rows.count - 1
        var start = 0
        let sets = rows.map { count -> Range<Int> in defer { start += count }; return start..<(start + count) }
        let spans = rows.indices.map { r in r == last ? 1000.0 : 930 }, bow = 30.0, drop = 15.0, play = 24.0
        var scale = 1000.0
        for (r, row) in sets.enumerated() { scale = min(scale, spans[r] * 0.98 / row.reduce(0) { $0 + glasses[$1].wide }) }
        // From an arm to the feet under it. A thread is never shorter than its yoke needs.
        func deep(_ row: Range<Int>, _ scale: Double) -> Double { bow + drop + play + (row.map { glasses[$0].drop(scale) }.max() ?? 0) }
        let room = floor - 58
        while scale > 60, sets.reduce(0, { $0 + deep($1, scale) }) - Double(last) * bow * 0.6 > room { scale *= 0.985 }
        let spare = max(0, room - sets.reduce(0) { $0 + deep($1, scale) } + Double(last) * bow * 0.6) / Double(rows.count)
        var plan = Plan(type: 40), y = 58.0, gap = 520.0, before: MobileArm?
        for (r, row) in sets.enumerated() {
            let aside = r % 2 == 0 ? -1.0 : 1, middle = 540 + (r == last ? 0 : aside * 28), left = middle - spans[r] / 2, pivot = p(gap, y)
            let arm = MobileArm(p(left, y + bow + aside * 7), pivot, p(left + spans[r], y + bow - aside * 7))
            plan.pieces += [.thread(before?.at(pivot.x) ?? p(pivot.x, -10), pivot), .arm(arm, r == 0 ? 7.5 : 6)]
            if let before { plan.pieces.append(.knot(before.at(pivot.x), 4)) }
            let air = (spans[r] - row.reduce(0) { $0 + glasses[$1].wide } * scale) / Double(row.count)
            var x = left + air / 2
            for (c, i) in row.enumerated() {
                let axis = x + glasses[i].left * scale, from = arm.at(axis), low = Double((c * 2 + r) % 3) / 2
                let own = glasses[i].drop(scale), most = y + bow + drop + play + (row.map { glasses[$0].drop(scale) }.max() ?? 0) - own
                let hung = hang(i, x: axis, from: min(most, from.y + drop + (play + spare * 0.5) * low), scale, room: 0, line: 0)
                plan.glasses.append(hung)
                plan.pieces += [.knot(from, 3)] + hold(hung, from: from)
                x += glasses[i].wide * scale + air
            }
            before = arm
            // The next arm hangs from between two glasses, never in front of one.
            let hung = plan.glasses.suffix(row.count)
            gap = zip(hung, hung.dropFirst()).map { ($0.box.maxX + $1.box.minX) / 2 }.min { abs($0 - 540) < abs($1 - 540) } ?? 540
            y += deep(row, scale) - bow * 0.6 + spare
        }
        return plan
    }

    private func plan(_ scale: Double) -> Plan? {
        switch glasses.count {
        case 1: one(scale)
        case 2: two(scale)
        case 3: three(scale)
        case 4: four(scale)
        case 5: five(scale)
        default: six(scale)
        }
    }

    // MARK: Setting out

    private struct Columns {
        /// Where the threads come down, the middle of the air between two columns, and the room a name has.
        var axes: [Double], seams: [Double], rooms: [Double]
    }

    /// Columns side by side, each as wide as its widest glass, with the air shared out between them.
    private func columns(_ sets: [[Int]], _ scale: Double, edge: Double = 34, gap: Double) -> Columns? {
        // No narrower than a name on two lines.
        let sides = sets.map { set in
            let least = min(berth, max(100, set.map { glasses[$0].longest * 41 / 2 + 8 }.max()!))
            return (max(least, set.map { glasses[$0].left * scale }.max()!), max(least, set.map { glasses[$0].right * scale }.max()!))
        }
        let spare = 1080 - edge * 2 - gap * Double(sets.count - 1) - sides.reduce(0) { $0 + $1.0 + $1.1 }
        guard spare >= 0 else { return nil }
        let air = spare / (Double(sets.count - 1) + 1.2)
        var x = edge + air * 0.6, axes: [Double] = [], seams: [Double] = []
        for side in sides {
            axes.append(x + side.0)
            x += side.0 + side.1
            seams.append(x + (gap + air) / 2)
            x += gap + air
        }
        let rooms = axes.indices.map { i in
            2 * min(i == 0 ? axes[i] - 16 : axes[i] - seams[i - 1] - 20, i == axes.count - 1 ? 1064 - axes[i] : seams[i] - axes[i] - 20)
        }
        return Columns(axes: axes, seams: Array(seams.dropLast()), rooms: rooms)
    }

    /// One size for all names; only a name much too long for its place goes on two lines.
    private func lettering(_ rooms: [Double], most: Double) -> (type: Double, lines: [Double]) {
        let least = max(41, most * 0.86), ones = zip(glasses, rooms).map { min(most, $1 / $0.run) }
        let type = zip(zip(glasses, rooms), ones).map { pair, one in one >= least ? one : max(37, min(most, pair.1 * 0.94 / pair.0.longest)) }.min() ?? most
        return (type, zip(glasses, rooms).map { ($0.run * type > $1 ? $0.leading * 2.06 : 1.3) * type })
    }

    private static let gap = 10.0

    /// From the end of its thread to the last line of its name.
    private func block(_ i: Int, _ scale: Double, _ lines: [Double]) -> Double { glasses[i].drop(scale) + Self.gap + lines[i] }

    private func hang(_ i: Int, x: Double, from y: Double, _ scale: Double, room: Double, line: Double) -> Hung {
        let g = glasses[i], rim = y + g.yoke(scale), top = rim - g.rim * scale, foot = top + g.tall * scale
        return Hung(drink: i, x: x, end: y, rim: rim, half: g.half * scale, box: CGRect(x: x - g.left * scale, y: top, width: g.wide * scale, height: g.tall * scale),
                    name: CGRect(x: x - room / 2, y: foot + Self.gap, width: room, height: line))
    }

    /// The thread to a glass and the yoke that holds it by the rim.
    private func hold(_ glass: Hung, from: CGPoint) -> [Piece] {
        let end = CGPoint(x: glass.x, y: glass.end), y = glass.rim + 4
        return [.thread(from, end), .thread(CGPoint(x: glass.x - glass.half, y: y), end), .thread(end, CGPoint(x: glass.x + glass.half, y: y))]
    }

    private func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }

    // MARK: One hanging for each number

    /// A wire that comes straight down and turns, once, into the stalk of a leaf.
    private func crook(_ from: CGPoint, _ to: CGPoint) -> Piece {
        let long = to.y - from.y
        return .limb(from, p(from.x, from.y + long * 0.6), p(from.x, to.y - 2), to, 5)
    }
    /// A leaf that hangs straight down from the end of an arm.
    private func leaf(_ form: MobileLeaf, from: CGPoint, thread: Double, long: Double, degrees: Double = 90, flipped: Bool = false, _ color: RGB) -> [Piece] {
        let stalk = p(from.x, from.y + thread)
        return [.thread(from, p(stalk.x, stalk.y + long * 0.1)), .leaf(form, stalk, long, degrees, flipped, color)]
    }
    /// The red leaf at the top of the page, out to the right of the joint it balances.
    private func flag(_ joint: CGPoint) -> [Piece] {
        let stalk = p(joint.x + 96, joint.y - 30), long = min(210, 1046 - stalk.x)
        return [.limb(joint, p(joint.x + 14, joint.y - 26), p(stalk.x - 40, stalk.y - 4), p(stalk.x + 14, stalk.y + 2), 5), .leaf(.fin, stalk, long, 6, false, MobileSheet.red)]
    }
    /// The same on the largest spot there was for it, if there was one.
    private func leaf(_ form: MobileLeaf, from: CGPoint, in nook: (y: Double, long: Double)?, _ color: RGB) -> [Piece] {
        nook.map { leaf(form, from: from, thread: $0.y - from.y, long: $0.long, degrees: 94, color) } ?? []
    }
    /// A long thread from somewhere along an arm.
    private func thread(_ arm: MobileArm, to end: CGPoint) -> [Piece] { [.knot(arm.at(end.x), 4), .thread(arm.at(end.x), end)] }
    /// Where the whole of it hangs from the top of the page, and its first two arms, one under the end of the other.
    private func top(_ main: MobileArm, _ weight: Double, _ second: MobileArm) -> [Piece] {
        [.thread(p(main.pivot.x, -10), main.pivot), .arm(main, weight), .thread(main.right, second.pivot), .arm(second, weight - 1.5)] + flag(main.right)
    }
    /// Half an arm: from where it is held out to one side, with an eye at its end.
    private func bough(_ knot: CGPoint, _ end: CGPoint) -> [Piece] {
        let a = (end.x - knot.x) / 3
        return [.limb(knot, p(knot.x + a, knot.y), p(end.x - a, end.y - 2 * (end.y - knot.y) / 3), end, 6.5), .ring(end, 6)]
    }

    /// How far `at` lies from the nearest glass or name, to either side; never more than 200.
    private func room(_ at: CGPoint, among hung: [Hung], type: Double) -> Double {
        hung.reduce(200.0) { least, glass in
            var least = least
            if at.y > glass.box.minY, at.y < glass.box.maxY {
                let rows = glasses[glass.drink].outline, row = rows[min(rows.count - 1, Int((at.y - glass.box.minY) / glass.box.height * Double(rows.count)))]
                least = min(least, max(glass.box.minX + row.left * glass.box.width - at.x, at.x - glass.box.minX - row.right * glass.box.width))
            }
            if at.y > glass.name.minY - 6, at.y < glass.name.maxY { least = min(least, abs(at.x - glass.x) - glasses[glass.drink].width(type, in: glass.name.width) / 2) }
            return least
        }
    }

    /// The largest leaf that can hang on a thread at `x` between `top` and `foot`, clear of every glass and name: low in its
    /// place, though not on the floor of it, or as high as it goes.
    private func nook(_ x: Double, _ top: Double, _ foot: Double, among hung: [Hung], type: Double, most: Double, high: Bool = false) -> (y: Double, long: Double)? {
        let rows = stride(from: top, to: max(top, foot), by: 10).map { (y: $0, room: room(p(x, $0), among: hung, type: type) - 28) }
        for long in stride(from: most, through: 76, by: -6) {
            let need = Int(long / 10) + 1, fits = rows.indices.dropLast(need).filter { i in rows[i...(i + need)].allSatisfy { $0.room > long * 0.5 } }
            if let i = high ? fits.first : fits.dropLast(fits.count / 4).last { return (rows[i].y, long) }
        }
        return nil
    }

    /// A wire from where it is held over and down to a leaf, in the widest bow that stays clear of glasses and names.
    private func bow(_ knot: CGPoint, _ stalk: CGPoint, among hung: [Hung], type: Double) -> Piece {
        let way = stalk.x > knot.x ? 1.0 : -1, tall = stalk.y - knot.y
        let bows = [70.0, 50, 34, 22, 12, 4].flatMap { out in [0.45, 0.7, 0.9].map { hang in
            [knot, p(knot.x + way * out, knot.y), p(stalk.x - way * abs(stalk.x - knot.x) * hang, stalk.y - tall * 0.4), p(stalk.x, stalk.y + 12)]
        } } + [0.35, 0.6, 0.8].map { down in [knot, p(knot.x, knot.y + tall * down), p(knot.x + way * 6, stalk.y - tall * (1 - down) * 0.4), p(stalk.x, stalk.y + 12)] }
        func least(_ q: [CGPoint]) -> Double { MobileWire.curve(q[0], q[1], q[2], q[3]).dropFirst(4).map { room($0, among: hung, type: type) }.min() ?? 0 }
        let best = bows.first { least($0) > 16 } ?? bows.max { least($0) < least($1) }!
        return .limb(best[0], best[1], best[2], best[3], 6.5)
    }

    /// A portrait: the glass on one side, and on the other a cascade of leaves that weighs as much.
    private func one(_ scale: Double) -> Plan? {
        let g = glasses[0], x = max(380 - max(0, g.right * scale - 260) * 0.4, 40 + g.left * scale), type = min(78, 700 / g.run), line = type * 1.3
        let spare = floor - 280 - block(0, scale, [line])
        guard x + g.right * scale < 672, scale < 900, spare >= 0 else { return nil }
        let glass = hang(0, x: x, from: 280 + spare * 0.45, scale, room: min(2 * x - 40, 720), line: line)
        let main = MobileArm(p(x, 236), p(540, 104), p(784, 178), lean: 0.05), second = MobileArm(p(728, 350), p(784, 214), p(960, 330), lean: -0.15)
        let third = MobileArm(p(840, 610), p(960, 480), p(1018, 540), lean: 0.05)
        return Plan(type: type, glasses: [glass], pieces: top(main, 8.5, second) + [.thread(second.right, third.pivot), .arm(third, 6)] + hold(glass, from: main.left)
            + leaf(.petal, from: second.left, thread: 60, long: 132, MobileSheet.yellow) + leaf(.pebble, from: third.left, thread: 150, long: 256, degrees: 96, MobileSheet.ink)
            + leaf(.petal, from: third.right, thread: 60, long: 88, flipped: true, MobileSheet.red))
    }

    /// A duet: the first high, the second low, a leaf over the one and a leaf under the other.
    private func two(_ scale: Double) -> Plan? {
        guard let c = columns([[0], [1]], scale, gap: 70), scale < 860 else { return nil }
        let (type, lines) = lettering(c.rooms, most: 60), a = c.axes[0], b = c.axes[1], seam = c.seams[0]
        let spare = [214.0, 430].enumerated().map { floor - $1 - block($0, scale, lines) }
        guard spare[0] >= 150, spare[1] >= 0 else { return nil }
        let left = hang(0, x: a, from: 214 + spare[0] * 0.06, scale, room: c.rooms[0], line: lines[0]), right = hang(1, x: b, from: 430 + spare[1] * 0.85, scale, room: c.rooms[1], line: lines[1])
        let main = MobileArm(p(a, 180), p(seam - 80, 84), p(b - 70, 140)), second = MobileArm(p(max(b - 164, seam + 74), 268), p(b - 70, 176), p(b, 246))
        let out = main.at(seam - 10), room = floor - left.name.maxY, long = min(170, room * 0.62), stalk = p(a + long * 0.5, left.name.maxY + room * 0.5)
        let over = nook(second.left.x, second.left.y + 50, right.box.minY + 160, among: [left, right], type: type, most: min(170, (second.left.x - out.x - 16) / 0.6), high: true)
        return Plan(type: type, glasses: [left, right], pieces: top(main, 8, second) + hold(left, from: main.left) + hold(right, from: second.right)
            + leaf(.pebble, from: second.left, in: over, MobileSheet.ink) + [.knot(out, 4), crook(out, stalk), .leaf(.petal, p(stalk.x + 10, stalk.y), long, 174, false, MobileSheet.yellow)])
    }

    /// High, low and between: the black leaf fills the air under the first.
    private func three(_ scale: Double) -> Plan? {
        guard let c = columns([[0], [1], [2]], scale, gap: 44), scale < 700 else { return nil }
        let (type, lines) = lettering(c.rooms, most: 54), (l, m, r) = (c.axes[0], c.axes[1], c.axes[2]), tops = [186.0, 270, 260]
        let spare = tops.enumerated().map { floor - $1 - block($0, scale, lines) }
        guard spare.allSatisfy({ $0 >= 0 }) else { return nil }
        let all = zip(tops, [0.05, 0.96, 0.42]).enumerated().map { i, at in hang(i, x: c.axes[i], from: at.0 + spare[i] * at.1, scale, room: c.rooms[i], line: lines[i]) }
        let joint = m + (r - m) * 0.55, main = MobileArm(p(l, 156), p(c.seams[0] + 40, 78), p(joint, 134)), second = MobileArm(p(m, 244), p(joint, 166), p(r, 230))
        let out = main.at(c.seams[0]), under = all[0].name.maxY, room = floor - under, long = min(190, room * 0.56), stalk = p(max(l + long * 0.42, 60 + long), under + room * 0.5)
        let small = second.at(m + (joint - m) * 0.52)
        return Plan(type: type, glasses: all, pieces: top(main, 7.5, second) + hold(all[0], from: main.left) + hold(all[1], from: second.left) + hold(all[2], from: second.right)
            + leaf(.petal, from: small, thread: 90, long: 112, MobileSheet.yellow) + [.knot(out, 4), crook(out, stalk), .leaf(.pebble, p(stalk.x + 10, stalk.y), long, 172, false, MobileSheet.ink)])
    }

    /// Two and two, the lower pair on an arm of its own that hangs through the middle, with the black leaf between them.
    private func four(_ scale: Double) -> Plan? {
        guard let c = columns([[0, 2], [1, 3]], scale, gap: 90) else { return nil }
        let rooms = c.rooms + c.rooms, (type, lines) = lettering(rooms, most: 52), (l, r) = (c.axes[0], c.axes[1])
        let high = max(158 + block(0, scale, lines), 226 + block(1, scale, lines)), low = high + 88, spare = [2, 3].map { floor - low - block($0, scale, lines) }
        guard spare.allSatisfy({ $0 >= 0 }) else { return nil }
        let starts = [158, high - block(1, scale, lines), low + spare[0] * 0.5, low + spare[1]]
        let all = starts.enumerated().map { i, y in hang(i, x: c.axes[i % 2], from: y, scale, room: rooms[i], line: lines[i]) }
        let seam = (all[0].box.maxX + all[1].box.minX) / 2, joint = r - 70
        let main = MobileArm(p(l, 130), p(seam - 10, 70), p(joint, 110)), second = MobileArm(p(seam + 60, 220), p(joint, 142), p(r, 190))
        let third = MobileArm(p(l, high + 64), p(seam - 40, high + 4), p(r, high + 64)), stem = third.at(seam + 6)
        return Plan(type: type, glasses: all, pieces: top(main, 7.5, second) + thread(main, to: third.pivot) + [.arm(third, 7)]
            + leaf(.petal, from: second.left, thread: 70, long: 120, MobileSheet.yellow)
            + leaf(.pebble, from: stem, in: nook(stem.x, stem.y + 70, floor, among: all, type: type, most: 200), MobileSheet.ink)
            + zip(all, [main.left, second.right, third.left, third.right]).flatMap { hold($0, from: $1) })
    }

    /// Two at each side and one between them, over the two leaves that balance the lower glasses.
    private func five(_ scale: Double) -> Plan? {
        guard let c = columns([[0, 3], [2], [1, 4]], scale, gap: 40) else { return nil }
        let (l, m, r) = (c.axes[0], c.axes[1], c.axes[2]), rooms = [0, 2, 1, 0, 2].map { c.rooms[$0] }, (type, lines) = lettering(rooms, most: 48), step = 88.0
        let left = floor - 160 - step - block(0, scale, lines) - block(3, scale, lines), right = floor - 228 - step - block(1, scale, lines) - block(4, scale, lines)
        let middle = floor - 240 - block(2, scale, lines)
        guard left >= 0, right >= 0, middle >= 190 else { return nil }
        func place(_ i: Int, _ x: Double, _ y: Double) -> Hung { hang(i, x: x, from: y, scale, room: rooms[i], line: lines[i]) }
        let a = place(0, l, 160 + left * 0.2), b = place(1, r, 228 + right * 0.2), d = place(2, m, 240 + middle * 0.24)
        let all = [a, b, d, place(3, l, a.name.maxY + step + left * 0.4), place(4, r, b.name.maxY + step + right * 0.6)]
        let joint = m + (r - m) * 0.5, main = MobileArm(p(l, 130), p(c.seams[0] + 50, 70), p(joint, 112)), second = MobileArm(p(m, 210), p(joint, 144), p(r, 198))
        let hook = p(c.seams[0], a.name.maxY + 12), other = p(c.seams[1], b.name.maxY + 12), ends = [p(l, hook.y + 50), p(r, other.y + 50)]
        let room = floor - d.name.maxY, dark = p(m - 46, d.name.maxY + room * 0.4), gold = p(m + 104, d.name.maxY + room * 0.12)
        return Plan(type: type, glasses: all, pieces: top(main, 7.5, second) + thread(main, to: hook) + thread(second, to: other) + bough(hook, ends[0]) + bough(other, ends[1]) + [
            bow(hook, dark, among: all, type: type), .knot(hook, 6.5), .leaf(.pebble, dark, min(180, room * 0.52), 80, false, MobileSheet.ink),
            bow(other, gold, among: all, type: type), .knot(other, 6.5), .leaf(.petal, gold, min(116, room * 0.32), 88, false, MobileSheet.yellow)
        ] + zip(all, [main.left, second.right, second.left] + ends).flatMap { hold($0, from: $1) })
    }

    /// Three and three. Two of the lower ones share an arm, whichever two can hang most alike; small leaves go where there is air.
    private func six(_ scale: Double) -> Plan? {
        guard let c = columns([[0, 3], [1, 4], [2, 5]], scale, gap: 36) else { return nil }
        let (type, lines) = lettering(c.rooms + c.rooms, most: 46), tops = [160.0, 228, 222], (l, m, r) = (c.axes[0], c.axes[1], c.axes[2])
        let ends = (0..<3).map { tops[$0] + block($0, scale, lines) }, first = abs(ends[0] - ends[1]) < abs(ends[1] - ends[2])
        let pair = first ? [0, 1] : [1, 2], alone = first ? 2 : 0, high = max(ends[pair[0]], ends[pair[1]])
        let starts = (0..<3).map { $0 == alone ? ends[alone] + 88 : high + 92 }, spare = (0..<3).map { floor - starts[$0] - block($0 + 3, scale, lines) }
        guard spare.allSatisfy({ $0 >= 0 }) else { return nil }
        func place(_ i: Int, _ y: Double) -> Hung { hang(i, x: c.axes[i % 3], from: y, scale, room: c.rooms[i % 3], line: lines[i]) }
        let up = (0..<3).map { place($0, $0 == alone ? tops[$0] + spare[$0] * 0.3 : high - block($0, scale, lines)) }
        let all = up + (0..<3).map { place($0 + 3, starts[$0] + spare[$0] * ($0 == 1 ? 0.2 : 0.7)) }
        let joint = (m + r) / 2, main = MobileArm(p(l, 130), p(c.seams[0] + 44, 70), p(joint, 112)), second = MobileArm(p(m, 198), p(joint, 144), p(r, 192))
        let hook = p(c.seams[first ? 1 : 0], up[alone].name.maxY + 12), end = p(c.axes[alone], hook.y + 50)
        let third = MobileArm(p(c.axes[pair[0]], high + 64), p(c.seams[first ? 0 : 1], high + 8), p(c.axes[pair[1]], high + 64)), stem = third.pivot
        return Plan(type: type, glasses: all, pieces: top(main, 7.5, second) + thread(first ? second : main, to: hook) + thread(first ? main : second, to: stem)
            + bough(hook, end) + [.knot(hook, 6.5), .arm(third, 6.5)]
            + leaf(.pebble, from: stem, in: nook(stem.x, stem.y + 60, floor, among: all, type: type, most: 170), MobileSheet.ink)
            + leaf(.petal, from: hook, in: nook(hook.x, hook.y + 60, floor, among: all, type: type, most: 130, high: true), MobileSheet.yellow)
            + zip(all, [main.left, second.left, second.right] + (first ? [third.left, third.right, end] : [end, third.left, third.right])).flatMap { hold($0, from: $1) })
    }
}
