import Catalog
import Engine
import Foundation
import Testing

struct MonthAndPartyTests {
    private let catalog = Catalog.shared
    private func mark(_ day: Int, _ recipe: String, drunk: Bool = false, served: Bool = false, month: Int = 12) -> DayMark {
        let recipe = catalog.recipe(recipe)
        return DayMark(day: Day(year: 2026, month: month, day: day), title: recipe?.name ?? "x", recipe: recipe, colors: recipe?.look.colors ?? [], isDrunk: drunk || served, isServed: served)
    }

    @Test func aMonthHoldsEachDrinkOnce() throws {
        let pages = MonthPage.pages(of: [mark(3, "mojito"), mark(9, "mojito", drunk: true), mark(12, "mojito", drunk: true), mark(5, "negroni"), mark(2, "gimlet", month: 11)])
        #expect(pages.map(\.month) == [12, 11])
        let december = try #require(pages.first)
        #expect(december.glasses.map { $0.recipe?.id } == ["negroni", "mojito"])
        #expect(december.glasses.last?.day.day == 9 && december.drunk == 1)
    }

    @Test func thePictureKeepsWhatWasDrunk() {
        let poured = (0..<MonthPage.most).map { mark($0 % 28 + 2, catalog.recipes[$0].id) }.filter { $0.recipe?.cocktailID != catalog.recipe("old_fashioned")?.cocktailID }
        let page = MonthPage.pages(of: poured + (0..<8).map { mark(30, catalog.recipes[100 + $0].id) } + [mark(1, "old_fashioned", drunk: true)])[0]
        #expect(page.painted.count == MonthPage.most)
        #expect(page.painted.first?.recipe?.id == "old_fashioned", "A drink that was had is never crowded out by pours")
        let painting = page.painting(in: catalog)
        #expect(painting == page.painting(in: catalog) && painting.isValid)
        #expect(painting.drinks.count == MonthPage.most && painting.selectedPosterStyle == .window)
        #expect(painting.designOptions.month == page.id)
        var repainted = page
        repainted.style = .lily
        #expect(repainted.painting(in: catalog).selectedPosterStyle == .lily && repainted.painting(in: catalog).drinks == painting.drinks)
    }

    @Test func whatFriendsWereServedNeverStandsForTheHostsDay() {
        let evening = [mark(31, "virgin_mojito", served: true), mark(31, "negroni", served: true)]
        func day(poured: [DayMark] = [], _ logged: [DayMark]) -> DayMark? { DayMark.days(poured: poured, logged: logged)[Day(year: 2026, month: 12, day: 31)] }
        #expect(day(evening + [mark(31, "boulevardier", drunk: true)]) == mark(31, "boulevardier", drunk: true))
        #expect(day([mark(31, "boulevardier", drunk: true)] + evening) == mark(31, "boulevardier", drunk: true), "Also when it was drunk after the friends had left")
        #expect(day(poured: [mark(31, "boulevardier")], evening) == mark(31, "boulevardier"))
        #expect(day(evening) == evening[0])
        #expect(day(poured: [mark(31, "mojito")], evening + [mark(31, "negroni", drunk: true)]) == mark(31, "negroni", drunk: true), "The same drink, the host's own")
        #expect(day([mark(31, "mojito", drunk: true), mark(31, "negroni", drunk: true)]) == mark(31, "mojito", drunk: true), "The last one of a day stands for it")
    }

    @Test func aMonthKnowsWhichDrinksWentToFriends() {
        let page = MonthPage.pages(of: [mark(3, "mojito", served: true), mark(9, "mojito", drunk: true), mark(5, "negroni", served: true)])[0]
        #expect(page.glasses.map(\.isServed) == [false, true] && page.drunk == 2 && page.hasServed)
        #expect(page.glasses[0].day.day == 3, "The picture of a month that was already there stays as it is")
        #expect(!MonthPage.pages(of: [mark(3, "mojito", served: true), mark(9, "mojito", drunk: true)])[0].hasServed)
    }

    @Test func aGlassOpensItsOwnNote() {
        func noted(_ day: Int, _ id: UUID?, served: Bool = false) -> DayMark {
            let recipe = catalog.recipe("mojito")
            return DayMark(day: Day(year: 2026, month: 12, day: day), title: "mojito", recipe: recipe, colors: [], isDrunk: id != nil, isServed: served, note: id)
        }
        let first = UUID(), second = UUID()
        #expect(MonthPage.pages(of: [noted(3, nil), noted(9, first)])[0].glasses.map(\.note) == [first], "Poured on one day and drunk on another, it is the one that was drunk")
        #expect(MonthPage.pages(of: [noted(12, second), noted(9, first)])[0].glasses.map(\.note) == [first])
        #expect(MonthPage.pages(of: [noted(3, first, served: true), noted(9, second)])[0].glasses.map(\.note) == [second], "The reader's own words before an evening's")
        #expect(DayMark.days(poured: [], logged: [noted(9, first)]).values.map(\.note) == [first])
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
