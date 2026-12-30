import Catalog
import CoreGraphics
import Ink
import SwiftUI

// The pages that are made from the pictures of the drinks: 彩窗 and all that follow it. Each is its own sheet, whatever paper
// the menu has, and carries its title inside the painting. What they share is here; each keeps its own hand in its own file.

/// The title of a painted page, set before anything is painted: a longer one makes a taller page and never smaller drinks.
@MainActor struct PictureHeading {
    /// How much of the page it takes, from the top edge (or from the foot), of 440 across.
    var height: CGFloat
    /// What a page of the usual height already leaves for it.
    var usual: CGFloat
    var atFoot = false
    /// How much of the page's width the title leaves free beside it, all the way up, on the side a mirrored page swaps; of 1.
    var beside: CGFloat = 0
    /// Laid over the whole painting; it places itself.
    var view: AnyView
}

@MainActor protocol PictureSheet {
    associatedtype Names: View
    associatedtype Backdrop: View
    /// What lies under the painting, and beside and below it. `night` when words printed on it have to be pale.
    nonisolated static var ground: RGB { get }
    nonisolated static var night: Bool { get }
    /// Room under the painting for the imprint. A painting that carries it on itself needs none.
    nonisolated static var apron: CGFloat { get }
    static func heading(_ credit: MenuCredit) -> PictureHeading
    /// The paint, and where the names go. Off the main thread. `cups` are the drinks' own pictures, cut out.
    nonisolated static func paint(_ drinks: [PrintDrink], _ cups: [CupCutout], _ shape: MenuPigments.Shape) -> MenuPrint
    /// Printed over the paint, in points of a page 440 wide.
    static func names(_ scene: MenuCompositionScene, _ print: MenuPrint) -> Names
    /// There from the first moment, while the paint is still being made.
    static func backdrop(_ height: CGFloat) -> Backdrop
    /// A sign of the style, 78 by 100, for the row it is chosen from.
    static func thumbnail(_ pen: PictureThumbnail)
}

extension PictureSheet {
    nonisolated static var night: Bool { false }
    nonisolated static var apron: CGFloat { 47 }
    static func backdrop(_ height: CGFloat) -> some View { ground.color }
}

struct PictureThumbnail {
    let context: GraphicsContext
    var page: Path { Path(CGRect(x: 0, y: 0, width: 78, height: 100)) }
    func fill(_ path: Path, _ hex: String, _ alpha: Double = 1) { context.fill(path, with: .color(Color(hex: hex).opacity(alpha))) }
    func stroke(_ path: Path, _ hex: String, _ width: CGFloat) {
        context.stroke(path, with: .color(Color(hex: hex)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
    func line(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ hex: String, _ width: CGFloat) {
        stroke(Path { $0.move(to: CGPoint(x: x0, y: y0)); $0.addLine(to: CGPoint(x: x1, y: y1)) }, hex, width)
    }
    /// A coupe: the bowl alone, and the stem it stands on. `y` is the rim.
    func bowl(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat) -> Path {
        Path {
            $0.move(to: CGPoint(x: x - 7 * scale, y: y))
            $0.addQuadCurve(to: CGPoint(x: x + 7 * scale, y: y), control: CGPoint(x: x, y: y + 15 * scale))
            $0.closeSubpath()
        }
    }
    func glass(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat, _ hex: String, line ink: String, _ width: CGFloat = 1) {
        fill(bowl(x, y, scale), hex)
        stroke(bowl(x, y, scale), ink, width)
        line(x, y + 7.5 * scale, x, y + 16 * scale, ink, width)
        line(x - 4 * scale, y + 16 * scale, x + 4 * scale, y + 16 * scale, ink, width)
    }
}

extension DrinkMenu.PosterStyle {
    var painter: (any PictureSheet.Type)? {
        switch self {
        case .lily: LilySheet.self
        case .dots: DotsSheet.self
        case .woodcut: WoodcutSheet.self
        case .engraving: EngravingSheet.self
        case .crayon: CrayonSheet.self
        case .memphis: MemphisSheet.self
        case .tower: TowerSheet.self
        case .mobile: MobileSheet.self
        case .impasto: ImpastoSheet.self
        case .field: FieldSheet.self
        case .shape: ShapeSheet.self
        case .ledger: LedgerSheet.self
        case .night: NightSheet.self
        case .curtain: CurtainSheet.self
        default: nil
        }
    }
    /// The colour of a page that brings its own sheet, or nil for one printed on the menu's paper.
    var ownGround: (color: RGB, night: Bool)? {
        self == .window ? (RGB(hex: "#17151B"), true) : painter.map { ($0.ground, $0.night) }
    }
    var apron: CGFloat { self == .window ? 47 : painter?.apron ?? 54 }
}

extension MenuCompositionScene {
    var heading: PictureHeading? { credit.flatMap { style.painter?.heading($0) } }

    @ViewBuilder var picture: some View { if let painter = style.painter { picture(painter) } }

    private func picture<Sheet: PictureSheet>(_ sheet: Sheet.Type) -> AnyView {
        AnyView(painting { print in Sheet.names(self, print) }
            .background { Sheet.backdrop(height) }
            .overlay { heading?.view.allowsHitTesting(false) })
    }

    /// The name of one drink, centred on its mark. `inset` keeps it off the edges of whatever it stands on.
    func name(_ mark: MenuPrint.Mark, _ face: MenuFace, inset: CGFloat = 0, lines: Int = 2) -> some View {
        let entry = entries[mark.drink], size = mark.type * 440
        return title(entry, size: size, lines: lines, font: face.font(for: entry.name, size: size * type.scale), alignment: .center)
            .foregroundStyle(mark.color.color)
            .padding(.horizontal, inset)
            .frame(width: mark.size.width * 440, height: mark.size.height * 440)
            .rotationEffect(.degrees(mark.angle))
            .position(x: mark.center.x * 440, y: mark.center.y * 440)
    }
}

// MARK: Where the glasses stand

extension MenuPigments {
    /// The drinks' own pictures; a stand-in where one is missing, and whether none was.
    static func cups(_ drinks: [PrintDrink], stills: [Int: CupCutout]) -> (cups: [CupCutout], whole: Bool) {
        var whole = true
        let cups = drinks.enumerated().map { i, drink -> CupCutout in
            if let cup = drink.plate.flatMap({ CupCutout.print($0, glass: drink.glass) }) ?? stills[i] { return cup }
            whole = false
            return tumbler(drink) ?? CupCutout(image: blank, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), body: 1)
        }
        return (cups, whole)
    }

    private static let blank: CGImage = {
        let page = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        return page!.makeImage()!
    }()

    /// A drink's own colour at full voice, for things that take their colour from it.
    static func voice(_ drink: PrintDrink) -> RGB { rich(drink.colors[0].mix(drink.colors[drink.colors.count - 1], 0.4), 1.9) }

    /// One glass on the page. Everything in 1/1080 of the page's width, from the top left corner.
    struct Place: Sendable {
        let drink: Int, row: Int, column: Int, count: Int
        /// The middle of its share of the row, and where it stands.
        let x: Double, foot: Double
        /// The painted part of its picture, garnish and all; and the share of the row it has.
        let width: Double, height: Double, cell: Double
        var body: CGRect { CGRect(x: x - width / 2, y: foot - height, width: width, height: height) }
        func picture(_ cup: CupCutout) -> CGRect {
            let w = width / cup.bounds.width, h = height / cup.bounds.height
            return CGRect(x: x - width / 2 - cup.bounds.minX * w, y: foot - height - cup.bounds.minY * h, width: w, height: h)
        }
        /// The square its picture fills, in page widths, as `MenuPrint.plates` wants it.
        func plate(_ cup: CupCutout) -> CGRect { picture(cup).applying(.init(scaleX: 1 / 1080, y: 1 / 1080)) }
    }

    /// Stands up to nine drinks in rows on one scale: a coupe is a coupe beside a highball, whatever hangs on its rim.
    struct Rows {
        /// The band the glasses and their captions have to fit in.
        var top: Double, bottom: Double
        /// The sides of each row, first to last; the last pair serves every row after it.
        var sides: [(Double, Double)] = [(40, 1040)]
        /// Room for a name under every glass.
        var caption: Double
        /// How much of its share of the row a glass may fill, and how tall a highball may get.
        var fill = 0.84, tallest = 700.0
        /// How far a glass stands below its row, by row, place and how many stand there. Keep it within the caption.
        var step: (Int, Int, Int) -> Double = { _, _, _ in 0 }

        private static let shapes = [1: [1], 2: [2], 3: [1, 2], 4: [2, 2], 5: [2, 3], 6: [3, 3], 7: [2, 3, 2], 8: [3, 2, 3], 9: [3, 3, 3]]
        static func shape(_ n: Int) -> [Int] { shapes[n] ?? stride(from: 0, to: n, by: 3).map { min(3, n - $0) } }

        func cell(_ row: Int, of count: Int) -> Double { let side = sides[min(row, sides.count - 1)]; return (side.1 - side.0) / Double(count) }

        /// Whether any name needs a second line at `type`, with `margin` kept free of its share of the row.
        func wraps(_ drinks: [PrintDrink], type: Double, margin: Double = 24) -> Bool {
            var start = 0
            return Self.shape(drinks.count).enumerated().contains { row, count in
                defer { start += count }
                return drinks[start..<(start + count)].contains { $0.ems * type * 1.04 > cell(row, of: count) - margin }
            }
        }

        func stand(_ drinks: [PrintDrink], _ cups: [CupCutout], mirrored: Bool) -> [Place] {
            let shape = Self.shape(drinks.count)
            let sizes = zip(drinks, cups).map { drink, cup -> CGSize in
                let tall = stature(drink.glass) / cup.body
                return CGSize(width: tall * cup.aspect, height: tall)
            }
            var start = 0
            let rows = shape.map { count -> Range<Int> in defer { start += count }; return start..<(start + count) }
            let highest = rows.map { row in row.map { sizes[$0].height }.max() ?? 1 }
            var scale = min(tallest, (bottom - top - caption * Double(rows.count)) / highest.reduce(0, +))
            for (r, row) in rows.enumerated() { for i in row { scale = min(scale, cell(r, of: row.count) * fill / sizes[i].width) } }
            let air = max(0, bottom - top - highest.reduce(0) { $0 + $1 * scale + caption }) / Double(rows.count), several = rows.count > 1
            var y = top, places: [Place] = []
            for (r, row) in rows.enumerated() {
                y += air * (several ? 0.5 : 0.7)
                let foot = y + highest[r] * scale, cell = cell(r, of: row.count), side = sides[min(r, sides.count - 1)]
                for (c, i) in row.enumerated() {
                    let along = side.0 + cell * (Double(c) + 0.5)
                    places.append(.init(drink: i, row: r, column: c, count: row.count, x: mirrored ? 1080 - along : along, foot: foot + step(r, c, row.count),
                                        width: sizes[i].width * scale, height: sizes[i].height * scale, cell: cell))
                }
                y = foot + caption + air * (several ? 0.5 : 0.3)
            }
            return places
        }
    }

    /// Three stand as a group, the second between the others and higher up, where each can be larger than in two rows. The outer
    /// two stand no lower than `bottom`; of any height to spare, `lift` stays under them.
    static func trio(_ drinks: [PrintDrink], _ cups: [CupCutout], top: Double, bottom: Double, width: Double, air: Double, lift: Double = 0.5, mirrored: Bool) -> [Place] {
        let sizes = zip(drinks, cups).map { drink, cup -> CGSize in
            let tall = stature(drink.glass) / cup.body
            return CGSize(width: tall * cup.aspect, height: tall)
        }
        let room = bottom - top, middle = sizes[1].height, outer = max(sizes[0].height, sizes[2].height)
        let scale = min((width - air * 2) / sizes.reduce(0) { $0 + $1.width }, room / max(outer, middle * 1.3))
        let drop = min(room - middle * scale, middle * scale * 0.75), high = max(outer * scale, middle * scale + drop)
        let foot = top + high + (room - high) * (1 - lift)
        var x = (1080 - sizes.reduce(0) { $0 + $1.width * scale } - air * 2) / 2
        return sizes.enumerated().map { i, size in
            let wide = size.width * scale, along = x + wide / 2
            x += wide + air
            return Place(drink: i, row: 0, column: i, count: 3, x: mirrored ? 1080 - along : along, foot: foot - (i == 1 ? drop : 0),
                         width: wide, height: size.height * scale, cell: wide + air * 2)
        }
    }

    /// A name's mark in 1/1080 of the page's width.
    static func mark(_ drink: Int, x: Double, y: Double, width: Double, height: Double, type: Double, angle: Double = 0, color: RGB) -> MenuPrint.Mark {
        .init(drink: drink, center: CGPoint(x: x / 1080, y: y / 1080), size: CGSize(width: width / 1080, height: height / 1080), type: type / 1080, angle: angle, color: color)
    }
}
