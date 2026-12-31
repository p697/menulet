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

    /// A new menu has one beginning: the wall of colours. Going back from it leaves nothing behind.
    @MainActor func testANewMenuStartsOnTheColoursAndLeavesNothingWhenGivenUp() {
        let app = launch()
        app.buttons["menus.create"].tap()
        let done = app.buttons["colours.print-selection"]
        XCTAssertTrue(done.waitForExistence(timeout: 8))
        XCTAssertFalse(done.isEnabled)
        capture(app, "新建酒单_在色谱上挑")
        app.buttons["colours.cancel-print"].tap()
        app.openChapter(.drinkMenus)
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.cover.'")).count, 0)
    }

    @MainActor func testDeletionCanBeCalledOff() {
        let app = launch(seed: true)
        app.openPrint()
        let more = app.buttons["menus.more"]
        more.tap(); app.buttons["menus.delete"].tap()
        XCTAssertTrue(app.staticTexts["删除这份酒单？"].waitForExistence(timeout: 5))
        capture(app, "删除确认_酒单锚点")
        dismissPopover(app)
        more.tap(); app.buttons["menus.delete"].tap()
        XCTAssertTrue(app.staticTexts["删除这份酒单？"].waitForExistence(timeout: 5))
        dismissPopover(app)
        more.tap(); app.buttons["menus.delete"].tap()
        XCTAssertTrue(app.staticTexts["删除这份酒单？"].waitForExistence(timeout: 5))
        app.buttons["删除"].firstMatch.tap()
        // Nothing is left of it, and the wall is back.
        XCTAssertTrue(app.buttons["menus.create"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.cover.'")).count, 0)
    }

    @MainActor func testDraftDiscardAndPasteReplacementStayAtToolbar() {
        let app = launch()
        app.writeRecipe()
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

    /// Letters in a painting do not grow, so at the largest sizes the same page is written out under it and changed there.
    @MainActor func testTheLargestTypeChangesAMenuFromTheListUnderThePainting() {
        let app = launch(seed: true, large: true)
        app.openPrint()
        let line = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.read.'")).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 8))
        XCTAssertTrue(line.isHittable)
        capture(app, "酒单_最大辅助字号")
        line.tap()
        XCTAssertTrue(app.staticTexts["menu.hint"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menu.drop"].isHittable && app.buttons["menu.name"].isHittable)
        capture(app, "酒单_最大辅助字号拿起一杯")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.drink.' AND isSelected == YES")).firstMatch.tap()
        XCTAssertTrue(app.buttons["menus.add"].wait(for: \.isHittable, toEqual: true, timeout: 5))
    }

    @MainActor func testClearingAllDataCanBeCancelled() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-seed-menus"]
        app.launch()
        app.openSettings()
        let reset = app.buttons["清空所有数据"]
        for _ in 0..<5 where !reset.isHittable { app.swipeUp() }
        XCTAssertTrue(reset.isHittable); reset.tap()
        XCTAssertTrue(app.staticTexts["清空小酒单的所有数据？"].waitForExistence(timeout: 5))
        capture(app, "清空数据_设置行锚点")
        dismissPopover(app)
        app.buttons["settings.close"].tap(); app.openChapter(.drinkMenus)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.cover.'")).firstMatch.waitForExistence(timeout: 5))
    }

}
