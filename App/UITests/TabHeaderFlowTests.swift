import XCTest

/// Headers share a stable native bar: scrolling and modal flows must not move the page under them. Of the chapters only
/// the cabinet still has a masthead in that bar.
final class TabHeaderFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding"] + arguments
        app.launch()
        return app
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testCabinetMastheadCollapsesAndGivesWayToSelection() {
        let app = launch(["-seed-cabinet"])
        app.openChapter(.cabinet)
        let title = app.staticTexts["tab-header-expanded"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, "酒柜")
        let add = app.buttons["添加材料"]
        XCTAssertTrue(add.isHittable)
        XCTAssertEqual(title.frame.midY, add.frame.midY, accuracy: 8)
        XCTAssertLessThan(title.frame.maxX, add.frame.minX)
        let navigation = app.navigationBars.firstMatch.frame
        capture(app, "酒柜_紧凑页头")

        for _ in 0..<2 { app.swipeUp() }
        let compact = app.staticTexts["tab-header-collapsed"]
        XCTAssertTrue(compact.waitForExistence(timeout: 5))
        XCTAssertEqual(compact.label, "酒柜")
        XCTAssertEqual(app.navigationBars.firstMatch.frame.maxY, navigation.maxY, accuracy: 1)
        XCTAssertTrue(add.isHittable)
        capture(app, "背景连续_酒柜")
        for _ in 0..<5 where !title.exists { app.swipeDown() }
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(app.navigationBars.firstMatch.frame.maxY, navigation.maxY, accuracy: 1)

        app.buttons["选择"].tap()
        XCTAssertTrue(app.staticTexts["选择材料"].waitForExistence(timeout: 5))
        XCTAssertFalse(title.exists)
        app.buttons["完成"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
    }

    @MainActor func testEmptyChaptersInEnglish() {
        let app = launch(["-app-language", "en"])
        app.openChapter(.cabinet)
        let title = app.staticTexts["tab-header-expanded"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, "Cabinet")
        capture(app, "英文_空酒柜")
        app.openChapter(.journal)
        XCTAssertTrue(app.staticTexts["My Folio"].waitForExistence(timeout: 5))
        capture(app, "英文_空画册")
        app.openSearch()
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        capture(app, "英文_搜索")
    }

    /// Attachments cover paper/board continuity, scrolling text staying below the toolbar, and the native-list
    /// ingredient picker.
    @MainActor func testScrolledHeadersAcrossDetailsAndSheets() {
        let app = launch(["-seed-cabinet", "-seed-journal"])
        app.openSettings()
        for _ in 0..<2 { app.swipeUp() }
        XCTAssertTrue(app.buttons["settings.close"].isHittable)
        capture(app, "背景连续_设置")
        app.buttons["settings.close"].tap()

        app.terminate()
        app.launchArguments += ["-route", "xiaojiudan://recipe/negroni"]
        app.launch()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 10))
        for _ in 0..<2 { app.swipeUp() }
        XCTAssertTrue(app.buttons["detail.close"].isHittable)
        capture(app, "背景连续_配方详情")
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))

        app.writeRecipe()
        XCTAssertTrue(app.buttons["recipe.add-ingredient"].waitForExistence(timeout: 5))
        app.buttons["recipe.add-ingredient"].tap()
        XCTAssertTrue(app.buttons["按分类"].waitForExistence(timeout: 5))
        app.swipeUp()
        capture(app, "背景连续_材料列表")
        app.buttons["按分类"].tap()
        app.buttons["recipe.category.spirit"].tap()
        app.swipeUp()
        capture(app, "背景连续_材料分类")
        // There are also navigation bars in the covered composer and page; target this visible sheet's bar.
        app.navigationBars["基酒"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["按分类"].waitForExistence(timeout: 5))
    }

    @MainActor func testLargestTypeKeepsChaptersAndActionsInReach() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        app.openChapter(.cabinet)
        XCTAssertTrue(app.buttons["添加材料"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["tab-header-expanded"].exists)
        XCTAssertTrue(app.staticTexts["酒柜"].firstMatch.isHittable)
        capture(app, "酒柜_最大辅助字号")
        app.writeRecipe()
        XCTAssertTrue(app.textFields["recipe-name"].waitForExistence(timeout: 5))
    }
}
