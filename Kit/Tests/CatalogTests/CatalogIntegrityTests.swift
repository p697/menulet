import Foundation
import Testing
@testable import Catalog

/// Guards the hand-authored JSON: every reference resolves and every field is in range.
@Suite struct CatalogIntegrityTests {
    let catalog: Catalog

    init() throws { catalog = try Catalog.bundled() }

    @Test func loadsSomething() {
        #expect(!catalog.ingredients.isEmpty)
        #expect(!catalog.recipes.isEmpty)
    }

    @Test func recipeIDsAreUnique() {
        let ids = catalog.recipes.map(\.id)
        let duplicates = Dictionary(grouping: ids, by: { $0 }).filter { $1.count > 1 }.keys.sorted()
        #expect(duplicates.isEmpty, "Duplicate recipe ids: \(duplicates)")
    }

    @Test func recipeNamesAreUnique() {
        let names = catalog.drinks.map(\.name)
        let duplicates = Dictionary(grouping: names, by: { $0 }).filter { $1.count > 1 }.keys.sorted()
        #expect(duplicates.isEmpty, "Duplicate recipe names: \(duplicates)")
    }

    @Test func ingredientReferencesResolve() {
        var problems: [String] = []
        for ingredient in catalog.ingredients.values {
            if let parent = ingredient.parent, catalog[parent] == nil { problems.append("\(ingredient.id).parent → \(parent)") }
            for sub in ingredient.substitutes where catalog[sub.id] == nil { problems.append("\(ingredient.id).substitute → \(sub.id)") }
            if catalog.lineage(of: ingredient.id).count > 4 { problems.append("\(ingredient.id) lineage too deep or cyclic") }
        }
        for product in catalog.products where catalog[product.ingredient] == nil {
            problems.append("product \(product.id) → \(product.ingredient)")
        }
        for recipe in catalog.recipes {
            for item in recipe.items where catalog[item.ingredient] == nil && item.ingredient != "water" && item.ingredient != "ice" {
                problems.append("recipe \(recipe.id) → \(item.ingredient)")
            }
            if let base = recipe.base, catalog[base] == nil { problems.append("recipe \(recipe.id).base → \(base)") }
        }
        #expect(problems.isEmpty, "Unresolved references:\n\(problems.sorted().joined(separator: "\n"))")
    }

    @Test func recipesAreWellFormed() {
        var problems: [String] = []
        for recipe in catalog.recipes {
            if recipe.items.isEmpty { problems.append("\(recipe.id): no items") }
            if recipe.steps.isEmpty { problems.append("\(recipe.id): no steps") }
            if recipe.flavors.isEmpty { problems.append("\(recipe.id): no flavors") }
            if !(1...3).contains(recipe.difficulty) { problems.append("\(recipe.id): difficulty") }
            if recipe.look.colors.isEmpty || !recipe.look.colors.allSatisfy(Self.isHex) { problems.append("\(recipe.id): look colors") }
            if !(0.2...1).contains(recipe.look.fill) || !(0...1).contains(recipe.look.opacity) { problems.append("\(recipe.id): look range") }
            // The limit is for the Chinese as written; translations run longer.
            if L10n.$override.withValue("zh-Hans", operation: { recipe.tagline.count }) > 40 {
                problems.append("\(recipe.id): tagline longer than 40 chars")
            }
            for item in recipe.items where item.amount.value <= 0 { problems.append("\(recipe.id): non-positive amount") }
        }
        #expect(problems.isEmpty, "Malformed recipes:\n\(problems.joined(separator: "\n"))")
    }

    /// Only drinks marked alcohol-free may go without alcohol, and those use none at all: optional lines included,
    /// no bitters, no alcohol-based extracts. Every version of a drink agrees, since the menu decides per drink.
    @Test func alcoholFreeDrinksAreMarkedAndStrictlyAlcoholFree() {
        var problems: [String] = []
        for recipe in catalog.recipes {
            let alcoholic = recipe.items.map(\.ingredient).filter(catalog.containsAlcohol)
            if recipe.isNonAlcoholic && !alcoholic.isEmpty { problems.append("\(recipe.id): marked alcohol-free but uses \(alcoholic)") }
            if !recipe.isNonAlcoholic && alcoholic.isEmpty { problems.append("\(recipe.id): contains no alcohol") }
        }
        for drink in catalog.drinks where catalog.versions(of: drink.cocktailID).contains(where: { $0.isNonAlcoholic != drink.isNonAlcoholic }) {
            problems.append("\(drink.cocktailID): versions disagree on being alcohol-free")
        }
        #expect(problems.isEmpty, "Alcohol-free marking:\n\(problems.joined(separator: "\n"))")
    }

    @Test func ingredientsAreWellFormed() {
        var problems: [String] = []
        for ingredient in catalog.ingredients.values {
            if !Self.isHex(ingredient.color) { problems.append("\(ingredient.id): color") }
            if let abv = ingredient.abv, !(0...0.96).contains(abv) { problems.append("\(ingredient.id): abv") }
            if ingredient.name.isEmpty || ingredient.nameEn.isEmpty { problems.append("\(ingredient.id): names") }
        }
        #expect(problems.isEmpty, "Malformed ingredients:\n\(problems.sorted().joined(separator: "\n"))")
    }

    @Test func famousDrinksAreOnTheMenu() {
        let drinks = Set(catalog.drinks.map(\.id))
        #expect(Catalog.famous.count >= 30)
        #expect(Set(Catalog.famous).count == Catalog.famous.count, "Duplicate famous drinks")
        #expect(Catalog.famous.filter { !drinks.contains($0) }.isEmpty, "Not drinks: \(Catalog.famous.filter { !drinks.contains($0) })")
        #expect(Catalog.famousRank(of: "margarita") == 0)
        #expect(Catalog.famousRank(of: "industry_sour") == nil)
    }

    static func isHex(_ value: String) -> Bool {
        value.count == 7 && value.hasPrefix("#") && value.dropFirst().allSatisfy(\.isHexDigit)
    }
}
