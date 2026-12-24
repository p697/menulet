import XCTest

final class DefaultDrinkMenuFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(language: String = "zh-Hans") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-default-menus", "-app-language", language,
                               "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        // The shelf is the tab's root: the leading menu and the masthead's create action are there at once.
        let cover = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        XCTAssertTrue(cover.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["menus.create"].isHittable)
        return app
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor func testThreeDefaultsExportThenRenameAndDeleteAsOrdinaryMenus() {
        let app = launch()
        let ids = ["DC27A301-6373-4E04-983D-38A8A0B2D101", "DC27A301-6373-4E04-983D-38A8A0B2D102", "DC27A301-6373-4E04-983D-38A8A0B2D103"]
        let titles = ["海边的午后", "晚餐之后", "无酒精"]
        let menus = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.open.'"))
        XCTAssertEqual(menus.count, 3)
        capture(app, "默认酒单_酒单架")
        let create = app.buttons["menus.list-create"]
        for _ in 0..<4 where !create.isHittable { app.swipeUp() }
        XCTAssertTrue(create.isHittable)
        capture(app, "默认酒单_三份封面与新建入口")
        for _ in 0..<4 where !app.buttons["menus.create"].isHittable { app.swipeDown() }
        for (index, id) in ids.enumerated() {
            let title = titles[index]
            app.buttons["menus.open.\(id)"].tap()
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
            app.buttons["menu.drinks"].tap()
            XCTAssertTrue(app.staticTexts["酒款：\([5, 4, 6][index])"].exists)
            app.buttons["menu.design"].tap()
            XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 15))
            XCTAssertTrue(app.buttons["menu.design-done"].isEnabled)
            capture(app, "默认酒单_\(title)_图片预览")
            app.buttons["menu.design-done"].tap()
            XCTAssertTrue(app.buttons["返回"].waitForExistence(timeout: 5))
            app.buttons["返回"].tap()
        }
        app.buttons["menus.open.\(ids[0])"].tap()
        app.buttons["menu.manage"].tap(); app.buttons["编辑酒单"].tap()
        let title = app.textFields["menu.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        // Tapping a multiline title can put the insertion point at the start.
        app.buttons["清空"].firstMatch.tap()
        title.tap()
        title.typeText("Friday Home Bar")
        assertValue(title, "Friday Home Bar")
        app.buttons["menu.metadata-done"].tap()
        // The poster is a picture; the page of drinks carries the name as text.
        XCTAssertTrue(app.buttons["menu.metadata-done"].waitForNonExistence(timeout: 5))
        app.buttons["menu.drinks"].tap()
        XCTAssertTrue(app.buttons["menu.rename"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menu.rename"].label.contains("Friday Home Bar"))
        app.buttons["menu.guests"].tap()
        let close = app.buttons["guest.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        let guestTitle = app.staticTexts["guest.title"]
        XCTAssertTrue(guestTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(guestTitle.label, "Friday Home Bar")
        capture(app, "默认酒单_改名后交给朋友")
        close.tap()
        app.buttons["menu.manage"].tap(); app.buttons["删除"].tap(); app.buttons["删除"].tap()
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 5))
        XCTAssertEqual(menus.count, 2)
        app.buttons["studio.tab.menu"].tap(); app.buttons["studio.tab.drinkMenus"].tap()
        XCTAssertEqual(menus.count, 2)
        XCTAssertFalse(app.buttons["menus.open.\(ids[0])"].exists)
        capture(app, "默认酒单_删除后保留另外两份")
    }

    @MainActor func testEnglishDefaultsUseLocalizedNamesAndExport() {
        let app = launch(language: "en")
        for title in ["An afternoon by the sea", "After dinner", "Alcohol-free"] {
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.open.' AND label CONTAINS %@", title)).firstMatch.exists)
        }
        capture(app, "默认酒单_英文列表")
        app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D102"].tap()
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 15))
        capture(app, "默认酒单_英文餐后图片")
    }
}
