import Engine
import Testing
@testable import Screens

@Suite struct PlusPaintingsTests {
    /// Every painting has one place, and the first to dry hangs in the middle.
    @Test func eachPaintingHasOnePlaceFromTheMiddleOut() {
        for count in 3...20 {
            let rows = PlusPaintings.rows(of: count)
            #expect(rows.flatMap { $0 }.sorted() == Array(0..<count))
            #expect(rows[1].contains(0))
            #expect((rows.map(\.count).max() ?? 0) - (rows.map(\.count).min() ?? 0) <= 1)
        }
        #expect(PlusPaintings.rows(of: PlusAccess.paintings.count).map(\.count) == [4, 5, 4])
    }
}
