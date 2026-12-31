import XCTest

final class DrinkMenuFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    @MainActor private func app(seed: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-route", "xiaojiudan://tab/drinkMenus"] + (seed ? ["-seed-menus"] : [])
        app.launch()
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 15))
        return app
    }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    /// Picked on the wall of colours, named on the painting, then saved as a picture and shared.
    @MainActor func testPickDrinksThenNameAndExportTheMenu() {
        let app = app()
        app.pickThreeDrinks()
        app.buttons["colours.print-selection"].tap()
        XCTAssertTrue(app.buttons["menus.more"].waitForExistence(timeout: 10))
        let drinks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.drink.'"))
        XCTAssertTrue(drinks.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(drinks.count, 3)
        app.writeTitle("Team Night")
        capture(app, "酒单_写标题")
        app.finishWriting()
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.open.'")).firstMatch.label, "Team Night")
        app.buttons["menus.share"].tap()
        let save = app.buttons["menu.save-image"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        capture(app, "酒单_完整图片预览")
        save.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if springboard.alerts.firstMatch.waitForExistence(timeout: 3) {
            let allow = springboard.alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Allow' OR label BEGINSWITH '允许'")).firstMatch
            XCTAssertTrue(allow.exists); allow.tap()
        }
        // The first Photos prompt can close the sheet while the export is still writing.
        if !save.waitForExistence(timeout: 3) { app.buttons["menus.share"].tap() }
        XCTAssertTrue(save.wait(for: \.label, toEqual: "已保存", timeout: 15))
        XCTAssertFalse(save.isEnabled)
        app.buttons["menu.share-image"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 20))
        capture(app, "酒单_图片系统分享")
    }

    /// Everything on a page is changed where it is printed, and the last change can be taken back.
    @MainActor func testADrinkIsAddedMovedRenamedAndTakenOffOnThePage() {
        let app = app(seed: true)
        app.openPrint()
        let drinks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.drink.'"))
        XCTAssertTrue(drinks.firstMatch.waitForExistence(timeout: 8))
        let count = drinks.count
        app.buttons["menus.add"].tap()
        let cup = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menu.swap.'")).firstMatch
        XCTAssertTrue(cup.waitForExistence(timeout: 8))
        let added = cup.identifier.replacingOccurrences(of: "menu.swap.", with: "menus.drink.")
        capture(app, "酒单_加一杯")
        cup.tap()
        XCTAssertTrue(app.buttons[added].waitForExistence(timeout: 8))
        XCTAssertEqual(drinks.count, count + 1)
        app.buttons[added].tap()
        XCTAssertTrue(app.buttons["menu.sooner"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["menu.later"].isEnabled, "It is the last one")
        capture(app, "酒单_拿起一杯")
        app.buttons["menu.sooner"].tap()
        XCTAssertTrue(app.buttons["menu.later"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        app.buttons["menu.name"].tap()
        let name = app.textFields["menu.drink-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.buttons["清空"].firstMatch.tap()
        name.typeText("Garden")
        capture(app, "酒单_改酒名")
        app.finishWriting()
        XCTAssertTrue(app.buttons[added].wait(for: \.label, toEqual: "Garden", timeout: 5))
        app.buttons[added].tap()
        XCTAssertTrue(app.buttons["menu.drop"].waitForExistence(timeout: 5))
        app.buttons["menu.drop"].tap()
        XCTAssertTrue(app.buttons[added].waitForNonExistence(timeout: 5))
        XCTAssertEqual(drinks.count, count)
        app.buttons["menus.undo"].tap()
        XCTAssertTrue(app.buttons[added].wait(for: \.label, toEqual: "Garden", timeout: 5))
    }

    @MainActor func testInlineSignatureAndCustomIngredientReturnToMenu() {
        let app = app(seed: true)
        app.openPrint()
        app.buttons["menus.add"].tap()
        let all = app.buttons["menu.browse"], cups = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menu.swap.'"))
        XCTAssertTrue(cups.firstMatch.waitForExistence(timeout: 8))
        // Asked whether it can be hit while only its edge shows, the row's last button fails the test instead of answering no.
        for _ in 0..<12 where !(all.exists && app.frame.contains(all.frame)) { app.scrollViews.containing(NSPredicate(format: "identifier BEGINSWITH 'menu.swap.'")).firstMatch.swipeLeft() }
        all.tap()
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
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.drink.' AND label == 'Garden Signature'")).firstMatch.waitForExistence(timeout: 10))
        capture(app, "酒单_新材料与特调已加入")
    }

    @MainActor func testDuplicateArchiveRestoreAndDeleteMenu() {
        let app = app(seed: true)
        let menus = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.cover."))
        let away = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.open."))
        @MainActor func choose(_ id: String) {
            app.buttons["menus.more"].tap()
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5))
            app.buttons[id].tap()
        }
        app.openPrint()
        let original = away.firstMatch.identifier
        choose("menus.copy")
        // The copy lies on the table now, and the way back is still the wall.
        XCTAssertTrue(app.buttons[original].waitForNonExistence(timeout: 5))
        app.buttons["返回"].firstMatch.tap()
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 5))
        XCTAssertEqual(menus.count, 2)
        capture(app, "酒单_管理列表")
        app.openPrint()
        choose("menus.put-away")
        // Archived menus wait behind the link under the others.
        let archive = app.buttons["menus.archive"]
        XCTAssertTrue(archive.waitForExistence(timeout: 5))
        bringClear(archive, of: app.buttons["menus.party"], in: app)
        archive.tap()
        XCTAssertTrue(away.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(away.count, 1)
        away.firstMatch.tap()
        XCTAssertTrue(app.buttons["menus.painting"].waitForExistence(timeout: 8), "One put away still opens as its own page")
        choose("menus.put-away")
        app.openColours(); app.openChapter(.drinkMenus)
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["menus.archive"].exists)
        XCTAssertEqual(menus.count, 2)
        app.openPrint()
        choose("menus.pin")
        app.buttons["menus.more"].tap()
        XCTAssertTrue(app.buttons["取消置顶"].waitForExistence(timeout: 5))
        app.buttons["menus.delete"].tap()
        app.buttons["删除"].firstMatch.tap()
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 5))
        XCTAssertEqual(menus.count, 1)
    }
}
