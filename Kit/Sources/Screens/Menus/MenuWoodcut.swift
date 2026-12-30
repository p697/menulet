import Catalog
import CoreGraphics
import Ink
import SwiftUI

// 木刻. Cut straight into the block: black, paper, and one colour for each glass, a little out of register. Rays of light behind
// them, names on black slips pasted a little askew, and the title on what is left of the block.

enum WoodcutSheet: PictureSheet {
    static let ground = RGB(hex: "#14110F"), night = true
    nonisolated private static let paper = RGB(hex: "#F2E6CC"), block = PigmentEasel.Block(ink: ground, paper: paper)
    nonisolated private static let face = MenuFace(han: .init("LXGWMarkerGothic-Regular"), latin: .init("MarkerFelt-Wide", 1.08))
    /// Between a slip's edge and its name, and between a glass and its slip, in points.
    nonisolated private static let inset: CGFloat = 9, clearance = 6.0

    /// Whether a text is set in the bundled Chinese face, as `MenuFace` chooses it.
    fileprivate static func brush(_ text: String) -> Bool {
        text.unicodeScalars.contains(where: \.properties.isIdeographic) && !["zh-Hant", "ja", "ko"].contains(L10n.language)
    }

    static func heading(_ credit: MenuCredit) -> PictureHeading {
        let width: CGFloat = 396, size = face.size(fitting: credit.title, width: width, most: 68 * credit.scale, least: 33 * credit.scale)
        let small = face.size(fitting: credit.subtitle, width: width, most: 17 * credit.scale, least: 14.5 * credit.scale)
        let title = face.extent(of: credit.title, size: size, width: width).height, line = credit.subtitle.isEmpty ? 0 : face.extent(of: credit.subtitle, size: small, width: width).height + 5
        // Our own Chinese face brings air above its letters; the others stand close under the edge without some more.
        let top: CGFloat = brush(credit.title) ? 12 : 18, height = top + title + line + 9
        return PictureHeading(height: height, usual: 108, view: AnyView(
            VStack(alignment: .leading, spacing: 5) {
                // A Chinese letter brings its own air at the side; at this size the title would look indented.
                Text(verbatim: credit.title).font(face.font(for: credit.title, size: size)).hewn(credit.title, size: size)
                    .offset(x: credit.title.first.map { $0.unicodeScalars.allSatisfy(\.properties.isIdeographic) } == true ? -size * 0.05 : 0)
                if !credit.subtitle.isEmpty { Text(verbatim: credit.subtitle).font(face.font(for: credit.subtitle, size: small)).hewn(credit.subtitle, size: small) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(paper.color)
            .frame(width: width, height: title + line, alignment: .topLeading)
            .padding(.horizontal, 22).padding(.top, top).padding(.bottom, 9)
            .background { SplitEdge().fill(ground.color) }
            .frame(maxHeight: .infinity, alignment: .top)
        ))
    }

    static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint {
        let n = drinks.count, type: Double = n == 1 ? 72 : n == 2 ? 62 : n < 5 ? 52 : 46, gap = clearance * 1080 / 440
        var rows = MenuPigments.Rows(top: shape.head * 1080 + 26, bottom: (shape.height - shape.tail) * 1080 - 26, caption: 0)
        rows.sides = n == 5 ? [(70, 1010), (14, 1066)] : n == 2 ? [(26, 1066)] : [(16, 1064)]
        rows.fill = n == 1 ? 0.74 : n == 2 ? 0.9 : 0.93
        rows.tallest = 1500
        // Two glasses stand as a pair, one higher than the other; in a row they are only a little uneven.
        let lift = n == 2 ? 80.0 : 0
        rows.top += lift
        rows.step = { _, place, count in count == 3 ? [2, 20, -4][place] : n == 2 ? [-lift, lift][place] : count == 2 ? [-4, 12][place] : 0 }
        // Other alphabets can run wider than the estimate; Chinese does not.
        var slip = type * (rows.wraps(drinks, type: type * 0.84, margin: drinks.contains(where: \.latin) ? 84 : 56) ? 2.35 : 1.25) + 20
        rows.caption = gap + slip + 26 + lift
        var places = rows.stand(drinks, cups, mirrored: shape.mirrored), rooms = places.map { $0.cell - 14 }
        if n == 3 {
            let tight = type * 2.35 + 20, trio = trio(drinks, cups, top: rows.top, bottom: rows.bottom, caption: gap + tight, mirrored: shape.mirrored)
            if trio[0].height > places[0].height * 1.08, trio[0].foot - trio[1].foot > gap + tight {
                (places, slip) = (trio, tight)
                // The outer two may run on below the glass between them.
                rooms = trio.map { $0.column == 1 ? $0.cell - 10 : 2 * min($0.x < 540 ? $0.x - 12 : 1068 - $0.x, abs(540 - $0.x) - 8) }
            }
        }
        let easel = PigmentEasel(width: shape.width, tall: shape.height)
        if let easel {
            PigmentEasel.burst(block, on: easel.page, tall: easel.tall)
            for place in places {
                let cup = cups[place.drink]
                // A tall glass needs less of a lean to look as if it leaned.
                let lean = [-2, 2.4, -1.6, 1.8, -2.2, 1.4][place.drink % 6] * min(1, 460 / place.height)
                easel.carve(.init(image: cup.image, picture: place.picture(cup), body: place.body, color: paper, degrees: lean), block, seed: place.drink)
            }
        }
        return MenuPrint(sheet: easel?.finish(), marks: places.map {
            MenuPigments.mark($0.drink, x: $0.x, y: $0.foot + gap + slip / 2, width: rooms[$0.drink], height: slip, type: type, angle: [-2, 1.6, 1.2, -1.5, 1.8, -1.2][$0.drink % 6], color: paper)
        }, plates: places.map { $0.plate(cups[$0.drink]) })
    }

    /// Three stand as a group, the second between the others and higher up, where each can be larger than in two rows.
    nonisolated private static func trio(_ drinks: [PrintDrink], _ cups: [CupCutout], top: Double, bottom: Double, caption: Double, mirrored: Bool) -> [MenuPigments.Place] {
        let air = 22.0, sizes = zip(drinks, cups).map { drink, cup -> CGSize in
            let tall = MenuPigments.stature(drink.glass) / cup.body
            return CGSize(width: tall * cup.aspect, height: tall)
        }
        let room = bottom - top - caption, middle = sizes[1].height, outer = max(sizes[0].height, sizes[2].height)
        let scale = min((1016 - air * 2) / sizes.reduce(0) { $0 + $1.width }, room / max(outer, middle * 1.3))
        let drop = min(room - middle * scale, middle * scale * 0.75), foot = top + (room + max(outer * scale, middle * scale + drop)) / 2
        var x = (1080 - sizes.reduce(0) { $0 + $1.width * scale } - air * 2) / 2
        return sizes.enumerated().map { i, size in
            let wide = size.width * scale, along = x + wide / 2
            x += wide + air
            return .init(drink: i, row: 0, column: i, count: 3, x: mirrored ? 1080 - along : along, foot: foot - (i == 1 ? drop : 0), width: wide, height: size.height * scale, cell: wide + air * 2)
        }
    }

    /// As large as one line allows; a name that has to break takes the size at which its longest piece and two lines fit.
    private static func fit(_ name: String, _ room: CGSize, _ most: CGFloat) -> CGFloat {
        let width = room.width - 2, one = face.size(fitting: name, width: width, most: most, least: 15.5)
        guard face.extent(of: name, size: one).width > room.width else { return one }
        // A dot stays at the end of its line.
        var pieces = name.replacing("・", with: "・ ").split { " ·-".contains($0) }.map(String.init)
        if pieces.count == 1, !name.utf8.allSatisfy({ $0 < 128 }) { pieces = [String(name.prefix(name.count / 2 + 1))] }
        var size = pieces.map { face.size(fitting: $0, width: width, most: most * 0.92, least: 10) }.min() ?? one
        while size > 11, face.extent(of: name, size: size, width: width).height > min(room.height, face.extent(of: name, size: size).height * 2.9) { size -= 0.5 }
        return size
    }

    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> some View {
        ForEach(print.marks, id: \.drink) { mark in
            let entry = scene.entries[mark.drink], most = mark.size.width * 440, room = most - inset * 2 - 4, tall = mark.size.height * 440
            let size = fit(entry.name, CGSize(width: room, height: tall - 5), mark.type * 440 * scene.type.scale), words = face.extent(of: entry.name, size: size, width: room)
            let width = min(most, max(72, words.width + inset * 2 + 4)), height = min(tall, words.height + 5)
            scene.title(entry, size: size, font: face.font(for: entry.name, size: size), alignment: .center)
                .hewn(entry.name, size: size)
                .foregroundStyle(mark.color.color)
                .padding(.horizontal, inset)
                .frame(width: width, height: height)
                .background {
                    Slip(seed: mark.drink).fill(paper.color).padding(-1.6)
                    Slip(seed: mark.drink).fill(ground.color)
                }
                .rotationEffect(.degrees(mark.angle))
                .position(x: mark.center.x * 440, y: mark.center.y * 440 - (tall - height) / 2)
        }
    }

    /// The same rays the paint will have.
    static func backdrop(_ height: CGFloat) -> some View {
        Canvas { context, size in
            context.withCGContext { page in
                page.scaleBy(x: size.width / 1080, y: size.width / 1080)
                PigmentEasel.burst(block, on: page, tall: size.height * 1080 / size.width)
            }
        }
    }

    static func thumbnail(_ pen: PictureThumbnail) {
        pen.fill(pen.page, "#14110F")
        for (i, angle) in stride(from: 0.1, to: 6.2, by: 0.57).enumerated() {
            pen.fill(Path {
                $0.move(to: CGPoint(x: 39, y: 54))
                for turn in [-0.13, 0.13] { $0.addLine(to: CGPoint(x: 39 + cos(angle + turn) * 90, y: 54 + sin(angle + turn) * (i % 3 == 0 ? 56 : 90))) }
            }, "#F2E6CC")
        }
        pen.fill(Path(CGRect(x: 0, y: 0, width: 78, height: 17)), "#14110F")
        pen.fill(Path(CGRect(x: 8, y: 6, width: 44, height: 5)), "#F2E6CC")
        for grow in [CGFloat(7), 3.4] { pen.glass(39, 34, 2.4, grow > 5 ? "#F2E6CC" : "#E23A20", line: grow > 5 ? "#F2E6CC" : "#14110F", grow) }
    }
}

// MARK: What the knife leaves

/// The lower edge of the block the title stands on, broken off along the grain.
private struct SplitEdge: Shape {
    func path(in rect: CGRect) -> Path {
        var dice = PigmentDice(31), x = rect.minX
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY + 1))
            while x < rect.maxX {
                x = min(rect.maxX, x + 14 + dice.next() * 52)
                path.addLine(to: CGPoint(x: x, y: rect.maxY + dice.next() * 5))
                if dice.next() < 0.5 { path.addLine(to: CGPoint(x: x + 1.5, y: rect.maxY - 1 + dice.next() * 3)) }
            }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.closeSubpath()
        }
    }
}

/// A strip cut out by hand: no two sides quite parallel.
private struct Slip: Shape {
    let seed: Int
    func path(in rect: CGRect) -> Path {
        var dice = PigmentDice(seed + 71)
        func off(_ most: Double) -> Double { (dice.next() - 0.5) * 2 * most }
        let corners = [CGPoint(x: rect.minX + off(2), y: rect.minY + off(1.4)), CGPoint(x: rect.midX + off(20), y: rect.minY + off(0.8)), CGPoint(x: rect.maxX + off(2), y: rect.minY + off(1.4)),
                       CGPoint(x: rect.maxX + off(2), y: rect.maxY + off(1.4)), CGPoint(x: rect.midX + off(20), y: rect.maxY + off(0.8)), CGPoint(x: rect.minX + off(2), y: rect.maxY + off(1.4))]
        return Path { $0.addLines(corners); $0.closeSubpath() }
    }
}

private extension View {
    /// Letters cut one by one, each a little off the line, and every script as heavy as the Latin. Letters that join stay in line.
    func hewn(_ text: String, size: CGFloat) -> some View {
        let latin = text.unicodeScalars.allSatisfy { $0.value < 0x250 || (0x2000...0x20CF).contains($0.value) }
        let han = text.unicodeScalars.contains { $0.properties.isIdeographic || (0x3040...0x30FF).contains($0.value) }
        // The Chinese face is heavy already, and at the size of a name its small gaps would close.
        let weight = latin ? 0 : WoodcutSheet.brush(text) ? max(0, size - 22) * 0.032 : min(han ? 0.6 : 1.2, max(0.3, (size - 13) * 0.025))
        return textRenderer(Hewn(size: size, weight: weight, sway: latin || han ? 1 : 0))
    }
}

private struct Hewn: TextRenderer {
    let size: CGFloat, weight: CGFloat, sway: Double
    /// None at the sides: there it would push centred lines off their middle.
    var displayPadding: EdgeInsets { EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var dice = PigmentDice(9)
        for line in layout {
            for run in line {
                for letter in run {
                    let box = letter.typographicBounds.rect
                    var pen = context
                    pen.translateBy(x: box.midX, y: box.midY + (dice.next() - 0.5) * size * 0.035 * sway)
                    pen.rotate(by: .degrees((dice.next() - 0.5) * 3.4 * sway))
                    pen.translateBy(x: -box.midX, y: -box.midY)
                    pen.draw(letter)
                    guard weight > 0 else { continue }
                    // Around the sides of a square, so that corners stay corners, in steps too small to show on a slant.
                    let steps = Int((weight / 0.4).rounded(.up))
                    for x in -steps...steps {
                        for y in -steps...steps where max(abs(x), abs(y)) == steps {
                            var stroke = pen
                            stroke.translateBy(x: weight * CGFloat(x) / CGFloat(steps), y: weight * CGFloat(y) / CGFloat(steps))
                            stroke.draw(letter)
                        }
                    }
                }
            }
        }
    }
}
