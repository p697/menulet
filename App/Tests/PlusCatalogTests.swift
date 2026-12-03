import StoreKit
import XCTest
@testable import Xiaojiudan

@MainActor
final class PlusCatalogTests: XCTestCase {
    func testConcurrentFailuresStopAtTwoAndManualRetryStartsANewLookup() async {
        let store = PlusStore()
        var attempts = 0
        let lookup: @MainActor () async throws -> [Product] = {
            attempts += 1
            if attempts.isMultiple(of: 2) { throw URLError(.timedOut) }
            return []
        }
        async let first: Void = store.loadProduct(using: lookup)
        async let second: Void = store.loadProduct(using: lookup)
        _ = await (first, second)
        XCTAssertEqual(attempts, 2)
        XCTAssertTrue(store.productUnavailable)
        XCTAssertFalse(store.loadingProduct)
        await store.purchase()
        XCTAssertFalse(store.hasPlus)
        await store.loadProduct(using: lookup)
        XCTAssertEqual(attempts, 4)
        XCTAssertTrue(store.productUnavailable)
    }
}
