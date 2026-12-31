import Catalog
import CoreGraphics
import Engine
import Ink
import SwiftUI
import Testing
@testable import Screens

/// What the first page says under its glass is told in full: the page leaves room for the words, never the other way round.
@MainActor struct TodayPageTests {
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
