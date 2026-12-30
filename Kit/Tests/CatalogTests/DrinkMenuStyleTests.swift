import Catalog
import Foundation
import Testing

struct DrinkMenuStyleTests {
    @Test func oldMenusWithoutTemplateKeepTheirOriginalAppearance() throws {
        for legacy in DrinkMenu.Style.allCases {
            var menu = DrinkMenu(title: "Saved before templates"); menu.style = legacy; menu.posterStyle = nil
            let data = try JSONEncoder().encode(menu)
            let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(object["posterStyle"] == nil)
            let restored = try JSONDecoder().decode(DrinkMenu.self, from: data)
            #expect(restored.selectedPosterStyle == .list)
            #expect(restored.selectedPaper == (legacy == .paper ? .ivory : .chalkboard))
        }
    }

    @Test(arguments: DrinkMenu.PosterStyle.allCases)
    func templatesRoundTripAndRemainReadableByOldApps(_ style: DrinkMenu.PosterStyle) throws {
        var menu = DrinkMenu(title: "Friday"); menu.selectedPosterStyle = style
        let catalog = Catalog.shared
        menu.add(try #require(catalog.recipe("gin_tonic")), catalog: catalog)
        for paper in DrinkMenu.Paper.allCases {
            menu.selectedPaper = paper
            let encoded = try JSONEncoder().encode(menu)
            #expect(try JSONDecoder().decode(DrinkMenu.self, from: encoded) == menu)
            struct OldAppearance: Decodable { let style: DrinkMenu.Style; let drinks: [DrinkMenu.Drink] }
            let old = try JSONDecoder().decode(OldAppearance.self, from: encoded)
            #expect(old.drinks == menu.drinks)
            #expect(old.style == (paper == .chalkboard ? .chalkboard : .paper))
            #expect(menu.duplicate().selectedPosterStyle == style)
            #expect(menu.duplicate().selectedPaper == paper)
        }
        menu.selectedPosterStyle = .list
        #expect(menu.posterStyle == nil)
    }

    @Test func retiredTemplatesOpenInTheNearestNewOne() throws {
        let nearest: [String: DrinkMenu.PosterStyle] = [
            "notebook": .signature, "bistro": .signature, "gallery": .gilded,
            "paper": .list, "chalkboard": .list, "aperitivo": .list, "midnight": .list, "blueprint": .list,
        ]
        for (retired, template) in nearest {
            var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(DrinkMenu(title: retired))) as? [String: Any])
            object["posterStyle"] = retired
            let restored = try JSONDecoder().decode(DrinkMenu.self, from: JSONSerialization.data(withJSONObject: object))
            #expect(restored.selectedPosterStyle == template, "\(retired)")
        }
    }

    @Test func newMenusOpenAtDuskAndEachTemplateOnItsOwnPaper() {
        var menu = DrinkMenu(title: "New")
        #expect(menu.selectedPosterStyle == .dusk)
        #expect(!menu.showsDescriptions)
        #expect(menu.selectedPaper == .ivory)
        menu.selectedPosterStyle = .handwritten
        #expect(menu.selectedPaper == .kraft)
        // A paper the user picked stays when the template changes.
        menu.selectedPaper = .chalkboard
        menu.selectedPosterStyle = .gilded
        #expect(menu.selectedPaper == .chalkboard)
    }

    @Test(arguments: DefaultDrinkMenus.allCases)
    func aNewViewOfAnOldStarterChangesNeitherStorageNorAnEditedCopy(_ preset: DefaultDrinkMenus) throws {
        let current = try #require(preset.make(catalog: .shared))
        var old = current
        old.selectedPosterStyle = .signature
        old.showsDescriptions = true
        #expect(DefaultDrinkMenus.forDisplay(old) == current)
        #expect(old.selectedPosterStyle == .signature)
        #expect(old.showsDescriptions)
        var edited = old
        edited.modifiedAt = .now
        #expect(DefaultDrinkMenus.forDisplay(edited) == edited)
        let copy = old.duplicate()
        #expect(DefaultDrinkMenus.forDisplay(copy) == copy)
        old.drinks.removeLast()
        #expect(DefaultDrinkMenus.forDisplay(old) == old)
    }

    @Test func alcoholFreeStarterDistinguishesEveryDrinkAndKeepsTheOriginalVariants() throws {
        var menu = try #require(DefaultDrinkMenus.zeroProof.make(catalog: .shared))
        #expect(Set(menu.drinks.map { $0.snapshot.recipe.nameEn }).count == menu.drinks.count)
        menu.selectedPosterStyle = .signature
        menu.drinks.removeAll()
        for id in ["shirley_temple", "virgin_mojito", "virgin_mojito_ginger", "half_and_half", "half_and_half_shaken", "espresso_tonic"] {
            menu.add(try #require(Catalog.shared.recipe(id)), catalog: .shared)
        }
        let display = DefaultDrinkMenus.forDisplay(menu)
        #expect(display.selectedPosterStyle == .swatch)
        #expect(display.drinks == menu.drinks)
    }

    @Test func paintingDeckCyclesInBothDirectionsAndKeepsOlderPrintsReadable() {
        let deck = DrinkMenu.PosterStyle.paintings
        #expect(deck.count == 20)
        #expect(DrinkMenu.PosterStyle.signature.adjacentPainting(forward: true) == .dusk)
        #expect(DrinkMenu.PosterStyle.list.adjacentPainting(forward: false) == .curtain)
        for style in deck {
            #expect(style.adjacentPainting(forward: true).adjacentPainting(forward: false) == style)
        }
        #expect(DrinkMenu.PosterStyle.curtain.adjacentPainting(forward: true) == .dusk)
        // 剪影 is no longer offered; a menu printed in it still leafs on from where it used to lie.
        #expect(!deck.contains(.cut) && DrinkMenu.PosterStyle.cut.isPainting && DrinkMenu.PosterStyle.cut.adjacentPainting(forward: true) == .ledger)
    }

    @Test func anUnknownFutureTemplateOrPaperDoesNotDiscardTheMenu() throws {
        var menu = DrinkMenu(title: "Keep my menu"); menu.selectedPosterStyle = .gilded; menu.selectedPaper = .kraft
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(menu)) as? [String: Any])
        object["posterStyle"] = "a_future_template"
        object["paper"] = "a_future_paper"
        let restored = try JSONDecoder().decode(DrinkMenu.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(restored.title == menu.title)
        #expect(restored.selectedPosterStyle == .list)
        #expect(restored.selectedPaper == .ivory)
    }
}
