import XCTest

final class MenuSharingFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    /// Drinks picked by name become a menu that is kept and opened again.
    @MainActor func testPickedDrinksBecomeAnEditableSavedMenu() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-cabinet", "-app-language", "zh-Hans"]
        app.launch()
        app.openChapter(.drinkMenus)
        app.buttons["menus.create"].tap()
        XCTAssertTrue(app.buttons["menus.create-drinks"].waitForExistence(timeout: 5))
        app.buttons["menus.create-drinks"].tap()
        let search = app.textFields["ink.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["menu.confirm-drinks"].isEnabled)
        search.tap(); search.typeText("gin tonic")
        let gin = app.buttons["menu.pick.gin_tonic"]
        XCTAssertTrue(gin.waitForExistence(timeout: 5)); gin.tap()
        app.buttons["search.clear"].tap(); search.typeText("gimlet")
        let gimlet = app.buttons["menu.pick.gimlet"]
        XCTAssertTrue(gimlet.waitForExistence(timeout: 5)); gimlet.tap()
        capture(app, "制作酒单_已选两杯")
        app.buttons["menu.confirm-drinks"].tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 8))
        app.buttons["menu.drinks"].tap()
        XCTAssertTrue(app.buttons["menu.drink.gin_tonic"].exists)
        XCTAssertTrue(app.buttons["menu.drink.gimlet"].exists)
        XCTAssertTrue(app.buttons["menu.reorder"].isEnabled)
        app.buttons["menu.reorder"].tap()
        capture(app, "酒单_统一排序编辑")
        app.buttons["menu.reorder"].tap()
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 12))
        capture(app, "酒单_统一纸张图片")
        app.buttons["menu.panel.style"].tap()
        app.buttons["黑板"].tap()
        app.buttons["menu.panel.copy"].tap()
        // The ink checkbox keeps native switch semantics for accessibility.
        let measures = app.switches["用量"]
        measures.tap()
        assertValue(measures, "1")
        XCTAssertTrue(app.buttons["menu.design-done"].isEnabled)
        capture(app, "酒单_统一黑板图片")
        app.buttons["menu.design-done"].tap()
        XCTAssertTrue(app.buttons["返回"].waitForExistence(timeout: 5))
        app.buttons["返回"].tap()
        let menus = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.cover."))
        XCTAssertTrue(menus.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(menus.count, 1)
        capture(app, "酒单_已保存可复用")
        app.openPrint()
        app.buttons["menus.more"].tap(); app.buttons["menus.edit"].tap()
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 12))
        app.buttons["menu.panel.style"].tap()
        XCTAssertTrue(app.buttons["黑板"].isSelected)
        app.buttons["menu.panel.copy"].tap()
        assertValue(app.switches["用量"], "1")
    }
}
