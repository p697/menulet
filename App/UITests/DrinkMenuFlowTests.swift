import XCTest

final class DrinkMenuFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    @MainActor private func app(seed: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-route", "xiaojiudan://tab/drinkMenus"] + (seed ? ["-seed-menus"] : [])
        app.launch()
        XCTAssertTrue(app.buttons[seed ? "menus.more" : "menus.list-create"].waitForExistence(timeout: 15))
        return app
    }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor func testCreateFromIngredientsThenNameAndExportCompleteMenu() {
        let app = app()
        app.buttons["menus.list-create"].tap()
        app.buttons["从原料开始"].tap()
        XCTAssertTrue(app.buttons["加入酒架原料"].waitForExistence(timeout: 5))
        app.buttons["加入酒架原料"].tap()
        capture(app, "酒单_独立原料选择")
        app.buttons["下一步"].firstMatch.tap()
        let gin = app.buttons["menu.pick.gin_tonic"]
        let search = app.textFields["ink.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5)); search.tap()
        capture(app, "酒单_选酒搜索")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        search.typeText("gin tonic")
        XCTAssertTrue(gin.waitForExistence(timeout: 5)); gin.tap()
        app.buttons["menu.confirm-drinks"].tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 5))
        app.buttons["menu.manage"].tap(); app.buttons["编辑酒单"].tap()
        XCTAssertTrue(app.textFields["menu.title"].waitForExistence(timeout: 5))
        app.textFields["menu.title"].tap(); app.textFields["menu.title"].typeText("Team Night")
        app.buttons["menu.metadata-done"].tap()
        app.buttons["menu.drinks"].tap()
        XCTAssertTrue(app.buttons["menu.rename"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["menu.rename"].label, "Team Night")
        capture(app, "酒单_完成编排")
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 15))
        if app.buttons["menu.design-done"].exists { app.buttons["menu.design-done"].tap() }
        app.buttons["menu.export-actions"].tap()
        XCTAssertTrue(app.buttons["menu.save-image"].isEnabled)
        XCTAssertTrue(app.buttons["menu.share-image"].isEnabled)
        capture(app, "酒单_完整图片预览")
        app.buttons["menu.save-image"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if springboard.alerts.firstMatch.waitForExistence(timeout: 3) {
            let allow = springboard.alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Allow' OR label BEGINSWITH '允许'")).firstMatch
            XCTAssertTrue(allow.exists); allow.tap()
        }
        if app.buttons["menu.design-done"].exists { app.buttons["menu.design-done"].tap() }
        // The first Photos prompt can close while the export is still writing.
        let export = app.buttons["menu.export-actions"]
        XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        XCTAssertTrue(app.buttons["menu.guests"].isEnabled)
        export.tap()
        let saved = app.buttons["menu.save-image"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertEqual(saved.label, "已保存")
        XCTAssertFalse(saved.isEnabled)
        app.buttons["menu.share-image"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10))
        capture(app, "酒单_图片系统分享")
    }

    @MainActor func testInlineSignatureAndCustomIngredientReturnToMenu() {
        let app = app(seed: true)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.open.")).firstMatch.tap()
        app.buttons["menu.drinks"].tap()
        app.buttons["menu.add-drinks"].tap()
        XCTAssertTrue(app.buttons["menu.new-special"].waitForExistence(timeout: 5))
        app.buttons["menu.new-special"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        XCTAssertTrue(app.textFields["recipe-name"].waitForExistence(timeout: 5))
        app.textFields["recipe-name"].tap(); app.textFields["recipe-name"].typeText("Garden Signature")
        app.buttons["recipe.add-ingredient"].tap()
        let search = app.textFields["ink.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5)); search.tap(); search.typeText("Garden Cordial")
        app.buttons["新建材料"].firstMatch.tap()
        // The recipe page underneath has its own 保存.
        let keep = app.buttons.matching(NSPredicate(format: "label == '保存' AND identifier != 'recipe-save'")).firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 5))
        keep.tap()
        XCTAssertTrue(app.buttons["recipe-save"].waitForExistence(timeout: 5))
        app.buttons["recipe-save"].tap()
        // On the page being edited a name is a button.
        XCTAssertTrue(app.buttons["Garden Signature"].waitForExistence(timeout: 10))
        capture(app, "酒单_新材料与特调已加入")
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 15))
    }
    @MainActor func testDuplicateArchiveRestoreAndDeleteMenu() {
        let app = app(seed: true)
        app.buttons["menus.more"].tap()
        app.buttons["menus.shelf"].tap()
        XCTAssertTrue(app.buttons["menus.back-to-print"].waitForExistence(timeout: 5))
        let menus = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.open."))
        menus.firstMatch.tap()
        app.buttons["menu.manage"].tap(); app.buttons["复制酒单"].tap()
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 5))
        XCTAssertEqual(menus.count, 2)
        capture(app, "酒单_管理列表")
        menus.firstMatch.tap()
        app.buttons["menu.manage"].tap(); app.buttons["归档"].tap()
        // Archived menus wait behind the link at the shelf's foot.
        let archive = app.buttons["menus.archive"]
        XCTAssertTrue(archive.waitForExistence(timeout: 5))
        for _ in 0..<4 where !archive.isHittable { app.swipeUp() }
        archive.tap()
        XCTAssertEqual(menus.count, 1)
        menus.firstMatch.tap()
        app.buttons["menu.manage"].tap(); app.buttons["移出归档"].tap()
        // With nothing left in the archive, the shelf comes back on its own.
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["menus.archive"].exists)
        XCTAssertEqual(menus.count, 2)
        menus.firstMatch.tap()
        app.buttons["menu.manage"].tap(); app.buttons["置顶"].tap()
        app.buttons["menu.manage"].tap()
        XCTAssertTrue(app.buttons["取消置顶"].exists)
        app.buttons["删除"].tap()
        app.buttons["删除"].firstMatch.tap()
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 5))
        XCTAssertEqual(menus.count, 1)
    }

}
