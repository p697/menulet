import Catalog
import Foundation
import Testing
@testable import Engine

struct MenuArtworkPlanningTests {
    private let catalog = Catalog.shared
    private func menu(_ ids: [String]) throws -> DrinkMenu {
        var result = DrinkMenu()
        for id in ids { result.add(try #require(catalog.recipe(id)), catalog: catalog) }
        return result
    }
    private let evening = ["gin_tonic", "margarita", "negroni", "daiquiri", "screwdriver", "mojito", "old_fashioned",
                           "whiskey_sour", "cuba_libre", "paloma", "french_75", "clover_club", "espresso_martini"]

    @Test(arguments: DrinkMenu.PosterStyle.allCases.filter(\.isPaged))
    func paginationPreservesOrderSpreadsEvenlyAndNeverLosesVerboseEntries(_ style: DrinkMenu.PosterStyle) throws {
        var value = try menu(evening)
        value.selectedPosterStyle = style
        let pages = value.artworkPages(in: catalog)
        #expect(pages.flatMap { $0 }.map(\.id) == value.drinks.map(\.id))
        #expect(pages.allSatisfy { !$0.isEmpty })
        #expect(pages.count == (value.drinks.count + style.capacity - 1) / style.capacity)
        // As few pages as hold them, as evenly filled as they can be.
        #expect(pages.count == value.recommendedPageCount)
        let verbose = value.drinks[1]
        value.designOptions.text[verbose.id.uuidString] = .init(note: String(repeating: "Long copy ", count: 30))
        let page = try #require(value.artworkPages(in: catalog).first { $0.contains { $0.id == verbose.id } })
        #expect(!page.isEmpty)
        #expect(value.artworkPages(in: catalog).flatMap { $0 }.map(\.id) == value.drinks.map(\.id))
        #expect(value.artworkPages(in: catalog).count == value.recommendedPageCount)
    }

    @Test func thePlainListIsOneImage() throws {
        var value = try menu(evening)
        value.selectedPosterStyle = .list
        value.designOptions.longImage = true
        #expect(value.artworkPages(in: catalog).map(\.count) == [evening.count])
        #expect(value.artworkStickers(in: catalog).isEmpty)
    }

    @Test func matchingUsesActualIngredientsIncludingSaltAndSnapshotOnlyCustomMaterials() throws {
        let margarita = try menu(["margarita"])
        let matched = MenuStickerMatcher.ranked(for: margarita.drinks, catalog: catalog)
        #expect(matched.contains(.salt)); #expect(matched.contains(.lime))
        let custom = Ingredient(id: "custom_lime_cordial", name: "青柠浸泡液", nameEn: "Lime cordial",
                                kind: .syrup, vessel: .syrupBottle, color: "#aacc44")
        var recipe = try #require(catalog.recipe("gin_tonic")); recipe.id = "personal_test"
        recipe.name = "橙子盐樱桃"; recipe.items = [RecipeItem(custom.id, Amount(30, .ml))]
        let drink = DrinkMenu.Drink(snapshot: .init(recipe: recipe, ingredients: [custom]))
        let result = MenuStickerMatcher.ranked(for: [drink], catalog: catalog)
        #expect(result == [.lime]) // No name-based matches, no mistaken lemon for 青柠.
    }

    @Test func automaticLayoutIsStableAndManualDeletionIsRespected() throws {
        var value = try menu(["gin_tonic", "margarita", "negroni"])
        let automatic = value.artworkStickers(in: catalog)
        #expect(automatic.isEmpty)
        #expect(value.artworkStickers(in: catalog) == automatic)
        value.designOptions.stickers = []
        #expect(value.artworkStickers(in: catalog).isEmpty)
        // Stickers placed by hand survive a change of template.
        value.designOptions.stickers = [.init(asset: "lime", page: 0, x: 0.2, y: 0.3)]
        value.selectedPosterStyle = .gilded
        #expect(value.artworkStickers(in: catalog).count == 1)
        #expect(value.artworkStickers(in: catalog).allSatisfy { $0.page < value.artworkPages(in: catalog).count })
        var largest = DrinkMenu()
        let source = try #require(catalog.recipe("margarita"))
        for index in 0..<100 {
            var recipe = source; recipe.id = "custom_\(index)"
            largest.add(recipe, catalog: catalog)
            // Every drink too wordy to share a page: the most pages, and so the most decorations, a menu can have.
            largest.designOptions.text[largest.drinks[index].id.uuidString] = .init(note: String(repeating: "长", count: 100))
        }
        largest.designOptions.pageCount = 100
        #expect(largest.artworkPages(in: catalog).count == 100)
        largest.designOptions.stickers = largest.artworkStickers(in: catalog)
        #expect(largest.designOptions.stickers?.isEmpty == true)
        #expect(largest.isValid) // Materializing automatic decorations must remain editable at the menu limit.
    }

    @Test func customizationRoundTripsCopiesAndLeavesRecipesUnchanged() throws {
        var value = try menu(["gin_tonic"])
        let recipe = value.drinks[0].snapshot
        value.designOptions.caption = "House night"
        value.designOptions.text[value.drinks[0].id.uuidString] = .init(name: "My drink", note: "", illustrationOnRight: true)
        value.designOptions.stickers = [.init(asset: "olive", page: 0, x: 0.3, y: 0.2, rotation: 15)]
        let restored = try JSONDecoder().decode(DrinkMenu.self, from: JSONEncoder().encode(value))
        #expect(restored == value)
        let copy = restored.duplicate()
        #expect(copy.id != value.id)
        #expect(copy.drinks[0].id != value.drinks[0].id)
        #expect(copy.designOptions.text[copy.drinks[0].id.uuidString]?.name == "My drink")
        #expect(copy.designOptions.text[copy.drinks[0].id.uuidString]?.note == "")
        #expect(copy.drinks[0].snapshot == recipe)
        #expect(copy.designOptions.stickers == value.designOptions.stickers)
    }

    @Test func legacyAndMalformedDesignDataAreHandled() throws {
        var value = try menu(["gin_tonic"])
        #expect(value.designOptions.showsTitle)
        #expect(try JSONDecoder().decode(MenuDesign.self, from: Data("{}".utf8)) == MenuDesign())
        // Designs saved when the user chose how many drinks a page held still open; pages now hold what fits.
        let legacy = try JSONDecoder().decode(MenuDesign.self, from: Data(#"{"drinksPerPage": 2, "caption": "Old"}"#.utf8))
        #expect(legacy.caption == "Old")
        value.designOptions.stickers = [.init(asset: "lime", page: 0, x: .nan, y: 0.5)]
        #expect(!value.isValid)
    }
}
