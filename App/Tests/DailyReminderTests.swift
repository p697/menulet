import Catalog
import Engine
import Foundation
import Testing
@testable import Xiaojiudan

@MainActor struct DailyReminderTests {
    private let calendar = Calendar.current

    @Test func onlyWhatIsStillToComeIsAnnounced() throws {
        let catalog = Catalog.shared
        let today = Day(year: 2026, month: 12, day: 30)
        let picks = ["negroni", "mojito", "paloma"].enumerated().map { DailyPick(day: today.adding($0.offset), recipe: $0.element, reason: .known) }
        let noon = try #require(calendar.date(bySettingHour: 12, minute: 0, second: 0, of: today.date))
        let night = try #require(calendar.date(bySettingHour: 22, minute: 0, second: 0, of: today.date))
        let notes = DailyReminder.notes(for: picks, poured: false, hour: 19, now: noon, catalog: catalog)
        #expect(notes.map(\.title) == ["negroni", "mojito", "paloma"].compactMap { catalog.recipe($0)?.name })
        #expect(notes.allSatisfy { $0.at.hour == 19 } && Set(notes.map(\.id)).count == 3)
        #expect(DailyReminder.notes(for: picks, poured: true, hour: 19, now: noon, catalog: catalog).count == 2, "Today's glass is already full")
        #expect(DailyReminder.notes(for: picks, poured: false, hour: 19, now: night, catalog: catalog).count == 2, "Today's hour is past")
    }
}
