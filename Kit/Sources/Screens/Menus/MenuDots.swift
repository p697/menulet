import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 点彩. An afternoon on the lawn by the water. No colour is mixed: dots lie side by side and the eye does the rest. The first
// glasses stand in the sun with the water behind them, the last ones in the shade of the tree, and round every glass the ground
// goes the other way: darker and cooler by a pale drink, lighter by a dark one.

enum DotsSheet: PictureSheet {
    static let ground = RGB(hex: "#2A1C63"), night = true
    nonisolated fileprivate static let ink = RGB(hex: "#2C1259"), cream = RGB(hex: "#FFF6CF")
    nonisolated private static let face = MenuFace(han: .init("NotoSerifSC-Bold"), latin: .init("Baskerville-Bold", 1.06))
    /// The title keeps to this much of the page, and the leaves to what is left of it.
    private static let titleWidth: CGFloat = 304
    nonisolated fileprivate static let leaves = 858.0, frame = 30.0

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        // A word with a hyphen in it goes to the next line whole.
        let title = credit.title.replacingOccurrences(of: "-", with: "-\u{2060}")
        let size = face.size(fitting: title, width: titleWidth, most: 48 * credit.scale, least: 30 * credit.scale)
        let small = credit.subtitle.isEmpty ? 0 : face.size(fitting: credit.subtitle, width: titleWidth, most: 18 * credit.scale, least: 15 * credit.scale)
        func tall(_ text: String, _ size: CGFloat) -> CGFloat { text.isEmpty ? 0 : face.extent(of: text, size: size, width: titleWidth).height }
        return PictureHeading(height: 24 + tall(title, size) + tall(credit.subtitle, small), usual: 112, view: AnyView(
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title).font(face.font(for: title, size: size))
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(face.font(for: credit.subtitle, size: small)) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(ink.color)
            .frame(width: titleWidth, alignment: .leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 25).padding(.top, 22)
        ))
    }

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        let line = drinks.count == 1 ? 62.0 : drinks.count == 2 ? 54 : shape.crowd ? 40 : 46
        func stand(_ lines: Double) -> [MenuPigments.Place] {
            if shape.crowd {
                var rows = MenuPigments.Rows(top: shape.head * 1080 + 26, bottom: shape.height * 1080 - frame - (shape.nameless ? 22 : 10), sides: [(44, 1036)],
                                             caption: shape.nameless ? 14 : lines * line + 18, fill: 0.92, crowd: true)
                rows.loose = true
                return rows.stand(drinks, cups, mirrored: shape.mirrored)
            }
            return self.stand(drinks, cups, top: shape.head * 1080 + 22, bottom: shape.height * 1080 - frame - 18, caption: lines * line + 32, mirrored: shape.mirrored)
        }
        // Names a little too long for one line are all set a little smaller; much longer ones get a second line.
        var lines = 1.45, places = stand(lines), type = line * (places.map { ($0.cell - 14) / (drinks[$0.drink].ems * line * (drinks[$0.drink].latin ? 1.13 : 1.04)) }.min() ?? 1)
        if type < line * 0.8 { (lines, type) = (2.5, line); places = stand(lines) }
        type = min(type, line)
        let last = places.last?.row ?? 0
        let marks = shape.nameless ? [] : places.map {
            MenuPigments.mark($0.drink, x: $0.x, y: $0.foot + 6 + lines * line / 2, width: $0.cell - 14, height: lines * line, type: type, color: $0.row == last ? cream : ink)
        }
        return MenuPrint(sheet: Lawn(drinks, places, cups, marks, shape)?.paint(), marks: marks, plates: places.map { $0.plate(cups[$0.drink]) })
    }

    /// Rows on one scale like `Rows`, but a wide glass gets a wider share of its row than a narrow one, so all of them grow.
    nonisolated private static func stand(_ drinks: [PrintDrink], _ cups: [CupCutout], top: Double, bottom: Double, caption: Double, mirrored: Bool) -> [MenuPigments.Place] {
        let left = 42.0, wide = 996.0, gap = 26.0, step = [[0.0], [-6, 12], [0, 14, -6]]
        let sizes = zip(drinks, cups).map { drink, cup -> CGSize in
            let tall = MenuPigments.stature(drink.glass) / cup.body
            return CGSize(width: tall * cup.aspect, height: tall)
        }
        var start = 0
        let rows = MenuPigments.Rows.shape(drinks.count).map { count -> Range<Int> in defer { start += count }; return start..<(start + count) }
        let highest = rows.map { row in row.map { sizes[$0].height }.max() ?? 1 }, all = highest.reduce(0, +)
        var scale = min(1120, (bottom - top - caption * Double(rows.count)) / all)
        for row in rows { scale = min(scale, (wide - gap * Double(row.count)) / row.reduce(0) { $0 + sizes[$1].width }) }
        let air = (bottom - top - all * scale) / Double(rows.count) - caption, before = rows.count > 1 ? 0.5 : 0.66
        var y = top, places: [MenuPigments.Place] = []
        for (r, row) in rows.enumerated() {
            let foot = y + air * before + highest[r] * scale, shares = row.map { sizes[$0].width * scale + 60 }, total = shares.reduce(0, +)
            var x = left
            for (c, i) in row.enumerated() {
                let cell = wide * shares[c] / total, middle = x + cell / 2
                places.append(.init(drink: i, row: r, column: c, count: row.count, x: mirrored ? 1080 - middle : middle, foot: foot + step[min(row.count, 3) - 1][c],
                                    width: sizes[i].width * scale, height: sizes[i].height * scale, cell: cell))
                x += cell
            }
            y = foot + caption + air * (1 - before)
        }
        return places
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ForEach(print.marks, id: \.drink) { scene.name($0, face) }
    }

    /// The view from far off: sky, water, lawn and shade inside their frame.
    static func backdrop(_ height: CGFloat) -> some View {
        LinearGradient(stops: [.init(color: Color(hex: "#DCDDF2"), location: 0.18), .init(color: Color(hex: "#7E9C93"), location: 0.21), .init(color: Color(hex: "#A9B2EA"), location: 0.27),
                               .init(color: Color(hex: "#B3BBEA"), location: 0.36), .init(color: Color(hex: "#D2D545"), location: 0.42), .init(color: Color(hex: "#D9D53E"), location: 0.56),
                               .init(color: Color(hex: "#7561AE"), location: 0.68), .init(color: Color(hex: "#6547A8"), location: 1)], startPoint: .top, endPoint: .bottom)
            .overlay { Rectangle().strokeBorder(ground.color, lineWidth: 12) }
    }

    static func thumbnail(_ pen: PictureThumbnail) {
        let bands: [(rows: Range<Int>, colors: [String])] = [(0..<4, ["#CFD9F6", "#F3E3E6", "#DDE0F7"]), (4..<8, ["#7E9BEB", "#A9BDF5", "#EBCFC8"]),
                                                            (8..<13, ["#F2DC1E", "#B9CC2A", "#F7E85A", "#86B53A"]), (13..<19, ["#5B3DB5", "#3C2A93", "#8463C9", "#EFA33A"])]
        pen.fill(pen.page, "#9C93C4")
        var dice = PigmentDice(3)
        func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ hex: String) { pen.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), hex) }
        for band in bands {
            for row in band.rows {
                for column in 0..<15 {
                    let color = band.colors[Int(dice.next() * Double(band.colors.count))]
                    dot(CGFloat(column) * 5.6 + (row % 2 == 0 ? 0 : 2.8), CGFloat(row) * 5.4 + 1.5, 3.1, color)
                }
            }
        }
        pen.stroke(pen.page, "#2A1C63", 7)
        pen.glass(39, 34, 2.5, "#E23A22", line: "#2C1259", 1.6)
        for k in 0..<9 { dot(25 + CGFloat(k) * 3.5, 34, 1.5, "#FFF6CF") }
    }
}

// MARK: The painting

/// Everything there is to paint, and what colour each spot of it is.
private struct Lawn {
    typealias Tone = PigmentDots.Tone
    private let easel: PigmentEasel, H: Double, mirrored: Bool, titled: Bool
    /// The view, the glasses, the glasses from very far off, and their shadows on the grass.
    private let scene: PigmentEasel.Draft, glass: PigmentEasel.Draft, haze: PigmentEasel.Draft, shade: PigmentEasel.Draft
    private let outline: PigmentSilhouette
    private let names: [(box: CGRect, long: Double, pale: Bool)]
    /// How large the dots of a glass are: the smaller the glasses, the smaller.
    private let fine: Double
    /// Where the hills, the bank, the edge of the shade and the deep of it lie on this page.
    private let hills: Double, shore: Double, dusk: Double, deep: Double

    init?(_ drinks: [PrintDrink], _ places: [MenuPigments.Place], _ cups: [CupCutout], _ marks: [MenuPrint.Mark], _ shape: MenuPigments.Shape) {
        guard let easel = shape.easel, let first = places.first, let last = places.last else { return nil }
        let stand = places.map { PigmentEasel.Cup(image: cups[$0.drink].image, picture: $0.picture(cups[$0.drink]), body: $0.body, color: DotsSheet.ground) }
        let front = places.filter { $0.row == first.row }, back = places.filter { $0.row == last.row }, high = front.map(\.height).max() ?? 0
        (self.easel, H, mirrored, titled) = (easel, easel.tall, shape.mirrored, shape.head * 1080 > 40)
        fine = places.count < 3 ? 1.28 : !shape.crowd ? 1 : places.count <= 12 ? 0.86 : places.count <= 20 ? 0.74 : 0.62
        // The first glasses rise over the water, the last ones into the shade; a single row does both.
        hills = max(110, shape.head * 1080 - 4)
        shore = max(hills + 190, (front.map(\.foot).min() ?? 0) - high * 0.40)
        dusk = max(shore + 60, first.row == last.row ? last.foot - high * 0.06 : (back.map(\.body.minY).min() ?? 0) - 70)
        deep = dusk + (H - dusk) * 0.32
        func only(_ page: CGContext) { for cup in stand { PigmentEasel.put(cup, on: page) } }
        let fading = CGColorSpace(name: CGColorSpace.sRGB).flatMap { CGGradient(colorSpace: $0, colorComponents: [0, 0, 0, 1, 0, 0, 0, 0.9, 0, 0, 0, 0], locations: [0, 0.4, 0.96], count: 3) }
        func fallen(_ page: CGContext) {
            for cup in stand {
                // Three times, a little apart, or a stem would leave no shadow; and fainter the further it falls.
                for low in [-7.0, 0, 7] {
                    page.saveGState()
                    page.translateBy(x: cup.body.midX, y: cup.body.maxY - 10 + low)
                    page.concatenate(CGAffineTransform(a: 1, b: 0, c: shape.mirrored ? 0.95 : -0.95, d: 0.30, tx: 0, ty: 0))
                    page.translateBy(x: -cup.body.midX, y: -cup.body.maxY)
                    page.beginTransparencyLayer(in: cup.body, auxiliaryInfo: nil)
                    PigmentEasel.put(cup, on: page)
                    page.setBlendMode(.destinationIn)
                    fading.map { page.drawLinearGradient($0, start: CGPoint(x: 0, y: cup.body.maxY), end: CGPoint(x: 0, y: cup.body.minY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
                    page.endTransparencyLayer()
                    page.restoreGState()
                }
            }
        }
        guard let view = PigmentEasel.scene("dots"),
              let scene = easel.draft(scale: 0.25, cups: [], { PigmentEasel.put(view, in: CGRect(x: 0, y: 0, width: 1080, height: 1440), on: $0) }),
              let glass = easel.draft(cups: stand, only), let haze = easel.draft(scale: 1 / 26, cups: [], only), let shade = easel.draft(scale: 0.1, cups: [], fallen)
        else { return nil }
        (self.scene, self.glass, self.haze, self.shade, outline) = (scene, glass, haze, shade, glass.silhouette())
        names = marks.map { mark in
            let w = mark.size.width * 1080, h = mark.size.height * 1080
            return (CGRect(x: mark.center.x * 1080 - w / 2, y: mark.center.y * 1080 - h / 2, width: w, height: h), min(w, drinks[mark.drink].ems * mark.type * 1080), mark.color == DotsSheet.cream)
        }
    }

    /// The view, its bands moved to where this page needs them. In the picture the hills begin at 150, the boats end at 300, the
    /// bank runs from 405 up to 350 and the shade begins at 1000.
    private func view(_ x: Double, _ y: Double) -> (tone: Tone, sky: Bool) {
        var x = mirrored ? 1080 - x : x, down: Double
        let rise = 55 * x / 1080, bank = shore - rise, boats = hills + 150
        var sky = false
        // Beside a title there is nothing but sky; the leaves begin where it ends, bough by bough.
        let leaves = titled && y < hills + 40 ? DotsSheet.leaves - 34 + 120 * PigmentEasel.grain(4, y / 64) + 40 * (PigmentEasel.grain(x / 24, y / 24) - 0.5) : 0
        if y < hills, titled, x >= leaves {
            // However high the sky, leaves keep their size: the boughs go up and down it.
            let up = (hills - y).truncatingRemainder(dividingBy: 280)
            down = 150 - (up < 140 ? up : 280 - up)
        } else if y < hills {
            down = y / hills * 150
        } else if y < boats {
            down = 150 + y - hills
        } else if y < bank {
            // Ripples, and the reflections of the boats breaking up in them.
            let far = (y - boats) / (bank - boats), ripple = PigmentEasel.grain(x / 46, y / 6)
            down = 300 + (101 - rise) * (far + ripple) / 2
            if x < 980, far * 1.7 > PigmentEasel.grain(x * 0.7, y * 0.7) { x = 270 + 320 * PigmentEasel.grain(x / 70, y / 8) }
        } else if y < dusk {
            down = 405 - rise + (595 + rise) * (y - bank) / (dusk - bank)
        } else {
            down = y < deep ? 1000 + 200 * (y - dusk) / (deep - dusk) : 1200 + 240 * (y - deep) / (H - deep)
        }
        if x < leaves {
            x *= 230 / DotsSheet.leaves
            sky = y < hills
        }
        let tone = scene.soft(x, down).color.lab
        // From this near the peach dots turn the water pink; let it be water.
        let water = sky ? 0 : PigmentEasel.smooth(0.02, -0.03, tone.z) * PigmentEasel.smooth(0.62, 0.75, tone.x)
        return ([tone.x - 0.07 * water, tone.y * 1.3 - 0.02 * water, tone.z * (1.3 + 0.9 * water)], sky)
    }

    /// The colour of the ground, and how far its dots may stray from it. `bare` is the ground as it is seen through a glass.
    private func ground(_ x: Double, _ y: Double, bare: Bool = false) -> (tone: Tone, play: Double) {
        let seen = view(x, y)
        var tone = seen.tone, play = seen.sky ? 0.55 : 1.0
        // Where a name will stand the dots calm down: full sun on the lawn, deep shade below it, and no shadow across either.
        var calm = 0.0, night = false
        for name in names where abs(y - name.box.midY) < name.box.height * 0.26 + 60 {
            let u = max(0, abs(x - name.box.midX) - name.long / 2) / 150, v = max(0, abs(y - name.box.midY) - name.box.height * 0.26) / 44
            let k = PigmentEasel.smooth(1, 0.1, hypot(u, v) + (PigmentEasel.grain(x / 40 + 9, y / 22) - 0.5) * 0.5)
            if k > calm { (calm, night) = (k, name.pale) }
        }
        let shadow = shade.soft(x, y)
        if shadow.cover > 0.05 {
            // Light that has been through a drink keeps some of its colour.
            let own = shadow.color.lab
            tone += (Tone(0.40, 0.055 + own.y * 0.5, -0.14 + max(0, own.z) * 0.5) - tone) * PigmentEasel.smooth(0.05, 0.5, shadow.cover) * 0.88 * (1 - calm)
        }
        let near = haze.soft(x, y)
        if !bare, near.cover > 0.02 {
            let k = PigmentEasel.smooth(0.02, 0.36, near.cover) * (night ? 1 : 1 - calm), pale = PigmentEasel.smooth(0.55, 0.8, near.color.lab.x)
            let dark = Tone(min(tone.x, 0.54), tone.y * 1.1 - 0.025, tone.z * 0.35 - 0.085), light = Tone(max(tone.x, 0.80), tone.y * 0.6, tone.z * 0.6 + 0.03)
            tone += (light + (dark - light) * pale - tone) * k * 0.68
            play *= 1 - 0.35 * k
        }
        tone += ((night ? Tone(0.33, 0.035, -0.135) : Tone(0.89, -0.05, 0.175)) - tone) * calm * (night ? 0.86 : 0.78)
        play *= 1 - 0.5 * calm
        return (tone, play)
    }

    func paint() -> PigmentPress.Sheet? {
        var brush = PigmentDots(seed: 5)
        // Large dots to cover, small ones to sing; and all of them smaller on the far side of the water.
        let far = CGRect(x: 0, y: 0, width: 1080, height: shore + 20), close = CGRect(x: 0, y: shore + 20, width: 1080, height: H - shore - 20)
        for (area, gap, r, shake) in [(far, 11.0, 8.2, 0.2), (close, 13, 9.8, 0.2), (far, 8, 4.1, 0.3), (close, 9.6, 4.9, 0.3)] {
            brush.scatter(area, gap: gap, shake: shake) { brush, x, y in
                guard !outline.holds(x, y) else { return }
                let (tone, play) = ground(x, y)
                brush.touch(x, y, r * (0.8 + brush.dice.next() * 0.35), brush.part(of: tone, play: play))
            }
        }
        border(&brush)
        drinks(&brush)
        easel.page.ink(RGB(hex: "#B0A4AA"))
        easel.page.fill(CGRect(x: 0, y: 0, width: 1080, height: H))
        return easel.finish { brush.press(on: &$0) }
    }

    /// A band of dark dots, and among them the opposite of whatever they lie beside.
    private func border(_ brush: inout PigmentDots) {
        let night = DotsSheet.ground.lab, frame = DotsSheet.frame, inner = frame * 1.6
        brush.scatter(CGRect(x: 0, y: 0, width: 1080, height: H), gap: 10.5) { brush, x, y in
            let edge = min(x, y, 1080 - x, H - y)
            guard edge < frame else { return }
            let beside = view(min(1080 - inner, max(inner, x)), min(H - inner, max(inner, y))).tone, z = brush.dice.next()
            brush.touch(x, y, 7.2 * (0.8 + brush.dice.next() * 0.35),
                        edge < 7 || z < 0.45 ? night + [z * 0.1, 0, 0] : z < 0.84 ? [0.42, 0.03, -0.20] : [0.60, -beside.y * 1.3, -beside.z * 1.3])
        }
    }

    /// The glasses in the finest dots of the page (larger where they stand larger), and a string of beads round each: dark in the sun, pale in the shade.
    private func drinks(_ brush: inout PigmentDots) {
        let all = CGRect(x: 0, y: 0, width: 1080, height: H), size = fine
        for (gap, r, play) in [(6.6 * size, 4.9 * size, 0.3), (5.2 * size, 2.6 * size, 0.5)] {
            brush.scatter(all, gap: gap) { brush, x, y in
                guard outline.holds(x, y) else { return }
                let c = glass.color(x, y), a = max(1, c.w), cover = c.w / 255
                var tone = RGB(r: min(1, c.x / a), g: min(1, c.y / a), b: min(1, c.z / a)).lab
                // Pale drinks speak up; clear glass and strong ones have enough.
                let strength = hypot(tone.y, tone.z), voice = 1.35 + 0.55 * PigmentEasel.smooth(0.025, 0.06, strength) * PigmentEasel.smooth(0.16, 0.08, strength)
                tone = [tone.x, tone.y * (tone.y < 0 ? voice * 1.35 : voice), tone.z * voice]
                if cover < 0.95 {
                    let behind = ground(x, y, bare: true).tone, pane = behind + (Tone(0.92, 0, 0.02) - behind) * 0.45
                    tone = pane + (tone - pane) * cover
                }
                brush.touch(x, y, r * (0.8 + brush.dice.next() * 0.35), brush.part(of: tone, play: play))
            }
        }
        for bead in outline.beads(gap: 5.8 * size) {
            let around = [(0.0, 0.0), (-46, 0), (46, 0), (0, -46), (0, 46)].reduce(0.0) { $0 + ground(bead.x + $1.0, bead.y + $1.1).tone.x } / 5
            brush.touch(bead.x, bead.y, 2.8 * size, bead.y > deep || (bead.y > dusk && around < 0.6) ? [0.93, 0, 0.03] : [0.32, 0.04, -0.13])
        }
    }
}
