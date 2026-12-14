import Catalog
import Foundation
import Ink

/// The table of contents holds identifiers. Only the current spread requests drawings.
/// Built when the reader opens the book, independently of the user's recipe or journal count.
struct DrinkAlbum: Identifiable, Sendable {
    enum Topic: String, CaseIterable, Sendable {
        case all, variants, favorites, practiced, fizzy, citrus, herbal, tropical, creamy, coffee, nonAlcoholic

        var name: String {
            switch self {
            case .all: L10n.tr("全部")
            case .variants: CoastOrder.tr("一酒多调")
            case .nonAlcoholic: L10n.tr("无酒精")
            case .practiced: CoastOrder.tr("已试调")
            case .favorites: L10n.tr("收藏")
            default: Flavor(rawValue: rawValue)?.name ?? ""
            }
        }
    }

    struct Spread: Sendable {
        let topic: Topic
        let ids: [String]
        let page: Int
        let count: Int
        let stride: Int
        let chapterStarts: [Int]

        /// The bookmark is an offset, so changing between small and large pages keeps the same glass in view.
        func position(for page: Int) -> Int {
            let index = min(max(0, page), max(0, count - 1))
            return chapterStarts.indices.contains(index) ? chapterStarts[index] : index * stride
        }

        func randomPage() -> Int {
            count > 1 ? (page + Int.random(in: 1..<count)) % count : page
        }
    }

    let id = UUID()
    let topics: [Topic]
    let numbers: [String: Int]
    let versions: Set<String>
    let differences: [String: String]
    let practiced: Set<String>
    private let chapters: [Topic: [String]]
    private let pageStarts: [Int: [Int]]

    /// Twelve familiar originals open the book alongside distinctive glassware and colors.
    /// The rest are interleaved by glass in a stable order, irrespective of the pantry.
    private static let order: [String] = {
        let prelude = [
            "tequila_sunrise", "mojito", "espresso_martini", "blue_hawaiian", "negroni",
            "moscow_mule", "gin_tonic", "lava_flow", "margarita", "ramos_gin_fizz",
            "pina_colada", "old_fashioned", "daiquiri", "bloody_mary", "b52",
            "spritz", "dry_martini", "mint_julep", "new_york_sour", "irish_coffee",
            "whiskey_sour", "paloma", "manhattan", "hugo_spritz", "mai_tai",
            "jasmine_breeze", "boulevardier", "white_russian", "cuba_libre", "cosmopolitan"
        ]
        let chosen = Set(prelude)
        var vessels: [Glassware: [String]] = [:]
        for recipe in Catalog.shared.recipes where !chosen.contains(recipe.id) {
            vessels[recipe.glass, default: []].append(recipe.id)
        }
        var result = prelude
        let depth = vessels.values.map(\.count).max() ?? 0
        for row in 0..<depth {
            for glass in Glassware.allCases {
                if let matches = vessels[glass], row < matches.count { result.append(matches[row]) }
            }
        }
        return result
    }()

    init(menu: MenuScreen.Model, practiced: Set<String> = [], favorites: Set<String> = [], allowsAlcoholFreeShelf: Bool) {
        var chapters: [Topic: [String]] = [:]
        var numbers: [String: Int] = [:]
        var families: [String: [Recipe]] = [:]
        var recorded = Set<String>()
        // Fixed budget: 442 bundled IDs in this edition. Never call versions(of:) per drink,
        // which would rescan the entire editable catalog. An edited snapshot isn't a plate.
        for id in Self.order {
            guard let recipe = Catalog.shared.recipe(id), menu.albumFamilies.contains(recipe.cocktailID),
                  menu.catalog.recipe(id) == recipe else { continue }
            numbers[id] = numbers.count + 1
            chapters[.all, default: []].append(id)
            families[recipe.cocktailID, default: []].append(recipe)
            for flavor in recipe.flavors {
                if let topic = Topic(rawValue: flavor.rawValue) { chapters[topic, default: []].append(id) }
            }
            if favorites.contains(id) { chapters[.favorites, default: []].append(id) }
            if allowsAlcoholFreeShelf, recipe.isNonAlcoholic { chapters[.nonAlcoholic, default: []].append(id) }
            if practiced.contains(recipe.cocktailID) {
                recorded.insert(recipe.cocktailID)
                chapters[.practiced, default: []].append(id)
            }
        }
        let series = families.values.filter { $0.count > 1 }.sorted { a, b in
            if a.count != b.count { return a.count < b.count }
            return (numbers[a[0].id] ?? 0) < (numbers[b[0].id] ?? 0)
        }
        var pairs: [[String]] = []
        var differences: [String: String] = [:]
        for group in series {
            // Keep a family together. Two pairs share a spread, the three Perroquet syrups get their own.
            let ordered = group.sorted {
                if ($0.id == $0.cocktailID) != ($1.id == $1.cocktailID) { return $0.id == $0.cocktailID }
                return $0.id < $1.id
            }
            pairs.append(ordered.map(\.id))
            for recipe in ordered {
                differences[recipe.id] = Self.difference(recipe, in: ordered)
            }
        }
        if !pairs.isEmpty { chapters[.variants] = pairs.flatMap { $0 } }
        self.chapters = chapters
        var starts: [Int: [Int]] = [:]
        for capacity in [2, 4, 6, 12] {
            var used = 0
            var offset = 0
            for family in pairs {
                if offset == 0 || used + family.count > capacity {
                    starts[capacity, default: []].append(offset)
                    used = 0
                }
                used += family.count
                offset += family.count
            }
        }
        self.pageStarts = starts
        self.numbers = numbers
        self.versions = Set(chapters[.variants] ?? [])
        self.practiced = recorded
        self.differences = differences
        self.topics = Topic.allCases.filter { chapters[$0] != nil }
    }

    func spread(topic choice: Topic, position: Int, wide: Bool, small: Bool, largeText: Bool = false) -> Spread {
        let topic = chapters[choice] == nil ? Topic.all : choice
        let rows = chapters[topic] ?? []
        let offset = topic == choice ? max(0, min(position, rows.count - 1)) : 0
        let stride: Int
        if largeText { stride = small || topic == .variants ? 2 : 1 }
        else if small { stride = wide ? 12 : 6 }
        else { stride = topic == .variants ? 4 : wide ? 5 : 3 }

        let starts = topic == .variants ? pageStarts[stride] ?? [] : []
        let index = starts.lastIndex { $0 <= offset } ?? (offset / stride)
        let lower = starts.isEmpty ? index * stride : starts[index]
        let limit = starts.isEmpty ? min(rows.count, lower + stride) :
            (starts.indices.contains(index + 1) ? starts[index + 1] : rows.count)
        let count = starts.isEmpty ? (rows.count + stride - 1) / stride : starts.count
        return Spread(topic: topic, ids: Array(rows[lower..<limit]), page: index, count: count,
                      stride: stride, chapterStarts: starts)
    }

    /// A visible difference between actual editions. Skip optional ingredients and keep the user's volume unit.
    private static func difference(_ recipe: Recipe, in group: [Recipe]) -> String? {
        if Set(group.map(\.method)).count == group.count { return recipe.method.name }
        if Set(group.map(\.glass)).count == group.count { return recipe.glass.name }
        if Set(group.map(\.ice)).count == group.count { return recipe.ice.name }
        let lines = group.map { $0.items.filter { !$0.optional } }
        func distinct(_ row: [RecipeItem]) -> RecipeItem? {
            row.first { item in lines.count { line in line.contains { $0.ingredient == item.ingredient } } == 1 }
        }
        func caption(_ item: RecipeItem, comparedTo other: Amount? = nil) -> String? {
            guard let name = Catalog.shared[item.ingredient]?.name else { return nil }
            let amount = Serving.comparison(item.amount, against: other)
            return name + " " + (L10n.isRTL ? "\u{2068}" + amount + "\u{2069}" : amount)
        }
        if lines.allSatisfy({ distinct($0) != nil }),
           let unique = distinct(recipe.items.filter { !$0.optional }) { return caption(unique) }
        for item in recipe.items where !item.optional {
            let values = lines.compactMap { row in row.first { $0.ingredient == item.ingredient }?.amount }
            if Set(values).count == group.count {
                return caption(item, comparedTo: values.first { $0 != item.amount })
            }
        }
        return nil
    }
}
