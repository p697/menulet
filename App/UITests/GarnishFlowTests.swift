import XCTest

final class GarnishFlowTests: XCTestCase {
    @MainActor func testComposerGarnishesStaySelectableInCombinations() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-skip-onboarding", "-app-language", "zh-Hans"]
        app.launch()
        XCTAssertTrue(app.buttons["studio.tab.journal"].waitForExistence(timeout: 12))
        app.buttons["studio.tab.journal"].tap()
        app.buttons["folio.creations"].tap()
        XCTAssertTrue(app.buttons["写配方"].waitForExistence(timeout: 10))
        app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        XCTAssertTrue(app.textFields["recipe-name"].waitForExistence(timeout: 5))
        let control = app.buttons["recipe.garnish"]
        for title in ["柠檬片", "青柠片", "橙片"] {
            control.tap()
            let option = app.buttons[title]
            XCTAssertTrue(option.waitForExistence(timeout: 4))
            option.tap()
            XCTAssertTrue(option.waitForNonExistence(timeout: 4))
            XCTAssertTrue(control.label.contains(title))
        }
        control.tap()
        app.buttons["柠檬片"].tap()
        XCTAssertTrue(app.buttons["柠檬片"].waitForNonExistence(timeout: 4))
        XCTAssertFalse(control.label.contains("柠檬片"))
        XCTAssertTrue(control.label.contains("青柠片"))
    }
}
