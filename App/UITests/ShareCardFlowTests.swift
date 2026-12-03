import XCTest

final class ShareCardFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    /// A drink goes out as its recipe card first; the classic card and the chalkboard are each a tap away.
    @MainActor func testRecipeShareOffersTheRecipeCardAndTheClassicCard() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "zh-Hans", "-route", "xiaojiudan://recipe/margarita"]
        app.launch()
        XCTAssertTrue(app.buttons["recipe.share"].waitForExistence(timeout: 10))
        app.buttons["recipe.share"].tap()
        let recipeCard = app.buttons["配方卡"], classic = app.buttons["经典卡"], save = app.buttons["存到相册"]
        XCTAssertTrue(recipeCard.waitForExistence(timeout: 8))
        XCTAssertTrue(recipeCard.isSelected)
        XCTAssertTrue(save.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        capture(app, "分享_配方卡_纸张")
        app.buttons["黑板"].tap()
        XCTAssertTrue(app.buttons["黑板"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        capture(app, "分享_配方卡_黑板")
        classic.tap()
        XCTAssertTrue(classic.wait(for: \.isSelected, toEqual: true, timeout: 5))
        XCTAssertTrue(save.isHittable)
        capture(app, "分享_经典卡_黑板")
    }
}
