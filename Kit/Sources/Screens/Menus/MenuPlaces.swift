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
        switch style {
        // A band of the sky from edge to edge, and a line of the list with everything it says. Few of the list's drinks are painted.
        case .dusk: return print.marks.map { ($0.drink, own($0, width: 2, height: $0.size.height / 0.72), false) }
        case .ledger: return print.marks.map { ($0.drink, own($0, width: $0.size.width, height: $0.size.height), false) }
        default:
            // These two hang and lay their glasses in an order of their own, names and pictures alike.
            let order = style == .mobile || style == .shape ? print.marks.map(\.drink) : Array(print.plates.indices)
            return zip(order, print.plates).filter { entries.indices.contains($0.0) }.map { drink, plate in
                let box = PlateBox.of(FolioPlate.original(for: entries[drink].recipe))
                return (drink, CGRect(x: plate.minX + box.left * plate.width, y: plate.minY + box.top * plate.height,
                                      width: (box.right - box.left) * plate.width, height: (box.foot - box.top) * plate.height).intersection(page), true)
            }
        }
    }
}
