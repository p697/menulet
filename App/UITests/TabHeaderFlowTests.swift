import XCTest

/// Tab mastheads share a stable native bar; scrolling and modal flows must not move the underlying page.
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

    @MainActor func testHomeMastheadCollapsesWithoutMovingTheNavigationBar() {
        let app = launch()
        let title = app.staticTexts["tab-header-expanded"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, "配方")
        let add = app.buttons["写配方"]
        XCTAssertEqual(title.frame.midY, add.frame.midY, accuracy: 8)
        XCTAssertLessThan(title.frame.maxX, add.frame.minX)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '标红的买来就能调'")).firstMatch.exists)
        let navigation = app.navigationBars.firstMatch.frame
        capture(app, "首页_品牌页头_空酒柜")

        // Stay over the recipe list as the hero scrolls away. Full-speed flicks
        // travel very different distances depending on the number of loaded images.
        for _ in 0..<3 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.78))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.25))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.12)
        }
        let compact = app.staticTexts["tab-header-collapsed"]
        XCTAssertTrue(compact.waitForExistence(timeout: 5))
        XCTAssertEqual(compact.label, "配方")
        XCTAssertEqual(app.navigationBars.firstMatch.frame.maxY, navigation.maxY, accuracy: 1)
        XCTAssertTrue(add.isHittable)
        let vodka = app.buttons["home.family.vodka"].firstMatch
        capture(app, "首页_吸顶时的基酒筛选")
        XCTAssertTrue(vodka.waitForExistence(timeout: 5))
        XCTAssertEqual(vodka.label, "伏特加")
        XCTAssertTrue(vodka.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let pickerY = vodka.frame.minY
        XCTAssertGreaterThanOrEqual(pickerY, navigation.maxY - 1)
        XCTAssertLessThan(pickerY, navigation.maxY + 12)
        vodka.tap()
        XCTAssertTrue(vodka.isSelected)
        XCTAssertEqual(vodka.frame.minY, pickerY, accuracy: 1)
        capture(app, "首页_导航收起_基酒吸顶")
        vodka.tap()
        XCTAssertFalse(vodka.isSelected)
        XCTAssertEqual(vodka.frame.minY, pickerY, accuracy: 1)

        for _ in 0..<5 where !title.exists { app.swipeDown() }
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(app.navigationBars.firstMatch.frame.maxY, navigation.maxY, accuracy: 1)
        let card = app.buttons["home.recipe"]
        XCTAssertTrue(card.label.hasPrefix("今天推荐"))
        let cardY = card.frame.minY
        card.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 5))
        XCTAssertFalse(title.isHittable)
        app.buttons["detail.close"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(card.frame.minY, cardY, accuracy: 1)
    }

    @MainActor func testAllTabActionsAndModalHeadersRemainIndependent() {
        let app = launch(["-seed-cabinet", "-seed-journal"])
        let title = app.staticTexts["tab-header-expanded"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["分享今晚的酒单"].exists)
        XCTAssertTrue(app.buttons["写配方"].isHittable)
        XCTAssertLessThan(title.frame.maxX, app.buttons["写配方"].frame.minX)
        capture(app, "配方_简化后的页头")
        app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        XCTAssertTrue(app.textFields["recipe-name"].waitForExistence(timeout: 5))
        XCTAssertFalse(title.isHittable)
        app.buttons["sheet.close"].tap()

        app.tabBars.buttons["酒柜"].tap()
        XCTAssertTrue(title.wait(for: \.label, toEqual: "酒柜", timeout: 5))
        XCTAssertTrue(app.buttons["添加材料"].isHittable)
        capture(app, "酒柜_紧凑页头")
        app.buttons["选择"].tap()
        XCTAssertTrue(app.staticTexts["选择材料"].waitForExistence(timeout: 5))
        XCTAssertFalse(title.exists)
        app.buttons["完成"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))

        app.tabBars.buttons["记录"].tap()
        XCTAssertTrue(title.wait(for: \.label, toEqual: "记录", timeout: 5))
        capture(app, "记录_紧凑页头")
        XCTAssertTrue(app.buttons["记一杯"].isHittable)
        XCTAssertFalse(app.buttons["menu.settings"].exists)
        app.tabBars.buttons["配方"].tap()
        XCTAssertTrue(title.wait(for: \.label, toEqual: "配方", timeout: 5))
        XCTAssertGreaterThan(app.buttons["menu.settings"].frame.midX, app.buttons["写配方"].frame.midX)
        app.buttons["menu.settings"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 5))
        XCTAssertFalse(title.isHittable)
        app.buttons["settings.close"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))

        app.buttons["menu.search"].tap()
        XCTAssertTrue(title.wait(for: \.label, toEqual: "找一杯", timeout: 5))
        let search = app.textFields["ink.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        capture(app, "搜索_紧凑页头")
        search.tap()
        search.typeText("金酒")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '金汤力，'")).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor func testEmptyTabsInEnglish() {
        let app = launch(["-app-language", "en"])
        let title = app.staticTexts["tab-header-expanded"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, "Recipe")
        capture(app, "英文_首页")
        for (tab, expected) in [("Bar", "Bar"), ("Journal", "Journal"), ("Search", "Find a drink")] {
            if tab == "Search" {
                app.tabBars.buttons["Recipe"].tap()
                app.buttons["menu.search"].tap()
            } else { app.tabBars.buttons[tab].tap() }
            XCTAssertTrue(title.wait(for: \.label, toEqual: expected, timeout: 5))
            if tab == "Search" {
                XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            }
            capture(app, "英文_" + expected)
        }
    }

    /// Exercise the shared scroll surface both with tab mastheads and ordinary page titles. Attachments also cover
    /// paper/board continuity, scrolling text staying below the toolbar, and the native-list ingredient picker.
    @MainActor func testScrolledHeadersAcrossTabsDetailsAndSheets() {
        let app = launch(["-seed-cabinet", "-seed-journal"])
        XCTAssertTrue(app.staticTexts["tab-header-expanded"].waitForExistence(timeout: 10))
        for (tab, title) in [("配方", "配方"), ("酒柜", "酒柜"), ("记录", "记录"), ("搜索", "找一杯")] {
            if tab == "搜索" {
                app.tabBars.buttons["配方"].tap()
                app.buttons["menu.search"].tap()
            } else { app.tabBars.buttons[tab].tap() }
            if tab == "搜索" {
                let field = app.textFields["ink.search"]
                XCTAssertTrue(field.waitForExistence(timeout: 5))
                field.tap()
                field.typeText("酒\n")
                XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            }
            let navigation = app.navigationBars.firstMatch.frame
            for _ in 0..<2 { app.swipeUp() }
            XCTAssertTrue(app.staticTexts["tab-header-collapsed"].wait(for: \.label, toEqual: title, timeout: 5))
            XCTAssertEqual(app.navigationBars.firstMatch.frame.maxY, navigation.maxY, accuracy: 1)
            capture(app, "背景连续_" + title)
        }

        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons["配方"].tap()
        app.buttons["menu.settings"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 5))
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

    @MainActor func testLargestTypeKeepsWrappingHeadersAndActions() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.buttons["写配方"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["tab-header-expanded"].exists)
        XCTAssertTrue(app.staticTexts["配方"].firstMatch.isHittable)
        capture(app, "首页_最大辅助字号")
        app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        XCTAssertTrue(app.textFields["recipe-name"].waitForExistence(timeout: 5))
    }
}
