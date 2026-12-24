import XCTest

/// Full-screen details cover a stable page and own their follow/log child flows.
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
        let card = app.buttons["home.recipe"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let originalFrame = card.frame
        for _ in 0..<2 {
            card.tap()
            XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["home.colours"].isHittable)

            let log = app.buttons["recipe.log"]
            if log.frame.maxY >= app.buttons["recipe.mix"].frame.minY {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).press(forDuration: 0.1,
                    thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)), withVelocity: .slow, thenHoldForDuration: 0.3)
            }
            XCTAssertTrue(log.isHittable)
            log.tap()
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
            XCTAssertTrue(app.buttons["home.colours"].isHittable)
            XCTAssertEqual(card.frame.minY, originalFrame.minY, accuracy: 1)
            XCTAssertEqual(card.frame.height, originalFrame.height, accuracy: 1)
        }
    }

    @MainActor func testTonightDetailPreservesTheFilteredPage() {
        let app = launch()
        app.openChapter(.tonight)
        let mojito = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '莫吉托，'")).firstMatch
        XCTAssertTrue(mojito.waitForExistence(timeout: 10))
        app.buttons["金酒"].firstMatch.tap()
        XCTAssertTrue(mojito.waitForNonExistence(timeout: 5))
        let drink = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '金汤力，'")).firstMatch
        for _ in 0..<5 where !drink.isHittable { app.swipeUp() }
        XCTAssertTrue(drink.isHittable)
        let originalFrame = drink.frame
        drink.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 5))
        XCTAssertFalse(drink.isHittable)
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(drink.isHittable)
        XCTAssertFalse(mojito.exists)
        XCTAssertEqual(drink.frame.minY, originalFrame.minY, accuracy: 1)
    }

    @MainActor func testJournalDetailReturnsToTheSameTimelinePosition() {
        let app = launch(route: "xiaojiudan://tab/journal", journal: true)
        XCTAssertTrue(app.buttons["folio.journal"].waitForExistence(timeout: 10))
        app.buttons["folio.journal"].tap()
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS '金汤力' AND label CONTAINS '颗星'")).firstMatch
        XCTAssertTrue(app.buttons["记一杯"].waitForExistence(timeout: 10))
        for _ in 0..<5 where !entry.isHittable { app.swipeUp() }
        XCTAssertTrue(entry.isHittable)
        let originalFrame = entry.frame
        entry.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["chapter.back"].isHittable)
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["chapter.back"].isHittable)
        XCTAssertEqual(entry.frame.minY, originalFrame.minY, accuracy: 1)
    }

    @MainActor func testCabinetSelectionKeepsTheWayBack() {
        let app = launch(route: "xiaojiudan://tab/cabinet")
        XCTAssertTrue(app.buttons["选择"].waitForExistence(timeout: 10))
        app.buttons["选择"].tap()
        XCTAssertTrue(app.buttons["cabinet-remove-picked"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["chapter.back"].isHittable)
        app.buttons["完成"].tap()
        XCTAssertTrue(app.buttons["cabinet-remove-picked"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["chapter.back"].isHittable)
    }
}
