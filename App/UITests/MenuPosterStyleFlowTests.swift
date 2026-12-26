import XCTest

final class MenuPosterStyleFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    @MainActor func testEveryTemplateAndPaperRemainEditableInTheSameCanvas() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-menus", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        let menu = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.open.")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 15)); menu.tap()
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.style"].waitForExistence(timeout: 10))
        app.buttons["menu.panel.style"].tap()
        for style in ["dusk", "group", "swatch", "poem", "cut", "light", "signature", "signatureList", "handwritten", "gilded", "cellar", "list"] {
            let button = app.buttons["menu.style." + style]
            for _ in 0..<6 where !button.isHittable { app.scrollViews["menu.appearance"].swipeLeft() }
            XCTAssertTrue(button.isHittable); button.tap()
            XCTAssertTrue(button.isSelected)
        }
        let paper = app.buttons["牛皮纸"]
        for _ in 0..<5 where !paper.isHittable { app.scrollViews["menu.design-inspector"].swipeUp() }
        XCTAssertTrue(paper.isHittable); paper.tap()
        app.buttons["menu.design-done"].tap(); app.buttons["menu.design"].tap()
        app.buttons["menu.panel.style"].tap()
        for _ in 0..<5 where !paper.isHittable { app.scrollViews["menu.design-inspector"].swipeUp() }
        XCTAssertTrue(paper.isSelected)
    }
}
