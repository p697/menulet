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
        XCTAssertFalse(app.buttons["colours.cabinet"].exists)
        app.setLight("mine")
        for chapter in [XCUIApplication.Chapter.drinkMenus, .journal, .cabinet] {
            app.openChapter(chapter)
            let back = app.buttons["chapter.back"]
            XCTAssertTrue(back.waitForExistence(timeout: 8), "\(chapter)")
            XCTAssertFalse(glass.isHittable)
            XCTAssertEqual(app.tabBars.count, 0)
            back.tap()
            XCTAssertTrue(back.waitForNonExistence(timeout: 8), "\(chapter)")
            XCTAssertTrue(all.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertTrue(all.label.contains("喝过"), all.label)
        }

        app.setLight("showAll")
        app.openCounter()
        XCTAssertFalse(all.isHittable)
        XCTAssertEqual(app.tabBars.count, 0)
        app.buttons["bar.close"].tap()
        XCTAssertTrue(app.buttons["bar.close"].waitForNonExistence(timeout: 8))
        XCTAssertTrue(all.isHittable)
        XCTAssertTrue(all.label.contains("全部"), all.label)

        // And back to the glass.
        app.buttons["colours.close"].tap()
        XCTAssertTrue(all.waitForNonExistence(timeout: 8))
        XCTAssertTrue(glass.isHittable)
        capture("phone-after-card")
    }

    func testHandBasketAndNearMiss() {
        let app = launch()
        app.openSearch()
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

    func testFavoriteInFolio() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.recipe"].waitForExistence(timeout: 10))
        app.buttons["home.recipe"].tap()
        let heart = app.buttons["recipe.favorite"]
        XCTAssertTrue(heart.waitForExistence(timeout: 10))
        capture("detail")
        if heart.label == "收藏" { heart.tap() }
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))
        app.openChapter(.journal)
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
        app.openChapter(.journal)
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
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))
        openOrder(app)
        app.swipeUp()
        let custom = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'guest.add.' AND NOT (identifier IN %@)", ["guest.add.spritz", "guest.add.mojito", "guest.add.tequila_sunrise", "guest.add.gin_tonic", "guest.add.daiquiri"])).firstMatch
        for _ in 0..<4 where !custom.exists { app.swipeUp() }
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
    }

    /// 给朋友点酒 on the first menu of the shelf, 海边的午后.
    private func openOrder(_ app: XCUIApplication) {
        app.openChapter(.drinkMenus)
        app.buttons["menus.more"].tap()
        let order = app.buttons["menus.order.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        XCTAssertTrue(order.waitForExistence(timeout: 8))
        order.tap()
        XCTAssertTrue(app.buttons["guest.review"].waitForExistence(timeout: 8))
    }

    func testMenuStartsWithOrdering() {
        let app = launch()
        openOrder(app)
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
