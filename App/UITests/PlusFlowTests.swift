import XCTest

/// UI coverage is independent of simulated transaction controls. PlusStoreTests exercises verified StoreKit transactions.
final class PlusFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testSettingsPaywallShowsBenefitsAndCanBeDismissed() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-seed-journal", "-app-language", "en",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-route", "xiaojiudan://tab/menu"]
        app.launch()
        XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 10))
        app.buttons["menu.settings"].tap()
        let entry = app.buttons["settings.plus"]
        for _ in 0..<5 where !entry.isHittable { app.swipeUp() }
        XCTAssertTrue(entry.isHittable)
        entry.tap()
        XCTAssertTrue(app.buttons["plus.restore"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Make room for more."].exists)
        for title in ["Privacy Policy", "Terms of Use"] {
            XCTAssertTrue(app.links[title].exists || app.buttons[title].exists, "Missing actionable link: \(title)")
        }
        XCTAssertTrue(app.staticTexts["One payment. No subscription."].exists)
        inspect(app, name: "Menulet Plus paywall English")
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings.close"].exists)
    }

    @MainActor func testThirdRecipePaywallKeepsDraftWhenDismissed() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-seed-two-recipes"]
        app.launch()
        XCTAssertTrue(app.buttons["写配方"].waitForExistence(timeout: 10))
        app.buttons["写配方"].tap()
        let name = app.textFields["recipe-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap(); name.typeText("Third draft\n")
        app.buttons["添加材料"].tap()
        let search = app.textFields["ink.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("gin")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '金酒'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["金酒用量"].waitForExistence(timeout: 5))
        app.buttons["recipe-save"].tap()
        XCTAssertTrue(app.buttons["plus.restore"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["前两款个人配方免费，买断后继续收藏自己的创作。"].exists)
        inspect(app, name: "第三款配方付费墙")
        // The composer is still presented underneath; close only the topmost paywall.
        app.buttons.matching(identifier: "sheet.close").allElementsBoundByIndex.last!.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Third draft")
        XCTAssertTrue(app.buttons["金酒用量"].exists)
        app.buttons["recipe-save"].tap()
        XCTAssertTrue(app.buttons["plus.restore"].waitForExistence(timeout: 5), "Dismissing the paywall must not accidentally save a third recipe")
    }

    @MainActor private func inspect(_ app: XCUIApplication, name: String) {
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = name; image.lifetime = .keepAlways; add(image)
    }
}
