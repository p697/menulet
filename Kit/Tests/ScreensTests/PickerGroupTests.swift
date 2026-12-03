import Catalog
import Engine
import Testing
@testable import Screens

@Suite struct PickerGroupTests {
    /// Every curated shelf in the picker must point at real catalog ingredients, or it silently disappears.
    @Test func defaultGroupsOfferEveryCuratedIngredient() throws {
        let catalog = try Catalog.bundled()
        let offered = [true, false].map { PickerGroup.defaultGroups(catalog: catalog, eastAsia: $0).flatMap(\.items).count }.reduce(0, +)
        let curated = PickerGroup.curatedIDs.count
        #expect(offered == curated, "Missing from catalog: \(PickerGroup.curatedIDs.filter { catalog[$0] == nil })")
    }

    /// Outside East Asia the shelves are an American home bar's: no baijiu or corner-store row, and the bottles its
    /// classics call for.
    @Test func shelvesFollowTheMarket() throws {
        let catalog = try Catalog.bundled()
        let ids = { (eastAsia: Bool) in Set(PickerGroup.defaultGroups(catalog: catalog, eastAsia: eastAsia).flatMap(\.items).map(\.id)) }
        let american = ids(false), eastAsian = ids(true)
        #expect(american.isDisjoint(with: ["baijiu", "umeshu", "white_peach", "vitamin_c_drink", "jasmine_tea", "yakult"]))
        #expect(american.isSuperset(of: ["rye_whiskey", "mezcal", "prosecco", "orange_bitters", "maraschino_liqueur", "agave_syrup", "egg",
                                         "cocktail_cherry", "lime", "lemon"]))
        #expect(eastAsian.isSuperset(of: ["baijiu", "umeshu", "vitamin_c_drink", "lime_juice"]))
    }
}

@Suite struct PickerPresetTests {
    /// Every set's drinks and ingredients are in the catalog, and each set, circled on its own, makes its drinks.
    @Test func everySetMakesItsDrinks() throws {
        let catalog = try Catalog.bundled()
        for (showcase, items) in PickerPreset.curated {
            #expect(items.allSatisfy { catalog[$0] != nil }, "Missing: \(items.filter { catalog[$0] == nil })")
            #expect(showcase.count == 1 && showcase.allSatisfy { catalog.recipe($0) != nil }, "\(showcase)")
            #expect((2...3).contains(items.count), "Quick start must not imply a fully stocked bar")
            let matcher = Matcher(catalog: catalog)
            let index = matcher.index(for: Pantry(owned: Set(items)))
            for id in showcase {
                #expect(catalog.recipe(id).map { matcher.match($0, index: index).canMake } == true, "\(id) from \(items)")
            }
        }
    }
}

@Suite struct PastedListTests {
    @Test func pastedTextSplitsIntoItems() {
        #expect(PastedList.lines(in: "gin, vodka\ncampari、lime; mint\n\n | soda") == ["gin", "vodka", "campari", "lime", "mint", "soda"])
        #expect(PastedList.lines(in: "  Campari  ") == ["Campari"])
    }
}
