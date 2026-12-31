import XCTest

final class MenuVisualFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    @MainActor private func launch(large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-menus", "-route", "xiaojiudan://tab/drinkMenus"]
            + (large ? ["-app-language", "en", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        app.launch()
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 12))
        return app
    }
    /// Every drink there is, for the end of the first menu.
    @MainActor private func openPicker(_ app: XCUIApplication) {
        app.openPrint()
        app.buttons["menus.add"].tap()
        let all = app.buttons["menu.browse"]
        XCTAssertTrue(all.waitForExistence(timeout: 8))
        for _ in 0..<12 where !all.isHittable { app.scrollViews.containing(NSPredicate(format: "identifier == 'menu.browse'")).firstMatch.swipeLeft() }
        all.tap()
        XCTAssertTrue(app.textFields["ink.search"].waitForExistence(timeout: 8))
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor func testCombinedFiltersSelectionAndTheLinesOfAMenu() {
        let app = launch()
        openPicker(app)
        let search = app.textFields["ink.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(search.frame.midY, app.frame.midY)
        capture(app, "选酒_手绘筛选与底部搜索")
        app.buttons["金酒"].firstMatch.tap()
        search.tap(); search.typeText("gimlet")
        XCTAssertTrue(app.buttons["menu.pick.gimlet"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["menu.confirm-drinks"].exists)
        capture(app, "选酒_搜索与键盘")
        app.buttons["menu.pick.gimlet"].tap()
        XCTAssertTrue(app.buttons["menu.confirm-drinks"].waitForExistence(timeout: 5))
        app.buttons["search.clear"].tap(); search.typeText("cuba libre\n")
        XCTAssertTrue(app.buttons["清除筛选"].waitForExistence(timeout: 5))
        capture(app, "选酒_组合筛选无结果")
        app.buttons["清除筛选"].tap()
        assertValue(search, "cuba libre")
        XCTAssertTrue(app.buttons["menu.pick.cuba_libre"].waitForExistence(timeout: 5))
        app.buttons["menu.pick.cuba_libre"].tap()
        XCTAssertTrue(app.buttons["menu.confirm-drinks"].label.contains("2"))
        app.buttons["menu.confirm-drinks"].tap()
        XCTAssertTrue(app.buttons["menus.drink.gimlet"].waitForExistence(timeout: 8) && app.buttons["menus.drink.cuba_libre"].exists)
        app.buttons["menus.more"].tap(); app.buttons["menus.edit"].tap()
        let measures = app.switches["用量"], notes = app.switches["介绍"]
        XCTAssertTrue(measures.waitForExistence(timeout: 5))
        for _ in 0..<4 where !measures.isHittable { app.textFields["menu.subtitle"].swipeUp() }
        measures.tap(); assertValue(measures, "1")
        notes.tap(); let shown = notes.value as? String
        app.finishWriting()
        app.buttons["menus.more"].tap(); app.buttons["menus.edit"].tap()
        XCTAssertTrue(measures.waitForExistence(timeout: 5))
        assertValue(measures, "1")
        XCTAssertEqual(notes.value as? String, shown)
        capture(app, "分享_圈选样式与手绘勾选")
    }

    @MainActor func testNothingFoundCanStillBecomeADrinkOfOnesOwn() {
        let app = launch()
        openPicker(app)
        app.buttons["特调"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["没有找到合适的配方"].waitForExistence(timeout: 5))
        app.buttons["menu.new-special"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        XCTAssertTrue(app.textFields["recipe-name"].waitForExistence(timeout: 5))
    }

    @MainActor func testLargeEnglishPickerKeepsActionsReachable() {
        let app = launch(large: true)
        openPicker(app)
        capture(app, "选酒_英文最大字号")
        XCTAssertTrue(app.textFields["ink.search"].isHittable)
        let search = app.textFields["ink.search"]
        search.tap(); search.typeText("gimlet\n")
        let result = app.buttons["menu.pick.gimlet"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        // XCTest can mark rows under a safe-area inset as hittable, then auto-scroll on tap.
        // Explicitly bring the name above the search bar so the screenshot also verifies the visible layout.
        for _ in 0..<5 where result.frame.minY > search.frame.minY - 80 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        }
        XCTAssertTrue(result.isHittable)
        XCTAssertLessThan(result.frame.minY, search.frame.minY - 80)
        capture(app, "选酒_英文最大字号结果")
        result.tap()
        XCTAssertTrue(app.buttons["menu.confirm-drinks"].isHittable)
        app.buttons["menu.confirm-drinks"].tap()
        XCTAssertTrue(app.buttons["menus.add"].waitForExistence(timeout: 8))
    }
}
