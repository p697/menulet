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
        // The title is touched where it is printed.
        let printed = app.buttons["menus.title"]
        XCTAssertTrue(printed.waitForExistence(timeout: 8))
        printed.tap()
        let title = field("menu.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.writeTitle("Friday at Home")
        let subtitle = field("menu.subtitle", in: app)
        subtitle.tap(); subtitle.typeText("Good drinks, good company")
        capture(app, "酒单_纸面编辑与键盘")
        app.finishWriting()
        XCTAssertTrue(printed.wait(for: \.label, toEqual: "Friday at Home", timeout: 5))

        printed.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        assertValue(title, "Friday at Home")
        assertValue(subtitle, "Good drinks, good company")
        let date = app.switches["显示日期"]
        for _ in 0..<4 where !date.isHittable { subtitle.swipeUp() }
        date.tap()
        XCTAssertTrue(app.datePickers["menu.date"].waitForExistence(timeout: 5))
        capture(app, "酒单_编辑全貌与日期")
        app.finishWriting()
        app.buttons["返回"].firstMatch.tap()
        app.openPrint()
        app.buttons["menus.more"].tap(); app.buttons["menus.edit"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        assertValue(title, "Friday at Home")
        assertValue(app.switches["显示日期"], "1")
    }

    @MainActor func testBlankMenuTitleIsDiscoverableAndCanBeNamed() {
        let app = launch()
        app.writeTitle("")
        app.finishWriting()
        let page = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.open.'")).firstMatch
        XCTAssertTrue(page.wait(for: \.label, toEqual: "未命名酒单", timeout: 5))
        app.writeTitle("Team Night")
        app.finishWriting()
        XCTAssertTrue(page.wait(for: \.label, toEqual: "Team Night", timeout: 5))
        // One touch takes the writing back, not one letter of it.
        app.buttons["menus.undo"].tap()
        XCTAssertTrue(page.wait(for: \.label, toEqual: "未命名酒单", timeout: 5))
    }

    @MainActor func testEnglishLargeTextCanRenameAndFinish() {
        let app = launch(language: "en", large: true)
        app.writeTitle("A long Friday evening with friends", clear: "Clear")
        XCTAssertTrue(app.buttons["menu.written"].isHittable)
        capture(app, "酒单_英文最大字号改名")
        app.finishWriting()
        XCTAssertTrue(app.buttons["menus.read-title"].label.contains("A long Friday evening with friends"))
        capture(app, "酒单_英文长标题")
    }
}
