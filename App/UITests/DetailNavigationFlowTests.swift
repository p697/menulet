import XCTest

/// Full-screen details cover a stable tab hierarchy and own their follow/log child flows.
final class DetailNavigationFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(route: String? = nil, journal: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet"]
        if journal { app.launchArguments.append("-seed-journal") }
        if let route { app.launchArguments += ["-route", route] }
        app.launch()
        return app
    }

    @MainActor func testHomeDetailOwnsChildFlowsAndReturnsToTheSameCard() {
        let app = launch()
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '今晚这一杯'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let originalFrame = card.frame
        for _ in 0..<2 {
            card.tap()
            XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.tabBars.buttons["配方"].isHittable)

            app.buttons["recipe.log"].tap()
            XCTAssertTrue(app.buttons["sheet.close"].waitForExistence(timeout: 5))
            app.buttons["sheet.close"].tap()
            XCTAssertTrue(app.buttons["sheet.close"].waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["detail.close"].isHittable)

            app.buttons["recipe.follow"].tap()
            XCTAssertTrue(app.buttons["follow.close"].waitForExistence(timeout: 5))
            app.buttons["follow.close"].tap()
            XCTAssertTrue(app.buttons["follow.close"].waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["detail.close"].isHittable)
            app.buttons["detail.close"].tap()
            XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.tabBars.buttons["配方"].isHittable)
            XCTAssertEqual(card.frame.minY, originalFrame.minY, accuracy: 1)
            XCTAssertEqual(card.frame.height, originalFrame.height, accuracy: 1)
        }
    }

    @MainActor func testTonightDetailPreservesTheFilteredPage() {
        let app = launch(route: "xiaojiudan://tab/tonight")
        let drink = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '金汤力，'")).firstMatch
        XCTAssertTrue(drink.waitForExistence(timeout: 10))
        app.buttons["金酒"].firstMatch.tap()
        let originalFrame = drink.frame
        drink.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 5))
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["现在就能调"].exists)
        XCTAssertTrue(app.tabBars.buttons["配方"].isHittable)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '莫吉托，'")).firstMatch.exists)
        XCTAssertEqual(drink.frame.minY, originalFrame.minY, accuracy: 1)
    }

    @MainActor func testJournalDetailReturnsToTheSameTimelinePosition() {
        let app = launch(route: "xiaojiudan://tab/journal", journal: true)
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS '金汤力' AND label CONTAINS '颗星'")).firstMatch
        XCTAssertTrue(app.buttons["记一杯"].waitForExistence(timeout: 10))
        for _ in 0..<5 where !entry.isHittable { app.swipeUp() }
        XCTAssertTrue(entry.isHittable)
        let originalFrame = entry.frame
        entry.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["记录"].isHittable)
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["记录"].isHittable)
        XCTAssertEqual(entry.frame.minY, originalFrame.minY, accuracy: 1)
    }

    @MainActor func testCabinetSelectionKeepsTheTabBarAvailable() {
        let app = launch(route: "xiaojiudan://tab/cabinet")
        XCTAssertTrue(app.buttons["选择"].waitForExistence(timeout: 10))
        app.buttons["选择"].tap()
        XCTAssertTrue(app.buttons["cabinet-remove-picked"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["酒柜"].isHittable)
        app.buttons["完成"].tap()
        XCTAssertTrue(app.buttons["cabinet-remove-picked"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["酒柜"].isHittable)
    }
}
