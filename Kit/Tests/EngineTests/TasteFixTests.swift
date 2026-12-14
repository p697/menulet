import Catalog
import Testing
@testable import Engine

@Suite struct TasteFixTests {
    let catalog = Catalog.shared

    private func fixes(_ id: String, _ vessel: TasteFix.Vessel) -> [TasteFix.Verdict: TasteFix.Remedy?] {
        let list = TasteFix.fixes(for: catalog.recipe(id)!, catalog: catalog, vessel: vessel)
        return Dictionary(uniqueKeysWithValues: list.map { ($0.verdict, $0.remedy) })
    }

    @Test func aSourIsSweetenedSouredOrShakenLonger() {
        let daiquiri = fixes("daiquiri", .shaker)
        // A quarter of its 15 ml syrup is under a teaspoon: a teaspoon it is.
        #expect(daiquiri[.tooSour] == .add("simple_syrup", perGlass: 5))
        #expect(daiquiri[.tooSweet] == .add("lime_juice", perGlass: 5))
        #expect(daiquiri[.tooStrong] == .mixLonger(seconds: 5))
        #expect(daiquiri[.justRight] == .some(nil))
        #expect(TasteFix.fixes(for: catalog.recipe("daiquiri")!, catalog: catalog, vessel: .shaker).map(\.verdict)
            == [.tooSour, .tooSweet, .tooStrong, .justRight])
    }

    @Test func aQuarterMoreOfItsOwnSweetenerToTheNearestHalfBarSpoon() {
        var recipe = catalog.recipe("daiquiri")!
        recipe.items = [RecipeItem("white_rum", Amount(60, .ml)), RecipeItem("lime_juice", Amount(30, .ml)), RecipeItem("honey_syrup", Amount(30, .ml))]
        let sour = TasteFix.fixes(for: recipe, catalog: catalog, vessel: .shaker).first { $0.verdict == .tooSour }
        #expect(sour?.remedy == .add("honey_syrup", perGlass: 7.5))
    }

    @Test func aLiqueurSweetenedSourGetsPlainSyrup() {
        #expect(fixes("margarita", .shaker)[.tooSour] == .add("simple_syrup", perGlass: 5))
    }

    @Test func aHighballIsLengthenedWithItsOwnMixer() {
        #expect(fixes("gin_tonic", .glass) == [.tooStrong: .add("tonic_water", perGlass: 30), .justRight: nil])
        #expect(fixes("mojito", .glass)[.tooStrong] == .add("soda_water", perGlass: 30))
        #expect(fixes("moscow_mule", .glass)[.tooStrong] == .add("ginger_beer", perGlass: 30))
        #expect(fixes("screwdriver", .glass)[.tooStrong] == .add("orange_juice", perGlass: 30))
    }

    @Test func aStirredDrinkOnlyStirsLonger() {
        #expect(fixes("manhattan", .mixingGlass) == [.tooStrong: .mixLonger(seconds: 10), .justRight: nil])
        // Built over ice with nothing to lengthen it.
        #expect(fixes("old_fashioned", .glass) == [.tooStrong: .mixLonger(seconds: 10), .justRight: nil])
    }

    @Test func neverAddsAlcohol() {
        for recipe in catalog.recipes {
            for vessel in [TasteFix.Vessel.shaker, .mixingGlass, .glass] {
                for case .add(let id, _)? in TasteFix.fixes(for: recipe, catalog: catalog, vessel: vessel).map(\.remedy) {
                    let kind = catalog[id]?.kind
                    #expect(kind != .spirit && kind != .liqueur && kind != .wine && kind != .bitters, "\(recipe.id) adds \(id)")
                }
            }
        }
    }

    @Test func drinksNotTastedOnTheWay() {
        // Egg white, layered, blended, hot, a shot.
        for id in ["whiskey_sour", "b52", "pina_colada", "irish_coffee"] where catalog.recipe(id) != nil {
            #expect(TasteFix.fixes(for: catalog.recipe(id)!, catalog: catalog, vessel: .shaker).isEmpty, "\(id)")
        }
        #expect(catalog.recipes.contains { $0.glass == .shot })
        for recipe in catalog.recipes where recipe.glass == .shot {
            #expect(TasteFix.fixes(for: recipe, catalog: catalog, vessel: .glass).isEmpty, "\(recipe.id)")
        }
    }

    @Test func alcoholFreeDrinksAreNeverTooStrong() {
        for recipe in catalog.recipes where recipe.isNonAlcoholic {
            #expect(!TasteFix.fixes(for: recipe, catalog: catalog, vessel: .glass).contains { $0.verdict == .tooStrong }, "\(recipe.id)")
        }
    }

    @Test func whatWentInIsAddedToItsLine() {
        let recipe = catalog.recipe("margarita")!
        let snapshot = RecipeSnapshot(recipe: recipe, servings: 2, brands: ["tequila": "Test"])
        let tasted = snapshot.tasted([.add("lime_juice", perGlass: 5), .mixLonger(seconds: 5), .add("simple_syrup", perGlass: 5)], catalog: catalog)
        #expect(tasted.recipe.items.first { $0.ingredient == "lime_juice" }?.amount == Amount(20, .ml))
        #expect(tasted.recipe.items.last == RecipeItem("simple_syrup", Amount(5, .ml)))
        #expect(tasted.ingredients.contains { $0.id == "simple_syrup" })
        #expect(tasted.servings == 2 && tasted.brands == ["tequila": "Test"])
        #expect(tasted.recipe.versionName.hasSuffix(L10n.tr(" · 本次调整")))
        // Tasted twice, still said once.
        #expect(tasted.tasted([.add("lime_juice", perGlass: 5)], catalog: catalog).recipe.versionName == tasted.recipe.versionName)
        #expect(snapshot.tasted([.mixLonger(seconds: 5)], catalog: catalog) == snapshot)
    }

    @Test func aTopUpTakesMoreOfItsMixer() {
        let snapshot = RecipeSnapshot(recipe: catalog.recipe("gin_tonic")!)
        let tasted = snapshot.tasted([.add("tonic_water", perGlass: 30)], catalog: catalog)
        #expect(tasted.recipe.items.first { $0.ingredient == "tonic_water" }?.amount == Amount(150, .topUp))
    }

    @Test func repeatedWaterForTheSyrupAndTheGlassKeepTheirOwnMeasures() throws {
        let base = try #require(catalog.recipe("agua_de_jamaica"))
        #expect(base.items.filter { $0.ingredient == "water" }.count == 2)
        #expect(TasteFix.changes(from: base.items, to: base.items).isEmpty)
        let poured = base.afterTasting([.add("lime_juice", perGlass: 5)])
        let changes = TasteFix.changes(from: base.items, to: poured.items)
        #expect(changes.map(\.ingredient) == ["lime_juice"])
        #expect(changes.first?.to == Amount(6.5, .ml))
    }

    @Test func changesListOnlyWhatMoved() {
        let base = catalog.recipe("daiquiri")!.items
        let made = RecipeSnapshot(recipe: catalog.recipe("daiquiri")!)
            .tasted([.add("simple_syrup", perGlass: 5), .add("agave_syrup", perGlass: 5)], catalog: catalog).recipe.items
        let changes = TasteFix.changes(from: base, to: made)
        #expect(changes.map(\.ingredient) == ["simple_syrup", "agave_syrup"])
        #expect(changes[0].from == Amount(15, .ml) && changes[0].to == Amount(20, .ml))
        #expect(changes[1].from == nil && changes[1].to == Amount(5, .ml))
    }
}
