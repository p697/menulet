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
        app.writeRecipe()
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
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '前两款个人配方免费，买断后继续收藏自己的创作。'")).firstMatch.exists)
        inspect(app, name: "第三款配方付费墙")
        // The composer is still presented underneath; close only the topmost paywall.
        app.buttons.matching(identifier: "sheet.close").allElementsBoundByIndex.last!.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        assertValue(name, "Third draft")
        XCTAssertTrue(app.buttons["金酒用量"].exists)
        app.buttons["recipe-save"].tap()
        XCTAssertTrue(app.buttons["plus.restore"].waitForExistence(timeout: 5), "Dismissing the paywall must not accidentally save a third recipe")
    }

    @MainActor func testCounterKeepsTheNamedGlassWhenDismissingPlus() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-reset-coast", "-skip-onboarding", "-seed-two-recipes", "-app-language", "zh-Hans"]
        app.launch()
        app.openCounter()
        func tap(_ name: String) {
            let item = app.buttons["bar." + name].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 8))
            item.tap()
        }
        for item in ["item.lemon_juice", "item.soda_water", "item.mint", "serve", "save", "rename"] { tap(item) }
        let title = app.textFields["bar.name"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("Blue Hour")
        assertValue(title, "Blue Hour")
        tap("confirmSave")
        XCTAssertTrue(app.buttons["plus.restore"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Blue Hour"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '前两款个人配方免费，买断后继续收藏自己的创作。'")).firstMatch.exists)
        inspect(app, name: "海岸酒馆_第三杯_作品与权益")
        let close = try XCTUnwrap(app.buttons.matching(identifier: "sheet.close").allElementsBoundByIndex.last)
        close.tap()
        XCTAssertTrue(app.buttons["plus.restore"].waitForNonExistence(timeout: 6))
        XCTAssertTrue(title.wait(for: \.isHittable, toEqual: true, timeout: 6))
        assertValue(title, "Blue Hour")
        tap("sheet.close")
        tap("resume")
        tap("item.mint")
        tap("item.mint")
        tap("serve")
        tap("save")
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        assertValue(title, "Blue Hour")
        tap("confirmSave")
        XCTAssertTrue(app.buttons["plus.restore"].waitForExistence(timeout: 6))
    }

    @MainActor private func inspect(_ app: XCUIApplication, name: String) {
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = name; image.lifetime = .keepAlways; add(image)
    }
}
