import Catalog
import Ink
import SwiftUI

extension EnvironmentValues {
    /// Off while something on the page is in hand: then the red pencil shows that.
    @Entry var printsOrders = true
}

extension DrinkMenu {
    /// The friends with a name who had this drink.
    func friends(for drink: UUID) -> [String] { (orders?[drink.uuidString] ?? []).filter { !Self.isNumbered($0) } }
}

/// An evening afterwards: the red rings its friends drew, with their names. Part of the print, so the page, the cover and
/// whatever is shared agree.
struct MenuOrders: View {
    let menu: DrinkMenu
    let drinks: [DrinkMenu.Drink]
    let frames: MenuNameFrames.Value
    @Environment(\.menuPress) private var press
    @Environment(\.printsOrders) private var isShown
    @Environment(\.accessibilityReduceMotion) private var reduced
    private static let size: CGFloat = 20

    var body: some View {
        GeometryReader { page in
            let all = MenuPlace.all(of: drinks, frames, in: page), had = all.filter { menu.orders?[$0.id.uuidString]?.isEmpty == false }
            ZStack(alignment: .topLeading) {
                ForEach(had) { place in
                    OrderCircle(seed: UInt64(place.order + 3), progress: 1)
                        .frame(width: place.circle.width, height: place.circle.height).offset(x: place.circle.minX, y: place.circle.minY)
                }
                // On a cover the letters would be too small to read. The rings still tell of the evening.
                if press.width >= MenuPress.page.width {
                    let signed = had.filter { !menu.friends(for: $0.id).isEmpty }, texts = signed.map { text(menu.friends(for: $0.id)) }
                    let others = all.flatMap { [$0.main, $0.name] }, titles = frames.lines.values.map { page[$0] }
                    let spots = Self.spots(zip(signed, texts).map { ($0.circle, Self.measure($1)) }, avoiding: others + had.filter { menu.friends(for: $0.id).isEmpty }.map(\.circle), titles: titles, on: CGRect(origin: .zero, size: page.size))
                    ForEach(signed.indices, id: \.self) { i in
                        name(texts[i]).frame(width: spots[i].width, height: spots[i].height)
                            .rotationEffect(.degrees(i.isMultiple(of: 2) ? -3 : 2))
                            .offset(x: spots[i].minX, y: spots[i].minY)
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .opacity(isShown ? 1 : 0)
        .animation(reduced ? nil : .easeOut(duration: 0.25), value: isShown)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func text(_ friends: [String]) -> String {
        friends.prefix(3).joined(separator: L10n.listSeparator) + (friends.count > 3 ? "…" : "")
    }

    /// Red on a pale edge, like the ring, so it is read on any painting.
    private func name(_ text: String) -> some View {
        let letters = Text(verbatim: text).font(InkFont.menuTitle(Self.size)).lineLimit(1).minimumScaleFactor(0.6)
        return ZStack {
            ForEach(0..<8, id: \.self) { i in
                let angle = Double(i) * .pi / 4
                letters.foregroundStyle(OrderCircle.pale).offset(x: 1.5 * cos(angle), y: 1.5 * sin(angle))
            }
            letters.foregroundStyle(OrderCircle.red)
        }
    }

    /// Wide enough for either script. Longer than a third of the page, it is written smaller.
    static func measure(_ text: String) -> CGSize {
        let wide = text.unicodeScalars.reduce(0) { $0 + ($1.properties.isIdeographic || (0x3040...0x30FF).contains($1.value) || (0xAC00...0xD7AF).contains($1.value) ? 1 : 0.62) }
        return CGSize(width: min(150, wide * size + 10), height: size * 1.35)
    }

    /// Beside each ring, where the fewest other things are: first at its upper right, as one signs a mark.
    static func spots(_ marks: [(ring: CGRect, size: CGSize)], avoiding others: [CGRect], titles: [CGRect] = [], on page: CGRect) -> [CGRect] {
        var taken: [CGRect] = []
        let page = page.insetBy(dx: 6, dy: 6)
        for (index, (ring, size)) in marks.enumerated() {
            // Near another ring it could be taken for the name of that one.
            let rings = marks.indices.filter { $0 != index }.map { marks[$0].ring.insetBy(dx: -12, dy: -12) }
            let left = ring.minX - size.width * 0.35, right = ring.maxX - size.width * 0.65, middle = ring.midX - size.width / 2
            let top = ring.minY - size.height * 0.7, foot = ring.maxY - size.height * 0.3, centre = ring.midY - size.height / 2
            let ways = [(right, top), (left, top), (right, foot), (left, foot), (middle, top), (middle, foot), (ring.maxX - 2, centre), (ring.minX - size.width + 2, centre)]
            let tried = ways.enumerated().map { order, at in
                let x = min(max(at.0, page.minX), page.maxX - size.width), y = min(max(at.1, page.minY), page.maxY - size.height)
                let box = CGRect(x: x, y: y, width: size.width, height: size.height)
                let covers = others.reduce(0) { $0 + Self.area($1.intersection(box)) } + taken.reduce(0) { $0 + 4 * Self.area($1.intersection(box)) }
                    + rings.reduce(0) { $0 + 2 * Self.area($1.intersection(box)) }
                    // A title has a strip from edge to edge and seldom fills it.
                    + titles.reduce(0) { $0 + 0.4 * Self.area($1.intersection(box)) }
                return (box, covers + Double(order) * 12)
            }
            taken.append(tried.min { $0.1 < $1.1 }!.0)
        }
        return taken
    }

    private static func area(_ box: CGRect) -> Double { box.isNull ? 0 : box.width * box.height }
}
