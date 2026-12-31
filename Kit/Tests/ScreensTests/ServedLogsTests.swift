import Catalog
import Foundation
import Screens
import Testing

struct ServedLogsTests {
    private let evening = Date(timeIntervalSinceReferenceDate: 820_000_000.731)
    private func log(_ title: String, _ date: Date, _ note: String = "") -> LogEntry {
        LogEntry(id: UUID(), recipeID: nil, title: title, date: date, rating: 0, note: note, tags: [], photo: nil)
    }
    private func menu(_ date: Date?, guests: [String]?) -> DrinkMenu {
        var menu = DrinkMenu(title: "Tonight")
        (menu.date, menu.guests) = (date, guests)
        return menu
    }

    @Test func anEveningIsKnownByTheMomentItsMenuWasPutAway() {
        let own = log("Negroni", evening.addingTimeInterval(-3_600)), after = log("Negroni", evening.addingTimeInterval(1_200))
        let served = log("Negroni", evening, "和Lin")
        #expect(LogEntry.served(in: [after, served, own], menus: [menu(evening, guests: ["Lin"])]) == [served.id], "The host's own Negroni is not the friend's")
        let justBefore = log("Negroni", evening.addingTimeInterval(-0.02))
        #expect(LogEntry.served(in: [served, justBefore], menus: [menu(evening, guests: ["Lin"])]) == [served.id], "Their own, written down a moment before")
        #expect(LogEntry.served(in: [served], menus: [menu(evening, guests: nil)]).isEmpty, "A menu that is only dated had no friends")
        let restored = Date(timeIntervalSinceReferenceDate: evening.timeIntervalSinceReferenceDate.rounded(.down))
        #expect(LogEntry.served(in: [served], menus: [menu(restored, guests: ["Lin"])]) == [served.id], "An archive drops the fraction of a second")
    }

    @Test func anEveningIsStillOneWithoutItsMenu() {
        let two = [log("Mojito", evening, "和Lin、Mia"), log("Negroni", evening, "和Lin、Mia")]
        #expect(LogEntry.served(in: two, menus: []) == Set(two.map(\.id)))
        #expect(LogEntry.served(in: [log("Mojito", evening), log("Negroni", evening)], menus: []).isEmpty, "Two drinks set to one time by hand")
    }
}
