import Catalog
import Foundation
import Testing
@testable import Screens

struct JournalDateTests {
    @Test func weekdayNamesStartWhereTheWeekStarts() {
        L10n.$override.withValue("en") {
            #expect(JournalDate.weekdays(startingOn: 1) == ["S", "M", "T", "W", "T", "F", "S"])
            #expect(JournalDate.weekdays(startingOn: 2) == ["M", "T", "W", "T", "F", "S", "S"])
        }
    }

    @Test func aMomentNamesItsYearOnlyOnceItIsAnother() throws {
        let calendar = Calendar.current
        let drunk = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 20, minute: 15)))
        let later = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 2)))
        L10n.$override.withValue("zh-Hans") {
            let moment = JournalDate.moment(drunk, today: drunk)
            #expect(moment.hasPrefix("12月24日") && moment.hasSuffix("15"))
            #expect(JournalDate.moment(drunk, today: later).hasPrefix("2026年12月24日"))
        }
    }
}
