import XCTest

final class MenuSharingFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// 今晚能调 is reached by its link, as from the widget and Siri.
    @MainActor private func launchTonight() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-cabinet", "-route", "xiaojiudan://tab/tonight"]
        app.launch()
        XCTAssertTrue(app.buttons["tonight.create-menu"].waitForExistence(timeout: 12))
        return app
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor func testFilteredTonightBecomesAnEditableSavedMenu() {
        let app = launchTonight()
        app.buttons["金酒"].firstMatch.tap()
        capture(app, "今晚能调_制作酒单入口")
        app.buttons["tonight.create-menu"].tap()
        let search = app.textFields["ink.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["menu.confirm-drinks"].isEnabled)
        search.tap(); search.typeText("cuba libre")
        XCTAssertTrue(app.staticTexts["没找到“cuba libre”"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["menu.pick.cuba_libre"].exists, "Only the captured gin filter is offered")
        app.buttons["search.clear"].tap(); search.typeText("gin tonic")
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
        XCTAssertFalse(app.buttons["menu.drink.cuba_libre"].exists)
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
        XCTAssertEqual(measures.value as? String, "1")
        XCTAssertTrue(app.buttons["menu.design-done"].isEnabled)
        capture(app, "酒单_统一黑板图片")
        app.buttons["menu.design-done"].tap()
        XCTAssertTrue(app.buttons["返回"].waitForExistence(timeout: 5))
        app.buttons["返回"].tap()
        let menus = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.open."))
        XCTAssertTrue(menus.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(menus.count, 1)
        capture(app, "酒单_已保存可复用")
        menus.firstMatch.tap()
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 12))
        app.buttons["menu.panel.style"].tap()
        XCTAssertTrue(app.buttons["黑板"].isSelected)
        app.buttons["menu.panel.copy"].tap()
        XCTAssertEqual(app.switches["用量"].value as? String, "1")
    }

    @MainActor func testCancelDoesNotLeaveDraftsAndAllSelectedDrinksSurvive() {
        var app = launchTonight()
        for _ in 0..<2 {
            app.buttons["tonight.create-menu"].tap()
            XCTAssertTrue(app.buttons["menu.select-all"].waitForExistence(timeout: 5))
            app.buttons["sheet.close"].tap()
            XCTAssertTrue(app.buttons["tonight.create-menu"].waitForExistence(timeout: 5))
        }
        app.navigationBars.buttons["返回"].firstMatch.tap()
        XCTAssertTrue(app.buttons["studio.tab.drinkMenus"].waitForExistence(timeout: 5))
        app.buttons["studio.tab.drinkMenus"].tap()
        XCTAssertTrue(app.buttons["menus.list-create"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.open.")).count, 0)
        app.terminate()
        app = launchTonight()
        app.buttons["tonight.create-menu"].tap()
        app.buttons["menu.select-all"].tap()
        let confirm = app.buttons["menu.confirm-drinks"]
        XCTAssertTrue(confirm.isEnabled)
        let count = Int(confirm.label.filter(\.isNumber)) ?? 0
        XCTAssertGreaterThan(count, 10)
        app.buttons["menu.select-all"].tap()
        XCTAssertFalse(confirm.isEnabled)
        app.buttons["menu.select-all"].tap()
        confirm.tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 8))
        app.buttons["menu.drinks"].tap()
        XCTAssertTrue(app.staticTexts["酒款：\(count)"].exists)
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 12))
        capture(app, "酒单_全部酒款进入统一长图")
    }
}
