import Catalog
import Engine
import Foundation
import Ink
import Synchronization

/// The liquid colours, reduced to eight paint dabs. Layered drinks can belong to more than one dab.
/// This reads the recipe's own colours, never its garnish or the theme's night-time paint.
enum SearchColor: String, CaseIterable, Sendable {
    case pale, golden, orange, red, pink, green, blue, amber

    var name: String {
        switch self {
        case .pale: L10n.tr("浅色")
        case .golden: L10n.tr("金黄")
        case .orange: L10n.tr("橙")
        case .red: L10n.tr("红")
        case .pink: L10n.tr("粉")
        case .green: L10n.tr("绿")
        case .blue: L10n.tr("蓝紫")
        case .amber: L10n.tr("琥珀与棕")
        }
    }

    var paint: [String] {
        switch self {
        case .pale: ["#EEE9D7"]
        case .golden: ["#E8D069"]
        case .orange: ["#E69A46"]
        case .red: ["#BB3841"]
        case .pink: ["#D98DAB"]
        case .green: ["#90B887"]
        case .blue: ["#658EBB", "#A18BB8"]
        case .amber: ["#B48048", "#70472F"]
        }
    }

    static func of(_ hex: String) -> Self {
        let rgb = RGB(hex: hex)
        let high = max(rgb.r, rgb.g, rgb.b), low = min(rgb.r, rgb.g, rgb.b), delta = high - low
        if high < 0.3 { return .amber }
        if rgb.saturation < 0.14 || (high > 0.88 && rgb.saturation < 0.24) { return .pale }
        var hue: Double
        if high == rgb.r { hue = (rgb.g - rgb.b) / delta }
        else if high == rgb.g { hue = 2 + (rgb.b - rgb.r) / delta }
        else { hue = 4 + (rgb.r - rgb.g) / delta }
        hue = (hue * 60 + 360).truncatingRemainder(dividingBy: 360)
        switch hue {
        case 70..<180: return .green
        case 180..<320: return .blue
        case 320..<360, 0..<12: return low > 0.35 && high > 0.7 ? .pink : .red
        default:
            if high < 0.78 { return .amber }
            return hue < 43 ? .orange : .golden
        }
    }
}

enum SearchStrength: String, CaseIterable, Sendable {
    case gentle, medium, strong

    var name: String {
        switch self {
        case .gentle: L10n.tr("低度")
        case .medium: L10n.tr("中度")
        case .strong: L10n.tr("烈一点")
        }
    }

    var fill: Double {
        switch self { case .gentle: 0.3; case .medium: 0.55; case .strong: 0.8 }
    }

    /// The same bands as the strength printed on every recipe, without rounding the estimate at a boundary.
    static func of(_ strength: Strength) -> Self? {
        guard strength.isKnown else { return nil }
        return switch strength.level { case .gentle: .gentle; case .medium: .medium; case .strong: .strong }
    }
}

enum SearchFilter: Hashable, Sendable {
    case color(SearchColor), strength(SearchStrength), family(DrinkFamily), mood(Mood)

    var name: String {
        switch self {
        case .color(let value): value.name
        case .strength(let value): value.name
        case .family(let value): value.name
        case .mood(let value): value.name
        }
    }

    func includes(_ drink: DrinkSummary, catalog: Catalog) -> Bool {
        switch self {
        case .color(let color): drink.recipe.look.colors.contains { SearchColor.of($0) == color }
        case .strength(let strength): SearchStrength.of(drink.strength) == strength
        case .family(let family): DrinkFamily.of(drink.recipe, in: catalog) == family
        case .mood(let mood): mood.matches(drink.recipe, strength: drink.strength)
        }
    }
}

/// Cabinet readiness is independent of the words or visual filter being explored.
/// Exact matches and substitutions stay separate, just as on the home menu.
enum SearchAvailability: CaseIterable, Hashable, Sendable {
    case all, ready, substitute, oneAway

    var name: String {
        switch self {
        case .all: L10n.tr("不限材料")
        case .ready: L10n.tr("今晚能调")
        case .substitute: L10n.tr("用替代材料")
        case .oneAway: L10n.tr("只差一样")
        }
    }

    func includes(_ drink: DrinkSummary) -> Bool {
        switch self {
        case .all: true
        case .ready: drink.canMake && !drink.usesSubstitute
        case .substitute: drink.canMake && drink.usesSubstitute
        case .oneAway: drink.missing.count == 1 && drink.needsConfirmation.isEmpty
        }
    }
}

struct SearchResults: Sendable {
    var drinks: [DrinkSummary]
    var hints: [String: SearchHint] = [:]
}

/// A picker narrows its supplied candidates, never the global catalog. "Ready" includes explicit substitutions.
public enum RecipePickerScope: Hashable, Sendable {
    case all, ready, personal
    public var name: String {
        switch self { case .all: L10n.tr("全部"); case .ready: L10n.tr("能调"); case .personal: L10n.tr("特调") }
    }
    func includes(_ drink: DrinkSummary) -> Bool {
        switch self { case .all: true; case .ready: drink.canMake; case .personal: drink.recipe.isPersonal }
    }
}

/// One index per menu snapshot: its counts and browse memberships cannot outlive changes to the cabinet or recipes.
/// A small result cache also makes re-creating a SwiftUI view and returning to a recent query cheap.
final class SearchBrowseIndex: Sendable {
    struct Request: Hashable {
        let query: String
        let filter: SearchFilter?
        var availability: SearchAvailability = .all
        var scope: RecipePickerScope = .all
        var language = L10n.language
        var ounces = VolumeUnit.showsOunces
    }

    let id = UUID()
    let groups: [SearchFilter: [DrinkSummary]]
    /// Stable while typing: base spirits for a full menu, useful tastes for a single-family picker (including alcohol-free).
    let menuFilters: [SearchFilter]
    /// The same available versions as 今晚能调, without changing the reader's preferred recipe on the full menu.
    private let cabinetDrinks: [DrinkSummary]
    private let cache = Mutex<[(Request, SearchResults)]>([])

    init(drinks: [DrinkSummary], catalog: Catalog, cabinetMatches: [DrinkSummary] = []) {
        let matched = Dictionary(cabinetMatches.map { ($0.recipe.cocktailID, $0) }, uniquingKeysWith: { first, _ in first })
        cabinetDrinks = drinks.map { matched[$0.recipe.cocktailID] ?? $0 }.sorted(by: MenuScreen.Model.menuOrder)
        var groups: [SearchFilter: [DrinkSummary]] = [:]
        for drink in drinks {
            // Each colour appears only once even when adjacent layers share its bucket.
            for color in Set(drink.recipe.look.colors.map(SearchColor.of)) {
                groups[.color(color), default: []].append(drink)
            }
            if let band = SearchStrength.of(drink.strength) {
                groups[.strength(band), default: []].append(drink)
            }
            groups[.family(DrinkFamily.of(drink.recipe, in: catalog)), default: []].append(drink)
            for mood in Mood.allCases where mood.matches(drink.recipe, strength: drink.strength) {
                groups[.mood(mood), default: []].append(drink)
            }
        }
        self.groups = groups
        let families = DrinkFamily.allCases.map(SearchFilter.family).filter { groups[$0] != nil }
        menuFilters = families.count > 1 ? families : Mood.allCases.filter { $0 != .gentle && $0 != .strong }
            .map(SearchFilter.mood).filter {
                let count = groups[$0]?.count ?? 0
                return count > 0 && count < drinks.count
            }
    }

    func results(for request: Request, model: MenuScreen.Model) -> SearchResults {
        cache.withLock { cache in
            if let hit = cache.first(where: { $0.0 == request }) { return hit.1 }
            var found: SearchResults
            if !request.query.isEmpty {
                let result = L10n.$override.withValue(request.language) {
                    VolumeUnit.$override.withValue(request.ounces ? .ounces : .millilitres) {
                        model.search(request.query, candidates: request.availability == .all ? nil : cabinetDrinks)
                    }
                }
                let drinks = result.drinks.filter { request.filter?.includes($0, catalog: model.catalog) ?? true }
                let ids = Set(drinks.map(\.id))
                found = SearchResults(drinks: drinks, hints: result.hints.filter { ids.contains($0.key) })
            } else if request.availability != .all {
                found = SearchResults(drinks: cabinetDrinks.filter { request.filter?.includes($0, catalog: model.catalog) ?? true })
            } else if let filter = request.filter {
                found = SearchResults(drinks: groups[filter] ?? [])
            } else if request.scope != .all {
                found = SearchResults(drinks: model.drinks)
            } else {
                found = SearchResults(drinks: [])
            }
            if request.availability != .all {
                let drinks = found.drinks.filter(request.availability.includes)
                let ids = Set(drinks.map(\.id))
                found = SearchResults(drinks: drinks, hints: found.hints.filter { ids.contains($0.key) })
            }
            if request.scope != .all {
                found.drinks = found.drinks.filter(request.scope.includes)
                let ids = Set(found.drinks.map(\.id))
                found.hints = found.hints.filter { ids.contains($0.key) }
            }
            if cache.count == 24 { cache.removeFirst() }
            cache.append((request, found))
            return found
        }
    }
}

/// Search history stores only completed queries, in recency order, in the app's local preferences.
enum RecentDrinkSearches {
    static func read(_ json: String) -> [String] {
        guard let data = json.data(using: .utf8), let words = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return Array(words.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.prefix(6))
    }

    static func recording(_ query: String, in json: String) -> String {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, query.count <= 120 else { return json }
        let key = L10n.searchKey(query)
        let words = [query] + read(json).filter { L10n.searchKey($0) != key }
        guard let data = try? JSONEncoder().encode(Array(words.prefix(6))) else { return json }
        return String(decoding: data, as: UTF8.self)
    }
}
