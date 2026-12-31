import Catalog
import Ink
import SwiftUI

/// Where the drinks are on a printed page. Names give their actual glyph frame after the page is scaled, so even vertical
/// names on an unfolded phone stay tappable. Printing never adds buttons to the artwork.
struct MenuNameFrames: PreferenceKey {
    struct Value: ExpressibleByDictionaryLiteral {
        /// What of a page belongs to a drink besides its name: its glass, or the colour or lines it has to itself.
        struct Spot { let frame: Anchor<CGRect>, glass: Bool }
        var names: [UUID: Anchor<CGRect>] = [:]
        var spots: [UUID: Spot] = [:]
        /// The menu's own words: its title, and the small lines under everything.
        var lines: [PrintLine: Anchor<CGRect>] = [:]
        var stickers: [UUID: Anchor<CGRect>] = [:]

        init(spots: [UUID: Spot] = [:], lines: [PrintLine: Anchor<CGRect>] = [:], stickers: [UUID: Anchor<CGRect>] = [:]) {
            (self.spots, self.lines, self.stickers) = (spots, lines, stickers)
        }
        init(dictionaryLiteral names: (UUID, Anchor<CGRect>)...) { self.names = Dictionary(names, uniquingKeysWith: { _, newest in newest }) }
    }
    static var defaultValue: Value { [:] }
    static func reduce(value: inout Value, nextValue: () -> Value) {
        let next = nextValue()
        value.names.merge(next.names, uniquingKeysWith: { _, newest in newest })
        value.spots.merge(next.spots, uniquingKeysWith: { _, newest in newest })
        value.lines.merge(next.lines, uniquingKeysWith: { _, newest in newest })
        value.stickers.merge(next.stickers, uniquingKeysWith: { _, newest in newest })
    }
}

public enum PrintLine: Hashable { case title, note }

extension View {
    func menuName(_ drink: UUID) -> some View { anchorPreference(key: MenuNameFrames.self, value: .bounds) { [drink: $0] } }
    func menuLine(_ line: PrintLine) -> some View { anchorPreference(key: MenuNameFrames.self, value: .bounds) { .init(lines: [line: $0]) } }
}

extension MenuCompositionScene {
    /// Says where the painting put each drink. Nothing is printed.
    @ViewBuilder func places(_ print: MenuPrint) -> some View {
        if let heading {
            // It keeps to its strip of the page, and to its own side of that.
            let width = 440 * (1 - heading.beside)
            Color.clear.frame(width: width, height: heading.height)
                .menuLine(.title)
                .position(x: mirrored ? 440 - width / 2 : width / 2, y: heading.atFoot ? height - heading.height / 2 : heading.height / 2)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
        ForEach(spots(print), id: \.drink) { spot in
            Color.clear
                .frame(width: spot.box.width * 440, height: spot.box.height * 440)
                .anchorPreference(key: MenuNameFrames.self, value: .bounds) { .init(spots: [entries[spot.drink].id: .init(frame: $0, glass: spot.glass)]) }
                .position(x: spot.box.midX * 440, y: spot.box.midY * 440)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// In page widths, from the top left corner.
    func spots(_ print: MenuPrint) -> [(drink: Int, box: CGRect, glass: Bool)] {
        let page = CGRect(x: 0, y: 0, width: 1, height: height / 440)
        func own(_ mark: MenuPrint.Mark, width: Double, height: Double) -> CGRect {
            CGRect(x: mark.center.x - width / 2, y: mark.center.y - height / 2, width: width, height: height).intersection(page)
        }
        if !print.grounds.isEmpty { return print.grounds.sorted { $0.key < $1.key }.filter { entries.indices.contains($0.key) }.map { ($0.key, $0.value.intersection(page), false) } }
        switch style {
        // A band of the sky from edge to edge, and a line of the list with everything it says. Few of the list's drinks are painted.
        case .dusk: return print.marks.map { ($0.drink, own($0, width: 2, height: $0.size.height / 0.72), false) }
        case .ledger: return print.marks.map { ($0.drink, own($0, width: $0.size.width, height: $0.size.height), false) }
        default:
            // These two hang and lay their glasses in an order of their own, names and pictures alike. A month's are always in its own.
            let order = month == nil && (style == .mobile || style == .shape) ? print.marks.map(\.drink) : Array(print.plates.indices)
            return zip(order, print.plates).filter { entries.indices.contains($0.0) }.map { drink, plate in
                let box = PlateBox.of(FolioPlate.original(for: entries[drink].recipe))
                return (drink, CGRect(x: plate.minX + box.left * plate.width, y: plate.minY + box.top * plate.height,
                                      width: (box.right - box.left) * plate.width, height: (box.foot - box.top) * plate.height).intersection(page), true)
            }
        }
    }
}

/// One drink of a page as a finger and a red pencil find it.
struct MenuPlace: Identifiable {
    let drink: DrinkMenu.Drink, order: Int, main: CGRect, name: CGRect, circle: CGRect
    var id: UUID { drink.id }

    /// Nearer glasses come last, as they are painted.
    static func all(of drinks: [DrinkMenu.Drink], _ frames: MenuNameFrames.Value, in page: GeometryProxy) -> [Self] {
        drinks.enumerated().compactMap { order, drink -> Self? in
            let name = frames.names[drink.id].map { page[$0] }, spot = frames.spots[drink.id]
            guard let own = spot.map({ page[$0.frame] }) ?? name else { return nil }
            // In the list more is said close under the name; the loop stays clear of it. A band of the sky has only the name.
            let isLine = spot?.glass == false && own.width < page.size.width * 0.9, word = name ?? own
            let written = CGRect(x: word.minX - 13, y: word.minY - 9, width: word.width + 26, height: word.height + (isLine ? 8 : 18))
            // A name alone is all there is to touch, so it gets the paper around it too.
            let main = spot == nil ? own.insetBy(dx: min(-16, (own.width - 56) / 2), dy: min(-16, (own.height - 56) / 2)) : own
            return Self(drink: drink, order: order, main: main, name: spot == nil ? main : name ?? own,
                        circle: spot?.glass == true ? round(own, name) : written)
        }
        .sorted { $0.main.maxY < $1.main.maxY }
    }

    /// A name written right under or over its glass goes inside the loop, instead of being crossed out by it.
    private static func round(_ glass: CGRect, _ name: CGRect?) -> CGRect {
        var all = glass
        if let name, glass.minX...glass.maxX ~= name.midX, max(name.minY - glass.maxY, glass.minY - name.maxY) < glass.height * 0.16 { all = glass.union(name) }
        return all.insetBy(dx: -all.width * (all == glass ? 0.1 : 0.15) - 5, dy: -all.height * 0.06 - 4)
    }
}
