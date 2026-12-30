import XCTest

final class MenuMetadataFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(language: String = "zh-Hans", large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-menus", "-app-language", language,
                               "-route", "xiaojiudan://tab/drinkMenus"]
            + (large ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        app.launch()
        app.openPrint()
        let menu = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.open.")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 15))
        // The page is drawn before the route brings it forward.
        XCTAssertTrue(app.buttons["menus.more"].wait(for: \.isHittable, toEqual: true, timeout: 15))
        // Below the names: a name pours its drink.
        menu.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.93)).tap()
        app.buttons["menu.drinks"].tap()
        XCTAssertTrue(app.buttons["menu.rename"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor private func field(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND (elementType == %d OR elementType == %d)",
            id, XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue)).firstMatch
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor func testTapTitleRenameAndKeepMetadataOnReopen() {
        let app = launch()
        capture(app, "酒单_标题改名入口")
        app.buttons["menu.rename"].tap()
        let title = field("menu.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.buttons["清空"].firstMatch.tap()
        title.typeText("Friday at Home")
        let subtitle = field("menu.subtitle", in: app)
        subtitle.tap(); subtitle.typeText("Good drinks, good company")
        capture(app, "酒单_纸面编辑与键盘")
        app.buttons["menu.metadata-done"].tap()
        XCTAssertTrue(app.buttons["menu.rename"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menu.rename"].label.contains("Friday at Home"))
        XCTAssertTrue(app.staticTexts["Good drinks, good company"].exists)

        app.buttons["menu.manage"].tap(); app.buttons["编辑酒单"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        assertValue(title, "Friday at Home")
        assertValue(subtitle, "Good drinks, good company")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        app.switches["显示日期"].tap()
        XCTAssertTrue(app.datePickers["menu.date"].waitForExistence(timeout: 5))
        capture(app, "酒单_编辑全貌与日期")
        app.buttons["menu.metadata-done"].tap()
        XCTAssertTrue(app.buttons["menu.metadata-done"].waitForNonExistence(timeout: 5))
        app.buttons["menu.rename"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        assertValue(app.switches["显示日期"], "1")
        app.buttons["menu.metadata-done"].tap()
        XCTAssertTrue(app.buttons["menu.metadata-done"].waitForNonExistence(timeout: 5))
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 15))
    }

    @MainActor func testBlankMenuTitleIsDiscoverableAndCanBeNamed() {
        let app = launch()
        app.buttons["menu.rename"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.buttons["清空"].firstMatch.tap()
        app.buttons["menu.metadata-done"].tap()
        XCTAssertTrue(app.buttons["menu.rename"].label.contains("未命名酒单"))
        app.buttons["menu.rename"].tap()
        let title = field("menu.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        title.typeText("Team Night")
        app.buttons["menu.metadata-done"].tap()
        XCTAssertTrue(app.buttons["menu.rename"].label.contains("Team Night"))
    }

    @MainActor func testEnglishLargeTextCanRenameAndFinish() {
        let app = launch(language: "en", large: true)
        app.buttons["menu.rename"].tap()
        let title = field("menu.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.buttons["Clear"].firstMatch.tap()
        title.typeText("A long Friday evening with friends")
        XCTAssertTrue(app.buttons["menu.metadata-done"].isHittable)
        capture(app, "酒单_英文最大字号改名")
        app.buttons["menu.metadata-done"].tap()
        XCTAssertTrue(app.buttons["menu.rename"].label.contains("A long Friday evening with friends"))
        capture(app, "酒单_英文长标题")
    }
}
