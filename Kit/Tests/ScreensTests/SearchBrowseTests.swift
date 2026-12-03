import Catalog
import Engine
import Testing
@testable import Screens

struct SearchBrowseTests {
    let catalog = Catalog.shared

    private func model(includesNonAlcoholic: Bool = false, pantry: Pantry = Pantry()) -> MenuScreen.Model {
        let menu = MenuBuilder(catalog: catalog).menu(for: pantry, includesNonAlcoholic: includesNonAlcoholic)
        return MenuScreen.Model(drinks: menu.all, offMenu: menu.nonAlcoholic, catalog: catalog, cabinetMatches: menu.ready + menu.almost)
    }

    @Test func liquidColorsHaveStableBucketsIncludingPaleAndDarkDrinks() {
        #expect(SearchColor.of("#EEEEEA") == .pale)
        #expect(SearchColor.of("#E8D069") == .golden)
        #expect(SearchColor.of("#E69A46") == .orange)
        #expect(SearchColor.of("#BB3841") == .red)
        #expect(SearchColor.of("#D98DAB") == .pink)
        #expect(SearchColor.of("#90B887") == .green)
        #expect(SearchColor.of("#658EBB") == .blue)
        #expect(SearchColor.of("#A18BB8") == .blue)
        #expect(SearchColor.of("#70472F") == .amber)
        #expect(SearchColor.of("#151312") == .amber)
    }

    @Test func browseCountsAndResultsAgreeWithoutDuplicateLayers() {
        let model = model()
        for (filter, drinks) in model.searchBrowse.groups {
            let found = model.searchBrowse.results(for: .init(query: "", filter: filter), model: model)
            #expect(found.drinks == drinks)
            #expect(Set(drinks.map(\.id)).count == drinks.count)
            #expect(drinks.allSatisfy { !$0.recipe.isNonAlcoholic })
        }
        // Every displayed drink belongs to one strength and one base, but may have several colours.
        #expect(SearchStrength.allCases.reduce(0) { $0 + (model.searchBrowse.groups[.strength($1)]?.count ?? 0) } == model.drinks.count)
        #expect(DrinkFamily.allCases.reduce(0) { $0 + (model.searchBrowse.groups[.family($1)]?.count ?? 0) } == model.drinks.count)
        #expect(Set(SearchColor.allCases.flatMap { model.searchBrowse.groups[.color($0)] ?? [] }.map(\.id)) == Set(model.drinks.map(\.id)))
    }

    @Test func baseBrowsingIsExactWhileTextSearchStillFindsIngredients() {
        let model = model()
        let filter = SearchBrowseIndex.Request(query: "", filter: .family(.gin))
        let browsed = model.searchBrowse.results(for: filter, model: model).drinks
        #expect(!browsed.isEmpty)
        #expect(browsed.allSatisfy { DrinkFamily.of($0.recipe, in: catalog) == .gin })
        L10n.$override.withValue("en") {
            let text = model.searchBrowse.results(for: .init(query: "gin lime", filter: nil), model: model)
            #expect(text.drinks == model.search("gin lime").drinks)
            #expect(text.hints == model.search("gin lime").hints)
        }
    }

    @Test func menuPickerOffersOnlyFamiliesPresentInItsOwnMenu() {
        let full = model()
        #expect(full.searchBrowse.menuFilters == full.sections.map { .family($0.family) })
        let limited = MenuScreen.Model(drinks: full.drinks.filter {
            [.gin, .rum].contains(DrinkFamily.of($0.recipe, in: catalog))
        }, catalog: catalog)
        #expect(limited.searchBrowse.menuFilters == [.family(.gin), .family(.rum)])
        let query = SearchBrowseIndex.Request(query: "lime", filter: .family(.rum), language: "en")
        let found = limited.searchBrowse.results(for: query, model: limited)
        #expect(!found.drinks.isEmpty)
        #expect(found.drinks.allSatisfy { DrinkFamily.of($0.recipe, in: catalog) == .rum })
        #expect(found.drinks.map(\.id) == limited.searchBrowse.results(for: query, model: limited).drinks.map(\.id))
        #expect(limited.searchBrowse.results(for: .init(query: "lime", filter: nil, language: "en"), model: limited).drinks.count > found.drinks.count)
    }

    @Test func alcoholFreePickerOffersUsefulTastesAndKeepsExcludedDrinksOutOfSearch() {
        let drinks = model().offMenu.filter { $0.recipe.cocktailID != "shirley_temple" }
        let picker = MenuScreen.Model(drinks: drinks, catalog: catalog)
        #expect(picker.sections.count == 1)
        #expect(picker.searchBrowse.menuFilters.contains(.mood(.fizzy)))
        #expect(picker.searchBrowse.menuFilters.contains(.mood(.refreshing)))
        for filter in picker.searchBrowse.menuFilters {
            guard case .mood(let mood) = filter else { Issue.record("A single-family picker should offer tastes"); continue }
            #expect(mood != .gentle && mood != .strong)
            let found = picker.searchBrowse.results(for: .init(query: "", filter: filter), model: picker)
            #expect(!found.drinks.isEmpty && found.drinks.count < drinks.count)
            #expect(found.drinks.allSatisfy { $0.recipe.isNonAlcoholic && mood.matches($0.recipe, strength: $0.strength) })
        }
        let query = SearchBrowseIndex.Request(query: "lime", filter: .mood(.fizzy), language: "en")
        let found = picker.searchBrowse.results(for: query, model: picker)
        let searched = L10n.$override.withValue("en") { picker.search("lime") }
        #expect(!found.drinks.isEmpty)
        #expect(found.drinks == searched.drinks.filter { Mood.fizzy.matches($0.recipe, strength: $0.strength) })
        #expect(Set(found.hints.keys).isSubset(of: Set(found.drinks.map(\.id))))
        #expect(picker.searchBrowse.results(for: .init(query: "Shirley Temple", filter: nil, language: "en"), model: picker).drinks.isEmpty)
        #expect(picker.searchBrowse.results(for: .init(query: "Mojito", filter: nil, language: "en"), model: picker).drinks.allSatisfy { $0.recipe.isNonAlcoholic })
    }

    @Test func aPickerDoesNotOfferFiltersThatCannotNarrowItsList() throws {
        let drink = try #require(model().drinks.first)
        for drinks in [[DrinkSummary](), [drink]] {
            let picker = MenuScreen.Model(drinks: drinks, catalog: catalog)
            #expect(picker.searchBrowse.menuFilters.isEmpty)
        }
    }

    @Test func alcoholFreePreferenceAndTextSearchKeepTheirExistingBoundaries() {
        let hidden = model(), shown = model(includesNonAlcoholic: true)
        #expect(shown.searchBrowse.groups[.strength(.gentle), default: []].contains { $0.recipe.isNonAlcoholic })
        #expect(!hidden.searchBrowse.groups[.strength(.gentle), default: []].contains { $0.recipe.isNonAlcoholic })
        L10n.$override.withValue("en") {
            #expect(hidden.searchBrowse.results(for: .init(query: "Shirley Temple", filter: nil), model: hidden).drinks.contains { $0.recipe.isNonAlcoholic })
        }
    }

    @Test func cabinetFiltersSeparateExactSubstituteAndMissingIngredients() {
        let stocked = model(pantry: Pantry(owned: ["gin", "tonic_water", "bourbon", "sweet_vermouth", "angostura_bitters"]))
        func ids(_ availability: SearchAvailability) -> Set<String> {
            Set(stocked.searchBrowse.results(for: .init(query: "", filter: nil, availability: availability), model: stocked).drinks.map(\.id))
        }
        #expect(ids(.ready).contains("gin_tonic"))
        #expect(!ids(.substitute).contains("gin_tonic"))
        #expect(ids(.oneAway).contains("negroni"))
        #expect(!ids(.ready).contains("negroni"))
        #expect(ids(.ready).isDisjoint(with: ids(.substitute)))
        #expect(ids(.ready).isDisjoint(with: ids(.oneAway)))
        #expect(!ids(.substitute).isEmpty)
        let empty = model()
        #expect(empty.searchBrowse.results(for: .init(query: "", filter: nil, availability: .ready), model: empty).drinks.isEmpty)
    }

    @Test func wordsBrowseAndReadinessCombineWithoutDiscardingAnySelection() {
        let stocked = model(pantry: Pantry(owned: ["gin", "tonic_water", "lime"]))
        let request = SearchBrowseIndex.Request(query: "lime", filter: .family(.gin), availability: .ready, language: "en")
        let found = stocked.searchBrowse.results(for: request, model: stocked)
        #expect(found.drinks.contains { $0.id == "gin_tonic" })
        #expect(found.drinks.allSatisfy { $0.canMake && !$0.usesSubstitute && DrinkFamily.of($0.recipe, in: catalog) == .gin })
        #expect(!found.drinks.contains { $0.id == "cuba_libre" })
        let missing = stocked.searchBrowse.results(for: .init(query: "lime", filter: .family(.gin), availability: .oneAway, language: "en"), model: stocked)
        #expect(!missing.drinks.isEmpty)
        #expect(Set(found.drinks.map(\.id)).isDisjoint(with: missing.drinks.map(\.id)))
        // Opening a recipe and returning repeats the same request; the cache keeps the same selection and hints.
        let returned = stocked.searchBrowse.results(for: request, model: stocked)
        #expect(returned.drinks == found.drinks)
        #expect(returned.hints == found.hints)
    }

    @Test func readySearchUsesTheAvailableVersionWithoutChangingThePreferredRecipe() throws {
        let fruit = try #require(catalog.recipe("zombie_fruit"))
        let stocked = model(pantry: Pantry(owned: Set(fruit.items.map(\.ingredient))))
        let all = stocked.searchBrowse.results(for: .init(query: "Zombie", filter: nil, language: "en"), model: stocked)
        let ready = stocked.searchBrowse.results(for: .init(query: "Zombie", filter: nil, availability: .ready, language: "en"), model: stocked)
        #expect(all.drinks.contains { $0.id == "zombie" })
        #expect(ready.drinks.contains { $0.id == "zombie_fruit" })
        #expect(!ready.drinks.contains { $0.id == "zombie" })
        let filtered = stocked.searchBrowse.results(for: .init(query: "Zombie", filter: .family(.rum), availability: .ready, language: "en"), model: stocked)
        #expect(filtered.drinks.map(\.id) == ready.drinks.map(\.id))
    }

    @Test func oneUnconfirmedIngredientDoesNotMeanOnePurchaseAway() throws {
        let recipe = try #require(catalog.recipe("gin_tonic"))
        let gin = try #require(catalog["gin"])
        let uncertain = DrinkSummary(recipe: recipe, strength: StrengthEstimator(catalog: catalog).estimate(recipe),
                                     missing: [], usesSubstitute: false, needsConfirmation: [gin])
        #expect(!SearchAvailability.ready.includes(uncertain))
        #expect(!SearchAvailability.oneAway.includes(uncertain))
    }

    @Test func cacheTracksMenuLanguageAndUnits() {
        let empty = model()
        let stocked = model(pantry: Pantry(owned: ["gin", "tonic_water", "lime_juice"]))
        #expect(empty.searchBrowse.id != stocked.searchBrowse.id)
        let query = SearchBrowseIndex.Request(query: "gin tonic", filter: nil, language: "en", ounces: false)
        let old = empty.searchBrowse.results(for: query, model: empty).drinks
        let new = stocked.searchBrowse.results(for: query, model: stocked).drinks
        #expect(old.contains { $0.id == "gin_tonic" && !$0.canMake })
        #expect(new.contains { $0.id == "gin_tonic" && $0.canMake })
        let french = empty.searchBrowse.results(for: .init(query: "Frais", filter: nil, language: "fr-FR", ounces: false), model: empty)
        let english = empty.searchBrowse.results(for: .init(query: "Frais", filter: nil, language: "en", ounces: false), model: empty)
        #expect(french.drinks == empty.drinks.filter { Mood.refreshing.matches($0.recipe, strength: $0.strength) })
        #expect(english.drinks != french.drinks)
        for ounces in [false, true] {
            let units = SearchBrowseIndex.Request(query: "1 oz", filter: nil, language: "en", ounces: ounces)
            let expected = L10n.$override.withValue("en") {
                VolumeUnit.$override.withValue(ounces ? .ounces : .millilitres) { empty.search("1 oz") }
            }
            #expect(empty.searchBrowse.results(for: units, model: empty).drinks == expected.drinks)
        }
        // Eviction does not change an earlier query's answer.
        for number in 0..<30 { _ = empty.searchBrowse.results(for: .init(query: "no-drink-\(number)", filter: nil), model: empty) }
        #expect(empty.searchBrowse.results(for: query, model: empty).drinks == old)
    }

    @Test func recentQueriesAreTrimmedDeduplicatedBoundedAndRecoverFromBadStorage() {
        #expect(RecentDrinkSearches.read("not json").isEmpty)
        var json = "[]"
        for word in ["one", "two", "three", "four", "five", "six", "seven", "  TWO  "] {
            json = RecentDrinkSearches.recording(word, in: json)
        }
        #expect(RecentDrinkSearches.read(json) == ["TWO", "seven", "six", "five", "four", "three"])
        #expect(RecentDrinkSearches.recording("  ", in: json) == json)
        #expect(RecentDrinkSearches.recording(String(repeating: "a", count: 121), in: json) == json)
        #expect(RecentDrinkSearches.read(RecentDrinkSearches.recording("lime", in: "broken")) == ["lime"])
    }
}
