import Catalog
import Foundation

/// The drinks of one month, each once: what was poured by hand and, better, what was drunk. It is what the month's picture
/// is painted from, and nothing in it is a count to keep up.
public struct MonthPage: Hashable, Sendable, Identifiable {
    /// As many glasses as fit in one window.
    public static let panes = 6

    public let year: Int, month: Int
    /// Earliest first.
    public let glasses: [DayMark]
    /// How the month is painted.
    public var style = DrinkMenu.PosterStyle.window

    public init(year: Int, month: Int, glasses: [DayMark] = []) { (self.year, self.month, self.glasses) = (year, month, glasses) }

    public var id: Int { year * 12 + month }
    public var first: Day { Day(year: year, month: month, day: 1) }
    public var drunk: Int { glasses.count(where: \.isDrunk) }

    /// Every month with something in it, newest first. A drink had twice stands on the first day it was drunk.
    public static func pages(of marks: [DayMark]) -> [MonthPage] {
        Dictionary(grouping: marks) { $0.day.year * 12 + $0.day.month }.values.compactMap { marks in
            guard let one = marks.first?.day else { return nil }
            var kept: [String: DayMark] = [:]
            for mark in marks {
                let key = mark.recipe?.cocktailID ?? "“" + mark.title
                guard let before = kept[key] else { kept[key] = mark; continue }
                if mark.isDrunk != before.isDrunk ? mark.isDrunk : mark.day < before.day { kept[key] = mark }
            }
            return MonthPage(year: one.year, month: one.month, glasses: kept.values.sorted { ($0.day, $0.title) < ($1.day, $1.title) })
        }
        .sorted { $0.id > $1.id }
    }

    /// The glasses in the picture: those drunk before those only poured, the latest first when there are more than it holds.
    public var painted: [DayMark] {
        let drawable = glasses.filter { $0.recipe != nil }
        let order = drawable.filter(\.isDrunk).reversed() + drawable.filter { !$0.isDrunk }.reversed()
        return order.prefix(panes).sorted { ($0.day, $0.title) < ($1.day, $1.title) }
    }

    private var panes: Int { Self.panes }

    /// The month as one picture, stained glass unless another was chosen. The same drinks always give the same document, so its paint is made once.
    public func painting(in catalog: Catalog) -> DrinkMenu {
        var menu = DrinkMenu(id: Self.name("month-\(id)"), title: L10n.date(first.date, template: "LLLL"), now: first.date)
        if L10n.isChinese || ["ja", "ko"].contains(L10n.language) { menu.subtitle = Self.english.monthSymbols[month - 1] }
        menu.selectedPosterStyle = style
        for glass in painted {
            guard let recipe = glass.recipe, menu.add(recipe, catalog: catalog) else { continue }
            menu.drinks[menu.drinks.count - 1].id = Self.name("glass-" + recipe.id)
        }
        return menu
    }

    private static let english: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        return formatter
    }()

    /// An identity that depends on nothing but the words.
    private static func name(_ words: String) -> UUID {
        func hash(_ seed: UInt64) -> UInt64 { words.utf8.reduce(seed) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01B3 } }
        let halves = [hash(0xCBF2_9CE4_8422_2325), hash(0x9E37_79B9_7F4A_7C15)]
        let bytes = halves.flatMap { half in (0..<8).map { UInt8(truncatingIfNeeded: half >> (UInt64($0) * 8)) } }
        return bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }
}
