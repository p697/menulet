import Catalog
import Testing
@testable import Engine

/// Two typical American home bars against the bundled catalog: what they make, what they must, and what they must not.
/// Guards the matcher (hierarchy, "gives you", substitutes) and the catalogue data together.
@Suite struct HomeBarTests {
    let catalog = Catalog.shared

    /// About two dozen things a starter bar has: the main spirits, a couple of modifiers, fresh citrus, mixers.
    static let starter: Set<IngredientID> = [
        "gin", "vodka", "white_rum", "bourbon", "tequila", "triple_sec", "sweet_vermouth", "dry_vermouth", "angostura_bitters",
        "simple_syrup", "sugar", "lime", "lemon", "orange", "soda_water", "tonic_water", "cola", "ginger_beer", "cranberry_juice",
        "orange_juice", "pineapple_juice", "mint", "grenadine", "coffee_liqueur",
    ]

    /// About four dozen: the starter bar grown into a keen home bartender's, with amari, liqueurs, more bitters and syrups.
    static let enthusiast: Set<IngredientID> = starter.union([
        "rye_whiskey", "scotch", "dark_rum", "aged_rum", "mezcal", "cognac", "campari", "aperol", "amaretto", "irish_cream",
        "maraschino_liqueur", "elderflower_liqueur", "green_chartreuse", "orange_bitters", "peychauds_bitters", "absinthe",
        "honey_syrup", "agave_syrup", "orgeat", "ginger_ale", "grapefruit_juice", "prosecco", "egg", "cream",
    ])

    private func ready(_ owned: Set<IngredientID>) -> [DrinkSummary] { MenuBuilder(catalog: catalog).menu(for: Pantry(owned: owned)).ready }
    private func cocktails(_ drinks: [DrinkSummary]) -> Set<String> { Set(drinks.map(\.recipe.cocktailID)) }

    @Test func barsAreTheSizeTheyClaim() {
        #expect(Self.starter.count == 24)
        #expect(Self.enthusiast.count == 48)
        for id in Self.enthusiast { #expect(catalog[id] != nil, "\(id) is not in the catalog") }
    }

    @Test func starterBar() {
        let drinks = ready(Self.starter)
        let made = cocktails(drinks)
        // 52 when written; the floor leaves room for catalogue edits, not for a matcher that stops matching.
        #expect(made.count >= 48, "\(made.count): \(made.sorted())")
        for id in ["gin_tonic", "cuba_libre", "moscow_mule", "margarita", "daiquiri", "mojito", "old_fashioned", "dry_martini",
                   "whiskey_sour", "tom_collins", "screwdriver", "cape_codder", "tequila_sunrise", "black_russian", "gimlet"] {
            #expect(made.contains(id), "\(id)")
        }
        // Missing campari, espresso, cream, maraschino and violette, cream of coconut.
        for id in ["negroni", "espresso_martini", "white_russian", "aviation", "pina_colada"] {
            #expect(!made.contains(id), "\(id)")
        }
        // No rye, but bourbon stands in for it: a bourbon Manhattan, marked as a swap.
        #expect(drinks.first { $0.recipe.cocktailID == "manhattan" }?.usesSubstitute == true)
        // Fresh fruit gives its juice outright: no lemon juice on the shelf, yet a whiskey sour without any stand-in.
        #expect(drinks.first { $0.recipe.cocktailID == "whiskey_sour" }?.usesSubstitute == false)
    }

    @Test func enthusiastBar() {
        let made = cocktails(ready(Self.enthusiast))
        // 140 when written.
        #expect(made.count >= 125, "\(made.count): \(made.sorted())")
        #expect(made.isSuperset(of: cocktails(ready(Self.starter))), "more bottles never make fewer drinks")
        // Any bourbon makes the Amaretto Sour; a cask-strength bottle is the original's, not a category to confirm.
        for id in ["negroni", "boulevardier", "manhattan", "white_russian", "last_word", "sidecar", "sazerac", "spritz",
                   "whiskey_sour", "margarita", "mojito", "old_fashioned", "amaretto_sour"] {
            #expect(made.contains(id), "\(id)")
        }
        for id in ["espresso_martini", "aviation", "pina_colada"] {
            #expect(!made.contains(id), "\(id)")
        }
    }

    /// Without lemons the sours only stand in with lime; without either citrus they are gone.
    @Test func sourDrinksNeedCitrus() {
        let sours = ["whiskey_sour", "tom_collins", "sidecar", "pisco_sour", "bees_knees", "french_75"]
        let withLemon = ready(Self.enthusiast)
        let noLemon = ready(Self.enthusiast.subtracting(["lemon"]))
        for id in ["whiskey_sour", "tom_collins", "sidecar"] {
            #expect(withLemon.first { $0.recipe.cocktailID == id }?.usesSubstitute == false, "\(id) with lemons")
            let swapped = noLemon.first { $0.recipe.cocktailID == id }
            #expect(swapped == nil || swapped?.usesSubstitute == true, "\(id) without lemons")
        }
        let noCitrus = cocktails(ready(Self.enthusiast.subtracting(["lemon", "lime"])))
        for id in sours + ["daiquiri", "margarita", "gimlet", "mojito", "moscow_mule", "cuba_libre"] {
            #expect(!noCitrus.contains(id), "\(id) without citrus")
        }
        // Drinks without citrus are untouched.
        for id in ["old_fashioned", "negroni", "manhattan", "dry_martini"] { #expect(noCitrus.contains(id), "\(id)") }
    }

    /// One missing modifier takes exactly its drinks off the list.
    @Test func removingTheModifierRemovesItsDrinks() {
        let noVermouth = cocktails(ready(Self.enthusiast.subtracting(["sweet_vermouth"])))
        for id in ["negroni", "boulevardier", "manhattan", "americano"] { #expect(!noVermouth.contains(id), "\(id)") }
        let noBitters = cocktails(ready(Self.enthusiast.subtracting(["angostura_bitters"])))
        #expect(!noBitters.contains("old_fashioned"))
        #expect(noBitters.contains("negroni"))
    }
}
