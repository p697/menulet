import XCTest

final class MenuPreviewWorkspaceFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-default-menus", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        app.openPrint("DC27A301-6373-4E04-983D-38A8A0B2D101")
        let menu = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        XCTAssertTrue(menu.waitForExistence(timeout: 15)); menu.tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 10))
        return app
    }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        // The canvas and inspector resize over 0.2 s; capture the settled composition.
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Settle workspace transition")], timeout: 0.6)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
    @MainActor func testOpeningShowsArtworkAndDesignKeepsAllTools() {
        let app = launch()
        XCTAssertTrue(app.otherElements["menu.design-canvas"].exists)
        let title = app.staticTexts["海边的午后"]
        XCTAssertTrue(title.isHittable, "The preview must open at the top, with its title visible")
        XCTAssertFalse(app.buttons["menu.export"].exists)
        XCTAssertTrue(app.buttons["chapter.back"].waitForNonExistence(timeout: 3), "An open menu has the whole page")
        XCTAssertFalse(app.buttons["menu.panel.style"].exists)
        XCTAssertTrue(app.buttons["menu.export-actions"].isEnabled)
        capture(app, "合并酒单_进入即预览")
        let glass = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "menu.design-canvas", "金汤力")).firstMatch
        XCTAssertTrue(glass.isHittable); glass.tap()
        XCTAssertTrue(app.buttons["修改配方"].waitForExistence(timeout: 5))
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(app.buttons["sheet.close"].waitForNonExistence(timeout: 5))
        app.buttons["menu.design"].tap()
        for section in ["style", "layout", "copy", "stickers"] {
            XCTAssertTrue(app.buttons["menu.panel." + section].isHittable)
        }
        XCTAssertTrue(app.staticTexts["纸张"].exists)
        app.buttons["menu.panel.layout"].tap()
        XCTAssertTrue(app.buttons["menu.output.long"].exists)
        XCTAssertTrue(app.buttons["menu.page-more"].exists)
        app.buttons["menu.panel.copy"].tap()
        XCTAssertTrue(app.switches["酒精度"].exists)
        app.buttons["menu.panel.stickers"].tap()
        XCTAssertTrue(app.buttons["menu.stickers-auto"].exists)
        app.buttons["menu.inspector-expand"].tap()
        capture(app, "合并酒单_完整装饰工作区")
        app.buttons["menu.inspector-close"].tap()
        XCTAssertFalse(app.scrollViews["menu.design-inspector"].exists)
        app.buttons["menu.design-done"].tap()
        XCTAssertTrue(app.buttons["menu.drinks"].isHittable)
        XCTAssertFalse(app.buttons["menu.panel.style"].exists)
        XCTAssertTrue(app.buttons["menu.export-actions"].isEnabled)
    }

    @MainActor func testCoastalPrintReachesSystemShareSheet() {
        let app = launch()
        app.buttons["menu.export-actions"].tap()
        let share = app.buttons["menu.share-image"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 25))
    }

    @MainActor func testWholeDocumentSurvivesLeavingDesignAndReopeningMenu() {
        let app = launch()
        capture(app, "海边的午后")
        app.buttons["menu.design"].tap()
        app.buttons["menu.panel.layout"].tap()
        app.buttons["menu.page-more"].tap()
        XCTAssertEqual(app.staticTexts["menu.page-number"].label, "第 1 / 2 张")
        app.buttons["menu.panel.copy"].tap()
        app.buttons["酒单名称"].firstMatch.tap()
        let title = app.textFields["menu.studio-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap(); title.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + "周末的五杯")
        app.buttons["menu.design-done"].tap()
        XCTAssertTrue(app.buttons["返回"].waitForExistence(timeout: 5))
        app.buttons["返回"].tap()
        app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"].tap()
        app.buttons["menu.drinks"].tap()
        XCTAssertTrue(app.buttons["menu.rename"].label.contains("周末的五杯"))
        app.buttons["menu.design"].tap()
        app.buttons["menu.panel.layout"].tap()
        XCTAssertEqual(app.staticTexts["menu.page-number"].label, "第 1 / 2 张")
        capture(app, "合并酒单_整份文档保存后重新进入")
    }
}
