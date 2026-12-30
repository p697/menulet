import Catalog
import Engine
import Foundation
import Testing

struct MonthAndPartyTests {
    private let catalog = Catalog.shared
    private func mark(_ day: Int, _ recipe: String, drunk: Bool = false, month: Int = 12) -> DayMark {
        let recipe = catalog.recipe(recipe)
        return DayMark(day: Day(year: 2026, month: month, day: day), title: recipe?.name ?? "x", recipe: recipe, colors: recipe?.look.colors ?? [], isDrunk: drunk)
    }

    @Test func aMonthHoldsEachDrinkOnce() throws {
        let pages = MonthPage.pages(of: [mark(3, "mojito"), mark(9, "mojito", drunk: true), mark(12, "mojito", drunk: true), mark(5, "negroni"), mark(2, "gimlet", month: 11)])
        #expect(pages.map(\.month) == [12, 11])
        let december = try #require(pages.first)
        #expect(december.glasses.map { $0.recipe?.id } == ["negroni", "mojito"])
        #expect(december.glasses.last?.day.day == 9 && december.drunk == 1)
    }

    @Test func thePictureKeepsWhatWasDrunk() {
        let poured = ["mojito", "negroni", "gimlet", "daiquiri", "margarita", "manhattan", "paloma"].enumerated().map { mark($0.offset + 10, $0.element) }
        let page = MonthPage.pages(of: poured + [mark(1, "old_fashioned", drunk: true)])[0]
        #expect(page.painted.count == MonthPage.panes)
        #expect(page.painted.first?.recipe?.id == "old_fashioned", "A drink that was had is never crowded out by pours")
        let painting = page.painting(in: catalog)
        #expect(painting == page.painting(in: catalog) && painting.isValid)
        #expect(painting.drinks.count == 6 && painting.selectedPosterStyle == .window)
        var repainted = page
        repainted.style = .lily
        #expect(repainted.painting(in: catalog).selectedPosterStyle == .lily && repainted.painting(in: catalog).drinks == painting.drinks)
    }

    private func ready(_ owned: Set<IngredientID>) -> [DrinkSummary] {
        MenuBuilder(catalog: catalog).menu(for: Pantry(owned: owned), includesNonAlcoholic: true).all
    }

    @Test func anEveningIsVariedLightToStrongAndHasOneWithoutAlcohol() throws {
        let owned = Set(catalog.ingredients.keys)
        for seed in UInt64(1)...30 {
            let drinks = PartyPick.drinks(from: ready(owned), seed: seed)
            #expect(drinks.count == 5 && Set(drinks.map(\.cocktailID)).count == 5)
            #expect(drinks.count(where: \.isNonAlcoholic) == 1 && drinks.last?.isNonAlcoholic == true)
            #expect(Set(drinks.dropLast().map(\.base)).count >= 3)
            #expect(drinks == PartyPick.drinks(from: ready(owned), seed: seed))
        }
        #expect(Set((UInt64(1)...30).map { PartyPick.drinks(from: ready(owned), seed: $0).map(\.id) }).count > 15)
    }

    @Test func onlyWhatIsAtHomeIsOffered() {
        let owned: Set<IngredientID> = ["gin", "campari", "sweet_vermouth", "tonic_water"]
        let summaries = ready(owned), makeable = Set(summaries.filter(\.canMake).map(\.id))
        #expect(PartyPick.drinks(from: summaries, seed: 4).allSatisfy { makeable.contains($0.id) })
        #expect(PartyPick.drinks(from: ready([]), seed: 4).count < PartyPick.fewest)
    }
}
