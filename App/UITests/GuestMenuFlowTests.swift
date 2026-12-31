import XCTest

/// A new host, a guest using the same phone, and the host back at the bar.
final class GuestMenuFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-default-menus", "-seed-cabinet",
                               "-app-language", "zh-Hans", "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        XCTAssertTrue(app.buttons["menus.party"].waitForExistence(timeout: 12))
        return app
    }

    @MainActor private func capture(_ app: XCUIApplication, _ title: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = title
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The whole evening, from the drinks at home to the picture of the month.
    @MainActor func testAnEveningFromTheFirstDrinkToThePictureOfTheMonth() {
        let app = launch()
        app.buttons["menus.party"].tap()
        XCTAssertTrue(app.buttons["party.order"].waitForExistence(timeout: 10))
        let cups = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'party.cup.'"))
        XCTAssertTrue(cups.firstMatch.waitForExistence(timeout: 5))
        let before = cups.count
        capture(app, "请客_配酒")
        // One drink changes for another, and only that one.
        let first = cups.firstMatch.identifier
        cups.firstMatch.tap()
        let swap = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menu.swap.'")).firstMatch
        XCTAssertTrue(swap.waitForExistence(timeout: 5))
        capture(app, "请客_换一杯")
        swap.tap()
        XCTAssertTrue(app.buttons["party.shuffle"].waitForExistence(timeout: 5))
        XCTAssertEqual(cups.count, before)
        XCTAssertFalse(app.buttons[first].exists)
        // An invitation can go out before anybody comes.
        app.buttons["party.share"].tap()
        XCTAssertTrue(app.buttons["menu.share-image"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["menu.share-plain"].exists, "Nobody has ordered yet")
        capture(app, "请客_先发请柬")
        app.buttons["关闭"].firstMatch.tap()
        XCTAssertTrue(app.buttons["menu.share-image"].waitForNonExistence(timeout: 5))
        app.buttons["party.order"].tap()
        XCTAssertTrue(app.textFields["party.name"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["party.edit"].exists, "A friend holds this page")
        capture(app, "请客_点单")
        // Lin takes one, thinks again and takes another.
        order(app, 1, name: "Lin")
        app.buttons["party.change"].tap()
        assertValue(app.textFields["party.name"], "Lin")
        XCTAssertTrue(app.buttons["party.confirm"].isEnabled, "The drink is still circled")
        order(app, 0, name: nil); app.buttons["party.next"].tap()
        order(app, 0, name: "Mia"); app.buttons["party.next"].tap()
        order(app, 1, name: nil)
        capture(app, "请客_记下了")
        app.buttons["party.all"].tap()
        XCTAssertTrue(app.staticTexts["party.count"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["party.count"].label, "3 杯")
        capture(app, "请客_开调")
        // Two glasses of one, made one after the other with the recipe open.
        app.buttons["party.mix"].tap()
        XCTAssertTrue(app.buttons["follow-adjust"].waitForExistence(timeout: 8))
        app.buttons["follow.close"].firstMatch.tap()
        let ticks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'party.made.'"))
        XCTAssertTrue(ticks.firstMatch.waitForExistence(timeout: 8))
        for index in 0..<ticks.count { ticks.element(boundBy: index).tap() }
        let close = app.buttons["party.close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(app.buttons["party.keep"].waitForExistence(timeout: 5))
        capture(app, "请客_散场")
        app.buttons["party.keep"].tap()
        // The drinks served are this month's now, and the menu is kept with the date and the names.
        let glasses = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'month.' AND identifier != 'month.share'"))
        XCTAssertTrue(glasses.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(glasses.count, 2)
        capture(app, "请客_这个月的画")
        // A glass opens what was written about it, and from there its recipe.
        glasses.firstMatch.tap()
        let recipe = app.buttons["entry.recipe"]
        XCTAssertTrue(recipe.waitForExistence(timeout: 8))
        recipe.tap()
        XCTAssertTrue(app.buttons["recipe.mix"].firstMatch.waitForExistence(timeout: 8))
        capture(app, "请客_那一杯的配方")
        app.buttons["page.back"].firstMatch.tap()
        XCTAssertTrue(recipe.waitForExistence(timeout: 8))
        app.buttons["detail.close"].firstMatch.tap()
        XCTAssertTrue(glasses.firstMatch.wait(for: \.isHittable, toEqual: true, timeout: 8))
        app.buttons["返回"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.cover.' AND label CONTAINS 'Lin'")).firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.cover.' AND (label CONTAINS '今晚' OR label CONTAINS '号朋友')")).firstMatch.exists,
                       "An evening that is over goes by its day, and only those with a name are in its line")
        XCTAssertEqual(app.buttons["menus.party"].label, "请朋友来")
        capture(app, "请客_酒单页")
        // The rings and the names stay in its painting, and it can be shared without them.
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.cover.' AND label CONTAINS 'Lin'")).firstMatch.tap()
        let had = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.drink.' AND value CONTAINS 'Lin'")).firstMatch
        XCTAssertTrue(had.waitForExistence(timeout: 8))
        RunLoop.current.run(until: .now + 2)
        capture(app, "请客_圈和名字留在画上")
        app.buttons["menus.share"].tap()
        XCTAssertTrue(app.buttons["menu.share-plain"].waitForExistence(timeout: 5))
        capture(app, "请客_只分享酒单")
    }

    /// Leaving in the middle, or the app closing, keeps every order.
    @MainActor func testAnEveningUnderWayIsStillThereAfterTheAppCloses() {
        let app = launch()
        app.openPrint("DC27A301-6373-4E04-983D-38A8A0B2D101")
        XCTAssertTrue(app.buttons["menus.order.DC27A301-6373-4E04-983D-38A8A0B2D101"].waitForExistence(timeout: 8))
        app.buttons["menus.order.DC27A301-6373-4E04-983D-38A8A0B2D101"].tap()
        XCTAssertTrue(app.buttons["party.want.gin_tonic"].waitForExistence(timeout: 8))
        order(app, 0, name: "Lin")
        app.terminate()
        app.launchArguments.append("-keep-evening")
        app.launch()
        let back = app.buttons["menus.party"]
        XCTAssertTrue(back.waitForExistence(timeout: 12))
        XCTAssertEqual(back.label, "接着今晚的酒单")
        back.tap()
        let done = app.buttons["party.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 8))
        done.tap()
        XCTAssertEqual(app.staticTexts["party.count"].label, "1 杯")
    }

    /// Before anyone has ordered, going back is how the host changes the menu.
    @MainActor func testTheHostGoesBackFromTheFirstOrderToTheMenu() {
        let app = launch()
        app.buttons["menus.party"].tap()
        XCTAssertTrue(app.buttons["party.order"].waitForExistence(timeout: 10))
        app.buttons["party.order"].tap()
        XCTAssertTrue(app.textFields["party.name"].waitForExistence(timeout: 5))
        app.buttons["page.back"].tap()
        XCTAssertTrue(app.buttons["party.order"].waitForExistence(timeout: 5))
    }

    @MainActor private func order(_ app: XCUIApplication, _ index: Int, name: String?) {
        let drinks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'party.want.'"))
        XCTAssertTrue(drinks.firstMatch.waitForExistence(timeout: 8))
        if let name {
            let field = app.textFields["party.name"]
            field.tap(); field.typeText(name + "\n")
        }
        drinks.element(boundBy: index).tap()
        app.buttons["party.confirm"].tap()
        XCTAssertTrue(app.staticTexts["party.thanks"].waitForExistence(timeout: 5))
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
