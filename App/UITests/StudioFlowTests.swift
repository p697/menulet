import XCTest

@MainActor final class StudioFlowTests: XCTestCase {
    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-default-menus", "-app-language", "zh-Hans"] + arguments
        app.launch()
        return app
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Three screens and no tab bar: the glass, its recipe and the colour card reach each other, and whatever opens from
    /// the card comes back to it.
    func testPhoneKeepsOnlyPaperTabs() {
        continueAfterFailure = false
        let app = launch(["-reset-coast"])
        let glass = app.buttons["home.recipe"], all = app.buttons["colours.all"]
        XCTAssertTrue(glass.waitForExistence(timeout: 20))
        XCTAssertEqual(app.tabBars.count, 0)

        // The glass and its recipe.
        glass.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 8))
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 8))
        XCTAssertTrue(glass.isHittable)

        // The card, every chapter behind it, and back to the half it was opened from.
        app.buttons["home.colours"].tap()
        XCTAssertTrue(all.waitForExistence(timeout: 8))
        XCTAssertFalse(glass.isHittable)
        app.setLight("mine")
        for chapter in [XCUIApplication.Chapter.drinkMenus, .journal] {
            app.openChapter(chapter)
            let back = app.buttons["chapter.back"]
            XCTAssertTrue(back.waitForExistence(timeout: 8), "\(chapter)")
            XCTAssertFalse(glass.isHittable)
            XCTAssertEqual(app.tabBars.count, 0)
            back.tap()
            XCTAssertTrue(back.waitForNonExistence(timeout: 8), "\(chapter)")
            XCTAssertTrue(app.buttons["colours.mine"].wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertTrue(app.buttons["colours.mine"].isSelected)
        }

        app.setLight("all")
        XCTAssertTrue(all.label.contains("全部"), all.label)

        // And back to the glass.
        app.buttons["colours.close"].tap()
        XCTAssertTrue(all.waitForNonExistence(timeout: 8))
        XCTAssertTrue(glass.isHittable)
        capture("phone-after-card")
    }

    /// What is liked is a light on the card. In the largest type the card is a list, where one drink can be told from another.
    func testFavoriteOnTheCard() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        XCTAssertTrue(app.buttons["home.recipe"].waitForExistence(timeout: 10))
        app.buttons["home.recipe"].tap()
        let heart = app.buttons["recipe.favorite"]
        XCTAssertTrue(heart.waitForExistence(timeout: 10))
        capture("detail")
        if heart.label == "收藏" { heart.tap() }
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))
        app.openColours()
        app.setLight("liked")
        let kept = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'colours.recipe.'")).firstMatch
        XCTAssertTrue(kept.waitForExistence(timeout: 5))
        capture("liked")
        kept.tap()
        XCTAssertTrue(app.buttons["home.recipe"].waitForExistence(timeout: 8))
    }

    func testCreationKeepsItsRecipeAndMenuDestination() {
        let app = launch(["-seed-two-recipes", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"])
        app.openColours()
        app.setLight("creations")
        let creation = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'colours.recipe.'")).firstMatch
        XCTAssertTrue(creation.waitForExistence(timeout: 5))
        creation.tap()
        XCTAssertTrue(app.buttons["recipe.menu"].waitForExistence(timeout: 8))
        capture("creation")
        let add = app.buttons["recipe.menu"]
        if add.frame.maxY >= app.buttons["recipe.mix"].frame.minY {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).press(forDuration: 0.1,
                thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(add.isHittable)
        add.tap()
        let book = app.buttons["海边的午后"]
        XCTAssertTrue(book.waitForExistence(timeout: 5))
        book.tap()
        XCTAssertTrue(book.waitForNonExistence(timeout: 5))
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))
        openOrder(app)
        let custom = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'party.want.' AND NOT (identifier IN %@)", ["party.want.spritz", "party.want.mojito", "party.want.tequila_sunrise", "party.want.gin_tonic", "party.want.daiquiri"])).firstMatch
        for _ in 0..<4 where !custom.exists { app.swipeUp() }
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
    }

    /// 给朋友点酒 on 海边的午后.
    private func openOrder(_ app: XCUIApplication) {
        app.openChapter(.drinkMenus)
        app.openPrint("DC27A301-6373-4E04-983D-38A8A0B2D101")
        let order = app.buttons["menus.order.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        XCTAssertTrue(order.waitForExistence(timeout: 8))
        order.tap()
        XCTAssertTrue(app.buttons["party.confirm"].waitForExistence(timeout: 8))
    }

    func testMenuStartsWithOrdering() {
        let app = launch()
        openOrder(app)
        let spritz = app.buttons["party.want.spritz"]
        XCTAssertTrue(spritz.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["party.confirm"].isEnabled)
        capture("menu")
        spritz.tap()
        app.buttons["party.confirm"].tap()
        XCTAssertTrue(app.buttons["party.all"].waitForExistence(timeout: 5))
        app.buttons["party.all"].tap()
        XCTAssertTrue(app.buttons["party.round.spritz"].waitForExistence(timeout: 5))
        capture("order")
    }

    func testAppearancePersists() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://tab/menu"]
        app.launch(); app.openSettings()
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "settings"; shot.lifetime = .keepAlways; add(shot)
        app.buttons["settings.appearance"].tap(); app.buttons["深色"].tap()
        app.buttons["settings.close"].tap()
        app.terminate(); app.launch(); app.openSettings()
        XCTAssertTrue(app.buttons["settings.appearance"].label.contains("深色"))
        // Leave shared test preferences at the defaults for unrelated UI suites.
        app.buttons["settings.appearance"].tap(); app.buttons["自动"].tap()
    }
}
