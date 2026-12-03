import XCTest

/// Bringing a cabinet over from another app: what is read waits for review, and only the picker's 放进酒柜 stores it.
final class ImportFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testAPastedListIsReviewedThenCircled() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-route", "xiaojiudan://tab/cabinet"]
        app.launch()
        XCTAssertTrue(app.buttons["添加材料"].waitForExistence(timeout: 10)); app.buttons["添加材料"].tap()
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5)); search.tap()
        search.typeText("Campari, Limes, Angostura Bitters, Grandpa Joe's Hooch")
        let read = app.buttons["逐样认一认"]
        XCTAssertTrue(read.waitForExistence(timeout: 5)); read.tap()

        // Campari is at home already; limes and bitters are new; the line nothing matches waits below, as written.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '读到'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Grandpa Joe's Hooch"].exists)
        let keep = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '放进酒柜 '")).firstMatch
        XCTAssertEqual(keep.label, "放进酒柜 2 样")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "清单待确认"; shot.lifetime = .keepAlways; add(shot)
        keep.tap()

        // Circled in the picker, stored with its own 放进酒柜.
        let save = app.buttons["放进酒柜"]
        XCTAssertTrue(save.waitForExistence(timeout: 5)); save.tap()
        let lime = app.buttons["青柠"]
        for _ in 0..<6 where !lime.exists { app.swipeUp() }
        XCTAssertTrue(lime.waitForExistence(timeout: 5))
    }
}
