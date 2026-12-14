import Catalog
import Engine
import Foundation
import Ink
import Testing
@testable import Screens

struct HomeBarExperienceTests {
    private let catalog = Catalog.shared

    @Test func marginStudiesUseTheSameServingLinesAsTheRecipe() throws {
        let matcher = Matcher(catalog: catalog)
        let recipe = try #require(catalog.recipe("negroni"))
        let lines = matcher.match(recipe, pantry: Pantry()).lines
        let notes = RecipeMargins.notes(lines, in: catalog)
        #expect(notes.count == 3)
        for note in notes {
            #expect(lines[note.id].item.ingredient == note.ingredient.id)
            #expect(lines[note.id].item.amount == note.amount)
            #expect(Serving.text(for: note.amount, servings: 2, ounces: false) == "60 ml")
        }
        #expect(RecipeMargins.notes([], in: catalog).isEmpty)
        let long = Array(repeating: lines[0], count: 200) + lines
        #expect(RecipeMargins.notes(long, in: catalog).count == 1)
    }

    @Test func frontPageRotatesThePlatesAndStaysInsideTheCatalog() throws {
        let full = MenuBuilder(catalog: catalog).menu(for: Pantry())
        let model = MenuScreen.Model(drinks: full.all, catalog: catalog)
        let today = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 12)))
        let expected = Set(CoastArt.portraitEdition)
        #expect(expected.count == CoastArt.portraitEdition.count)
        #expect(expected.count >= 12)
        var heads = Set<String>()
        for day in 0..<expected.count {
            let date = today.addingTimeInterval(Double(day) * 86_400)
            let deck = model.frontPage(on: date)
            let ids = Set(deck.map(\.id))
            #expect(ids.count == deck.count)
            #expect(ids.intersection(expected).count >= min(12, expected.count))
            #expect(deck.count <= 13)
            heads.insert(try #require(deck.first?.id))
        }
        #expect(heads == expected)
        let limited = MenuScreen.Model(drinks: full.all.filter { $0.id == "negroni" }, catalog: catalog)
        #expect(limited.frontPage(on: today).map(\.id) == ["negroni"])
        #expect(MenuScreen.Model(drinks: [], catalog: catalog).frontPage(on: today).isEmpty)
    }

    @Test func stockedCoverPrioritizesPortraitsWithoutInventingMatches() throws {
        let group = try #require(catalog.recipe("negroni"))
        let exact = MenuBuilder(catalog: catalog).summary(for: group, pantry: Pantry())
        let mine = group.personalVersion(basedOn: "House pour")
        func card(_ recipe: Recipe, substitute: Bool) -> DrinkSummary {
            DrinkSummary(recipe: recipe, strength: exact.strength, missing: [], usesSubstitute: substitute)
        }
        let matches = [card(mine, substitute: true), card(mine, substitute: false),
                       card(group, substitute: true), card(group, substitute: false), exact]
        #expect(!exact.canMake)
        #expect(MenuScreen.Model.pageOrder(matches, on: .now) == [3, 1, 2, 0])
        #expect(MenuScreen.Model.pageOrder([matches[1], matches[2]], on: .now) == [0, 1])
        #expect(MenuScreen.Model.pageOrder([exact], on: .now).isEmpty)
    }

    @MainActor @Test func everyRecipeIncludingVariantsHasItsOwnPlate() throws {
        let unprinted = catalog.recipes.filter { !FolioDrink.hasPlate(for: $0, theme: .day) }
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
        #expect(FolioDrink.hasPlate(for: recipe, theme: .day))
        #expect(FolioDrink.hasPlate(for: recipe, theme: .night))
        #expect(!FolioDrink.hasPlate(for: recipe.personalVersion(basedOn: "A variation"), theme: .day))
        recipe.items[0] = RecipeItem("gin", Amount(17, .ml))
        #expect(!FolioDrink.hasPlate(for: recipe, theme: .day))
        recipe = try #require(catalog.recipe("negroni"))
        recipe.glass = .coupe
        #expect(!FolioDrink.hasPlate(for: recipe, theme: .night))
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

    @Test func printedRatiosMustAccountForAllRequiredMeasures() throws {
        var recipe = try #require(catalog.recipe("negroni"))
        #expect(FeaturedDrinkCard.ratio(for: recipe) == "1:1:1")
        recipe.items.append(RecipeItem("lemon", Amount(1, .wedge), optional: true))
        #expect(FeaturedDrinkCard.ratio(for: recipe) == "1:1:1")
        recipe.items.append(RecipeItem("angostura_bitters", Amount(1, .dash)))
        #expect(FeaturedDrinkCard.ratio(for: recipe) == nil)
        recipe.items = [RecipeItem("gin", Amount(45, .ml)), RecipeItem("tonic_water", Amount(90, .topUp))]
        #expect(FeaturedDrinkCard.ratio(for: recipe) == nil)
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
        var order = HouseOrder()
        order[first] = 2
        order[second] = 3
        let ticket = order.ticket(for: menu, catalog: catalog)
        #expect(order.total == 5)
        #expect(ticket.items.map(\.snapshot.servings) == [2, 3])
        #expect(ticket.items.first?.name == "Little Red")
        #expect(ticket.items.first?.snapshot.recipe == first.snapshot.recipe)
        #expect(menu.drinks.allSatisfy { $0.snapshot.servings == 1 })
        #expect(ticket.supplies.map(\.id.ingredient) == ["gin", "gin", "angostura_bitters"])
        #expect(ticket.supplies.map(\.amount) == [Amount(120, .ml), Amount(15, .topUp), Amount(3, .dash)])
    }

    @Test func removedOrCopiedDrinksNeverInheritAnOrder() throws {
        var menu = try #require(DefaultDrinkMenus.classics.make(catalog: catalog))
        let a = menu.drinks[0], b = menu.drinks[1]
        var order = HouseOrder()
        order[a] = -5
        order[b] = 99
        #expect(order[a] == 0)
        #expect(order[b] == 12)
        order[a] = 2
        menu.drinks.remove(at: 1)
        order.reconcile(with: menu)
        #expect(order.total == 2)
        #expect(order.ticket(for: menu, catalog: catalog).items.map(\.id) == [a.id])
        order.reconcile(with: menu.duplicate())
        #expect(order.total == 0)
    }
}
