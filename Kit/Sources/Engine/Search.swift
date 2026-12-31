import Catalog
import struct Foundation.Locale
import Synchronization

/// Finds drinks by name, ingredient, tagline or flavour.
///
/// A query that names a drink or an ingredient as it is ("尼格罗尼", "Gin & Tonic", "lime juice") is one word, found and
/// ranked as one word always has been. Anything else is split at spaces and listing marks ("金酒 青柠", "gin, lime",
/// "rum + cola"), even when a tagline happens to read the same, and words that only join the others ("gin and lime",
/// "金酒 和 青柠") are dropped. Drinks must match every word, in one of their versions, and rank by the words' scores
/// added up. A word that matches nothing, written without spaces ("金酒青柠", "伏特加蔓越莓", "金酒加青柠"), is cut where
/// ingredient names, or the start of one, meet.
///
/// What the catalog is searched by is read once per language, on the first search: keep one `RecipeSearch` for as long
/// as its catalog stays the same.
public struct RecipeSearch: Sendable {
    public let catalog: Catalog
    private let index = Index()

    public init(catalog: Catalog) { self.catalog = catalog }

    /// What a query found, and the words it was read as.
    public struct Found: Sendable {
        public let recipes: [Recipe]
        /// Search keys (`L10n.searchKey`), one per word.
        public let terms: [String]
        fileprivate var catalog: Catalog?
        fileprivate var ingredients: [IngredientID: [String]] = [:]

        /// Whether `term` names the ingredient at some level of its lineage, as the search read it.
        public func mentions(_ ingredient: IngredientID, _ term: String) -> Bool {
            guard let catalog else { return false }
            return catalog.lineage(of: ingredient).contains { level in ingredients[level]?.contains { $0.contains(term) } ?? false }
        }
    }

    public func search(_ query: String, in recipes: [Recipe]) -> Found {
        var phrase = L10n.searchKey(query)
        guard !phrase.isEmpty else { return Found(recipes: recipes, terms: []) }
        // A pinyin keyboard sets letters it can't read yet apart ("q q z z"). As words, one letter each would be in any drink.
        let letters = phrase.split(whereSeparator: \.isWhitespace)
        if letters.count > 1, letters.allSatisfy({ $0.count == 1 && $0.first?.isASCII == true && $0.first?.isLetter == true }) { phrase = letters.joined() }
        let reading = index.reading(of: catalog)
        // Each drink as the text its versions can be found by.
        let drinks = recipes.map { recipe in (recipe, reading.versions(of: recipe, in: catalog)) }
        func matches(_ term: String, scoring minimum: Int = 1) -> Bool {
            drinks.contains { $0.1.contains { Self.score(term, $0) >= minimum } }
        }
        func ranked(_ terms: [String]) -> Found {
            let ranked = drinks.compactMap { recipe, versions -> (recipe: Recipe, score: Int)? in
                versions.compactMap { Self.total(terms, $0) }.max().map { (recipe, $0) }
            }
            return Found(recipes: ranked.sorted { $0.score > $1.score }.map(\.recipe), terms: terms, catalog: catalog,
                         ingredients: reading.ingredients)
        }
        // A single word already has its final ranking unless it missed and can be split.
        // Keep hits in taglines and flavours too, before trying a compound like 金酒青柠.
        if !phrase.contains(where: Self.separates) {
            let whole = ranked([phrase])
            guard whole.recipes.isEmpty, let parts = Self.segment(phrase, into: reading.words), parts.count > 1 else { return whole }
            var seen = Set<String>()
            return ranked(parts.filter { seen.insert($0).inserted })
        }
        // A taste can be more than one word ("sans alcool"), and is still one thing.
        if matches(phrase, scoring: Self.ingredientScore) || drinks.contains(where: { $0.1.contains { $0.flavors.contains(phrase) } }) {
            return ranked([phrase])
        }
        let words = phrase.split(whereSeparator: Self.separates).map(String.init)
        let listed = words.filter { !Self.joiners.contains($0) }
        var seen = Set<String>()
        let terms = (listed.isEmpty ? words : listed).flatMap { word in
            guard !matches(word), let words = Self.segment(word, into: reading.words), words.count > 1 else { return [word] }
            return words
        }
        .filter { seen.insert($0).inserted }
        guard !terms.isEmpty else { return Found(recipes: [], terms: []) }
        return ranked(terms)
    }

    /// Whether `query`, whole, is (part of) what one of `recipes` or an ingredient in it is called ("Gingembre frais"):
    /// a query `search` reads as one word.
    public func names(_ query: String, among recipes: [Recipe]) -> Bool {
        let phrase = L10n.searchKey(query)
        guard !phrase.isEmpty else { return false }
        let reading = index.reading(of: catalog)
        return recipes.contains { reading.versions(of: $0, in: catalog).contains { Self.score(phrase, $0) >= Self.ingredientScore } }
    }

    /// Between words: spaces and the marks people list ingredients with. Full-width forms are folded by `searchKey`.
    public static func separates(_ character: Character) -> Bool { character.isWhitespace || ",、+/&".contains(character) }

    /// Words that join the ones listed, as search keys. "or" is not one: "gin or vodka" would turn into both.
    static let joiners: Set<String> = ["and", "with", "plus", "n", "和", "加", "配", "跟", "与", "與", "及"]
    /// The same between two names written together ("金酒加青柠"); a name's own ("伏特加") is read first.
    private static let joiningCharacters: Set<Character> = ["和", "加", "配", "跟", "与", "與", "及"]

    private static let ingredientScore = 20

    /// Name 100 exactly or 50 in part, an ingredient (at any level of its lineage) 20, the tagline 10, a flavour 10.
    static func score(_ term: String, _ fields: Fields) -> Int {
        if fields.names.contains(term) { return 100 }
        if fields.names.contains(where: { $0.contains(term) }) { return 50 }
        if fields.ingredients.contains(where: { $0.contains(term) }) { return ingredientScore }
        if fields.tagline.contains(term) { return 10 }
        if fields.flavors.contains(term) { return 10 }
        return 0
    }

    /// The words' scores added up, or nil as soon as one of them isn't found.
    static func total(_ terms: [String], _ fields: Fields) -> Int? {
        var total = 0
        for term in terms {
            let score = score(term, fields)
            guard score > 0 else { return nil }
            total += score
        }
        return total
    }

    /// "金酒青柠" → ["金酒", "青柠"]: the text cut into known words, longest first, stepping over a joining character
    /// between two of them ("金酒加青柠"). Nil when some of it is not a word, and when every piece is a single character
    /// ("橙水"), which says too little to be read as a list.
    static func segment(_ text: String, into words: Set<String>) -> [String]? {
        let characters = Array(text)
        let longest = words.map(\.count).max() ?? 0
        var dead = Set<Int>()
        func cut(from start: Int) -> [String]? {
            if start == characters.count { return [] }
            if dead.contains(start) { return nil }
            for length in stride(from: min(longest, characters.count - start), through: 1, by: -1) {
                let word = String(characters[start..<start + length])
                if words.contains(word), let rest = cut(from: start + length) { return [word] + rest }
            }
            if start > 0, joiningCharacters.contains(characters[start]), let rest = cut(from: start + 1), !rest.isEmpty { return rest }
            dead.insert(start)
            return nil
        }
        guard let words = cut(from: 0), words.contains(where: { $0.count > 1 }) else { return nil }
        return words
    }

    /// A recipe's searchable text, as search keys.
    struct Fields: Sendable {
        /// Its name in the app's language and the source language, its English name and aliases.
        let names: [String]
        /// Every name and alias along each ingredient's lineage.
        let ingredients: [String]
        let tagline: String
        let flavors: [String]
    }

    /// The catalog as one language searches it (taglines carry amounts, so the unit counts too).
    struct Reading: Sendable {
        let language: String
        let ounces: Bool
        /// Every name and alias of each ingredient.
        let ingredients: [IngredientID: [String]]
        /// Each drink's versions, by `cocktailID`.
        let drinks: [String: [Fields]]
        /// What words written together are cut into: ingredient names and aliases, and the start of any written in
        /// characters ("蔓越莓" of "蔓越莓汁", "汤力" of "汤力水").
        let words: Set<String>

        init(catalog: Catalog, language: String, ounces: Bool) {
            self.language = language
            self.ounces = ounces
            let locale = L10n.locale
            let flavors = Dictionary(uniqueKeysWithValues: Flavor.allCases.map { ($0, L10n.searchKey($0.name, locale: locale)) })
            let ingredients = catalog.ingredients.mapValues { ingredient in
                var seen = Set<String>()
                return ingredient.searchNames.map { L10n.searchKey($0, locale: locale) }.filter { seen.insert($0).inserted }
            }
            self.ingredients = ingredients
            var words = Set<String>()
            for name in ingredients.values.joined() where !name.isEmpty {
                words.insert(name)
                guard name.count > 2, !name.contains(where: { $0.isASCII && $0.isLetter }) else { continue }
                var start = name.index(name.startIndex, offsetBy: 2)
                while start < name.endIndex {
                    words.insert(String(name[..<start]))
                    start = name.index(after: start)
                }
            }
            self.words = words
            drinks = Dictionary(grouping: catalog.recipes, by: \.cocktailID).mapValues { versions in
                versions.map { Self.fields(of: $0, ingredients: ingredients, in: catalog, locale: locale, flavors: flavors) }
            }
        }

        /// A drink's versions as found: the catalog's, or a recipe the catalog doesn't hold read the same way.
        func versions(of recipe: Recipe, in catalog: Catalog) -> [Fields] {
            drinks[recipe.cocktailID] ?? [Self.fields(of: recipe, ingredients: ingredients, in: catalog)]
        }

        private static func fields(of recipe: Recipe, ingredients: [IngredientID: [String]], in catalog: Catalog,
                                   locale: Locale = L10n.locale, flavors: [Flavor: String] = [:]) -> Fields {
            Fields(names: ([recipe.name, recipe.canonicalName, recipe.nameEn] + recipe.aliases).map { L10n.searchKey($0, locale: locale) },
                   ingredients: recipe.items.flatMap { catalog.lineage(of: $0.ingredient) }.flatMap { ingredients[$0] ?? [] },
                   tagline: L10n.searchKey(recipe.tagline, locale: locale),
                   flavors: recipe.flavors.map { flavors[$0] ?? L10n.searchKey($0.name, locale: locale) }
                       + (recipe.isNonAlcoholic ? ["无酒精", "没有酒精", L10n.tr("无酒精"), "mocktail"].map { L10n.searchKey($0, locale: locale) } : []))
        }
    }

    /// The reading, made on the first search and again when the language or the unit changes.
    final class Index: Sendable {
        private let current = Mutex<Reading?>(nil)

        func reading(of catalog: Catalog) -> Reading {
            let language = L10n.language, ounces = VolumeUnit.showsOunces
            return current.withLock { current in
                if let current, current.language == language, current.ounces == ounces { return current }
                // Read in one language and unit throughout, worked out once rather than for every string.
                let reading = L10n.$override.withValue(language) {
                    VolumeUnit.$override.withValue(ounces ? .ounces : .millilitres) { Reading(catalog: catalog, language: language, ounces: ounces) }
                }
                current = reading
                return reading
            }
        }
    }
}
