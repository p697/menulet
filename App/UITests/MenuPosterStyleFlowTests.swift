import XCTest

final class MenuPosterStyleFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    @MainActor func testAPlainPrintKeepsThePaperChosenForIt() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-menus", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        app.openPrint()
        app.choosePainting("list")
        let paper = app.buttons["menu.paper.kraft"]
        XCTAssertTrue(paper.waitForExistence(timeout: 5))
        paper.tap()
        XCTAssertTrue(paper.wait(for: \.isSelected, toEqual: true, timeout: 5))
        app.buttons["返回"].firstMatch.tap()
        app.openPrint()
        app.buttons["menus.painting"].tap()
        XCTAssertTrue(paper.waitForExistence(timeout: 5))
        XCTAssertTrue(paper.isSelected)
    }

    /// A menu printed in an older style only tries a painting on. It is kept or taken back by the reader's own word.
    @MainActor func testAnOlderPrintTriesAPaintingBeforeKeepingIt() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-menus", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        app.openPrint()
        // New menus are painted, so this one is first put back to a plain list.
        app.choosePainting("list")
        app.buttons["返回"].firstMatch.tap()
        app.openPrint()
        let style = app.buttons["menus.painting"]
        XCTAssertTrue(style.wait(for: \.isHittable, toEqual: true, timeout: 8))
        let original = style.value as? String
        app.choosePainting("dusk")
        XCTAssertTrue(app.buttons["menus.revert"].waitForExistence(timeout: 5) && app.buttons["menus.apply"].exists)
        RunLoop.current.run(until: .now + 1.5)
        app.buttons["menus.revert"].tap()
        XCTAssertTrue(app.buttons["menus.revert"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(style.value as? String, original)

        app.choosePainting("dusk")
        let tried = style.value as? String
        XCTAssertNotEqual(tried, original)
        XCTAssertFalse(app.buttons["menus.add"].exists, "A print only tried on is not changed")
        app.buttons["menus.apply"].tap()
        XCTAssertTrue(app.buttons["menus.add"].waitForExistence(timeout: 5))
        XCTAssertEqual(style.value as? String, tried)
        XCTAssertFalse(app.buttons["menus.revert"].exists)
    }
}
