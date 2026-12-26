import XCTest

/// A new host, a guest using the same phone, and the host back at the bar.
final class GuestMenuFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-default-menus",
                               "-app-language", "zh-Hans", "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        XCTAssertTrue(app.buttons["menus.more"].waitForExistence(timeout: 12))
        return app
    }

    @MainActor private func capture(_ app: XCUIApplication, _ title: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = title
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor private func openGuests(_ app: XCUIApplication) {
        let card = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        let guests = app.buttons["menu.guests"]
        XCTAssertTrue(guests.waitForExistence(timeout: 8))
        guests.tap()
        XCTAssertTrue(app.buttons["guest.review"].waitForExistence(timeout: 5))
    }

    @MainActor func testLibraryCanSeatFriendsWithoutEditingAndKeepsTheirOrder() {
        let app = launch()
        app.buttons["menus.more"].tap()
        let guest = app.buttons["menus.order.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        XCTAssertTrue(guest.waitForExistence(timeout: 8))
        XCTAssertTrue(guest.isHittable)
        capture(app, "酒单书架")
        guest.tap()
        // The stepper appears with the first glass; until then a drink is poured from its picture.
        let pour = app.buttons["guest.pour.gin_tonic"]
        XCTAssertTrue(pour.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["guest.close"].wait(for: \.isHittable, toEqual: true, timeout: 6))
        let edit = app.buttons["menu.manage"]
        XCTAssertFalse(edit.exists && edit.isHittable)
        for _ in 0..<4 where !pour.isHittable { app.swipeUp() }
        pour.tap()
        let order = app.descendants(matching: .any)["guest.count.gin_tonic"]
        XCTAssertTrue(order.waitForExistence(timeout: 5))
        assertValue(order, "1 杯")
        capture(app, "从书架直接点酒")
        app.buttons["guest.close"].tap()
        let resume = app.buttons["menu.guests"]
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        // Back on the shelf the round is still waiting, and it is there again in the poster.
        app.navigationBars.buttons["返回"].firstMatch.tap()
        app.buttons["menus.more"].tap()
        XCTAssertTrue(guest.waitForExistence(timeout: 8))
        assertValue(guest, "1 杯")
        capture(app, "酒单架_待调一杯")
        app.buttons["关闭"].firstMatch.tap()
        XCTAssertTrue(guest.waitForNonExistence(timeout: 5))
        app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"].tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        resume.tap()
        XCTAssertTrue(order.waitForExistence(timeout: 6))
        assertValue(order, "1 杯")
    }

    @MainActor func testServingsScaleTheIngredientLines() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://recipe/negroni"]
        app.launch()
        let item = app.buttons["recipe.ingredient.sweet_vermouth"]
        XCTAssertTrue(item.waitForExistence(timeout: 12))
        let before = item.label
        let stepper = app.descendants(matching: .any)["份数"].firstMatch
        XCTAssertTrue(stepper.waitForExistence(timeout: 6))
        for _ in 0..<4 where !stepper.isHittable { app.swipeUp() }
        stepper.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5)).tap()
        let scaled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", before), object: item)
        XCTAssertEqual(XCTWaiter.wait(for: [scaled], timeout: 5), .completed, "The ingredient keeps the amount for one glass")
        capture(app, "尼格罗尼双杯")
    }

    @MainActor func testOrderTwoServingsReviewIngredientsAndFollowSnapshot() {
        let app = launch()
        openGuests(app)
        let review = app.buttons["guest.review"]
        XCTAssertFalse(review.isEnabled)
        // The first glass is poured from its picture; the stepper that appears takes the second.
        let pour = app.buttons["guest.pour.gin_tonic"]
        bringClear(pour, of: review, in: app)
        pour.tap()
        let count = app.descendants(matching: .any)["guest.count.gin_tonic"]
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        assertValue(count, "1 杯")
        bringClear(count, of: review, in: app)
        count.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        assertValue(count, "2 杯")
        XCTAssertTrue(review.isEnabled)
        capture(app, "点单_金汤力两杯")
        review.tap()
        let make = app.buttons["guest.follow.gin_tonic"]
        XCTAssertTrue(make.waitForExistence(timeout: 5))
        let supply = app.buttons["guest.supply.gin.ml"]
        XCTAssertTrue(supply.waitForExistence(timeout: 5))
        supply.tap()
        XCTAssertTrue(supply.isSelected)
        capture(app, "点单_用量合计")
        make.tap()
        XCTAssertTrue(app.buttons["follow-adjust"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '2 杯'")).firstMatch.exists)
        capture(app, "点单_跟调两杯")
    }

    @MainActor func testTurnThePageInsideTheIllustrationWithoutOpeningTheDrink() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-app-language", "zh-Hans"]
        app.launch()
        let picture = app.buttons["home.recipe"]
        XCTAssertTrue(picture.waitForExistence(timeout: 8))
        let first = picture.label
        let sheet = app.descendants(matching: .any)["home.glass"].firstMatch
        let left = sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
        let right = sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        right.press(forDuration: 0.08, thenDragTo: left)
        let changed = app.buttons.matching(identifier: "home.recipe")
            .matching(NSPredicate(format: "label != %@", first)).firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["detail.close"].exists)
        changed.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 6))
    }

    @MainActor func testFirstVisitBrowseWatchTryAndReturn() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-reset-coast", "-app-language", "zh-Hans"]
        app.launch()
        let start = app.buttons.matching(NSPredicate(format: "label CONTAINS '进来坐'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        capture(app, "初见_年龄确认")
        start.tap()
        let featured = app.buttons["home.recipe"]
        XCTAssertTrue(featured.waitForExistence(timeout: 8))
        let first = featured.label
        capture(app, "初见_今日推荐")
        let sheet = app.descendants(matching: .any)["home.glass"].firstMatch
        sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
            .press(forDuration: 0.08, thenDragTo: sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)))
        let next = app.buttons.matching(identifier: "home.recipe")
            .matching(NSPredicate(format: "label != %@", first)).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 4))
        let selected = next.label
        next.tap()
        let close = app.buttons["detail.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 8))
        let heart = app.buttons["recipe.favorite"]
        if heart.label == "收藏" { heart.tap() }
        XCTAssertEqual(heart.label, "取消收藏")
        tapRecipeTool("recipe.demonstration", in: app)
        let closeFilm = app.buttons["mixing.close"]
        XCTAssertTrue(closeFilm.waitForExistence(timeout: 8))
        closeFilm.tap()
        XCTAssertTrue(closeFilm.waitForNonExistence(timeout: 5))
        tapRecipeTool("recipe.mix", in: app)
        let closeBar = app.buttons["bar.close"]
        XCTAssertTrue(closeBar.waitForExistence(timeout: 8))
        capture(app, "初见_带入配方")
        closeBar.tap()
        XCTAssertTrue(closeBar.waitForNonExistence(timeout: 5))
        XCTAssertEqual(heart.label, "取消收藏")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertEqual(featured.label, selected)
    }
}
