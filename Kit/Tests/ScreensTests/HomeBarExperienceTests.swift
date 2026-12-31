import Catalog
import Engine
import Foundation
import Ink
import Testing
@testable import Screens

struct HomeBarExperienceTests {
    private let catalog = Catalog.shared

    @Test func frontPageRotatesThePlatesAndStaysInsideTheCatalog() throws {
        let full = MenuBuilder(catalog: catalog).menu(for: Pantry())
        let model = MenuScreen.Model(drinks: full.all, catalog: catalog)
        let today = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 12)))
        let edition = MenuScreen.Model.frontEdition
        #expect(Set(edition).count == edition.count)
        var heads = Set<String>()
        for day in 0..<edition.count {
            let deck = model.frontPage(on: today.addingTimeInterval(Double(day) * 86_400))
            #expect(Set(deck.map(\.id)) == Set(edition))
            #expect(deck.count == edition.count)
            heads.insert(try #require(deck.first?.id))
        }
        #expect(heads == Set(edition))
        let limited = MenuScreen.Model(drinks: full.all.filter { $0.id == "negroni" }, catalog: catalog)
        #expect(limited.frontPage(on: today).map(\.id) == ["negroni"])
        #expect(MenuScreen.Model(drinks: [], catalog: catalog).frontPage(on: today).isEmpty)
    }

    @Test func handBasketOnlyMatchesRequiredItems() {
        let match = RecipeShelf.edition.match(["gin", "tonic_water"])
        #expect(match.ready.map(\.id) == ["gin_tonic"])
        #expect(match.near.count == 9)
        #expect(match.near.first?.id == "dry_martini")
        #expect(match.missing["dry_martini"] == "dry_vermouth")
    }

    @MainActor @Test func everyRecipeIncludingVariantsHasItsOwnPlate() throws {
        let unprinted = catalog.recipes.filter { !FolioDrink.isInEdition($0) }
        #expect(unprinted.map(\.id) == [])
        let mismatched = catalog.recipes.filter { FolioPlate.original(for: $0) != $0.id }
        #expect(mismatched.map(\.id) == [])
        var variant = try #require(catalog.recipe("mai_tai_iba"))
        #expect(variant.id != variant.cocktailID)
        #expect(CoastArt.hasPortrait(variant.id))
        variant.garnish = []
        #expect(!FolioDrink.isInEdition(variant))
    }

    @MainActor @Test func calendarAndShareUseTheVersionThatWasPoured() throws {
        let recipe = try #require(catalog.recipe("mai_tai_iba"))
        var entry = LogEntry(recipeID: recipe.id, title: recipe.name, date: .now)
        let journal = Journal(.init(entries: [entry], catalog: catalog))
        #expect(journal.recipe(for: entry)?.id == recipe.id)
        #expect(entry.recordedRecipe(in: catalog).flatMap(FolioPlate.original) == recipe.id)

        // A change to the pour can keep the same ID. It cannot use the printed plate.
        var edited = recipe
        edited.items[0] = RecipeItem("gin", Amount(17, .ml))
        entry.snapshot = RecipeSnapshot(recipe: edited)
        #expect(journal.recipe(for: entry)?.items == edited.items)
        #expect(entry.recordedRecipe(in: catalog).flatMap(FolioPlate.original) == nil)

        // Deleting a personal recipe must leave its saved version in the journal.
        let personal = recipe.personalVersion(basedOn: "My edition")
        entry.recipeID = personal.id
        entry.snapshot = RecipeSnapshot(recipe: personal)
        #expect(catalog.recipe(personal.id) == nil)
        #expect(journal.recipe(for: entry)?.id == personal.id)
        #expect(entry.recordedRecipe(in: catalog).flatMap(FolioPlate.original) == nil)
        entry.snapshot = nil
        entry.recipeID = nil
        #expect(journal.recipe(for: entry) == nil)
    }

    @MainActor @Test func editionPortraitsNeverOverwriteAnEditedGlass() throws {
        var recipe = try #require(catalog.recipe("negroni"))
        #expect(FolioPlate.picture(recipe) == "negroni")
        // The same look, painted from its parts.
        let own = try #require(FolioPlate.picture(recipe.personalVersion(basedOn: "A variation")))
        #expect(own != "negroni" && !CoastArt.hasPortrait(own))
        recipe.items[0] = RecipeItem("gin", Amount(17, .ml))
        #expect(!FolioDrink.isInEdition(recipe) && FolioPlate.picture(recipe) != "negroni")
        recipe = try #require(catalog.recipe("negroni"))
        recipe.glass = .coupe
        #expect(!FolioDrink.isInEdition(recipe) && FolioPlate.picture(recipe) != own)
    }

    @Test func editingTheNameKeepsTheGarnishOnTheSameSide() throws {
        var cup = CoastCup()
        try cup.apply(.pour("gin", 30), in: catalog)
        try cup.place(.limeWheel, side: -1, in: catalog)
        let saved = try #require(cup.recipe(id: "personal_house", name: "Lime", catalog: catalog))
        var draft = RecipeDraft(saved, editing: true, catalog: catalog)
        draft.name = "Lime and gin"
        #expect(draft.recipe(catalog: catalog)?.look.garnishSides == ["limeWheel": -1])
        draft.toggle(.limeWheel)
        #expect(draft.recipe(catalog: catalog)?.look.garnishSides == nil)
    }

    @Test func guestOrderUsesFrozenRecipesAndSumsOnlyLikeUnits() throws {
        var recipe = try #require(catalog.recipe("negroni"))
        recipe.items = [RecipeItem("gin", Amount(15, .ml)), RecipeItem("mint", Amount(1, .sprig), optional: true)]
        var other = try #require(catalog.recipe("gin_tonic"))
        other.items = [RecipeItem("gin", Amount(30, .ml)), RecipeItem("gin", Amount(5, .topUp)),
                       RecipeItem("angostura_bitters", Amount(1, .dash))]
        var menu = DrinkMenu()
        menu.add(recipe, catalog: catalog)
        menu.add(other, catalog: catalog)
        try #require(menu.drinks.count == 2)
        let first = menu.drinks[0], second = menu.drinks[1]
        menu.designOptions.text[first.id.uuidString] = .init(name: "Little Red")
        var night = PartyNight(menu: menu)
        for guest in ["Lin", "Mia"] { night.order(first, for: guest) }
        for guest in ["Lin", " ", "Ada"] { night.order(second, for: guest) }
        let rounds = night.rounds(in: catalog), red = try #require(rounds.first { $0.id == first.id })
        #expect(night.orders.count == 5 && rounds.reduce(0) { $0 + $1.count } == 5)
        #expect(red.snapshot.servings == 2 && red.name == "Little Red")
        #expect(red.snapshot.recipe == first.snapshot.recipe)
        #expect(night.menu.drinks.allSatisfy { $0.snapshot.servings == 1 })
        #expect(night.guests.count == 4 && night.guests.first == "Lin")
        let supplies = PartyNight.supplies(for: rounds, catalog: catalog)
        #expect(Set(supplies.map(\.id.ingredient)) == ["gin", "angostura_bitters"])
        #expect(Set(supplies.map(\.amount)) == [Amount(120, .ml), Amount(15, .topUp), Amount(3, .dash)])
    }

    @Test func removedOrCopiedDrinksNeverInheritAnOrder() throws {
        var menu = try #require(DefaultDrinkMenus.zeroProof.make(catalog: catalog))
        let a = menu.drinks[0], b = menu.drinks[1]
        var night = PartyNight(menu: menu)
        night.order(a, for: "Lin")
        night.order(b, for: "Mia")
        night.made = [a.id, b.id]
        menu.drinks.remove(at: 1)
        night.menu = menu
        night.reconcile()
        #expect(night.orders.map(\.guest) == ["Lin"] && night.made == [a.id])
        #expect(night.rounds(in: catalog).map(\.id) == [a.id])
        night.menu = menu.duplicate()
        night.reconcile()
        #expect(night.orders.isEmpty && night.made.isEmpty)
    }

    @Test func anEveningSurvivesTheAppAndCountsOnlyWhatWasMade() throws {
        let menu = try #require(DefaultDrinkMenus.afterDinner.make(catalog: catalog))
        var night = PartyNight(menu: menu)
        for (guest, drink) in zip(["Lin", "Mia", "Ada"], menu.drinks) { night.order(drink, for: guest) }
        #expect(night.served(in: catalog).count == 3, "Nobody ticked anything: everything ordered was poured")
        night.made = [menu.drinks[1].id]
        #expect(night.served(in: catalog).map(\.id) == [menu.drinks[1].id])
        night.order(menu.drinks[1], for: "Lin")
        #expect(night.made.isEmpty, "Another round is waiting again")
        #expect(try JSONDecoder().decode(PartyNight.self, from: JSONEncoder().encode(night)) == night)
    }
}
