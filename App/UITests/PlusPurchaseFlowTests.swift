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

    @MainActor private func launch(twoRecipes: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "zh-Hans",
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        if twoRecipes { app.launchArguments += ["-seed-two-recipes"] }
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
        XCTAssertTrue(app.buttons["studio.tab.journal"].waitForExistence(timeout: 10))
        app.buttons["studio.tab.journal"].tap()
        XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 10))
        app.buttons["menu.settings"].tap()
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

    @MainActor func testThirdRecipePurchaseContinuesSavingTheDraft() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let app = launch(twoRecipes: true)
        XCTAssertTrue(app.buttons["studio.tab.journal"].waitForExistence(timeout: 10))
        app.buttons["studio.tab.journal"].tap()
        app.buttons["folio.creations"].tap()
        XCTAssertTrue(app.buttons["写配方"].waitForExistence(timeout: 10))
        app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        let name = app.textFields["recipe-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Plus UI third recipe\n")
        app.buttons["添加材料"].tap()
        let search = app.textFields["ink.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("gin")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '金酒'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["金酒用量"].waitForExistence(timeout: 5))
        app.buttons["recipe-save"].tap()
        XCTAssertTrue(app.staticTexts["前两款个人配方免费，买断后继续收藏自己的创作。"].waitForExistence(timeout: 5))
        let ready = try await waitUntil { app.buttons["plus.purchase"].isEnabled }
        XCTAssertTrue(ready)
        app.buttons["plus.purchase"].tap()
        XCTAssertTrue(app.staticTexts["Plus UI third recipe"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["recipe-more"].waitForExistence(timeout: 10),
                      "Saving the third recipe opens its detail screen")
        XCTAssertFalse(name.exists, "The editor must close after saving")
        XCTAssertFalse(app.buttons["plus.purchase"].exists)
        XCTAssertEqual(purchases(in: session).count, 1)
        inspect(app, "Local StoreKit - third recipe saved after purchase")
    }

    @MainActor func testAlcoholFreeCollectionUnlocksAndRelocksOnRefund() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let app = launch()
        let collection = app.buttons["collection.alcohol-free"]
        XCTAssertTrue(app.buttons["home.shelf"].waitForExistence(timeout: 10))
        app.buttons["home.shelf"].tap()
        for _ in 0..<5 where !collection.isHittable {
            let rail = app.scrollViews["home.spirits"]
            rail.swipeLeft()
        }
        XCTAssertTrue(collection.isHittable)
        collection.tap()
        XCTAssertTrue(app.staticTexts["把不含酒精的好滋味，也写进今晚。"].waitForExistence(timeout: 10))
        let ready = try await waitUntil { app.buttons["plus.purchase"].isEnabled }
        XCTAssertTrue(ready)
        app.buttons["plus.purchase"].tap()
        XCTAssertTrue(app.staticTexts["无酒精也好喝"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["plus.purchase"].exists)
        inspect(app, "Local StoreKit - alcohol-free collection unlocked")
        let transaction = try XCTUnwrap(purchases(in: session).first)
        try session.refundTransaction(identifier: transaction.identifier)
        XCTAssertTrue(app.buttons["plus.purchase"].waitForExistence(timeout: 10))
        inspect(app, "Local StoreKit - alcohol-free collection locked after refund")
    }
}
