import Catalog
import Engine
import StoreKit
import StoreKitTest
import XCTest
@testable import Xiaojiudan

/// Real StoreKit transactions signed by the Xcode test environment; never charges an Apple Account.
final class PlusStoreTests: XCTestCase {
    @MainActor private func session() throws -> SKTestSession {
        #if targetEnvironment(simulator)
        let os = ProcessInfo.processInfo.operatingSystemVersion
        try XCTSkipIf(os.majorVersion == 26 && os.minorVersion == 5,
                      "iOS 26.5 simulator StoreKitTest returns SKInternalErrorDomain 3. Run on iOS 26.6 or a supported runtime; see developer.apple.com/forums/thread/826971.")
        #endif
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Menulet", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        return session
    }

    @MainActor func testCatalogRetryRecoversWithoutBuying() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let products = try await StoreKit.Product.products(for: [PlusAccess.productID])
        let expected = try XCTUnwrap(products.first { $0.id == PlusAccess.productID })
        let store = PlusStore()
        for initiallyThrows in [false, true] {
            var attempts = 0
            await store.loadProduct {
                attempts += 1
                if attempts == 1 {
                    if initiallyThrows { throw URLError(.networkConnectionLost) }
                    return []
                }
                return products
            }
            XCTAssertEqual(attempts, 2)
            XCTAssertEqual(store.product?.id, expected.id)
            XCTAssertEqual(store.product?.displayPrice, expected.displayPrice)
            XCTAssertFalse(store.productUnavailable)
        }
        XCTAssertFalse(store.hasPlus)
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    @MainActor func testPurchaseRepeatRestoreRelaunchAndRefund() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let store = PlusStore()
        await store.start()
        await store.loadProduct()
        XCTAssertFalse(store.hasPlus)
        XCTAssertEqual(store.product?.price, Decimal(string: "9.99"))
        XCTAssertEqual(store.product?.type, .nonConsumable)
        await store.purchase()
        XCTAssertTrue(store.hasPlus)
        XCTAssertNil(store.action)
        await store.purchase()
        XCTAssertEqual(session.allTransactions().count, 1, "An owned non-consumable must not initiate another purchase")
        let reopened = PlusStore()
        await reopened.start()
        // Xcode's local receipt cache can publish the transaction after purchase() returns.
        for _ in 0..<40 where !reopened.hasPlus {
            try await Task.sleep(for: .milliseconds(100))
            await reopened.refreshEntitlements()
        }
        XCTAssertTrue(reopened.hasPlus, "A new store instance reads the cached verified entitlement")
        await reopened.restore()
        XCTAssertTrue(reopened.hasPlus)
        let transaction = try XCTUnwrap(session.allTransactions().first)
        try session.refundTransaction(identifier: transaction.identifier)
        for _ in 0..<40 where reopened.hasPlus { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertFalse(reopened.hasPlus, "Transaction updates revoke refunded access without an app restart")
    }

    @MainActor func testRestoreWithoutAPurchaseDoesNotGrantAccess() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let store = PlusStore()
        await store.start()
        await store.restore()
        XCTAssertFalse(store.hasPlus)
        XCTAssertNotNil(store.message)
        XCTAssertFalse(store.isBusy)
    }

    @MainActor func testCancelledAndFailedPurchasesKeepAccessLockedAndAllowRetry() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let store = PlusStore()
        await store.start()
        await store.loadProduct()
        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        await store.purchase()
        XCTAssertFalse(store.hasPlus)
        XCTAssertNil(store.message)
        XCTAssertFalse(store.isBusy)
        try await session.setSimulatedError(.generic(.notAvailableInStorefront), forAPI: .purchase)
        await store.purchase()
        XCTAssertFalse(store.hasPlus)
        XCTAssertNotNil(store.message)
        try await session.setSimulatedError(nil, forAPI: .purchase)
        session.resetToDefaultState()
        session.disableDialogs = true
        await store.loadProduct()
        await store.purchase()
        XCTAssertTrue(store.hasPlus, store.message ?? "No purchase error was shown")
    }

    @MainActor func testPendingApprovalUnlocksThroughTransactionUpdates() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        session.askToBuyEnabled = true
        let store = PlusStore()
        await store.start()
        await store.loadProduct()
        await store.purchase()
        XCTAssertFalse(store.hasPlus)
        XCTAssertNotNil(store.message)
        XCTAssertFalse(store.isBusy)
        let pending = try XCTUnwrap(session.allTransactions().first { $0.pendingAskToBuyConfirmation })
        try session.approveAskToBuyTransaction(identifier: pending.identifier)
        for _ in 0..<40 where !store.hasPlus { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(store.hasPlus)
    }

    @MainActor func testUnverifiedTransactionNeverGrantsAccess() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let store = PlusStore()
        await store.start()
        await store.loadProduct()
        try await session.setSimulatedError(.verification(.invalidSignature), forAPI: .verification)
        await store.purchase()
        XCTAssertFalse(store.hasPlus)
        XCTAssertNotNil(store.message)
        try await session.setSimulatedError(nil, forAPI: .verification)
        await store.restore()
        XCTAssertTrue(store.hasPlus)
    }

    @MainActor func testStoreAndRestoreFailuresRecoverWithoutGrantingAccess() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let store = PlusStore()
        await store.start()
        try await session.setSimulatedError(.generic(.notAvailableInStorefront), forAPI: .loadProducts)
        await store.loadProduct()
        XCTAssertTrue(store.productUnavailable)
        XCTAssertNil(store.product)
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        await store.loadProduct()
        XCTAssertFalse(store.productUnavailable)
        XCTAssertNotNil(store.product)
        try await session.setSimulatedError(.generic(.notAvailableInStorefront), forAPI: .appStoreSync)
        await store.restore()
        XCTAssertFalse(store.hasPlus)
        XCTAssertNotNil(store.message)
        XCTAssertFalse(store.isBusy)
    }
}
