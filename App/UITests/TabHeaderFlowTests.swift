import XCTest

/// Every chapter keeps its place while the page scrolls, and while details and sheets come and go above it.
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

    /// The spirits stop at the top of the list, stay there while the list changes, and the home page is where it was
    /// after a recipe closes.
    @MainActor func testSpiritsStayPinnedAndTheHomePageKeepsItsPlace() {
        let app = launch()
        let card = app.buttons["home.recipe"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        capture(app, "首页")
        let cardY = card.frame.minY
        card.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["menu.search"].isHittable)
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(card.frame.minY, cardY, accuracy: 1)

        // Full-speed flicks travel very different distances depending on the number of loaded images.
        for _ in 0..<4 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.78))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.25))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.12)
        }
        let vodka = app.buttons["home.family.vodka"].firstMatch
        XCTAssertTrue(vodka.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(vodka.label, "伏特加")
        let pickerY = vodka.frame.minY
        XCTAssertLessThan(pickerY, app.frame.height * 0.15, "The spirits stop at the top")
        capture(app, "首页_基酒吸顶")
        vodka.tap()
        XCTAssertTrue(vodka.isSelected)
        XCTAssertEqual(vodka.frame.minY, pickerY, accuracy: 1)
        let all = app.buttons["home.family.all"]
        all.tap()
        XCTAssertTrue(all.isSelected)
        XCTAssertFalse(vodka.isSelected)
        XCTAssertEqual(vodka.frame.minY, pickerY, accuracy: 1)
        XCTAssertTrue(app.buttons["studio.tab.menu"].isHittable)
    }

    @MainActor func testChapterActionsAndSheetsRemainIndependent() {
        let app = launch(["-seed-cabinet", "-seed-journal"])
        let journal = app.buttons["studio.tab.journal"]
        XCTAssertTrue(journal.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["menu.settings"].exists)
        journal.tap()
        app.buttons["folio.creations"].tap()
        app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        XCTAssertTrue(app.textFields["recipe-name"].waitForExistence(timeout: 5))
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(app.textFields["recipe-name"].waitForNonExistence(timeout: 5))
        app.buttons["bar.close"].tap()
        XCTAssertTrue(app.buttons["写配方"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["folio.creations"].isSelected)

        app.buttons["folio.journal"].tap()
        XCTAssertTrue(app.buttons["记一杯"].isHittable)
        capture(app, "收藏_酒记")
        app.buttons["menu.settings"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 5))
        XCTAssertFalse(journal.isHittable)
        app.buttons["settings.close"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["folio.journal"].isSelected)
        XCTAssertTrue(journal.isHittable)
    }

    /// Picking bottles swaps the cabinet's title for the selection's own, and gives it back.
    @MainActor func testCabinetSelectionOwnsTheTitle() {
        let app = launch(["-seed-cabinet", "-route", "xiaojiudan://tab/cabinet"])
        let title = app.staticTexts["tab-header-expanded"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, "酒柜")
        XCTAssertTrue(app.buttons["添加材料"].isHittable)
        capture(app, "酒柜")
        app.buttons["选择"].tap()
        XCTAssertTrue(app.staticTexts["选择材料"].waitForExistence(timeout: 5))
        XCTAssertFalse(title.exists)
        app.buttons["完成"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
    }

    @MainActor func testEmptyChaptersInEnglish() {
        let app = launch(["-app-language", "en"])
        let menu = app.buttons["studio.tab.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        XCTAssertEqual(menu.label, "Cocktails")
        capture(app, "英文_首页")
        app.buttons["studio.tab.drinkMenus"].tap()
        XCTAssertTrue(app.buttons["menus.list-create"].waitForExistence(timeout: 5))
        capture(app, "英文_酒单")
        app.buttons["studio.tab.journal"].tap()
        for (chapter, name) in [("favorites", "Favorites"), ("creations", "My creations"), ("journal", "Journal")] {
            let button = app.buttons["folio." + chapter]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            XCTAssertTrue(button.label.hasPrefix(name), button.label)
            button.tap()
            XCTAssertTrue(button.isSelected)
            capture(app, "英文_收藏_" + chapter)
        }
    }

    /// What closes a page stays in reach however far it has scrolled, down to the native-list ingredient picker.
    @MainActor func testClosingStaysInReachOnScrolledPagesAndSheets() {
        let app = launch(["-seed-cabinet", "-seed-journal", "-route", "xiaojiudan://recipe/negroni"])
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 10))
        for _ in 0..<2 { app.swipeUp() }
        XCTAssertTrue(app.buttons["detail.close"].isHittable)
        capture(app, "背景连续_配方详情")
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))

        app.buttons["studio.tab.journal"].tap()
        app.buttons["menu.settings"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 5))
        for _ in 0..<2 { app.swipeUp() }
        XCTAssertTrue(app.buttons["settings.close"].isHittable)
        capture(app, "背景连续_设置")
        app.buttons["settings.close"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForNonExistence(timeout: 5))

        app.buttons["folio.creations"].tap()
        app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        XCTAssertTrue(app.buttons["recipe.add-ingredient"].waitForExistence(timeout: 5))
        app.buttons["recipe.add-ingredient"].tap()
        XCTAssertTrue(app.buttons["按分类"].waitForExistence(timeout: 5))
        app.swipeUp()
        capture(app, "背景连续_材料列表")
        app.buttons["按分类"].tap()
        app.buttons["recipe.category.spirit"].tap()
        app.swipeUp()
        capture(app, "背景连续_材料分类")
        // There are also navigation bars in the covered composer and tab; target this visible sheet's bar.
        app.navigationBars["基酒"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["按分类"].waitForExistence(timeout: 5))
    }

    @MainActor func testLargestTypeKeepsChaptersAndActionsInReach() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.buttons["menu.search"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["menu.search"].isHittable)
        capture(app, "首页_最大辅助字号")
        app.buttons["studio.tab.journal"].tap()
        let creations = app.buttons["folio.creations"]
        XCTAssertTrue(creations.waitForExistence(timeout: 5))
        creations.tap()
        XCTAssertTrue(app.buttons["写配方"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture(app, "我的创作_最大辅助字号")
        app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        XCTAssertTrue(app.textFields["recipe-name"].waitForExistence(timeout: 5))
    }
}
