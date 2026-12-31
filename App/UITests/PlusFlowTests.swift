import XCTest

/// UI coverage is independent of simulated transaction controls. PlusStoreTests exercises verified StoreKit transactions.
final class PlusFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testSettingsPaywallShowsBenefitsAndCanBeDismissed() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-seed-journal", "-app-language", "en",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-route", "xiaojiudan://tab/menu"]
        app.launch()
        app.openSettings()
        let entry = app.buttons["settings.plus"]
        for _ in 0..<5 where !entry.isHittable { app.swipeUp() }
        XCTAssertTrue(entry.isHittable)
        entry.tap()
        XCTAssertTrue(app.buttons["plus.restore"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["More ways to paint"].exists)
        for title in ["Privacy Policy", "Terms of Use"] {
            XCTAssertTrue(app.links[title].exists || app.buttons[title].exists, "Missing actionable link: \(title)")
        }
        XCTAssertTrue(app.staticTexts["One payment. No subscription."].exists)
        inspect(app, name: "Menulet Plus paywall English")
        // A painting is taken off the wall, leafed through and pulled down again; what is under it stays where it is.
        let hung = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plus.painting.'")).firstMatch
        XCTAssertTrue(hung.waitForExistence(timeout: 5))
        hung.tap()
        let held = app.descendants(matching: .any)["plus.painting"].firstMatch
        XCTAssertTrue(held.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["plus.restore"].exists)
        let first = held.label
        inspect(app, name: "A Plus painting as wide as the page")
        held.swipeLeft()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'plus.painting' AND label != %@", first)).firstMatch.waitForExistence(timeout: 5))
        held.swipeDown()
        XCTAssertTrue(held.waitForNonExistence(timeout: 5))
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings.close"].exists)
    }

    /// A Plus painting can be tried freely; it asks only when the menu goes to a friend, and nothing is lost by saying no.
    @MainActor func testAPlusPaintingAsksOnlyWhenTheMenuIsHandedOver() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-cabinet", "-app-language", "zh-Hans", "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        let party = app.buttons["menus.party"]
        XCTAssertTrue(party.waitForExistence(timeout: 10))
        party.tap()
        let lily = app.buttons["party.style.lily"]
        XCTAssertTrue(lily.waitForExistence(timeout: 10))
        for _ in 0..<4 where !lily.isHittable { app.buttons["party.style.window"].swipeLeft() }
        lily.tap()
        XCTAssertFalse(app.buttons["plus.restore"].exists)
        // Sending the invitation asks at the same moment as handing over the menu: when it goes out.
        app.buttons["party.share"].tap()
        XCTAssertTrue(app.buttons["menu.share-image"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["plus.restore"].exists)
        app.buttons["menu.share-image"].tap()
        XCTAssertTrue(app.buttons["plus.restore"].waitForExistence(timeout: 10))
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(app.buttons["plus.restore"].waitForNonExistence(timeout: 5))
        if app.buttons["menu.share-image"].exists { app.buttons["关闭"].firstMatch.tap() }
        XCTAssertTrue(app.buttons["party.order"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        app.buttons["party.order"].tap()
        XCTAssertTrue(app.buttons["plus.restore"].waitForExistence(timeout: 10))
        inspect(app, name: "Plus painting asked for on the way to a friend")
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(lily.waitForExistence(timeout: 5))
        XCTAssertTrue(lily.isSelected)
        for _ in 0..<4 where !app.buttons["party.style.window"].isHittable { lily.swipeRight() }
        app.buttons["party.style.window"].tap()
        app.buttons["party.order"].tap()
        XCTAssertTrue(app.textFields["party.name"].waitForExistence(timeout: 5), "A free painting goes straight to the first friend")
    }

    @MainActor private func inspect(_ app: XCUIApplication, name: String) {
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = name; image.lifetime = .keepAlways; add(image)
    }
}
