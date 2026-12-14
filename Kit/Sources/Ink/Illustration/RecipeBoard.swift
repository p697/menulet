import Catalog
import SwiftUI

/// A recipe set out like the board behind a bar: the drink large in the middle over a wash of its colour, and down
/// either side what goes into it, each drawn and named, with an arrow into the glass and its amount written by the
/// arrow. The base spirit stands largest and store-cupboard bottles a size down. Lays itself out in whatever size it is
/// given, shrinking the drawings alike when a side is crowded.
public struct RecipeBoard: View {
    struct Item: Identifiable, Sendable {
        enum Art: Sendable {
            case bottle(Ingredient)
            case produce(ProduceIllustration.Kind)
            case ice(Ice)
        }

        /// The base spirit is drawn largest; syrups, sodas, bitters and the store cupboard a size down, so the spirit
        /// and the fresh things have the room.
        enum Emphasis: Sendable { case prominent, regular, minor }

        let id: String
        var art: Art
        var label: String
        var amount = ""
        var emphasis = Emphasis.regular
        var optional = false
    }

    let drink: DrinkSpec
    private let portrait: String?
    /// `#RRGGBB`, the drink's signature colour.
    let wash: String
    let left: [Item]
    let right: [Item]
    @Environment(\.inkTheme) private var theme

    /// The least height that keeps every drawing at a readable size; below it the board still fits, smaller.
    public var comfortableHeight: CGFloat {
        [left, right].map { side in
            side.reduce(Plan.gap) { total, item in
                total + Plan.natural(item).height * 0.72 + Lettering.label(item).height + Plan.labelGap + Plan.gap
            }
        }.max() ?? 0
    }

    public var body: some View {
        GeometryReader { proxy in
            let plan = Plan(size: proxy.size, drink: drink, left: left, right: right)
            let plate = theme.artStyle == .riso ? portrait : nil
            let backing = plate != nil && theme.isNight ? theme.paper : Color.clear
            ZStack(alignment: .topLeading) {
                if let plate {
                    FolioPlate(plate).placed(in: plan.plate)
                } else {
                    ColorWash(hex: wash, seed: drink.seed, flecked: true).placed(in: plan.wash)
                }
                Canvas { context, _ in
                    for (index, placed) in plan.placed.enumerated() {
                        Self.draw(placed.arrow, color: theme.inkSoft.opacity(0.9), seed: UInt64(index), in: &context)
                    }
                }
                .shadow(color: backing, radius: 1)
                if plate == nil { DrinkIllustration(drink).placed(in: plan.glass) }
                ForEach(plan.placed) { placed in
                    Self.art(placed.item.art).placed(in: placed.frame)
                    label(placed).placed(in: placed.label)
                    if let at = placed.amount {
                        amount(placed.item.amount).position(x: at.midX, y: at.midY)
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func label(_ placed: Plan.Placed) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: placed.lines)
                .font(.custom(InkFont.nameFace, fixedSize: Lettering.labelSize))
                .foregroundStyle(placed.item.optional ? theme.inkSoft : theme.ink)
            if placed.item.optional {
                Text(L10n.tr("可省略")).font(.custom(InkFont.bodyFace, fixedSize: Lettering.noteSize)).foregroundStyle(theme.inkSoft)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize()
    }

    private func amount(_ text: String) -> some View {
        let hand = Lettering.isHand(text), size = Lettering.amountSize(text)
        // Caveat has its own fractions; the running-text face borrows them from it.
        return (hand ? Text(verbatim: Text.readableVolumes(in: text)) : Text(amounts: text, size: size))
            .font(.custom(hand ? InkFont.hand : InkFont.bodyFace, fixedSize: size))
            .foregroundStyle(theme.ink.opacity(0.88))
            .fixedSize()
            .background {
                // A sliver of paper keeps the digits legible over a stray brush
                // mark or a line. Only the printed board needs this layer.
                if portrait != nil, theme.artStyle == .riso {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(theme.paper)
                        .padding(.horizontal, -2)
                        .blur(radius: 1.5)
                }
            }
    }

    @ViewBuilder private static func art(_ art: Item.Art) -> some View {
        switch art {
        case .ice(let ice): BarToolIllustration(.ice(ice))
        case .bottle(let ingredient): BottleIllustration(ingredient)
        case .produce(let kind): ProduceIllustration(kind, seed: 3)
        }
    }

    private static func draw(_ arrow: Plan.Arrow, color: Color, seed: UInt64, in context: inout GraphicsContext) {
        let pen = Pen(width: 1.15, wobble: 0.35, wavelength: 34, taper: 3, overshoot: 0.5, pressure: 0.2)
        var shaft = Path()
        shaft.move(to: arrow.start)
        shaft.addQuadCurve(to: arrow.end, control: arrow.control)
        context.ink(shaft, pen: pen, color: color, seed: seed &+ 0xA770)
        let angle = atan2(arrow.end.y - arrow.control.y, arrow.end.x - arrow.control.x)
        var head = Path()
        for side in [-1.0, 1.0] as [CGFloat] {
            head.move(to: CGPoint(x: arrow.end.x - cos(angle + side * 0.5) * 6.5, y: arrow.end.y - sin(angle + side * 0.5) * 6.5))
            head.addLine(to: arrow.end)
        }
        context.ink(head, pen: pen, color: color, seed: seed &+ 0xA771)
    }
}

extension RecipeBoard {
    /// `recipe` on the board. The bottles go down the left, the strongest of them standing largest at the foot; the fresh
    /// things and then the ice go down the right, and the lesser bottles cross over to even the sides up.
    public init(_ recipe: Recipe, catalog: Catalog) {
        let cupboard: Set<IngredientKind> = [.syrup, .soda, .bitters, .pantry]
        var bottles: [Item] = [], fresh: [Item] = []
        var base: (index: Int, abv: Double)?
        for (index, line) in recipe.items.enumerated() {
            guard let ingredient = catalog[line.ingredient] else { continue }
            let id = "\(index)-\(line.ingredient.rawValue)"
            let amount = line.amount.unit == .topUp ? L10n.tr("加满") : Serving.text(for: line.amount)
            if let kind = ProduceIllustration.Kind(ingredient: line.ingredient) {
                fresh.append(Item(id: id, art: .produce(kind), label: ingredient.name, amount: amount,
                                  emphasis: kind == .salt || kind == .sugar ? .minor : .regular, optional: line.optional))
                continue
            }
            // The base spirit is the strongest bottle, the first listed if two are as strong.
            if let abv = ingredient.abv, !line.optional, abv > base?.abv ?? 0 { base = (bottles.count, abv) }
            bottles.append(Item(id: id, art: .bottle(ingredient), label: ingredient.name, amount: amount,
                                emphasis: cupboard.contains(ingredient.kind) ? .minor : .regular, optional: line.optional))
        }
        if let base {
            var spirit = bottles.remove(at: base.index)
            spirit.emphasis = .prominent
            bottles.append(spirit)
        }
        var left = bottles, right = fresh
        if let ice = recipe.workingIce { right.append(Item(id: "ice", art: .ice(ice), label: ice.name)) }
        // Until neither side has more than one thing over the other, the lesser bottles head the right in order, or
        // the first fresh things head the left.
        var crossed = 0
        while left.count > right.count + 1, let index = left.firstIndex(where: { $0.emphasis != .prominent }) {
            right.insert(left.remove(at: index), at: crossed)
            crossed += 1
        }
        while right.count > left.count + 1 {
            left.insert(right.removeFirst(), at: crossed)
            crossed += 1
        }
        drink = DrinkSpec(recipe)
        portrait = FolioPlate.original(for: recipe)
        wash = ColorWash.signature(of: recipe.look.colors)
        self.left = left
        self.right = right
    }
}

// MARK: - Layout

extension RecipeBoard {
    /// Where everything goes on a board of a given size, in its points.
    struct Plan {
        struct Placed: Identifiable {
            let item: Item
            /// The frame the drawing is made in, and the part of it the drawing covers.
            let frame: CGRect
            let drawn: CGRect
            /// The label as set: at most two lines.
            let lines: String
            let label: CGRect
            /// A line kept under the label for the amount, when there is no clear place for it by the arrow.
            let reserved: CGRect?
            let arrow: Arrow
            var amount: CGRect?
            /// How much of the amount sits over drawings, words or the glass, as a share of it.
            var covered: CGFloat = 0
            var id: String { item.id }
        }

        struct Arrow {
            let start: CGPoint, control: CGPoint, end: CGPoint

            func point(at t: CGFloat) -> CGPoint {
                let u = 1 - t
                return CGPoint(x: u * u * start.x + 2 * u * t * control.x + t * t * end.x,
                               y: u * u * start.y + 2 * u * t * control.y + t * t * end.y)
            }

            /// The ground the arrow covers, as a few small boxes along it.
            var trail: [CGRect] {
                (0..<6).map { index in
                    let at = point(at: (CGFloat(index) + 0.5) / 6)
                    return CGRect(x: at.x - 4, y: at.y - 4, width: 8, height: 8)
                }
            }

            /// Places an amount `extent` big might be written beside the arrow, best first: off its middle on the side
            /// it bows toward, then the other, then further along.
            func spots(for extent: CGSize) -> [CGPoint] {
                let bow = CGPoint(x: control.x - (start.x + end.x) / 2, y: control.y - (start.y + end.y) / 2)
                let length = max(hypot(bow.x, bow.y), 1)
                let normal = CGPoint(x: bow.x / length, y: bow.y / length)
                let clearance = 4 + abs(normal.x) * extent.width / 2 + abs(normal.y) * extent.height / 2
                return [0.5, 0.36, 0.64, 0.22].flatMap { (t: CGFloat) -> [CGPoint] in
                    let at = point(at: t)
                    return [1, -1].map { (side: CGFloat) in
                        CGPoint(x: at.x + normal.x * clearance * side, y: at.y + normal.y * clearance * side)
                    }
                }
            }
        }

        /// The column each side's things stand in, and the room kept between things down it.
        static let column: CGFloat = 92
        static let gap: CGFloat = 8
        static let labelGap: CGFloat = 2

        let glass: CGRect
        let plate: CGRect
        let wash: CGRect
        let placed: [Placed]

        init(size: CGSize, drink: DrinkSpec, left: [Item], right: [Item]) {
            let stage = Stage(drink, in: CGRect(x: Self.column + 6, y: 0, width: size.width - Self.column * 2 - 12, height: size.height))
            glass = stage.frame
            // The painted plate already has space around the glass. Its watercolor
            // edges may reach under the arrows, which are drawn on the next layer.
            let tall = stage.outline.height > stage.outline.width * 1.65
            plate = stage.room.insetBy(dx: -stage.room.width * (tall ? 0.34 : 0.13), dy: 0)
            // Behind the drink itself, a little low and to the left, as large as the glass is wide or a tall one is high.
            let side = min(max(stage.outline.width * 0.95, stage.outline.height * 0.62), stage.room.width + 20)
            let middle = (stage.drink.lowerBound + stage.drink.upperBound) / 2
            wash = CGRect(x: stage.outline.midX - side * 0.58, y: middle - side * 0.38, width: side, height: side)

            // An amount with no clear place by its arrow is written under its own label, and the sides make room for it.
            let obstacles = stage.silhouette + [stage.rim, stage.garnish]
            var underLabel: Set<String> = [], placed: [Placed] = []
            for _ in 0..<3 {
                placed = Self.placeAmounts(Self.layout([left, right], in: size, to: stage, underLabel: underLabel),
                                           around: obstacles, in: CGRect(origin: .zero, size: size))
                let crowded = placed.filter { $0.covered > 0.03 }.map(\.id)
                if crowded.isEmpty { break }
                underLabel.formUnion(crowded)
            }
            self.placed = placed
        }

        /// Each side's things spread evenly down its column, every drawing at one scale so a lime keeps its size beside
        /// a bottle across the glass: shrunk alike when a side is crowded, grown a little when there is room.
        private static func layout(_ sides: [[Item]], in size: CGSize, to stage: Stage, underLabel: Set<String>) -> [Placed] {
            func line(_ item: Item) -> CGFloat { underLabel.contains(item.id) ? Lettering.amount(item.amount).height : 0 }
            let fit = sides.map { items -> CGFloat in
                let fixed = items.reduce(Self.gap) { $0 + Lettering.label($1).height + line($1) + Self.labelGap + Self.gap }
                let drawn = items.reduce(0) { $0 + Self.natural($1).height }
                return drawn > 0 ? (size.height - fixed) / drawn : 1
            }.min() ?? 1
            let scale = max(min(fit, 1.15), 0.3)
            var placed: [Placed] = []
            for (index, items) in sides.enumerated() {
                let onLeft = index == 0
                let x = onLeft ? Self.column / 2 : size.width - Self.column / 2
                let sizes = items.map { Self.natural($0).scaled(scale, within: Self.column - 4) }
                let labels = items.map(Lettering.label)
                let used = items.indices.reduce(0) { $0 + sizes[$1].height + labels[$1].height + line(items[$1]) + Self.labelGap }
                let gap = (size.height - used) / CGFloat(items.count + 1)
                var top = gap
                // On short glasses two arrows can otherwise end at exactly the
                // same point. Reserve room for the remaining arrowheads in order.
                let drink = stage.drink
                let height = drink.upperBound - drink.lowerBound
                let inset = min(5, height * 0.12)
                let spacing = min(12, (height - 2 * inset) / CGFloat(max(1, items.count - 1)))
                var minimum = drink.lowerBound + inset
                for (row, item) in items.enumerated() {
                    let drawn = sizes[row], label = labels[row]
                    let box = CGRect(x: x - drawn.width / 2, y: top, width: drawn.width, height: drawn.height)
                    let labelBox = CGRect(x: x - label.width / 2, y: box.maxY + Self.labelGap, width: label.width, height: label.height)
                    let extent = Lettering.amount(item.amount)
                    let reserved = underLabel.contains(item.id)
                        ? CGRect(x: x - extent.width / 2, y: labelBox.maxY - 2, width: extent.width, height: extent.height) : nil
                    let maximum = drink.upperBound - inset - CGFloat(items.count - row - 1) * spacing
                    let middle = drink.lowerBound + height / 2
                    let y = min(max(box.midY + (middle - box.midY) * 0.55, minimum), maximum)
                    minimum = y + spacing
                    placed.append(Placed(item: item, frame: drawn.frame(placing: box), drawn: box, lines: label.lines, label: labelBox,
                                         reserved: reserved, arrow: Self.arrow(from: box, onLeft: onLeft, to: stage, at: y)))
                    top = labelBox.maxY + line(item) + gap
                }
            }
            return placed
        }

        /// From beside a thing toward the drink in the glass, bowing up a little and stopping just short of the glass.
        private static func arrow(from box: CGRect, onLeft: Bool, to stage: Stage, at y: CGFloat) -> Arrow {
            let side: CGFloat = onLeft ? 1 : -1
            let start = CGPoint(x: onLeft ? box.maxX + 5 : box.minX - 5, y: box.midY)
            let span = stage.span(at: y)
            // Never back over the thing it comes from, however near the glass stands.
            let x = onLeft ? max(span.minX - 6, start.x + 24) : min(span.maxX + 6, start.x - 24)
            let end = CGPoint(x: x, y: y)
            let chord = CGPoint(x: end.x - start.x, y: end.y - start.y)
            let length = max(hypot(chord.x, chord.y), 1)
            // The normal on the upper side of the chord.
            let up = chord.x * side > 0 ? CGPoint(x: chord.y, y: -chord.x) : CGPoint(x: -chord.y, y: chord.x)
            let bow = 7 / length
            return Arrow(start: start, control: CGPoint(x: (start.x + end.x) / 2 + up.x * bow, y: (start.y + end.y) / 2 + up.y * bow), end: end)
        }

        /// Where each amount goes: in the line kept for it under its label, or of the spots by its arrow, beside or under
        /// its label or over its drawing, the one that hides least of every drawing, label, arrow, the glass and its
        /// garnish, and the amounts placed before it. Crossing an arrow counts for less than covering a drawing or words.
        private static func placeAmounts(_ placed: [Placed], around glass: [CGRect], in board: CGRect) -> [Placed] {
            typealias Taken = (rect: CGRect, weight: CGFloat)
            var solid: [Taken] = placed.flatMap { item in
                [(item.drawn, 3), (item.label.insetBy(dx: -2, dy: -1), 3)] + (item.reserved.map { [($0, 3)] } ?? [])
            }
            solid += glass.filter { !$0.isNull }.map { ($0, 3) }
            let arrows: [Taken] = placed.flatMap(\.arrow.trail).map { ($0, 2) }
            // Those placed so far, and with a margin, so two never run together into one line.
            var written: [CGRect] = [], margins: [Taken] = []
            let inside = board.insetBy(dx: 2, dy: 2)
            let area = { (rect: CGRect) in rect.isNull ? 0 : rect.width * rect.height }
            return placed.map { item in
                var item = item
                guard !item.item.amount.isEmpty else { return item }
                if let reserved = item.reserved {
                    item.amount = reserved
                    return item
                }
                let extent = Lettering.amount(item.item.amount)
                func box(_ center: CGPoint) -> CGRect {
                    CGRect(x: center.x - extent.width / 2, y: center.y - extent.height / 2, width: extent.width, height: extent.height)
                }
                func hidden(_ center: CGPoint) -> CGFloat {
                    let box = box(center)
                    let outside = area(box) - area(box.intersection(inside))
                    return (solid + arrows + margins).reduce(outside * 4) { $0 + area($1.rect.intersection(box)) * $1.weight }
                }
                let inward: CGFloat = item.arrow.end.x > item.arrow.start.x ? 1 : -1
                let beside = CGPoint(x: item.label.midX + inward * (item.label.width + extent.width) / 2 + inward * 4, y: item.label.midY)
                let below = CGPoint(x: item.label.midX, y: item.label.maxY + extent.height / 2 - 2)
                let above = CGPoint(x: item.drawn.midX, y: item.drawn.minY - extent.height / 2 - 1)
                let spot = box((item.arrow.spots(for: extent) + [beside, below, above]).min { hidden($0) < hidden($1) } ?? below)
                item.amount = spot
                let covers = solid.map(\.rect) + written
                item.covered = covers.reduce(0) { $0 + area($1.intersection(spot)) } / max(area(spot), 1)
                written.append(spot)
                margins.append((spot.insetBy(dx: -6, dy: -3), 3))
                return item
            }
        }

        /// How large a thing is drawn before the board fits it: the part of its frame the drawing covers, and the frame.
        struct Art {
            let design: CGSize
            let drawn: CGRect
            var height: CGFloat
            var width: CGFloat { height * drawn.width / drawn.height }

            /// At `scale`, and narrow enough for a column `limit` wide.
            func scaled(_ scale: CGFloat, within limit: CGFloat) -> Art {
                var art = self
                art.height = min(height * scale, limit * drawn.height / drawn.width)
                return art
            }

            /// The drawing's frame when the drawing itself covers `box`.
            func frame(placing box: CGRect) -> CGRect {
                let unit = box.height / drawn.height
                return CGRect(x: box.minX - drawn.minX * unit, y: box.minY - drawn.minY * unit,
                              width: design.width * unit, height: design.height * unit)
            }
        }

        static func natural(_ item: Item) -> Art {
            switch item.art {
            case .bottle(let ingredient):
                let height: CGFloat = switch item.emphasis { case .prominent: 98; case .regular: 70; case .minor: 52 }
                return Art(design: CGSize(width: 60, height: 100), drawn: outline(of: ingredient.vessel), height: height)
            case .ice:
                return Art(design: CGSize(width: 100, height: 100), drawn: CGRect(x: 8, y: 8, width: 84, height: 84), height: 52)
            case .produce(let kind):
                let drawn = kind.drawn
                let width: CGFloat = kind == .ice ? 52 : item.emphasis == .minor ? 48 : 60
                return Art(design: CGSize(width: 100, height: 100), drawn: drawn, height: width * drawn.height / drawn.width)
            }
        }

        /// Where a bottle's outline and the line round it sit in its 60 × 100 frame.
        private static func outline(of vessel: VesselShape) -> CGRect {
            let frame = CGRect(x: 0, y: 0, width: 60, height: 100)
            let drawn = BottleRenderer.parts(for: vessel).strokes.reduce(CGRect.null) { $0.union($1.boundingRect) }
            return drawn.isNull ? frame : drawn.insetBy(dx: -1.5, dy: -1.5).intersection(frame)
        }
    }

    /// The board's type: the interface's faces at fixed sizes, as the board is artwork.
    enum Lettering {
        /// Instrument Serif is drawn larger for the size it looks, as `InkFont` sets every name.
        static var labelSize: CGFloat { InkFont.nameFace == InkFont.serif ? 12 * InkFont.serifScale : 12 }
        static let noteSize: CGFloat = 10

        /// Amounts in Latin letters and figures are written by hand, in Caveat; others in the running-text face.
        static func isHand(_ amount: String) -> Bool {
            amount.unicodeScalars.allSatisfy { $0.isASCII || "½⅓⅔¼¾⅛".unicodeScalars.contains($0) }
        }

        static func amountSize(_ amount: String) -> CGFloat { isHand(amount) ? 16.5 : 12 }

        static func amount(_ amount: String) -> CGSize {
            InkFont.extent(of: amount, face: isHand(amount) ? InkFont.hand : InkFont.bodyFace, size: amountSize(amount))
        }

        /// A label as set under its drawing, its height and width; an optional thing says so on a line of its own.
        static func label(_ item: Item) -> (lines: String, height: CGFloat, width: CGFloat) {
            let lines = lines(of: item.label, face: InkFont.nameFace, size: labelSize, width: Plan.column - 6)
            var size = InkFont.extent(of: lines, face: InkFont.nameFace, size: labelSize)
            if item.optional {
                let note = InkFont.extent(of: L10n.tr("可省略"), face: InkFont.bodyFace, size: noteSize)
                size = CGSize(width: max(size.width, note.width), height: size.height + note.height)
            }
            return (lines, size.height, size.width)
        }

        /// A name on one line if it fits the column, otherwise broken into two lines as even as its words allow: at a
        /// space between words, or for Chinese and Japanese near the middle, so no line is left a character long.
        static func lines(of name: String, face: String, size: CGFloat, width: CGFloat) -> String {
            guard InkFont.extent(of: name, face: face, size: size).width > width, name.count > 3 else { return name }
            let characters = Array(name)
            let spaces = characters.indices.filter { characters[$0] == " " }
            func split(_ index: Int) -> (String, String) {
                (String(characters[..<index]), String(characters[(spaces.isEmpty ? index : index + 1)...]))
            }
            func widest(_ index: Int) -> CGFloat {
                let (first, second) = split(index)
                return max(InkFont.extent(of: first, face: face, size: size).width, InkFont.extent(of: second, face: face, size: size).width)
            }
            let best = (spaces.isEmpty ? [(characters.count + 1) / 2] : spaces).min { widest($0) < widest($1) } ?? 0
            let (first, second) = split(best)
            return first + "\n" + second
        }
    }

    /// The glass on the board: its 100 × 140 frame scaled so the drink and whatever stands on its rim fill the room
    /// between the columns.
    struct Stage {
        let geometry: GlassGeometry
        let zoom: CGFloat
        let frame: CGRect
        /// The glass's own outline, and the room it was fitted to.
        let outline: CGRect
        let room: CGRect
        /// The rim, which may overhang the bowl, and where whatever stands on it may reach (null for a bare rim).
        let rim: CGRect
        let garnish: CGRect
        /// From the top of the drink to the bottom, where arrows point.
        let drink: ClosedRange<CGFloat>

        init(_ spec: DrinkSpec, in room: CGRect) {
            self.room = room
            geometry = GlassGeometry.make(spec.glass)
            let drawn = geometry.strokes.reduce(CGRect.null) { $0.union($1.boundingRect) }
            let shape = drawn.isNull ? CGRect(x: 0, y: 0, width: 100, height: 140) : drawn
            // A garnish on the rim can reach the top of the drawing's frame and a little past the glass's sides.
            let garnished = spec.garnish.contains { $0 != .saltRim && $0 != .sugarRim }
            let top = garnished ? max(0, shape.minY - 24) : shape.minY - 3
            let minX = max(0, shape.minX - (garnished ? 8 : 3)), maxX = min(100, shape.maxX + (garnished ? 8 : 3))
            let content = CGRect(x: minX, y: top, width: maxX - minX, height: min(140, shape.maxY + 4) - top)
            zoom = min(room.width / content.width, room.height * 0.96 / content.height, 3.2)
            frame = CGRect(x: room.midX - content.midX * zoom, y: room.midY - content.midY * zoom, width: 100 * zoom, height: 140 * zoom)
            let toBoard = CGAffineTransform(translationX: frame.minX, y: frame.minY).scaledBy(x: zoom, y: zoom)
            outline = shape.applying(toBoard)
            let lip = geometry.rim
            rim = CGRect(x: lip.center.x - lip.rx - 2, y: lip.center.y - lip.ry - 2, width: lip.rx * 2 + 4, height: lip.ry * 2 + 4)
                .applying(toBoard)
            garnish = garnished
                ? CGRect(x: lip.center.x - lip.rx - 10, y: top, width: lip.rx * 2 + 20, height: lip.center.y + 4 - top).applying(toBoard)
                : .null
            let surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * CGFloat(min(max(spec.look.fill, 0.2), 1))
            drink = (frame.minY + surface * zoom)...(frame.minY + geometry.liquidBottom * zoom)
        }

        /// How far the glass reaches across at height `y`.
        func span(at y: CGFloat) -> (minX: CGFloat, maxX: CGFloat) {
            guard let width = geometry.width(at: (y - frame.minY) / zoom) else { return (outline.minX, outline.maxX) }
            return (frame.minX + width.minX * zoom, frame.minX + width.maxX * zoom)
        }

        /// The glass as a stack of bands, each as wide as the glass is there: below the bowl just its stem, then its foot.
        var silhouette: [CGRect] {
            stride(from: outline.minY, to: outline.maxY, by: 12).map { y in
                let reach = geometry.width(at: (y + 6 - frame.minY) / zoom).map { (frame.minX + $0.minX * zoom, frame.minX + $0.maxX * zoom) }
                    ?? (y + 12 < outline.maxY - 10 ? (outline.midX - 6, outline.midX + 6) : (outline.minX, outline.maxX))
                return CGRect(x: reach.0, y: y, width: reach.1 - reach.0, height: 12)
            }
        }
    }
}

extension BarTool {
    /// The tool a recipe's method is done with.
    public static func working(_ recipe: Recipe) -> BarTool {
        switch recipe.method {
        case .shake, .whipShake: .shaker
        case .stir: recipe.ice == .none ? .mixingGlass : .barSpoon
        case .muddle: .muddler
        case .blend: .blender
        case .build, .layer: .barSpoon
        }
    }
}

private extension View {
    /// Sets the view in `rect` of a top-leading parent.
    func placed(in rect: CGRect) -> some View {
        frame(width: rect.width, height: rect.height).position(x: rect.midX, y: rect.midY)
    }
}
