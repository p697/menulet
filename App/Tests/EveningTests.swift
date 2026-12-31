import Catalog
import Engine
import Foundation
import Screens
import SwiftData
import Testing
@testable import Xiaojiudan

/// What an evening with friends writes down, and what it leaves alone.
@MainActor @Suite struct EveningTests {
    enum Failure: Error { case disk }
    private let container = Store.makeContainer(inMemory: true)
    private func model() -> AppModel { AppModel(container: container, publishesWidgetSnapshot: false) }

    private func night(_ model: AppModel, _ ids: [String]) throws -> PartyNight {
        var menu = DrinkMenu(title: "Tonight")
        for id in ids { menu.add(try #require(model.catalog.recipe(id)), catalog: model.catalog) }
        var night = PartyNight(menu: menu)
        for drink in menu.drinks { night.order(drink, for: "Lin") }
        return night
    }

    /// The last entry made is never the evening's by its time alone.
    private func own(_ model: AppModel, _ id: String) throws -> Recipe {
        let recipe = try #require(model.catalog.recipe(id))
        #expect(model.drink(recipe))
        return recipe
    }

    @Test func theHostsOwnDrinkKeepsItsDay() throws {
        let model = model(), mine = try own(model, "boulevardier")
        try model.keep(night(model, ["mojito", "daiquiri"]), empty: [])
        #expect(model.logs.count == 3)
        #expect(model.days[Day()]?.recipe?.id == mine.id && model.days[Day()]?.isServed == false)
        #expect(model.thisMonth.hasServed && model.thisMonth.drunk == 3)
        #expect(self.model().days[Day()]?.recipe?.id == mine.id, "And after the next launch")
    }

    @Test func theHostsPourKeepsItsDay() throws {
        let model = model(), mine = try #require(model.catalog.recipe("boulevardier"))
        model.pour(mine)
        try model.keep(night(model, ["mojito"]), empty: [])
        #expect(model.days[Day()]?.recipe?.id == mine.id && model.days[Day()]?.isDrunk == false)
    }

    @Test func anEveningFillsAnEmptyDay() throws {
        let model = model()
        try model.keep(night(model, ["mojito"]), empty: [])
        #expect(model.days[Day()]?.recipe?.id == "mojito" && model.days[Day()]?.isServed == true)
        // The host has one too, afterwards.
        let mojito = try #require(model.catalog.recipe("mojito"))
        #expect(model.drunkToday(mojito) == nil && model.drink(mojito))
        #expect(model.logs.count == 2 && model.days[Day()]?.isServed == false)
    }

    @Test func theSameDrinkInBothIsStillTheHosts() throws {
        let model = model(), mine = try own(model, "negroni")
        try model.keep(night(model, ["mojito", "negroni"]), empty: [])
        #expect(model.logs.count == 2, "The Negroni of that day was already written down")
        #expect(model.days[Day()]?.recipe?.id == mine.id && model.days[Day()]?.isServed == false)
    }

    /// The tap that wrote it down can be taken back, but not once it also stands for the glass a friend had.
    @Test func takingBackLeavesTheEveningAlone() throws {
        let model = model(), mojito = try #require(model.catalog.recipe("mojito"))
        let mine = try own(model, "negroni")
        #expect(model.canTakeBack(mine))
        try model.keep(night(model, ["mojito", "negroni"]), empty: [])
        model.takeBack(mine)
        #expect(model.logs.count == 2 && model.days[Day()]?.recipe?.id == mine.id)
        // The host has the friend's drink too, and thinks better of it.
        #expect(model.drink(mojito) && model.canTakeBack(mojito))
        model.takeBack(mojito)
        #expect(model.logs.count == 2 && model.drunkToday(mojito) == nil && model.days[Day()]?.recipe?.id == mine.id)
    }

    @Test func anEveningIsWrittenDownWholeOrNotAtAll() throws {
        let model = model()
        model.add(["gin"])
        let night = try night(model, ["mojito", "negroni"])
        #expect(throws: Failure.self) { try model.keep(night, empty: ["gin"]) { throw Failure.disk } }
        try container.mainContext.save()
        model.reload()
        #expect(model.logs.isEmpty && model.drinkMenus.isEmpty && model.pantry.contains("gin"))
        try model.keep(night, empty: ["gin"])
        #expect(model.logs.count == 2 && model.drinkMenus.first?.guests == ["Lin"] && !model.pantry.contains("gin"))
        let kept = try #require(model.drinkMenus.first)
        #expect(kept.drinks.map { kept.orders?[$0.id.uuidString] } == [["Lin"], ["Lin"]] && night.menu.orders == nil)
    }

    /// An evening nobody put away waits, by its own day, and makes room for the next.
    @Test func anEveningOfAnotherDayWaitsAndBelongsToItsOwnNight() throws {
        let model = model(), defaults = try #require(UserDefaults(suiteName: "evening-tests"))
        defer { defaults.removePersistentDomain(forName: "evening-tests") }
        let book = PartyBook(defaults: defaults), past = Date.now.addingTimeInterval(-7 * 86_400)
        var old = PartyNight(menu: try night(model, ["mojito"]).menu, now: past)
        old.order(old.menu.drinks[0], for: "Lin", now: past)
        book.night = old
        #expect(!book.isUnderWay() && book.open().map(\.menu.id) == [old.menu.id])
        book.layAside()
        let new = try night(model, ["negroni"])
        book.night = new
        #expect(book.isUnderWay() && book.open().map(\.menu.id) == [old.menu.id])
        let again = PartyBook(defaults: defaults)
        #expect(again.night == new && again.aside == [old], "And after the next launch")
        again.take(up: old.menu.id)
        #expect(again.night == old && again.aside == [new], "Neither is lost")
        try model.keep(old, empty: [], on: old.date)
        #expect(model.logs.allSatisfy { Day($0.date) == Day(past) } && model.logs.count == 1)
        #expect(model.drinkMenus.first?.date.map { Day($0) } == Day(past))
    }

    /// The last picture stays up until something is poured in the new month.
    @Test func theLastPictureLeadsUntilTheFirstGlassOfAMonth() throws {
        let model = model(), past = try #require(Calendar.current.date(byAdding: .month, value: -1, to: .now))
        #expect(model.leadingMonth.id == model.thisMonth.id)
        try model.keep(night(model, ["mojito"]), empty: [], on: past)
        #expect(model.leadingMonth.first == model.months.first?.first && model.leadingMonth.id != model.thisMonth.id)
        #expect(model.drink(try #require(model.catalog.recipe("negroni"))))
        #expect(model.leadingMonth.id == model.thisMonth.id)
    }

    /// 喝过 on the colour card are one's own, as in the month.
    @Test func whatFriendsHadIsNotCountedAsTasted() throws {
        let model = model(), mine = try own(model, "boulevardier")
        try model.keep(night(model, ["mojito", "daiquiri"]), empty: [])
        #expect(model.hadCocktails == [mine.swatchID])
        #expect(model.drink(try #require(model.catalog.recipe("mojito"))) && model.hadCocktails.count == 2)
    }

    /// A glass in the month opens what was written about it.
    @Test func aDayKnowsItsNote() throws {
        let model = model(), mine = try own(model, "negroni")
        let note = try #require(model.days[Day()]?.note)
        #expect(model.logs.first { $0.id == note }?.recipeID == mine.id)
    }

    @Test func theDaysDrinkWithoutAlcohol() throws {
        let model = model()
        defer { model.dailyIsAlcoholFree = false }
        func strong() -> [String] { model.picks.map(\.recipe).filter { model.catalog.recipe($0)?.isNonAlcoholic != true } }
        #expect(!model.dailyIsAlcoholFree && !strong().isEmpty)
        model.dailyIsAlcoholFree = true
        #expect(model.picks.count == 7 && model.picks.first?.day == Day() && strong().isEmpty, "An empty glass changes at once")
        model.dailyIsAlcoholFree = false
        #expect(!strong().isEmpty)
    }

    @Test func aGlassThatWasBegunStays() throws {
        let model = model()
        defer { model.dailyIsAlcoholFree = false }
        let first = try #require(model.picks.first)
        model.pour(try #require(model.catalog.recipe(first.recipe)))
        model.dailyIsAlcoholFree = true
        #expect(model.picks.first == first && model.days[Day()]?.recipe?.id == first.recipe)
        #expect(model.picks.dropFirst().allSatisfy { model.catalog.recipe($0.recipe)?.isNonAlcoholic == true })
    }

    /// The offer promises what the shelf then really makes.
    @Test func everydayThingsGiveWhatTheyPromise() async throws {
        let model = model()
        model.add(["white_rum"])
        for _ in 0..<200 where model.everydayGain == nil { try await Task.sleep(for: .milliseconds(50)) }
        let gain = try #require(model.everydayGain), before = Set(model.menu.colourReady.map(\.recipe.swatchID)).count
        #expect(gain > 1)
        model.add(Kitchen.items())
        #expect(Set(model.menu.colourReady.map(\.recipe.swatchID)).count == before + gain)
    }
}
