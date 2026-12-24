import XCTest

/// A new host, a guest using the same phone, and the host back at the bar.
final class GuestMenuFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(stocked: Bool = false, language: String = "zh-Hans") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-default-menus",
                               "-app-language", language, "-route", "xiaojiudan://tab/drinkMenus"]
        if stocked { app.launchArguments.append("-seed-cabinet") }
        app.launch()
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 12))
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
        XCTAssertEqual(order.value as? String, "1 杯")
        capture(app, "从书架直接点酒")
        app.buttons["guest.close"].tap()
        let resume = app.buttons["menu.guests"]
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        // Back on the shelf the round is still waiting, and it is there again in the poster.
        app.navigationBars.buttons["返回"].firstMatch.tap()
        XCTAssertTrue(guest.waitForExistence(timeout: 8))
        XCTAssertEqual(guest.value as? String, "1 杯")
        capture(app, "酒单架_待调一杯")
        app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"].tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        resume.tap()
        XCTAssertTrue(order.waitForExistence(timeout: 6))
        XCTAssertEqual(order.value as? String, "1 杯")
    }

    @MainActor func testRecipeMarginNotesScaleAndJumpToTheIngredient() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://recipe/negroni"]
        app.launch()
        let side = app.buttons["recipe.margin.2"]
        XCTAssertTrue(side.waitForExistence(timeout: 12))
        let stepper = app.descendants(matching: .any)["份数"].firstMatch
        XCTAssertTrue(stepper.waitForExistence(timeout: 6))
        let before = side.value as? String
        XCTAssertFalse(before?.isEmpty ?? true)
        capture(app, "尼格罗尼的三味")
        stepper.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5)).tap()
        XCTAssertNotEqual(before, side.value as? String)
        capture(app, "尼格罗尼双杯")
        side.tap()
        let item = app.buttons["recipe.ingredient.sweet_vermouth"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        XCTAssertTrue(item.wait(for: \.isHittable, toEqual: true, timeout: 5))
    }

    @MainActor func testOrderTwoServingsReviewIngredientsAndFollowSnapshot() {
        let app = launch()
        openGuests(app)
        let review = app.buttons["guest.review"]
        XCTAssertFalse(review.isEnabled)
        let count = app.descendants(matching: .any)["guest.count.gin_tonic"]
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        let more = count.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        more.tap()
        more.tap()
        XCTAssertEqual(count.value as? String, "2 杯")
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

    @MainActor func testCabinetMenuIsImmediatelyReadyForGuests() {
        let app = launch(stocked: true, language: "en")
        let build = app.buttons["menus.from-bar"]
        XCTAssertTrue(build.waitForExistence(timeout: 6))
        build.tap()
        let guests = app.buttons["menu.guests"]
        XCTAssertTrue(guests.waitForExistence(timeout: 8))
        guests.tap()
        XCTAssertTrue(app.buttons["guest.close"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["guest.review"].isEnabled)
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'guest.count.'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        capture(app, "英文_从酒柜直接点单")
        app.buttons["guest.close"].tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 6))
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
        app.buttons["home.next"].tap()
        let next = app.buttons.matching(identifier: "home.recipe")
            .matching(NSPredicate(format: "label != %@", first)).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 4))
        let selected = next.label
        app.buttons["home.favorite"].tap()
        XCTAssertEqual(app.buttons["home.favorite"].label, "取消收藏")
        app.buttons["home.watch"].tap()
        let closeFilm = app.buttons["mixing.close"]
        XCTAssertTrue(closeFilm.waitForExistence(timeout: 8))
        closeFilm.tap()
        XCTAssertTrue(closeFilm.waitForNonExistence(timeout: 5))
        app.buttons["home.mix"].tap()
        let closeBar = app.buttons["bar.close"]
        XCTAssertTrue(closeBar.waitForExistence(timeout: 8))
        capture(app, "初见_带入配方")
        closeBar.tap()
        XCTAssertTrue(closeBar.waitForNonExistence(timeout: 5))
        XCTAssertEqual(featured.label, selected)
        XCTAssertEqual(app.buttons["home.favorite"].label, "取消收藏")
    }
}
