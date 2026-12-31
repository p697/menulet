import Foundation
import Testing
@testable import Catalog
@testable import Screens

/// How a menu is changed on its own page, and what an evening is called once it is over.
@MainActor struct MenuEveningTests {
    private let catalog = Catalog.shared
    private let calendar = Calendar.current
    private func time(_ day: Int, _ hour: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 1, day: day, hour: hour))! }

    private func menu(_ ids: [String], title: String = "") throws -> DrinkMenu {
        var menu = DrinkMenu(title: title)
        for id in ids { menu.add(try #require(catalog.recipe(id)), catalog: catalog) }
        return menu
    }

    @Test func anEveningThatIsOverGoesByItsDay() throws {
        try L10n.$override.withValue("zh-Hans") {
            var menu = try menu(["mojito"], title: "今晚")
            menu.date = time(7, 21)
            #expect(menu.displayTitle == "今晚", "It has not been held yet")
            menu.guests = ["Lin", "2 号朋友"]
            #expect(menu.displayTitle == "1月7日" && menu.title == "今晚", "Shown differently, not rewritten")
            #expect(menu.namedGuests == ["Lin"])
            #expect(menu.occasion == "和Lin")
            menu.guests = ["1 号朋友"]
            #expect(menu.occasion == nil)
            menu.title = "生日"
            #expect(menu.displayTitle == "生日", "What a host wrote is never touched")
        }
        // Written in one language, read in another.
        L10n.$override.withValue("en") {
            var menu = DrinkMenu(title: "今晚")
            (menu.date, menu.guests) = (time(7, 21), ["3 号朋友"])
            #expect(menu.displayTitle == "January 7" && menu.namedGuests.isEmpty)
        }
    }

    @Test func aFriendWhoseNameHasANumberIsStillNamed() {
        #expect(!DrinkMenu.isNumbered("Lin 2") && !DrinkMenu.isNumbered("号朋友") && DrinkMenu.isNumbered("12 号朋友"))
    }

    @Test func aDrinkChangesInItsPlace() throws {
        var menu = try menu(["mojito", "negroni", "daiquiri"])
        let old = menu.drinks[1].id, others = [menu.drinks[0].id, menu.drinks[2].id]
        menu.designOptions.text[old.uuidString] = .init(name: "House")
        menu.put(try #require(catalog.recipe("paloma")), for: old, catalog: catalog)
        #expect(menu.drinks.map { $0.snapshot.recipe.id } == ["mojito", "paloma", "daiquiri"])
        #expect([menu.drinks[0].id, menu.drinks[2].id] == others && menu.designOptions.text[old.uuidString] == nil)
        // One that is there already is not put there twice.
        let before = menu
        menu.put(try #require(catalog.recipe("mojito")), for: menu.drinks[2].id, catalog: catalog)
        #expect(menu == before)
        menu.move(menu.drinks[2].id, forward: false)
        #expect(menu.drinks.map { $0.snapshot.recipe.id } == ["mojito", "daiquiri", "paloma"])
        menu.move(menu.drinks[0].id, forward: false)
        menu.take(off: menu.drinks[1].id)
        #expect(menu.drinks.map { $0.snapshot.recipe.id } == ["mojito", "paloma"])
    }

    /// What older tools wrote on a menu is still there after it is changed with the new ones.
    @Test func whatOlderToolsLeftOnAMenuStays() throws {
        var menu = try menu(["mojito", "negroni", "daiquiri"])
        menu.selectedPosterStyle = .list
        menu.selectedPaper = .chalkboard
        menu.designOptions.pageCount = 2
        menu.designOptions.textScale = 1.2
        menu.designOptions.caption = "再来"
        menu.designOptions.text[menu.drinks[2].id.uuidString] = .init(name: "Ours", note: "Our own", illustrationOnRight: true)
        let design = menu.designOptions
        menu.put(try #require(catalog.recipe("paloma")), for: menu.drinks[0].id, catalog: catalog)
        menu.title = "Friday"
        #expect(menu.designOptions == design && menu.selectedPaper == .chalkboard && menu.selectedPosterStyle == .list)
    }

    @Test func anEmptiedTitleIsNotPrinted() throws {
        var menu = try menu(["mojito"], title: "Friday")
        #expect(menu.printsTitle)
        menu.designOptions.showsTitle = false
        #expect(!menu.printsTitle && menu.title == "Friday", "One saved with its title hidden keeps it")
        menu.designOptions.showsTitle = true
        menu.title = " "
        #expect(!menu.printsTitle && MenuCredit(menu) == nil)
    }

    @Test func whoHadWhatIsKeptWithTheMenu() throws {
        var night = PartyNight(menu: try menu(["mojito", "negroni", "daiquiri"], title: "Friday"))
        let drinks = night.menu.drinks
        for (drink, guest) in [(0, "Lin"), (0, "Lin"), (0, "安安"), (1, "")] { night.order(drinks[drink], for: guest) }
        var kept = night.menu
        #expect(kept.orders == nil, "What is sent out before tells nothing of it")
        kept.orders = night.had(in: .shared)
        #expect(kept.friends(for: drinks[0].id) == ["Lin", "安安"] && kept.friends(for: drinks[1].id).isEmpty)
        #expect(kept.orders?[drinks[1].id.uuidString]?.count == 1 && kept.orders?[drinks[2].id.uuidString] == nil, "A ring without a name, and none")
        #expect(kept.isValid && kept.duplicate().orders == nil)
        #expect(try JSONDecoder().decode(DrinkMenu.self, from: JSONEncoder().encode(kept)).orders == kept.orders)
        kept.take(off: drinks[0].id)
        #expect(kept.orders?.count == 1)
    }

    @Test func anEveningEndsInTheMorningNotAtMidnight() throws {
        let drink = try menu(["mojito"], title: L10n.tr("今晚"))
        var night = PartyNight(menu: drink, now: time(7, 19))
        #expect(!night.isOver(now: time(7, 23), calendar: calendar) && !night.isOver(now: time(8, 3), calendar: calendar))
        #expect(night.isOver(now: time(8, 7), calendar: calendar) && night.isOver(now: time(14, 20), calendar: calendar))
        // One more at two in the morning is still the same evening.
        night.order(drink.drinks[0], for: "Lin", now: time(8, 2))
        #expect(night.isOver(now: time(8, 7), calendar: calendar))
        #expect(night.name == L10n.date(time(7, 12), template: "MMMMd"))
        // Looking through it days later does not make it another one.
        night.invite(now: time(14, 20))
        #expect(night.isOver(now: time(14, 20), calendar: calendar) && night.stage == .bar)
        night.order(drink.drinks[0], for: "Mia", now: time(14, 20))
        #expect(!night.isOver(now: time(14, 21), calendar: calendar))
    }

    @Test func anEveningPlannedForADayWaitsForThatDay() throws {
        var menu = try menu(["mojito"], title: "Birthday")
        menu.date = time(10, 12)
        let night = PartyNight(menu: menu, now: time(7, 19))
        #expect(!night.isOver(now: time(9, 12), calendar: calendar) && !night.isOver(now: time(10, 23), calendar: calendar))
        #expect(night.isOver(now: time(11, 7), calendar: calendar) && night.name == "Birthday")
    }
}
