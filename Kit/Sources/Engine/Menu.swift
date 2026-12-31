import Catalog
import Foundation

/// Everything a list row needs to know about a drink for the current pantry.
public struct DrinkSummary: Identifiable, Hashable, Sendable {
    public let recipe: Recipe
    public let strength: Strength
    /// Ingredients still needed (empty when the drink can be made).
    public let missing: [Ingredient]
    public let usesSubstitute: Bool
    public let needsConfirmation: [Ingredient]
    /// Made with what is there, it would not be the colour it is painted in.
    public let losesColour: Bool
    public var neededCount: Int { missing.count + needsConfirmation.count }

    public var id: String { recipe.id }
    public var canMake: Bool { missing.isEmpty && needsConfirmation.isEmpty }

    public init(recipe: Recipe, strength: Strength, missing: [Ingredient], usesSubstitute: Bool, needsConfirmation: [Ingredient] = [],
                losesColour: Bool = false) {
        self.losesColour = losesColour
        self.recipe = recipe
        self.strength = strength
        self.missing = missing
        self.usesSubstitute = usesSubstitute
        self.needsConfirmation = needsConfirmation
    }
}

/// Builds the user's personal menu from the catalog and their pantry.
public struct MenuBuilder: Sendable {
    public let catalog: Catalog
    private let matcher: Matcher
    private let estimator: StrengthEstimator

    public init(catalog: Catalog) {
        self.catalog = catalog
        matcher = Matcher(catalog: catalog)
        estimator = StrengthEstimator(catalog: catalog)
    }

    public struct Menu: Sendable {
        /// Makeable now. The first one is tonight's pick, which rotates daily.
        public var ready: [DrinkSummary]
        /// The palette keeps personal variants separate from the makeable house edition.
        public var colourReady: [DrinkSummary]
        /// Missing exactly one ingredient.
        public var almost: [DrinkSummary]
        /// The main menu: every drink, less the alcohol-free ones unless they were asked for.
        public var all: [DrinkSummary]
        /// Alcohol-free drinks kept off the main menu: still found by search and opened by id.
        public var nonAlcoholic: [DrinkSummary]

        public init(ready: [DrinkSummary], almost: [DrinkSummary], all: [DrinkSummary], nonAlcoholic: [DrinkSummary] = []) {
            self.ready = ready
            colourReady = ready
            self.almost = almost
            self.all = all
            self.nonAlcoholic = nonAlcoholic
        }
    }

    /// `includesNonAlcoholic` puts alcohol-free drinks on the main menu and in `ready`/`almost` like any other;
    /// by default they are listed only in `nonAlcoholic`.
    public func menu(for pantry: Pantry, on date: Date = .now, preferred: [String: String] = [:],
                     includesNonAlcoholic: Bool = false) -> Menu {
        let index = matcher.index(for: pantry)
        // A drink's editorial default decides whether it is alcohol-free, so a personal version follows its drink.
        let drinks = catalog.drinks
        let listed = includesNonAlcoholic ? drinks : drinks.filter { !$0.isNonAlcoholic }
        let offMenu = includesNonAlcoholic ? [] : drinks.filter(\.isNonAlcoholic)
        func preferredRecipe(_ drink: Recipe) -> Recipe {
            guard let selected = preferred[drink.cocktailID].flatMap(catalog.recipe),
                  selected.cocktailID == drink.cocktailID else { return drink }
            return selected
        }
        var all: [DrinkSummary] = []
        all.reserveCapacity(listed.count)
        var paintings: [DrinkSummary] = []
        let tonight = listed.map { drink in
            var versions = catalog.versions(of: drink.cocktailID).map { summary(for: $0, index: index) }
            // Both menu and cabinet use the same matches. Pick the listed version before ranking
            // by availability, so even duplicate IDs keep the catalog's first match.
            let listedID = preferredRecipe(drink).id
            all.append(versions.first { $0.id == listedID }!)
            versions.sort {
                if $0.neededCount != $1.neededCount { return $0.neededCount < $1.neededCount }
                if $0.usesSubstitute != $1.usesSubstitute { return !$0.usesSubstitute }
                let desired = preferred[drink.cocktailID] ?? drink.id
                if ($0.id == desired) != ($1.id == desired) { return $0.id == desired }
                return $0.id < $1.id
            }
            if let house = versions.first(where: { !$0.recipe.isPersonal && $0.canMake }) { paintings.append(house) }
            paintings.append(contentsOf: versions.filter { $0.recipe.isPersonal && $0.canMake })
            return versions.first!
        }
        let ready = Self.featuring(tonight.filter(\.canMake).sorted(by: Self.readyOrder), on: date)
        let almost = tonight.filter { $0.missing.count == 1 && $0.needsConfirmation.isEmpty }.sorted(by: Self.readyOrder)
        let hiddenDrinks = offMenu.map { summary(for: preferredRecipe($0), index: index) }
        var menu = Menu(ready: ready, almost: almost, all: all, nonAlcoholic: hiddenDrinks)
        // Private non-alcoholic drinks also have their own drop when the house alcohol-free index is hidden.
        if !includesNonAlcoholic {
            let hidden = Set(offMenu.map(\.cocktailID))
            for recipe in catalog.recipes where recipe.isPersonal && hidden.contains(recipe.cocktailID) {
                let item = summary(for: recipe, index: index)
                if item.canMake { paintings.append(item) }
            }
        }
        menu.colourReady = paintings.sorted(by: Self.readyOrder)
        return menu
    }

    public func summary(for recipe: Recipe, pantry: Pantry) -> DrinkSummary {
        summary(for: recipe, index: matcher.index(for: pantry))
    }

    func summary(for recipe: Recipe, index: PantryIndex) -> DrinkSummary {
        let match = matcher.match(recipe, index: index)
        return DrinkSummary(
            recipe: recipe,
            strength: estimator.estimate(recipe),
            missing: match.lines.filter { $0.status == .missing }.compactMap { catalog[$0.item.ingredient] },
            usesSubstitute: match.usesSubstitute,
            needsConfirmation: match.lines.filter { $0.status.needsConfirmation }.compactMap { catalog[$0.item.ingredient] },
            losesColour: match.losesColour(in: catalog)
        )
    }

    /// Moves the day's pick to the front. The pick rotates daily through the list in its natural order,
    /// so the widget can work out tomorrow's pick from the same ordering.
    public static func featuring<T>(_ ordered: [T], on date: Date) -> [T] {
        guard ordered.count > 1 else { return ordered }
        var list = ordered
        let pick = list.remove(at: dayNumber(of: date) % list.count)
        list.insert(pick, at: 0)
        return list
    }

    public static func dayNumber(of date: Date) -> Int {
        Calendar(identifier: .gregorian).ordinality(of: .day, in: .era, for: date) ?? 0
    }

    /// The natural order of makeable drinks, before today's pick is moved to the front.
    public static func naturalOrder(_ ready: [DrinkSummary]) -> [DrinkSummary] { ready.sorted(by: readyOrder) }

    /// Exact matches before substitutes, then `familiarFirst`.
    static func readyOrder(_ a: DrinkSummary, _ b: DrinkSummary) -> Bool {
        if a.usesSubstitute != b.usesSubstitute { return !a.usesSubstitute }
        return familiarFirst(a.recipe, b.recipe)
    }

    /// The drinks people order by name first, best known first (`Catalog.famous`), then easier drinks, then by id for
    /// stability: a list a newcomer reads starts with a Margarita or a Mojito rather than whatever sorts first.
    public static func familiarFirst(_ a: Recipe, _ b: Recipe) -> Bool {
        let (fa, fb) = (Catalog.famousRank(of: a.cocktailID) ?? .max, Catalog.famousRank(of: b.cocktailID) ?? .max)
        if fa != fb { return fa < fb }
        if a.difficulty != b.difficulty { return a.difficulty < b.difficulty }
        return a.id < b.id
    }
}
