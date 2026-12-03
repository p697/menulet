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
}
