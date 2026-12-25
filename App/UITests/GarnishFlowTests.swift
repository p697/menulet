import XCTest

final class GarnishFlowTests: XCTestCase {
    @MainActor func testComposerGarnishesStaySelectableInCombinations() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-skip-onboarding", "-app-language", "zh-Hans"]
        app.launch()
        app.writeRecipe()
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
