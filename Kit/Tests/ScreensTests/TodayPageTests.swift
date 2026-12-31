import Catalog
import CoreGraphics
import Engine
import Ink
import SwiftUI
import Testing
@testable import Screens

/// What the first page says under its glass is told in full: the page leaves room for the words, never the other way round.
@MainActor struct TodayPageTests {
    /// Given another drink, the day changes its empty glass and no other.
    @Test func anotherPickTakesTheEmptyGlassOnly() async throws {
        let catalog = Catalog.shared, deck = DrinkDeck(), stage = PaintStage(), day = Day()
        func drink(_ id: String) throws -> PaintDrink { try #require(catalog.recipe(id).flatMap { PaintDrink.of($0, catalog: catalog) }) }
        func today(_ pick: String, poured: Bool = false, on day: Day = day) -> TodayPage {
            let mark = DayMark(day: day, title: pick, recipe: catalog.recipe(pick), colors: [], isDrunk: false)
            return TodayPage(day: day, pick: catalog.recipe(pick), reason: nil, marks: poured ? [day: mark] : [:])
        }
        let negroni = try drink("negroni"), tonic = try drink("shirley_temple")
        #expect(deck.awaits(negroni, today: today("negroni"), on: stage))
        stage.show(negroni, entrance: .waiting)
        (deck.opened, deck.placed) = (day, "negroni")
        #expect(!deck.awaits(negroni, today: today("negroni"), on: stage), "It is there already")
        #expect(deck.awaits(tonic, today: today("shirley_temple"), on: stage))
        #expect(!deck.awaits(tonic, today: today("shirley_temple", poured: true), on: stage), "The day has its drink")
        #expect(deck.awaits(negroni, today: today("negroni", on: Day(year: 2030, month: 1, day: 1)), on: stage), "A new day always comes")

        // Another drink swiped to is not the day's, and a glass with something in it stays.
        stage.show(try drink("bramble"), entrance: .waiting)
        #expect(!deck.awaits(tonic, today: today("shirley_temple"), on: stage))
        stage.show(negroni, entrance: .painted)
        #expect(!deck.awaits(tonic, today: today("shirley_temple"), on: stage))

        // So does one under a finger.
        stage.show(try drink("bramble"), entrance: .waiting)
        stage.show(negroni, entrance: .waiting)
        try await Task.sleep(for: .milliseconds(600))
        #expect(deck.awaits(tonic, today: today("shirley_temple"), on: stage))
        // It can be held once its print is there.
        for _ in 0..<400 where stage.isUntouched {
            stage.hold()
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(!deck.awaits(tonic, today: today("shirley_temple"), on: stage))
    }

    /// The foot of the page has this month's picture, and before its first glass the last one there was. It never looks ahead.
    @Test func theLastMonthPaintedStandsUntilTheNextBegins() throws {
        let negroni = try #require(Catalog.shared.recipe("negroni"))
        func mark(_ month: Int, _ recipe: Recipe? = negroni) -> DayMark { DayMark(day: Day(year: 2026, month: month, day: 4), title: "", recipe: recipe, colors: [], isDrunk: false) }
        let day = Day(year: 2026, month: 12, day: 1)
        func shown(_ marks: DayMark...) -> MonthPage { TodayPage(day: day, pick: nil, reason: nil, marks: [:], months: MonthPage.pages(of: marks)).month }
        #expect(shown(mark(11), mark(12)).month == 12)
        #expect(shown(mark(9), mark(11)).month == 11)
        #expect(shown(mark(11), mark(12, nil)).month == 11, "A drink without a glass to draw is not a picture yet")
        #expect(shown().month == 12 && shown().painted.isEmpty)
        #expect(TodayPage(day: Day(year: 2026, month: 10, day: 9), pick: nil, reason: nil, marks: [:], months: MonthPage.pages(of: [mark(11), mark(9)])).month.month == 9)
    }

    @Test(arguments: L10n.languages.map(\.id)) func theWordsUnderAGlassHaveRoom(_ language: String) {
        L10n.$override.withValue(language) {
            let catalog = Catalog.shared, page = PaintFrame(size: CGSize(width: 375, height: 640))
            let reasons: [DailyReason] = [.yearEnd, .newYear, .christmas, .friday, .weekend, .monday, .summer, .winterHot, .winter, .atHome, .lighter,
                                          .oneShort("sweet_vermouth"), .oneShort("green_chartreuse"), .like("corpse_reviver_2"), .like("negroni")]
            let longest = reasons.compactMap { $0.text(in: catalog) }.max { $0.count < $1.count }
            for recipe in catalog.recipes where FolioPlate.original(for: recipe) != nil {
                let told = TodayPage.tellings(recipe)
                #expect(told.last == recipe.tagline)
                #expect(told.dropLast().allSatisfy { recipe.story?.contains($0) == true }, "\(recipe.id) is told in its own sentences")
                let today = TodayPage(day: Day(), pick: recipe, reason: longest, marks: [:])
                for type in [DynamicTypeSize.large, .xxxLarge] {
                    // On the smallest phone, under its longest line, the glass still has the page.
                    let area = DrinkFront.area(on: page, type: type, today: today, recipe: recipe)
                    #expect(area.height > page.size.height * (type == .large ? 0.42 : 0.23), "\(recipe.id) \(type) \(area.height)")
                }
            }
        }
    }
}
