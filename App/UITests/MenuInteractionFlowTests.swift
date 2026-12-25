import UIKit
import XCTest

final class MenuInteractionFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(seed: Bool = false, large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-route", "xiaojiudan://tab/drinkMenus"]
            + (seed ? ["-seed-menus"] : [])
            + (large ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        app.launch()
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 15))
        return app
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor private func dismissPopover(_ app: XCUIApplication) {
        let outside = app.otherElements["PopoverDismissRegion"]
        XCTAssertTrue(outside.waitForExistence(timeout: 5))
        outside.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.65)).tap()
        // Until the popover is gone it takes the next tap too.
        XCTAssertTrue(outside.waitForNonExistence(timeout: 5))
    }

    @MainActor func testCreationReopensFromBothEntriesAndReturnsFromPicking() {
        let app = launch()
        for id in ["menus.create", "menus.list-create", "menus.create"] {
            app.buttons[id].tap()
            XCTAssertTrue(app.buttons["menus.create-ingredients"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["menus.create-drinks"].isHittable)
            capture(app, "新建酒单_原生半屏_\(id)")
            app.buttons["sheet.close"].tap()
            XCTAssertTrue(app.buttons["menus.create-ingredients"].waitForNonExistence(timeout: 5))
        }
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.open.'")).count, 0)
        app.buttons["menus.list-create"].tap()
        app.buttons["menus.create-drinks"].tap()
        XCTAssertTrue(app.buttons["menu.new-special"].waitForExistence(timeout: 8))
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(app.buttons["menu.manage"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["返回"].waitForExistence(timeout: 5))
        app.buttons["返回"].tap()
        XCTAssertTrue(app.buttons["menus.list-create"].waitForExistence(timeout: 5))
        capture(app, "酒单列表_末尾新建入口")
        app.buttons["menus.create"].tap()
        app.buttons["menus.create-ingredients"].tap()
        XCTAssertTrue(app.buttons["加入酒柜原料"].waitForExistence(timeout: 8))
    }

    @MainActor func testRowAndToolbarDeletionCanCancelAndReopen() {
        let app = launch(seed: true)
        let rowMenu = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.actions.'")).firstMatch
        rowMenu.tap(); app.buttons["删除"].tap()
        XCTAssertTrue(app.staticTexts["删除这份酒单？"].waitForExistence(timeout: 5))
        capture(app, "删除确认_酒单行内锚点")
        dismissPopover(app)
        rowMenu.tap(); app.buttons["删除"].tap()
        XCTAssertTrue(app.staticTexts["删除这份酒单？"].waitForExistence(timeout: 5))
        dismissPopover(app)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.open.'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["menu.manage"].waitForExistence(timeout: 5))
        app.buttons["menu.manage"].tap(); app.buttons["删除"].tap()
        XCTAssertTrue(app.staticTexts["删除这份酒单？"].waitForExistence(timeout: 5))
        capture(app, "删除确认_详情工具栏锚点")
        dismissPopover(app)
        app.buttons["menu.manage"].tap(); app.buttons["删除"].tap()
        app.buttons["删除"].tap()
        XCTAssertTrue(app.staticTexts["为下一次相聚，写一份酒单"].waitForExistence(timeout: 5))
        app.buttons["menus.list-create"].tap()
        XCTAssertTrue(app.buttons["menus.create-drinks"].waitForExistence(timeout: 5))
    }

    @MainActor func testDraftDiscardAndPasteReplacementStayAtToolbar() {
        let app = launch()
        app.buttons["studio.tab.journal"].tap()
        app.buttons["folio.creations"].tap()
        app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        let name = app.textFields["recipe-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("Keep this draft")
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(app.buttons["放弃编辑"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        capture(app, "放弃编辑_关闭按钮锚点")
        dismissPopover(app)
        assertValue(name, "Keep this draft")
        UIPasteboard.general.string = "Replacement\n45 ml gin\n15 ml lime juice"
        app.buttons["recipe.more"].tap(); app.buttons["recipe.paste"].tap()
        XCTAssertTrue(app.buttons["替换"].waitForExistence(timeout: 5))
        capture(app, "替换配方_粘贴菜单锚点")
        app.buttons["替换"].tap()
        let replaced = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'Replacement'"), object: name)
        XCTAssertEqual(XCTWaiter.wait(for: [replaced], timeout: 5), .completed)
        app.buttons["sheet.close"].tap(); app.buttons["放弃编辑"].tap()
        app.buttons["bar.close"].tap()
        XCTAssertTrue(app.buttons["写配方"].waitForExistence(timeout: 5))
    }

    @MainActor func testCreationUsesFullSheetAtLargestType() {
        let app = launch(large: true)
        app.buttons["menus.create"].tap()
        XCTAssertTrue(app.buttons["menus.create-ingredients"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menus.create-drinks"].isHittable)
        capture(app, "新建酒单_最大辅助字号")
        app.buttons["menus.create-drinks"].tap()
        XCTAssertTrue(app.buttons["menu.new-special"].waitForExistence(timeout: 8))
    }

    @MainActor func testClearingCabinetAndAllDataCanBeCancelled() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-seed-menus", "-route", "xiaojiudan://tab/cabinet"]
        app.launch()
        XCTAssertTrue(app.buttons["添加材料"].waitForExistence(timeout: 15))
        app.buttons["添加材料"].tap()
        XCTAssertTrue(app.buttons["清空重来"].waitForExistence(timeout: 5))
        app.buttons["清空重来"].tap(); app.buttons["清空酒柜"].tap()
        XCTAssertTrue(app.staticTexts["清空酒柜？"].waitForExistence(timeout: 5))
        capture(app, "清空酒柜_底部操作锚点")
        dismissPopover(app)
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(app.buttons["sheet.close"].waitForNonExistence(timeout: 5))
        app.buttons["studio.tab.journal"].tap(); app.buttons["menu.settings"].tap()
        let reset = app.buttons["清空所有数据"]
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 5))
        for _ in 0..<5 where !reset.isHittable { app.swipeUp() }
        XCTAssertTrue(reset.isHittable); reset.tap()
        XCTAssertTrue(app.staticTexts["清空小酒单的所有数据？"].waitForExistence(timeout: 5))
        capture(app, "清空数据_设置行锚点")
        dismissPopover(app)
        app.buttons["settings.close"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForNonExistence(timeout: 5))
        app.buttons["studio.tab.drinkMenus"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.open.'")).firstMatch.waitForExistence(timeout: 5))
    }

}
