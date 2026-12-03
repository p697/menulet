import XCTest

final class MenuDesignStudioFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    @MainActor private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-menus", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        let menu = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.open.")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 15)); menu.tap()
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 10))
        return app
    }
    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<10 where !element.isHittable { app.scrollViews["menu.design-inspector"].swipeUp() }
        XCTAssertTrue(element.isHittable, app.debugDescription)
    }
    @MainActor func testPageCountLongImageAndPersistentCopy() {
        let app = launch()
        app.buttons["menu.panel.layout"].tap()
        let more = app.buttons["menu.page-more"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        XCTAssertTrue(app.staticTexts["menu.page-number"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["menu.page-number"].label, "第 1 / 2 张")
        app.buttons["menu.page-next"].tap()
        XCTAssertEqual(app.staticTexts["menu.page-number"].label, "第 2 / 2 张")
        app.buttons["menu.output.long"].tap()
        XCTAssertFalse(app.buttons["menu.page-next"].exists)
        app.buttons["menu.panel.copy"].tap()
        let name = app.textFields["menu.copy-name.gin_tonic"]
        reveal(name, in: app)
        name.tap(); name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "海边青柠")
        app.buttons["menu.panel.copy"].tap()
        app.buttons["menu.design-done"].tap(); app.buttons["menu.design"].tap()
        app.buttons["menu.panel.copy"].tap(); reveal(name, in: app)
        XCTAssertEqual(name.value as? String, "海边青柠")
    }

    @MainActor func testDecorationEditingAndSingleExportMenu() {
        let app = launch()
        app.buttons["menu.panel.stickers"].tap()
        let olive = app.buttons["menu.sticker.olive"]
        reveal(olive, in: app); olive.tap()
        let remove = app.buttons["menu.sticker-delete"]
        for _ in 0..<8 where !remove.isHittable { app.scrollViews["menu.design-inspector"].swipeDown() }
        XCTAssertTrue(remove.isHittable); remove.tap()
        app.buttons["menu.design-done"].tap()
        app.buttons["menu.export-actions"].tap()
        XCTAssertTrue(app.buttons["menu.share-image"].waitForExistence(timeout: 5))
        app.buttons["menu.share-image"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 25))
    }
    @MainActor func testGlobalArtStyleAndAppearancePersist() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://tab/menu"]
        func openSettings() {
            XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 12))
            app.buttons["menu.settings"].tap()
            XCTAssertTrue(app.buttons["settings.art-style.watercolor"].waitForExistence(timeout: 5))
        }
        app.launch(); openSettings()
        app.buttons["settings.art-style.watercolor"].tap()
        XCTAssertTrue(app.buttons["settings.art-style.watercolor"].isSelected)
        XCTAssertFalse(app.buttons["settings.art-style.riso"].isSelected)
        app.buttons["settings.appearance"].tap(); app.buttons["深色"].tap()
        app.buttons["settings.close"].tap()
        app.terminate(); app.launch(); openSettings()
        XCTAssertTrue(app.buttons["settings.art-style.watercolor"].isSelected)
        XCTAssertTrue(app.buttons["settings.appearance"].label.contains("深色"))
        // Leave shared test preferences at the defaults for unrelated UI suites.
        app.buttons["settings.art-style.riso"].tap()
        XCTAssertTrue(app.buttons["settings.art-style.riso"].isSelected)
        app.buttons["settings.appearance"].tap(); app.buttons["跟随系统"].tap()
    }

    @MainActor func testArtStyleIsExplicitAndPanelCanBeCollapsed() {
        let app = launch()
        app.buttons["menu.panel.style"].tap()
        XCTAssertTrue(app.staticTexts["画风"].exists)
        let watercolor = app.buttons["menu.art-style.watercolor"]
        XCTAssertTrue(watercolor.isHittable); watercolor.tap()
        XCTAssertTrue(watercolor.isSelected)
        let styleShot = XCTAttachment(screenshot: app.screenshot())
        styleShot.name = "studio-style"; styleShot.lifetime = .keepAlways; add(styleShot)
        XCTAssertFalse(app.buttons["menu.art-style.follow"].exists)
        let handDrawn = app.buttons["menu.art-style.riso"]
        XCTAssertEqual(handDrawn.label, "手绘")
        handDrawn.tap()
        XCTAssertTrue(handDrawn.isSelected)
        app.buttons["menu.inspector-close"].tap()
        XCTAssertFalse(app.scrollViews["menu.design-inspector"].exists)
        app.buttons["menu.panel.layout"].tap()
        XCTAssertTrue(app.buttons["menu.page-more"].isHittable)
        let slider = app.otherElements["字号"]
        XCTAssertTrue(slider.exists)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.1,
            thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        XCTAssertEqual(slider.value as? String, "120%")
        let layoutShot = XCTAttachment(screenshot: app.screenshot())
        layoutShot.name = "studio-layout"; layoutShot.lifetime = .keepAlways; add(layoutShot)
    }

}
