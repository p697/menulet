import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 色域. Soft fields of the colours of the drinks, floating one above the other in the dark. Each drink stands quietly in its own
// light with its name beside it, Chinese from top to bottom, and the title is small at the foot.

enum FieldSheet: PictureSheet {
    static let ground = RGB(hex: "#2A0E1E"), night = true
    nonisolated private static let pale = RGB(hex: "#FFF1DC"), dark = RGB(hex: "#26060F")
    nonisolated private static let face = MenuFace(han: .init("NotoSerifSC-Bold"), latin: .init("BodoniSvtyTwoITCTT-Bold", 1.06))

    // MARK: Words

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let width: CGFloat = 392, size = face.size(fitting: credit.title, width: width, most: 37 * credit.scale, least: 27 * credit.scale), small = 16 * credit.scale
        let title = face.extent(of: credit.title, size: size, width: width), line = face.extent(of: credit.subtitle, size: small, width: width)
        // A short title has room for the other line beside it.
        let beside = !credit.subtitle.isEmpty && title.height < size * 2 && title.width + line.width < width - 22 && line.height < small * 2
        // Some faces keep a lot of air over and under their lines.
        let loose = max(0, face.extent(of: credit.title, size: size).height - size * 1.2), tall = title.height - loose
        return PictureHeading(height: (13 + tall + (beside || credit.subtitle.isEmpty ? 0 : line.height + 6) + 16).rounded(.up), usual: 76, atFoot: true, view: AnyView(
            (beside ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 22)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))) {
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size)).padding(.vertical, -loose / 2)
                if beside { Spacer(minLength: 0) }
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(face.font(for: credit.subtitle, size: small)).opacity(0.86) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(pale.color)
            .frame(width: width, alignment: .leading)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        ))
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        let column = scene.entries.allSatisfy { $0.upright && !$0.needsKey } && print.marks.count > 1
        return ForEach(print.marks, id: \.drink) { mark in
            let entry = scene.entries[mark.drink], room = CGSize(width: mark.size.width * 440, height: mark.size.height * 440), type = mark.type * 440 * scene.type.scale
            Group {
                if column {
                    let rows = Column.rows(entry.name.count), size = min(type, room.height / (Double(rows) * Column.pitch))
                    scene.title(entry, size: size, upright: true, font: face.font(for: entry.name, size: size), alignment: .center)
                        // Tracking makes the text wide enough to draw the second column in.
                        .tracking(rows < entry.name.count ? size * Column.breadth : 0).fixedSize().textRenderer(Column(size: size, count: entry.name.count, rows: rows))
                        .frame(width: room.width, height: room.height)
                } else {
                    let size = face.size(of: entry.name, in: room, most: type), side = print.plates[mark.drink].midX - mark.center.x
                    scene.title(entry, size: size, font: face.font(for: entry.name, size: size), alignment: abs(side) < 0.1 ? .center : side < 0 ? .leading : .trailing)
                        .frame(width: room.width, height: room.height, alignment: abs(side) < 0.1 ? .center : side < 0 ? .leading : .trailing)
                }
            }
            .foregroundStyle(mark.color.color)
            .position(x: mark.center.x * 440, y: mark.center.y * 440)
        }
    }

    /// One letter under the other, closer than lines of text would stand. A long name goes on in a second column, to the left.
    private struct Column: TextRenderer {
        nonisolated static let pitch = 1.1, breadth = 1.14
        nonisolated static func rows(_ count: Int) -> Int { count > 5 ? (count + 1) / 2 : count }
        let size: Double, count: Int, rows: Int
        func draw(layout: Text.Layout, in context: inout GraphicsContext) {
            guard let first = layout.first, let last = layout.last else { return }
            let middle = (first.typographicBounds.rect.minY + last.typographicBounds.rect.maxY) / 2
            for (i, line) in layout.enumerated() {
                var pen = context
                pen.translateBy(x: count > rows ? (i < rows ? 0.5 : -0.5) * size * Self.breadth : 0, y: middle + (Double(i % rows) - Double(rows - 1) / 2) * size * Self.pitch + size * 0.38 - line.typographicBounds.origin.y)
                pen.draw(line)
            }
        }
    }

    // MARK: Paint

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        guard !drinks.isEmpty else { return MenuPrint() }
        let tall = shape.height * 1080, calm = min(tall - shape.tail * 1080 + 20, tall - 60)
        let wall = Wall(drinks, cups, top: shape.head * 1080 + 18, bottom: min(calm - 34, tall - 96), mirrored: shape.mirrored, crowd: shape.crowd)
        let glasses = shape.mirrored ? wall.glasses.map(\.turned) : wall.glasses, names = shape.mirrored ? wall.names.map(\.turned) : wall.names
        let plates = zip(glasses, cups).map { $0.picture(of: $1).applying(.init(scaleX: 1 / 1080, y: 1 / 1080)) }
        // The colour of a name follows the paint under it.
        guard !shape.bare else { return MenuPrint(plates: plates) }
        let voices = voices(drinks, wall.fields.map { $0.floor ? [] : $0.drinks })
        let fields = wall.fields.map { field in
            if shape.crowd {
                let lamps = field.drinks.map { wall.glasses[$0] }
                return ColourField.Field(area: field.area, glazes: run(field.drinks.map { voices[$0] }, at: lamps.map { ($0.midX - field.area.minX) / field.area.width }), lamps: lamps, even: true)
            }
            return ColourField.Field(area: field.area, glazes: field.floor ? [floor(voices[0])] : field.drinks.count == 2 ? between(voices[field.drinks[0]], voices[field.drinks[1]]) : [glazes(voices[field.drinks[0]])], lamps: field.floor ? [] : field.drinks.map { wall.glasses[$0] })
        }
        guard let easel = PigmentEasel(width: shape.width, tall: shape.height) else { return MenuPrint() }
        let haze = voices.reduce(SIMD3<Double>.zero) { $0 + glazes($1).rim.lab * [0.84, 0.5, 0.5] } / Double(voices.count)
        let paint = ColourField(on: easel, ground: ground, haze: RGB(lab: haze), calm: calm)
        for (i, field) in fields.enumerated() { paint?.glaze(shape.mirrored ? field.turned : field, seed: i * 17 + (shape.crowd ? 21 : drinks.count * 3)) }
        paint?.dry(on: easel, calm: calm)
        for (glass, cup) in zip(glasses, cups) { easel.shine(.init(image: cup.image, picture: glass.picture(of: cup), body: glass, color: ground), light: light) }
        return MenuPrint(sheet: easel.finish(), marks: names.enumerated().map { i, name in
            // Dark or pale, by the paint that is really there.
            let under = paint?.light(under: name) ?? (low: 0, middle: 0, high: 0), black = ((under.low + under.middle) / 2 + 0.05) / (dark.relativeLuminance + 0.05), white = (pale.relativeLuminance + 0.05) / ((under.high + under.middle) / 2 + 0.05)
            return MenuPigments.mark(i, x: name.midX, y: name.midY, width: name.width, height: name.height, type: wall.types[i], color: white > 3.8 || white > black ? pale : dark)
        }, plates: plates)
    }

    // MARK: Colour

    /// The light the glasses are painted in.
    nonisolated private static let light = RGB(hex: "#FFF3DC")
    nonisolated private static let taste = DrinkVoice.Taste(light: 0.47...0.74, lift: 0.04, strength: 0.13...0.19, gain: 1.15, dark: (0.37, 0.075))

    /// Light needs dark: the clearer the drink, the deeper the field its glass shines out of. Greenish ones stand in bottle green,
    /// creams and yellows in ochre. Red is at its strongest when it is deep; an orange as dark as that would be brown, which is for coffee.
    nonisolated static func tone(_ own: DrinkVoice) -> DrinkVoice {
        if own.pale {
            let clear = max(0, 1 - own.strength / 0.06)
            return own.hue >= 105 ? DrinkVoice(0.51 - 0.12 * clear, 0.105 - 0.015 * clear, own.hue > 140 ? own.hue : own.hue + 8 + 6 * clear)
                : DrinkVoice(0.565 - 0.07 * clear, 0.125, own.hue > 70 ? own.hue - 14 : own.hue)
        }
        var voice = own.painted(taste)
        if own.dark { return voice }
        switch voice.hue {
        case 40..<108: voice.light = max(voice.light, 0.66)
        case 108..<335: (voice.light, voice.strength) = (min(voice.light, 0.55), min(voice.strength, 0.13))
        default: voice.light = min(voice.light, 0.52)
        }
        return voice
    }
    /// Two fields as deep as each other would run together, so the lower one goes deeper.
    nonisolated private static func voices(_ drinks: [PrintDrink], _ fields: [[Int]]) -> [DrinkVoice] {
        var voices = drinks.map { tone($0.voice) }
        for (above, below) in zip(fields, fields.dropFirst()) where !above.isEmpty && !below.isEmpty && abs(voices[above[0]].light - voices[below[0]].light) < 0.06 {
            for i in below { voices[i].light -= 0.07 }
        }
        return voices
    }
    /// How far the paint under a colour leans away from it: yellow out of orange, blue out of violet.
    nonisolated private static func lean(_ hue: Double) -> Double {
        let knots: [(hue: Double, by: Double)] = [(0, -9), (45, -13), (75, -30), (100, -36), (118, -4), (140, 0), (180, 8), (315, 8), (360, -9)]
        let k = max(1, knots.firstIndex { hue < $0.hue } ?? knots.count - 1), a = knots[k - 1], b = knots[k]
        return a.by + (b.by - a.by) * (hue - a.hue) / (b.hue - a.hue)
    }
    /// Warm colours come out of crimson, which stays a colour where it thins out over the dark, and shine towards yellow; cool
    /// ones come out of violet and shine towards green.
    nonisolated private static func glazes(_ voice: DrinkVoice) -> ColourField.Glazes {
        let cool = (135..<320).contains(voice.hue), hue = voice.hue
        return .init(rim: (cool ? DrinkVoice(0.46, 0.13, hue + 42) : DrinkVoice(0.44, 0.165, hue > 320 ? hue - 20 : min(22, max(4, hue - 28)))).rgb,
                     deep: DrinkVoice(voice.light - 0.10, voice.strength * 1.06, hue + lean(hue)).rgb,
                     main: voice.rgb, light: DrinkVoice(min(0.93, voice.light + 0.085), voice.strength * 0.92, hue + (cool ? -10 : (70..<100).contains(hue) ? -8 : 9)).rgb)
    }
    /// The low field under a single drink is the same colour late at night.
    nonisolated private static func floor(_ voice: DrinkVoice) -> ColourField.Glazes {
        // Yellow and lime have no night of their own: under them it is ember, and leaves.
        let night = switch voice.hue {
        case 58..<108: DrinkVoice(0.43, 0.13, 32)
        case 108..<150: DrinkVoice(0.33, 0.07, 152)
        default: DrinkVoice(max(0.32, voice.light - 0.17), voice.strength * 0.85, voice.hue - 14)
        }
        var low = glazes(night)
        low.rim = glazes(voice).rim
        return low
    }
    /// From one drink to the next around the wheel of colours, so that what lies between them is a colour too and not mud.
    nonisolated private static func between(_ a: DrinkVoice, _ b: DrinkVoice) -> [ColourField.Glazes] {
        let turn = (b.hue - a.hue + 540).truncatingRemainder(dividingBy: 360) - 180, ends = (glazes(a), glazes(b))
        return (0...8).map { step in
            let t = Double(step) / 8, quiet = 1 - 0.55 * max(0, abs(turn) - 70) / 110 * sin(.pi * t)
            var mixed = glazes(DrinkVoice(a.light + (b.light - a.light) * t, (a.strength + (b.strength - a.strength) * t) * quiet, a.hue + turn * t))
            mixed.rim = ends.0.rim.mix(ends.1.rim, t)
            return mixed
        }
    }

    /// The colours of a whole row, each under its own glass, and from one to the next around the wheel.
    nonisolated private static func run(_ voices: [DrinkVoice], at spots: [Double]) -> [ColourField.Glazes] {
        let ways = zip(voices, voices.dropFirst()).map(between)
        guard !ways.isEmpty else { return voices.map(glazes) }
        return (0...40).map { step in
            let x = Double(step) / 40, k = max(0, min(ways.count - 1, (spots.firstIndex { $0 > x } ?? spots.count) - 1))
            // Each colour keeps a while to itself around its glass.
            let t = PigmentEasel.smooth(0.2, 0.8, (x - spots[k]) / max(0.001, spots[k + 1] - spots[k]))
            return ways[k][Int((t * 8).rounded())]
        }
    }

    // MARK: Where everything hangs

    /// The fields, and in each of them one or two drinks with their names; in a month, a whole row.
    private struct Wall {
        struct Field { let area: CGRect, drinks: [Int]; var floor = false }
        private(set) var fields: [Field] = [], glasses: [CGRect] = [], names: [CGRect] = [], types: [Double] = []

        private mutating func gather(_ drinks: [PrintDrink], _ cups: [CupCutout], top: Double, bottom: Double) {
            let named = drinks.count <= MenuPigments.Crowd.named, type = 40.0, gap = 20.0
            var rows = MenuPigments.Rows(top: top + 14, bottom: bottom - 2, sides: [(78, 1002)], caption: 0, fill: 0.84, crowd: true)
            let high = type * (rows.wraps(drinks, type: type, margin: 10) ? 2.5 : 1.3)
            rows.caption = named ? high + 44 : 40
            let places = rows.stand(drinks, cups, mirrored: false), lines = MenuPigments.Crowd.shape(drinks.count).count
            glasses = places.map(\.body)
            types = places.map { _ in type }
            names = named ? places.map { CGRect(x: $0.x - $0.cell / 2 + 3, y: $0.foot + 8, width: $0.cell - 6, height: high) } : []
            var y = top
            for line in 0..<lines {
                let row = places.filter { $0.row == line }, foot = (row.first?.foot ?? top) + rows.caption
                let next = places.filter { $0.row == line + 1 }.map(\.body.minY).min(), end = next.map { max(foot - 16, (foot + $0 - 14) / 2) } ?? bottom
                fields.append(.init(area: CGRect(x: 44, y: y, width: 992, height: end - y - gap / 2), drinks: row.map(\.drink)))
                y = end + gap / 2
            }
        }

        init(_ drinks: [PrintDrink], _ cups: [CupCutout], top: Double, bottom: Double, mirrored: Bool, crowd: Bool) {
            if crowd { gather(drinks, cups, top: top, bottom: bottom); return }
            let n = drinks.count, left = 44.0, right = 1036.0, width = right - left, upright = drinks.allSatisfy(\.upright)
            let statures = zip(drinks, cups).map { drink, cup -> CGSize in
                let tall = MenuPigments.stature(drink.glass) / cup.body
                return CGSize(width: tall * cup.aspect, height: tall)
            }
            glasses = .init(repeating: .zero, count: n)
            names = glasses
            types = .init(repeating: 0, count: n)
            guard n > 1 else {
                // A portrait: it stands on the lower field as on a table, and its name lies there.
                let low = 300.0, line = bottom - low, size = statures[0], scale = min((line - top - 60) / size.height, 760 / size.width)
                fields = [.init(area: CGRect(x: left, y: top, width: width, height: line - top - 15), drinks: [0]), .init(area: CGRect(x: left, y: line + 15, width: width, height: low - 15), drinks: [0], floor: true)]
                glasses[0] = CGRect(x: 540 - size.width * scale / 2, y: line + 44 - size.height * scale, width: size.width * scale, height: size.height * scale)
                let long = drinks[0].ems * 122 > 880
                types[0] = long ? 84 : 122
                names[0] = CGRect(x: 90, y: line + low / 2 + 24 - (long ? 95 : 80), width: 900, height: long ? 190 : 160)
                return
            }
            let shape = [2: [1, 1], 3: [1, 1, 1], 4: [1, 2, 1], 5: [2, 1, 2]][n] ?? [2, 2, 2], gap = n > 3 ? 24.0 : 30, air = n == 2 ? 34.0 : 5
            var start = 0
            let rows = shape.map { count -> [Int] in defer { start += count }; return Array(start..<min(n, start + count)) }
            let highest = rows.map { row in row.map { statures[$0].height }.max() ?? 1 }, room = bottom - top - gap * Double(rows.count - 1)
            var scale = (room - air * 2 * Double(rows.count)) / highest.reduce(0, +)
            for row in rows { for i in row { scale = min(scale, (row.count == 2 ? 340 : 520) / statures[i].width) } }
            let spare = (room - highest.reduce(0, +) * scale) / Double(rows.count)
            let outlines = cups.map(CupOutline.init)
            var y = top
            for (r, row) in rows.enumerated() {
                let high = highest[r] * scale + spare, solo = row.count == 1, cell = width / Double(row.count)
                fields.append(.init(area: CGRect(x: left, y: y, width: width, height: high), drinks: row))
                for (c, i) in row.enumerated() {
                    let size = CGSize(width: statures[i].width * scale, height: statures[i].height * scale), after = !solo || (n == 4 ? r == 0 : r.isMultiple(of: 2))
                    // Glasses in one field stand on one line, a small one a little higher.
                    let foot = y + high / 2 + highest[r] * scale / 2 - (highest[r] * scale - size.height) * 0.4
                    var glass = CGRect(x: 0, y: foot - size.height, width: size.width, height: size.height), name = CGRect.zero
                    let most: Double = solo ? (n == 2 ? 100 : 84) : 60
                    if upright {
                        let count = drinks[i].name.count, rows = Column.rows(count), across = count > rows ? Column.breadth * 2 : 1.12, space = 26.0
                        let type = min(most, (high - 44) / Double(rows) / Column.pitch, solo ? most : (cell - 24 - space - size.width) / across)
                        types[i] = type
                        name.size = CGSize(width: type * across, height: Double(rows) * type * Column.pitch)
                        name.origin = CGPoint(x: size.width + space, y: y + high / 2 - name.height / 2)
                    } else {
                        // Beside a stem there is more room than beside a bowl, so the name looks for its height.
                        let space = solo ? 48.0 : 17, free = solo ? width * 0.67 - 48 + size.width / 2 : cell - 26, long = drinks[i].ems * most * 1.06
                        func edge(_ glass: CGRect, around middle: Double, _ high: Double) -> Double {
                            let seen = outlines[i].reach(in: glass, from: middle - most * high, to: middle + most * high) ?? 0...size.width
                            // The wall is turned round afterwards for a page that reads from the right, the pictures of the glasses are not.
                            return after == mirrored ? size.width - seen.lowerBound : seen.upperBound
                        }
                        let tries = [0.5, 0.58, 0.66, 0.72].map { [glass] at -> (y: Double, edge: Double) in
                            let middle = glass.minY + glass.height * at, one = edge(glass, around: middle, 0.9)
                            // A name on two lines is higher, and must not stand on the foot.
                            return (middle, long > free - one - space ? edge(glass, around: middle, 1.3) : one)
                        }
                        let best = tries.dropFirst().reduce(tries[0]) { $1.edge < $0.edge - 12 ? $1 : $0 }, wide = min(long, free - best.edge - space, long > free - best.edge - space ? (face.half(of: drinks[i].name) ?? 99) * most * 1.1 : long)
                        types[i] = most
                        name = CGRect(x: after ? best.edge + space : size.width - best.edge - space - wide, y: best.y - most * 1.25, width: wide, height: most * 2.5)
                        name.origin.y = min(max(name.minY, y + 6), y + high - name.height - 6)
                    }
                    if solo {
                        // Alone in its field, the glass stands a third of the way in and the name has the rest to itself.
                        glass.origin.x = left + width * (after ? 0.33 : 0.67) - size.width / 2
                        if upright {
                            name.origin.x = left + width * (after ? 0.68 : 0.32) - name.width / 2
                        } else {
                            name.origin.x += glass.minX
                            let spare = after ? right - 48 - name.maxX : name.minX - left - 48
                            name.origin.x += (after ? 0.5 : -0.5) * max(0, min(spare, 170))
                        }
                    } else {
                        // Two of them, each with its name, sit in the middle of their shares.
                        let x = left + cell * (Double(c) + 0.5) - glass.union(name).midX + (c == 0 ? 4 : -4)
                        glass.origin.x += x
                        name.origin.x += x
                    }
                    (glasses[i], names[i]) = (glass, name)
                }
                y += high + gap
            }
        }
    }

    // MARK: Before the paint

    static func backdrop(_ height: CGFloat) -> some View {
        ground.color.overlay(alignment: .top) {
            VStack(spacing: 22) { ForEach(0..<3, id: \.self) { _ in RoundedRectangle(cornerRadius: 26).fill(Color(hex: "#6B2436").opacity(0.5)) } }
                .padding(.horizontal, 26).padding(.top, 24)
                .frame(height: height - 92)
                .blur(radius: 14)
        }
    }

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.fill(pen.page, "#2A0E1E")
        for (y, tall, hex, light) in [(6, 38, "#B3282C", "#C94438"), (48, 20, "#A06C12", "#B88428"), (71, 15, "#34603A", "#4A7A4C")] as [(CGFloat, CGFloat, String, String)] {
            for (out, alpha) in [(2.5, 0.25), (1.2, 0.35), (0, 0.6), (-1.2, 1)] as [(CGFloat, Double)] {
                pen.fill(Path(roundedRect: CGRect(x: 7 - out, y: y - out, width: 64 + out * 2, height: tall + out * 2), cornerRadius: 4 + out), hex, alpha)
            }
            for inset in [4, 7] as [CGFloat] { pen.fill(Path(roundedRect: CGRect(x: 7 + inset * 1.6, y: y + inset * 0.7, width: 64 - inset * 3.2, height: tall - inset * 1.4), cornerRadius: 5), light, 0.35) }
        }
        pen.glass(39, 13, 1.7, "#FBE3A6", line: "#FFF1DC", 1.3)
        pen.fill(Path(CGRect(x: 9, y: 91, width: 26, height: 3.4)), "#FFF1DC")
    }
}

private extension ColourField.Field {
    /// The same field on a page that reads from the right.
    var turned: Self { .init(area: area.turned, glazes: glazes.reversed(), lamps: lamps.map(\.turned)) }
}
