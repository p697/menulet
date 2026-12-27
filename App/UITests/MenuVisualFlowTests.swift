import XCTest

final class MenuVisualFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    @MainActor private func launch(large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-route", "xiaojiudan://tab/drinkMenus"]
            + (large ? ["-app-language", "en", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        app.launch()
        XCTAssertTrue(app.buttons["menus.list-create"].waitForExistence(timeout: 12))
        return app
    }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor func testEmptyMenuThenCombinedFiltersSelectionAndInkPreviewControls() {
        let app = launch()
        app.buttons["menus.list-create"].tap(); app.buttons["menus.create-drinks"].tap()
        XCTAssertTrue(app.buttons["menu.new-special"].waitForExistence(timeout: 5))
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(app.staticTexts["把第一杯写进酒单"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["menu.export-actions"].isEnabled)
        XCTAssertFalse(app.buttons["menu.reorder"].exists)
        capture(app, "酒单_有引导的空状态")
        app.buttons["menu.add-drinks"].tap()
        let search = app.textFields["ink.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(search.frame.midY, app.frame.midY)
        capture(app, "选酒_手绘筛选与底部搜索")
        app.buttons["金酒"].firstMatch.tap()
        search.tap(); search.typeText("gin tonic")
        XCTAssertTrue(app.buttons["menu.pick.gin_tonic"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["menu.confirm-drinks"].exists)
        capture(app, "选酒_搜索与键盘")
        app.buttons["menu.pick.gin_tonic"].tap()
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
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 5))
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 12))
        app.buttons["menu.panel.style"].tap()
        app.buttons["黑板"].tap()
        app.buttons["menu.panel.copy"].tap()
        let measures = app.switches["用量"]
        XCTAssertTrue(measures.exists); measures.tap(); assertValue(measures, "1")
        assertValue(app.switches["介绍"], "0")
        app.switches["介绍"].tap(); assertValue(app.switches["介绍"], "1")
        app.buttons["menu.design-done"].tap(); app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 12))
        app.buttons["menu.panel.style"].tap()
        XCTAssertTrue(app.buttons["黑板"].isSelected)
        app.buttons["menu.panel.copy"].tap()
        assertValue(app.switches["用量"], "1")
        assertValue(app.switches["介绍"], "1")
        capture(app, "分享_圈选样式与手绘勾选")
    }

    @MainActor func testNoMakeableRecipesCanClearScopeAndCreateSignature() {
        let app = launch()
        app.buttons["menus.list-create"].tap(); app.buttons["menus.create-ingredients"].tap()
        XCTAssertTrue(app.buttons["下一步"].waitForExistence(timeout: 5)); app.buttons["下一步"].tap()
        XCTAssertTrue(app.staticTexts["没有找到合适的配方"].waitForExistence(timeout: 5))
        capture(app, "选酒_原料不足空状态")
        app.buttons["清除筛选"].tap()
        XCTAssertTrue(app.buttons["金酒"].firstMatch.isHittable)
        app.buttons["特调"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["没有找到合适的配方"].waitForExistence(timeout: 5))
        app.buttons["menu.new-special"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        XCTAssertTrue(app.textFields["recipe-name"].waitForExistence(timeout: 5))
    }

    @MainActor func testLargeEnglishEmptyAndPickerKeepActionsReachable() {
        let app = launch(large: true)
        app.buttons["menus.list-create"].tap(); app.buttons["menus.create-drinks"].tap()
        XCTAssertTrue(app.textFields["ink.search"].waitForExistence(timeout: 5))
        capture(app, "选酒_英文最大字号")
        XCTAssertTrue(app.textFields["ink.search"].isHittable)
        app.buttons["sheet.close"].tap()
        let add = app.buttons["menu.add-drinks"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        for _ in 0..<4 where !add.isHittable { app.swipeUp() }
        XCTAssertTrue(add.isHittable)
        capture(app, "空酒单_英文最大字号")
        add.tap(); XCTAssertTrue(app.buttons["menu.new-special"].waitForExistence(timeout: 5))
        let search = app.textFields["ink.search"]
        search.tap(); search.typeText("gin tonic\n")
        let result = app.buttons["menu.pick.gin_tonic"]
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
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 5))
    }
}
