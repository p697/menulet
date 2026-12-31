import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 睡莲. A pond with the evening in it: the glasses stand on the water, each over its own broken reflection, and the water goes
// from the last pink light at the top to night at the foot, where the title floats among the lilies.

enum LilySheet: PictureSheet {
    static let ground = RGB(hex: "#2B2A56"), night = true
    nonisolated private static let pale = RGB(hex: "#FFF6E6")
    nonisolated private static let face = MenuFace(han: .init("LXGWWenKaiGB-Medium"), latin: .init("InstrumentSerif-Regular", 1.24))
    nonisolated private static let slanted = MenuFace(han: .init("LXGWWenKaiGB-Regular"), latin: .init("InstrumentSerif-Italic", 1.2))

    // MARK: Words

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let width: CGFloat = 372, size = face.size(fitting: credit.title, width: width, most: 54 * credit.scale, least: 31 * credit.scale)
        let small = slanted.size(fitting: credit.subtitle, width: width, most: 17 * credit.scale, least: 15 * credit.scale)
        let tall = face.extent(of: credit.title, size: size, width: width).height
        let line = credit.subtitle.isEmpty ? 0 : slanted.extent(of: credit.subtitle, size: small, width: width).height + 3
        return PictureHeading(height: 10 + tall + line + 14, usual: 112, atFoot: true, view: AnyView(
            VStack(spacing: 3) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size))
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(slanted.font(for: credit.subtitle, size: small)) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.center)
            .foregroundStyle(pale.color)
            .shadow(color: ground.color.opacity(0.9), radius: 3)
            .shadow(color: ground.color.opacity(0.8), radius: 10)
            .frame(width: width + 12)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        ))
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ForEach(print.marks, id: \.drink) { mark in
            scene.name(mark, face)
                .shadow(color: ground.color.opacity(0.85), radius: 2)
                .shadow(color: ground.color.opacity(0.6), radius: 7)
        }
    }

    // MARK: Paint

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        let n = drinks.count, tall = shape.height * 1080, foot = tall - shape.tail * 1080, type = n < 3 ? 56.0 : shape.crowd ? 42 : 47
        var rows = MenuPigments.Rows(top: shape.head * 1080 + 26, bottom: foot - 16, caption: 0)
        rows.sides = n == 5 ? [(100, 980), (16, 1064)] : n == 3 ? [(16, 1064)] : [(24, 1056)]
        rows.fill = n < 3 ? 0.8 : 0.92
        rows.tallest = n == 1 ? 1040 : 900
        // A name a little too long for its place is set smaller; a much longer one gets a second line.
        let name = (rows.wraps(drinks, type: type * (drinks.allSatisfy(\.latin) ? 0.68 : 0.83), margin: 20) ? 2.6 : 1.36) * type
        // One or two glasses have room to show the whole of their reflection.
        rows.caption = name + 22 + (n < 3 ? 90 : 0)
        rows.step = { _, column, count in count == 3 ? [-6, 6, -6][column] : count == 2 ? [-6, 6][column] : 0 }
        if shape.crowd { (rows.crowd, rows.loose, rows.step) = (true, true, { _, _, _ in 0 }) }
        if shape.nameless { rows.caption = 16 }
        // The nearer ones stand before the others.
        let places = rows.stand(drinks, cups, mirrored: shape.mirrored).sorted { shape.nameless ? $0.foot < $1.foot : $0.drink < $1.drink }
        let marks = shape.nameless ? [] : places.map {
            MenuPigments.mark($0.drink, x: $0.x, y: $0.foot + 12 + name / 2, width: $0.cell - 20, height: name, type: type, color: pale)
        }
        let words = places.map { place in
            // Without a name there is still a little deep water under the foot.
            if shape.nameless { return CGRect(x: place.x - place.width * 0.3, y: place.foot + 4, width: place.width * 0.6, height: 22) }
            let run = drinks[place.drink].ems * type * 1.06, wide = min(run, place.cell - 30)
            return CGRect(x: place.x - wide / 2, y: place.foot + 12, width: wide, height: name)
        }
        let glasses = places.map { place in
            PigmentEasel.Cup(image: cups[place.drink].image, picture: place.picture(cups[place.drink]), body: place.body, color: MenuPigments.voice(drinks[place.drink]))
        }
        let sheet = shape.easel.flatMap { Pond(easel: $0, foot: foot, glasses: glasses, names: words, mirrored: shape.mirrored).paint() }
        return MenuPrint(sheet: sheet, marks: marks, plates: places.sorted { $0.drink < $1.drink }.map { $0.plate(cups[$0.drink]) })
    }

    // MARK: Before the paint

    static func backdrop(_ height: CGFloat) -> some View {
        LinearGradient(stops: [.init(color: Color(hex: "#C99ABF"), location: 0), .init(color: Color(hex: "#8F92C4"), location: 0.35),
                               .init(color: Color(hex: "#7480B8"), location: 0.72), .init(color: ground.color, location: 1)], startPoint: .top, endPoint: .bottom)
    }

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.context.fill(pen.page, with: .linearGradient(Gradient(colors: ["#E3A3BF", "#8F92C4", "#6C78B2", "#2B2A56"].map { Color(hex: $0) }), startPoint: .zero, endPoint: CGPoint(x: 0, y: 100)))
        for (x, y, long, hex) in [(8, 22, 20, "#F6C7CF"), (50, 16, 22, "#FBDDB0"), (4, 44, 15, "#B9A6D6"),
                                  (56, 46, 18, "#F2B4CB"), (6, 70, 16, "#8E9CD0"), (58, 73, 16, "#A9A0D8")] as [(CGFloat, CGFloat, CGFloat, String)] {
            pen.line(x, y, x + long, y, hex, 2.6)
        }
        for (x, y) in [(6, 17), (13, 26), (20, 14), (66, 13), (73, 24)] as [(CGFloat, CGFloat)] { pen.line(x, 0, x - 2, y, "#4F7A45", 3) }
        pen.glass(39, 24, 2.1, "#E8503A", line: "#FFF4E4", 1.4)
        for (y, half) in [(63, 6), (67, 9), (71, 12), (75, 8)] as [(CGFloat, CGFloat)] { pen.line(39 - half, y, 39 + half - 2, y, "#D9573F", 2) }
        pen.fill(Path(ellipseIn: CGRect(x: 6, y: 86, width: 30, height: 8)), "#5E8A5C")
        for (turn, hex) in [(-0.9, "#E77FA8"), (0.9, "#E77FA8"), (-0.4, "#F6AFC6"), (0.4, "#F6AFC6"), (0, "#FFE1E6")] {
            pen.line(21, 89, 21 + 9 * sin(turn), 89 - 9 * cos(turn), hex, 4)
        }
    }
}

/// The water and what lies on it, from the first wash to the last touch. Everything in 1/1080 of the page's width.
private struct Pond {
    typealias Tint = SIMD4<Double>
    let easel: PigmentEasel
    /// Where the title's water begins.
    let foot: Double
    let glasses: [PigmentEasel.Cup]
    /// Where the water has to lie dark and calm, because a name is written there.
    let names: [CGRect]
    let mirrored: Bool

    func paint() -> PigmentPress.Sheet? {
        guard let scene = PigmentEasel.scene("lily"), let plain = easel.draft(cups: [], { ground(scene, on: $0) }), let water = easel.draft(cups: [], { ground(scene, evening: true, on: $0) }),
              let mirror = easel.draft(cups: [], { page in for glass in glasses { reflect(glass, on: page) } }) else { return nil }
        for glass in glasses {
            PigmentEasel.silhouette(glass.image, RGB(hex: "#FFF6FA")).map { PigmentEasel.put($0, in: glass.picture, on: easel.page, alpha: 0.34) }
            PigmentEasel.put(glass, on: easel.page)
            // White glass takes the colour of the evening, most of all close to the water.
            easel.page.saveGState()
            easel.page.clip(to: glass.body.insetBy(dx: -4, dy: -4))
            easel.page.setBlendMode(.sourceAtop)
            shade(RGB(hex: "#7C78C0"), [(0, 0), (0.45, 0.05), (1, 0.27)], from: glass.body.minY, to: glass.body.maxY, on: easel.page)
            easel.page.restoreGState()
        }
        guard let whole = easel.draft(scale: 1, cups: glasses, { page in
            for layer in [water.picture, easel.page.makeImage()] { layer.map { PigmentEasel.put($0, in: CGRect(x: 0, y: 0, width: 1080, height: easel.tall), on: page) } }
        }) else { return nil }
        let oil = OilPaint(water, on: easel)
        var dice = PigmentDice(3)
        lap(oil, plain, water, mirror, &dice)
        deepen(oil, water, mirror, &dice)
        ripple(oil, whole, &dice)
        oil.lay(easel.page)
        glass(oil, whole, &dice)
        return oil.finish()
    }

    // MARK: The draft

    private var nightfall: Double { min(foot - 40, easel.tall - 170) }
    /// Lilies of the scene and where they go again, on either side of the title.
    private var corners: [(CGRect, CGRect)] {
        guard easel.tall - foot > 150 else { return [] }
        // Words that fill the width push them half out of the page.
        let out = easel.tall - foot > 330 ? 130.0 : 46
        return [(CGRect(x: 0, y: 1185, width: 300, height: 255), -74 - out), (CGRect(x: 262, y: 1268, width: 330, height: 172), 850 + out)].map { from, x in
            (from, CGRect(x: x, y: easel.tall - from.height * 0.82 - 14, width: from.width * 0.82, height: from.height * 0.82))
        }
    }
    private var blooms: [CGPoint] {
        [(42, 553), (53, 682), (1018, 915), (1040, 1018)].map { CGPoint(x: $0.0, y: $0.1) }.filter { $0.y < nightfall }
            + zip(corners, [CGPoint(x: 135, y: 143), CGPoint(x: 128, y: 120)]).map { CGPoint(x: $0.1.minX + $1.x * 0.82, y: $0.1.minY + $1.y * 0.82) }
    }
    /// Where a spot of the page lies in the scene, which is turned around when the page reads from the right.
    private func inScene(_ x: Double) -> Double { mirrored ? 1080 - x : x }

    /// The pond as it is by day; and with the evening on it, which is what gets painted.
    private func ground(_ scene: CGImage, evening: Bool = false, on page: CGContext) {
        page.saveGState()
        if mirrored { page.translateBy(x: 1080, y: 0); page.scaleBy(x: -1, y: 1) }
        PigmentEasel.put(scene, in: CGRect(x: 0, y: 0, width: 1080, height: 1440), on: page)
        // The calmest water of the scene goes on for as long as the title needs it.
        var y = nightfall - 20, turned = false
        while y < easel.tall {
            patch(scene, CGRect(x: 300, y: 1172, width: 780, height: 120), at: CGRect(x: 0, y: y, width: 1080, height: 170), turned: turned, on: page) {
                fade([(0, 0), (0.25, 1), (1, 1)], from: CGPoint(x: 0, y: y), to: CGPoint(x: 0, y: y + 170), on: $0)
            }
            y += 125
            turned.toggle()
        }
        let night = LilySheet.ground
        if evening {
            shade(RGB(hex: "#4B50A6"), [(0, 0), (1, 0.22)], from: 420, to: nightfall, on: page)
            shade(night, [(0, 0), (0.35, 0.62), (0.75, 0.86), (1, 1)], from: nightfall - 30, to: easel.tall - 14, on: page)
        }
        for (from, at) in corners {
            patch(scene, from, at: at, on: page) { round(RGB(r: 0, g: 0, b: 0), [(0, 1), (0.8, 1), (1, 0)], in: at, on: $0) }
        }
        page.restoreGState()
        guard evening else { return }
        if !corners.isEmpty { shade(night, [(0, 0), (1, 0.24)], from: nightfall, to: easel.tall, on: page) }
        // Under every row the water lies deeper, from bank to bank.
        for name in names {
            round(RGB(hex: "#454A9C"), [(0, 0.42), (0.55, 0.28), (1, 0)], in: CGRect(x: name.midX - 460, y: name.minY - 50, width: 920, height: name.height + 100), on: page)
        }
        // Every glass darkens the water it stands in, so its edges come forward.
        for glass in glasses {
            round(RGB(hex: "#3B3F86"), [(0, 0.3), (0.6, 0.24), (1, 0)], in: glass.body.insetBy(dx: -glass.body.width * 0.2, dy: -glass.body.height * 0.1), on: page)
        }
    }

    /// The glass upside down, a little shorter, fading as it goes.
    private func reflect(_ glass: PigmentEasel.Cup, on page: CGContext) {
        let foot = glass.body.maxY, squash = glasses.count < 3 ? 0.72 : glasses.count > 9 ? 0.34 : 0.6, long = glass.body.height * squash
        let all = CGRect(x: glass.picture.minX, y: foot + (foot - glass.picture.maxY) * squash, width: glass.picture.width, height: glass.picture.height * squash)
        page.saveGState()
        page.beginTransparencyLayer(in: all, auxiliaryInfo: nil)
        page.draw(glass.image, in: all)
        page.setBlendMode(.destinationIn)
        fade([(0, 0.95), (0.55, 0.86), (1, 0.12)], from: CGPoint(x: 0, y: foot), to: CGPoint(x: 0, y: foot + long), on: page)
        page.endTransparencyLayer()
        page.restoreGState()
    }

    private func patch(_ scene: CGImage, _ from: CGRect, at: CGRect, turned: Bool = false, on page: CGContext, _ mask: (CGContext) -> Void) {
        guard let piece = scene.cropping(to: from) else { return }
        page.saveGState()
        page.beginTransparencyLayer(in: at, auxiliaryInfo: nil)
        page.saveGState()
        if turned { page.translateBy(x: at.minX + at.maxX, y: 0); page.scaleBy(x: -1, y: 1) }
        PigmentEasel.put(piece, in: at, on: page)
        page.restoreGState()
        page.setBlendMode(.destinationIn)
        mask(page)
        page.endTransparencyLayer()
        page.restoreGState()
    }

    private func gradient(_ color: RGB, _ stops: [(Double, Double)]) -> CGGradient? {
        CGColorSpace(name: CGColorSpace.sRGB).flatMap {
            CGGradient(colorSpace: $0, colorComponents: stops.flatMap { [color.r, color.g, color.b, $0.1].map { CGFloat($0) } }, locations: stops.map { CGFloat($0.0) }, count: stops.count)
        }
    }
    /// Out from the middle of `area` to its edges.
    private func round(_ color: RGB, _ stops: [(Double, Double)], in area: CGRect, on page: CGContext) {
        page.saveGState()
        page.translateBy(x: area.midX, y: area.midY)
        page.scaleBy(x: area.width / 2, y: area.height / 2)
        gradient(color, stops).map { page.drawRadialGradient($0, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: .drawsAfterEndLocation) }
        page.restoreGState()
    }
    private func fade(_ stops: [(Double, Double)], from: CGPoint, to: CGPoint, on page: CGContext) {
        gradient(RGB(r: 0, g: 0, b: 0), stops).map { page.drawLinearGradient($0, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
    }
    private func shade(_ color: RGB, _ stops: [(Double, Double)], from: Double, to: Double, on page: CGContext) {
        gradient(color, stops).map { page.drawLinearGradient($0, start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to), options: .drawsAfterEndLocation) }
    }

    // MARK: The brush

    /// Places for strokes, evenly spread and in no order.
    private func spots(_ area: CGRect, _ across: Double, _ down: Double, _ dice: inout PigmentDice) -> [(x: Double, y: Double)] {
        var spots: [(x: Double, y: Double)] = []
        for y in stride(from: area.minY + down / 2, to: area.maxY, by: down) {
            let shift = dice.next() * across
            for x in stride(from: area.minX - shift, to: area.maxX + across, by: across) {
                spots.append((x + (dice.next() - 0.5) * across, y + (dice.next() - 0.5) * down * 1.6))
            }
        }
        for i in spots.indices.reversed() where i > 0 { spots.swapAt(i, Int(dice.next() * Double(i + 1))) }
        return spots
    }

    private func jitter(_ color: Tint, _ light: Double, _ hue: Double, _ dice: inout PigmentDice) -> Tint {
        let a = (dice.next() - 0.5) * light, b = (dice.next() - 0.5) * hue
        return (color + Tint(a + b, a, a - b, 0)).clamped(lowerBound: .zero, upperBound: Tint(repeating: 255))
    }

    private static func leaf(_ c: Tint) -> Bool { c.y > c.z * 1.04 && c.y > c.x * 0.89 && c.y < 185 }

    /// What the water shows at a spot: a piece of the glass standing over it, or nil. It is one or the other and never a
    /// mixture, so the reflections break by themselves; the further from the glass, the more its picture sways.
    private func piece(_ mirror: PigmentEasel.Draft, _ x: Double, _ y: Double, _ dice: inout PigmentDice) -> Tint? {
        let seen = mirror.color(x + (PigmentEasel.grain(x / 400 + 9, y / 11) - 0.5) * 46, y)
        guard seen.w > 40, dice.next() < seen.w / 255 * 0.92 else { return nil }
        var color = PigmentEasel.loud(Tint(seen.x, seen.y, seen.z, 0) * (255 / seen.w), 1.2)
        // The dark line around a glass is lost in the water, or it would lie there like a twig.
        color += (Self.line - color) * PigmentEasel.smooth(0.3, 0.08, PigmentEasel.light(color)) * 0.7
        return color + (Self.night - color) * PigmentEasel.smooth(foot - 60, foot + 40, y) * 0.62
    }

    private enum Pass { case broad, fine, plants }

    /// Level strokes over the whole pond, then the leaves and flowers in short ones that follow their drawing.
    private func lap(_ oil: OilPaint, _ plain: PigmentEasel.Draft, _ water: PigmentEasel.Draft, _ mirror: PigmentEasel.Draft, _ dice: inout PigmentDice) {
        let flow = PigmentEasel.flow(plain, soft: 1), blooms = blooms, corners = corners.map(\.1), all = CGRect(x: 0, y: 0, width: 1080, height: easel.tall - 22)
        for (pass, across, down) in [(Pass.broad, 20.0, 8.0), (.fine, 26, 15), (.plants, 5.4, 4.8)] {
            for (x, y) in spots(all, across, down, &dice) {
                var color = water.color(x, y)
                let bloom = blooms.contains { hypot((inScene(x) - $0.x) / 64, (y - $0.y) / 50) < 1 }
                // Where a glass is mirrored the water is clear of leaves.
                guard (bloom || (Self.leaf(plain.color(x, y)) && mirror.color(x, y).w < 90)) == (pass == .plants) else { continue }
                let near = 0.75 + 0.5 * y / easel.tall, dim = 1 - PigmentEasel.smooth(nightfall, easel.tall - 60, y) * 0.8, level = (PigmentEasel.grain(x / 170, y / 90) - 0.5) * 0.24
                var stroke: OilPaint.Stroke
                if pass == .plants {
                    // Flowers hold the last of the light.
                    if bloom { color *= 1.14 }
                    let way = flow.at(x, y), long = bloom ? 5 + dice.next() * 4 : 6 + dice.next() * 6
                    stroke = .init(x: x, y: y, reach: long, breadth: bloom ? 1.8 + dice.next() : 2.3 + dice.next() * 1.4,
                                   angle: bloom || way.strength > 0.015 ? way.angle : level, color: color, other: color)
                } else {
                    let fine = pass == .fine
                    // Night water comes right up to the lilies at the foot.
                    if corners.contains(where: { $0.insetBy(dx: -8, dy: -8).contains(CGPoint(x: inScene(x), y: y)) }) { color = water.color(260 + dice.next() * 560, y) }
                    var other = water.color(x + (dice.next() - 0.5) * 70, y + (dice.next() - 0.5) * 16)
                    if let piece = piece(mirror, x, y, &dice) {
                        color += (piece - color) * 0.88
                        other += (piece - other) * 0.62
                    }
                    stroke = .init(x: x, y: y, reach: (fine ? 9 + dice.next() * 13 : 20 + dice.next() * 26) * near,
                                   breadth: (fine ? 1.9 + dice.next() * 1.6 : 5.2 + dice.next() * 4) * near, angle: level, color: color, other: other)
                }
                stroke.color = jitter(PigmentEasel.loud(stroke.color, 1.3), 20 * dim, 14 * dim, &dice)
                stroke.other = jitter(PigmentEasel.loud(stroke.other, 1.3), 24 * dim, 14 * dim, &dice)
                stroke.bend = (dice.next() - 0.5) * stroke.breadth * 1.2
                (stroke.body, stroke.relief) = (0.92, dim)
                oil.lay(stroke, &dice)
            }
        }
    }

    /// The water around every foot catches the light, in broken rings.
    private func ripple(_ oil: OilPaint, _ whole: PigmentEasel.Draft, _ dice: inout PigmentDice) {
        let tints = ["#FFE3DC", "#EFB6D2", "#B9B4EC"].map { Self.tint($0) }
        for glass in glasses {
            let body = glass.body, line = body.maxY - 7, on = stride(from: body.minX, through: body.maxX, by: 3).filter { whole.cup($0, line) > 0.4 }
            let left = on.first ?? body.minX, right = on.last ?? body.maxX, half = max(30, (right - left) / 2), x0 = (left + right) / 2
            for ring in 0..<3 {
                let a = half * (1.08 + 0.3 * Double(ring)) + 10, b = a * 0.16, y0 = body.maxY - half * 0.1
                for step in stride(from: 0, to: 2 * Double.pi, by: 17 / a) {
                    // Widest and brightest at the two sides, where the water turns; gone in the middle of the outer rings.
                    let turn = step + dice.next() * 0.1, side = abs(cos(turn)), pick = Int(dice.next() * 3)
                    guard dice.next() < (ring == 0 ? 0.9 : side * side * (1.1 - 0.3 * Double(ring))) else { continue }
                    var stroke = OilPaint.Stroke(x: x0 + a * cos(turn), y: y0 + b * sin(turn), reach: 11 + (1 - side) * 16 + dice.next() * 10, breadth: 1.3 + dice.next() * 1.3,
                                                 angle: atan(tan(atan2(b * cos(turn), -a * sin(turn)))) * 0.08,
                                                 color: jitter(tints[pick], 16, 10, &dice), other: jitter(tints[(pick + 1) % 3], 30, 16, &dice))
                    stroke.body = (0.5 + 0.35 * side) * (1 - 0.25 * Double(ring))
                    oil.lay(stroke, &dice)
                }
            }
        }
    }

    /// Every glass stands over deeper water, coloured by what is in it, and there its name is written.
    private func deepen(_ oil: OilPaint, _ water: PigmentEasel.Draft, _ mirror: PigmentEasel.Draft, _ dice: inout PigmentDice) {
        let deep = ["#474A94", "#50509E", "#434F92"].map { Self.tint($0) }
        for (name, glass) in zip(names, glasses) {
            // However pale the drink, it stays darker than the words.
            let full = Tint(glass.color.r, glass.color.g, glass.color.b, 1) * 255, own = full * min(0.55, 0.38 / max(0.01, PigmentEasel.light(full)))
            let half = max(name.width * 0.5, glass.body.width * 0.36)
            for (x, y) in spots(CGRect(x: name.midX - half, y: name.minY, width: half * 2, height: name.height).insetBy(dx: -210, dy: -30), 17, 6, &dice) {
                let u = max(0, abs(x - name.midX) - half * 0.8) / 230, v = max(0, abs(y - name.midY) - name.height * 0.3) / (name.height * 0.2 + (y < name.midY ? 22 : 18))
                let near = PigmentEasel.smooth(0, 0.9, 1 - hypot(u, v))
                guard near > 0.05 else { continue }
                let under = piece(mirror, x, y, &dice) ?? water.color(x, y), dark = near * (0.74 + dice.next() * 0.2), pick = Int(dice.next() * 3)
                let fleck = dice.next() < 0.46 ? 0.5 + dice.next() * 0.4 : 0.12, shade = deep[pick] + (own - deep[pick]) * fleck, color = under + (shade - under) * dark
                var stroke = OilPaint.Stroke(x: x, y: y, reach: 16 + dice.next() * 26, breadth: 3.6 + dice.next() * 3, angle: (dice.next() - 0.5) * 0.08,
                                             color: jitter(color, 10, 8, &dice), other: jitter(under + (deep[(pick + 1) % 3] - under) * dark, 16, 12, &dice))
                (stroke.body, stroke.relief) = (min(0.92, near * 1.2), 0.8)
                oil.lay(stroke, &dice)
            }
        }
    }

    /// The glasses once more, in the same paint: broad strokes along their shape, then a fine brush for the edges and the light.
    private func glass(_ oil: OilPaint, _ whole: PigmentEasel.Draft, _ dice: inout PigmentDice) {
        let flow = PigmentEasel.flow(whole, soft: 2)
        for glass in glasses {
            let size = min(1.5, max(glasses.count > 9 ? 0.5 : 0.8, glass.body.height / 420))
            for (gap, reach, breadth, clear, body) in [(7.0, 12.0, 3.6, 0.0, 0.85), (4.2, 7, 1.7, 0.035, 0.9)] {
                for (x, y) in spots(glass.body, gap * size, gap * size, &dice) where whole.cup(x, y) > 0.35 {
                    let way = flow.at(x, y)
                    guard way.strength >= clear else { continue }
                    let color = whole.color(x, y), other = whole.color(x + (dice.next() - 0.5) * 8, y + (dice.next() - 0.5) * 8), long = reach * size * (0.6 + dice.next() * 0.7)
                    var stroke = OilPaint.Stroke(x: x, y: y, reach: long, breadth: breadth * size * (0.7 + dice.next() * 0.6), angle: way.angle,
                                                 color: jitter(PigmentEasel.loud(color, 1.16), 14, 10, &dice), other: jitter(PigmentEasel.loud(other, 1.16), 18, 12, &dice))
                    // Follow the curve of the glass to the end of the stroke.
                    let ahead = flow.at(x + cos(way.angle) * long * 0.7, y + sin(way.angle) * long * 0.7).angle - way.angle, turn = atan(tan(ahead))
                    stroke.bend = max(-0.35, min(0.35, turn)) * long * 0.6
                    (stroke.body, stroke.relief) = (body, 0.95)
                    oil.lay(stroke, &dice)
                }
            }
        }
    }

    private static let night = tint("#2B2A56"), line = tint("#4C3E78")
    private static func tint(_ hex: String) -> Tint { let c = RGB(hex: hex); return Tint(c.r * 255, c.g * 255, c.b * 255, 255) }
}
