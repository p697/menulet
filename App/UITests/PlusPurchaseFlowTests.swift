import StoreKit
import StoreKitTest
import XCTest

/// Isolated local StoreKit UI acceptance. Never signs into an Apple Account or uses a physical device.
final class PlusPurchaseFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func session() throws -> SKTestSession {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Purchase UI acceptance runs only on an isolated simulator.")
        #else
        let os = ProcessInfo.processInfo.operatingSystemVersion
        try XCTSkipIf(os.majorVersion == 26 && os.minorVersion == 5,
                      "iOS 26.5 has a StoreKitTest control-service defect. Use the isolated iOS 26.2 simulator.")
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Menulet", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        return session
        #endif
    }

    private func purchases(in session: SKTestSession) -> [SKTestTransaction] {
        session.allTransactions().filter { $0.state == .purchased || $0.state == .restored }
    }

    @MainActor private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "zh-Hans",
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"] + extra
        app.launch()
        return app
    }

    @MainActor private func waitUntil(_ condition: () -> Bool) async throws -> Bool {
        for _ in 0..<100 {
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    @MainActor private func openSettingsPaywall(_ app: XCUIApplication) {
        app.openSettings()
        XCTAssertTrue(app.buttons["settings.plus"].waitForExistence(timeout: 10))
        app.buttons["settings.plus"].tap()
        XCTAssertTrue(app.buttons["plus.restore"].waitForExistence(timeout: 10))
    }

    @MainActor private func inspect(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor func testPurchaseCancelRestoreRelaunchAndRefundInUI() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let app = launch()
        openSettingsPaywall(app)
        let ready = try await waitUntil { app.buttons["plus.purchase"].isEnabled }
        XCTAssertTrue(ready)
        XCTAssertTrue(app.buttons["plus.purchase"].label.contains("9.99"))

        app.buttons["plus.restore"].tap()
        XCTAssertTrue(app.staticTexts["这个 Apple 账户下还没有这项购买。"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["plus.owned"].exists)
        inspect(app, "Local StoreKit - restore without purchase")

        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        app.buttons["plus.purchase"].tap()
        let cancelled = try await waitUntil { app.buttons["plus.purchase"].isEnabled }
        XCTAssertTrue(cancelled)
        XCTAssertTrue(purchases(in: session).isEmpty, "A cancelled attempt must not produce a successful transaction")
        XCTAssertFalse(app.buttons["plus.owned"].exists)

        try await session.setSimulatedError(nil, forAPI: .purchase)
        session.resetToDefaultState()
        session.disableDialogs = true
        app.buttons["plus.purchase"].tap()
        let purchased = try await waitUntil { app.buttons["settings.plus"].label.contains("已买断") }
        XCTAssertTrue(purchased, "Successful purchase dismisses the paywall and updates Settings")
        XCTAssertEqual(purchases(in: session).count, 1)

        app.terminate()
        app.launch()
        openSettingsPaywall(app)
        XCTAssertTrue(app.buttons["plus.owned"].waitForExistence(timeout: 10))
        app.buttons["plus.restore"].tap()
        XCTAssertTrue(app.staticTexts["购买已恢复。"].waitForExistence(timeout: 10))
        XCTAssertEqual(purchases(in: session).count, 1, "Restoration must not make another purchase")
        inspect(app, "Local StoreKit - restored after relaunch")

        let transaction = try XCTUnwrap(purchases(in: session).first)
        try session.refundTransaction(identifier: transaction.identifier)
        XCTAssertTrue(app.buttons["plus.purchase"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["plus.owned"].exists)
        inspect(app, "Local StoreKit - refund removes entitlement")
    }

    @MainActor func testBuyingFromAPaintingGoesOnToTheFirstFriend() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let app = launch(["-skip-onboarding", "-route", "xiaojiudan://tab/drinkMenus"])
        let party = app.buttons["menus.party"]
        XCTAssertTrue(party.waitForExistence(timeout: 10))
        party.tap()
        let lily = app.buttons["party.style.lily"]
        XCTAssertTrue(lily.waitForExistence(timeout: 10))
        for _ in 0..<4 where !lily.isHittable { app.buttons["party.style.window"].swipeLeft() }
        lily.tap()
        app.buttons["party.order"].tap()
        let ready = try await waitUntil { app.buttons["plus.purchase"].isEnabled }
        XCTAssertTrue(ready)
        app.buttons["plus.purchase"].tap()
        XCTAssertTrue(app.textFields["party.name"].waitForExistence(timeout: 10), "The purchase goes on with what was asked for")
        XCTAssertFalse(app.buttons["plus.purchase"].exists)
        XCTAssertEqual(purchases(in: session).count, 1)
    }
}
