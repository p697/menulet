import XCTest

/// Headers share a stable native bar: scrolling and modal flows must not move the page under them.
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

    @MainActor func testEmptyChaptersInEnglish() {
        let app = launch(["-app-language", "en"])
        app.openShelf()
        capture(app, "英文_空酒架")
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
        app.openShelf()
        XCTAssertTrue(app.buttons["pan.gin"].waitForExistence(timeout: 5))
        capture(app, "酒架_最大辅助字号")
        app.buttons["pan.done"].tap()
        app.writeRecipe()
        XCTAssertTrue(app.textFields["recipe-name"].waitForExistence(timeout: 5))
    }
}
