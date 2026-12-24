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

    func testPhoneKeepsOnlyPaperTabs() {
        continueAfterFailure = false
        let app = launch(["-reset-coast"])
        func checkTabs(_ selected: String) {
            let button = app.buttons["studio.tab." + selected]
            XCTAssertTrue(button.waitForExistence(timeout: 10))
            XCTAssertTrue(button.isSelected)
            XCTAssertTrue(button.isHittable)
            XCTAssertEqual(app.tabBars.count, 0)
            XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'studio.tab.'")).count, 4)
        }

        checkTabs("menu")
        app.buttons["studio.tab.drinkMenus"].tap()
        checkTabs("drinkMenus")
        app.buttons["studio.tab.journal"].tap()
        checkTabs("journal")
        XCTAssertFalse(app.buttons["home.recipe"].exists)
        XCTAssertFalse(app.buttons["home.family.gin"].exists)
        app.buttons["studio.tab.counter"].tap()
        XCTAssertTrue(app.buttons["bar.close"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["studio.tab.menu"].exists)
        XCTAssertEqual(app.tabBars.count, 0)
        app.buttons["bar.close"].tap()
        checkTabs("journal")
        app.buttons["studio.tab.menu"].tap()
        app.buttons["home.recipe"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 8))
        app.buttons["detail.close"].tap()
        checkTabs("menu")
        capture("phone-after-detail")
    }

    func testHandBasketAndNearMiss() {
        let app = launch()
        XCTAssertTrue(app.buttons["menu.search"].waitForExistence(timeout: 10))
        capture("home")
        app.buttons["menu.search"].tap()
        let hand = app.buttons["hand.open"]
        XCTAssertTrue(hand.waitForExistence(timeout: 10))
        capture("search")
        hand.tap()
        XCTAssertTrue(app.buttons["hand.gin"].waitForExistence(timeout: 5))
        app.buttons["hand.gin"].tap()
        app.buttons["hand.tonic_water"].tap()
        XCTAssertTrue(app.buttons["shelf.recipe.gin_tonic"].waitForExistence(timeout: 5))
        capture("hand")
        app.buttons["hand.near"].tap()
        XCTAssertFalse(app.buttons["shelf.recipe.gin_tonic"].exists)
        capture("near")
        app.buttons["hand.choose"].tap()
        XCTAssertTrue(app.buttons["sheet.close"].waitForExistence(timeout: 5))
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(app.buttons["hand.tonic_water"].isSelected)
    }

    func testCombinedFilter() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.watch"].waitForExistence(timeout: 10))
        app.swipeUp()
        let family = app.buttons["home.family.gin"]
        XCTAssertTrue(family.waitForExistence(timeout: 5))
        family.tap()
        app.buttons["shelf.filters"].tap()
        XCTAssertTrue(app.buttons["气泡"].waitForExistence(timeout: 5))
        app.buttons["气泡"].tap()
        app.buttons["直调"].tap()
        capture("filters")
        app.buttons["shelf.apply"].tap()
        XCTAssertTrue(app.buttons["shelf.recipe.gin_tonic"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["shelf.recipe.negroni"].exists)
        capture("browse")
    }

    func testFavoriteInFolio() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.recipe"].waitForExistence(timeout: 10))
        app.buttons["home.recipe"].tap()
        let heart = app.buttons["recipe.favorite"]
        XCTAssertTrue(heart.waitForExistence(timeout: 10))
        capture("detail")
        if heart.label == "收藏" { heart.tap() }
        app.buttons["detail.close"].tap()
        app.buttons["studio.tab.journal"].tap()
        XCTAssertTrue(app.buttons["folio.favorites"].waitForExistence(timeout: 5))
        app.buttons["folio.favorites"].tap()
        let kept = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'shelf.recipe.'")).firstMatch
        XCTAssertTrue(kept.waitForExistence(timeout: 5))
        capture("folio")
        kept.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 5))
    }

    func testCreationKeepsItsRecipeAndMenuDestination() {
        let app = launch(["-seed-two-recipes"])
        XCTAssertTrue(app.buttons["studio.tab.journal"].waitForExistence(timeout: 10))
        app.buttons["studio.tab.journal"].tap()
        app.buttons["folio.creations"].tap()
        let creation = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'folio.creation.'")).firstMatch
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
        app.buttons["studio.tab.drinkMenus"].tap()
        app.buttons["menus.order.DC27A301-6373-4E04-983D-38A8A0B2D101"].tap()
        XCTAssertTrue(app.buttons["guest.review"].waitForExistence(timeout: 8))
        let custom = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'guest.add.' AND NOT (identifier IN %@)", ["guest.add.spritz", "guest.add.mojito", "guest.add.tequila_sunrise", "guest.add.gin_tonic", "guest.add.daiquiri"])).firstMatch
        for _ in 0..<4 where !custom.exists { app.swipeUp() }
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
    }

    func testMenuStartsWithOrdering() {
        let app = launch()
        XCTAssertTrue(app.buttons["studio.tab.drinkMenus"].waitForExistence(timeout: 10))
        app.buttons["studio.tab.drinkMenus"].tap()
        let order = app.buttons["menus.order.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        XCTAssertTrue(order.waitForExistence(timeout: 8))
        order.tap()
        let spritz = app.buttons["guest.add.spritz"]
        XCTAssertTrue(spritz.waitForExistence(timeout: 8))
        capture("menu")
        spritz.tap()
        let review = app.buttons["guest.review"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        XCTAssertTrue(review.isHittable)
        review.tap()
        XCTAssertTrue(app.buttons["guest.follow.spritz"].waitForExistence(timeout: 5))
        capture("order")
    }
}
