import Catalog
import Engine
import Foundation
import Ink
import Testing
@testable import Screens

/// A month with more drinks than a menu page holds is one picture, and stays the same one as it grows.
@MainActor @Suite(.serialized) struct MonthCrowdTests {
    private typealias Crowd = MenuPigments.Crowd
    nonisolated private static var styles: [DrinkMenu.PosterStyle] { DrinkMenu.PosterStyle.paintings }

    private func month(_ count: Int, _ style: DrinkMenu.PosterStyle) -> DrinkMenu {
        let recipes = Catalog.shared.recipes.filter { FolioPlate.original(for: $0) != nil }.prefix(count)
        var page = MonthPage(year: 2026, month: 12, glasses: recipes.enumerated().map { day, recipe in
            DayMark(day: Day(year: 2026, month: 12, day: day % 31 + 1), title: recipe.name, recipe: recipe, colors: recipe.look.colors, isDrunk: true)
        }.sorted { ($0.day, $0.title) < ($1.day, $1.title) })
        page.style = style
        return page.painting(in: .shared)
    }

    private func order(_ menu: DrinkMenu) -> MenuPigments.Order {
        let scene = MenuCompositionScene(entries: menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }, style: menu.selectedPosterStyle, paper: menu.selectedPaper,
                                         credit: menu.selectedPosterStyle.isPicture ? MenuCredit(menu) : nil, month: menu.designOptions.month)
        return scene.order(mirrored: false, press: .cover)
    }

    @Test func aNewGlassTakesTheEndOfARow() {
        for n in 7...35 {
            let shape = Crowd.shape(n), seats = Crowd.seats(n)
            #expect(shape.reduce(0, +) == n && seats.sorted() == Array(0..<n))
            #expect((shape.max() ?? 0) - (shape.min() ?? 0) <= 1)
            guard n < 35, Crowd.rows(n) == Crowd.rows(n + 1) else { continue }
            #expect(Crowd.seats(n + 1).filter { $0 < n } == seats, "Nobody changes places for number \(n + 1)")
        }
        #expect([6, 7, 12, 13, 20, 21, 35].map(Crowd.rows) == [0, 3, 3, 4, 4, 5, 5])
    }

    @Test(arguments: styles) func aFullMonthIsOneSheetWithEveryGlass(_ style: DrinkMenu.PosterStyle) throws {
        InkFonts.register()
        for count in [7, 13, 35] {
            let menu = month(count, style)
            #expect(menu.artworkPages(in: .shared).map(\.count) == [count])
            guard style != .poem else { continue }
            let print = MenuPigments.print(order(menu))
            #expect(print.sheet != nil && print.whole)
            // A few of these show only some of their glasses, however long the list.
            guard print.chosen == nil else { continue }
            // A list shows a few of its glasses. A sky and drops have none, but every drink has its own colour there.
            guard style != .ledger else { continue }
            if style == .dusk || style == .swatch { #expect(style.names(count) ? print.marks.count == count : print.grounds.count == count) } else { #expect(print.plates.count == count) }
            let height = order(menu).shape.height
            for (i, plate) in print.plates.enumerated() {
                #expect(plate.midX > 0.01 && plate.midX < 0.99 && plate.midY > 0 && plate.midY < height, "\(style.rawValue) \(count): \(i)")
            }
            // 合影 has its names in a list under the table.
            #expect(print.marks.isEmpty == !style.names(count) || style == .group)
        }
    }

    /// Up to six, a month is the menu it always was; and a menu for friends keeps to its pages.
    @Test func aSmallMonthAndAMenuAreAsTheyWere() {
        for style in Self.styles {
            #expect(month(6, style).designOptions.month == nil)
            var menu = month(20, style)
            menu.designOptions.month = nil
            #expect(menu.artworkPages(in: .shared).allSatisfy { $0.count <= style.capacity })
        }
    }

    @Test func aYearFillsItsPage() {
        for count in 1...12 {
            let phone = YearWall(count, wide: 351, high: 640, most: 3), pad = YearWall(count, wide: 1080, high: 700, most: 6)
            for wall in [phone, pad] {
                #expect(wall.rows.reduce(0, +) == count)
                #expect(wall.rows == wall.rows.sorted(by: >), "The latest are never the smallest")
            }
            #expect(phone.rows.allSatisfy { $0 <= 3 } && pad.rows.allSatisfy { $0 <= 6 })
        }
        #expect(YearWall(1, wide: 351, high: 640, most: 3).width(in: 0) > 250)
        #expect(YearWall(3, wide: 351, high: 640, most: 3).rows == [2, 1])
        #expect(YearWall(0, wide: 351, high: 640, most: 3).rows.isEmpty)
    }
}
