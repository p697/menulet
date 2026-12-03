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
            "notebook": .signature, "bistro": .signature, "watercolor": .signature, "gallery": .gilded,
            "paper": .list, "chalkboard": .list, "aperitivo": .list, "midnight": .list, "blueprint": .list,
        ]
        for (retired, template) in nearest {
            var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(DrinkMenu(title: retired))) as? [String: Any])
            object["posterStyle"] = retired
            let restored = try JSONDecoder().decode(DrinkMenu.self, from: JSONSerialization.data(withJSONObject: object))
            #expect(restored.selectedPosterStyle == template, "\(retired)")
        }
    }

    @Test func newMenusOpenOnTheSignatureTemplateAndEachTemplateOnItsOwnPaper() {
        var menu = DrinkMenu(title: "New")
        #expect(menu.selectedPosterStyle == .signature)
        #expect(menu.selectedPaper == .ivory)
        menu.selectedPosterStyle = .handwritten
        #expect(menu.selectedPaper == .kraft)
        // A paper the user picked stays when the template changes.
        menu.selectedPaper = .chalkboard
        menu.selectedPosterStyle = .gilded
        #expect(menu.selectedPaper == .chalkboard)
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
