import XCTest

/// The painted glass of the first page: poured by hand, swapped by a swipe, and carried over to its recipe.
@MainActor final class PaintFlowTests: XCTestCase {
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

    func testHoldingPoursTheDrinkAndItsRecipeKeepsIt() {
        continueAfterFailure = false
        let app = launch()
        let glass = app.descendants(matching: .any)["home.glass"].firstMatch
        let recipe = app.buttons["home.recipe"]
        XCTAssertTrue(recipe.waitForExistence(timeout: 20))
        let hint = app.staticTexts["home.hint"]
        XCTAssertTrue(hint.exists)

        // Left halfway, the drink waits. Some days it begins with ice and a handful of leaves, and the first bottle comes late.
        for _ in 0..<3 where hint.exists { glass.press(forDuration: 2.5) }
        capture("half-poured")
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5), "Poured once by hand, the hint has done its job")
        let first = recipe.label
        recipe.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 10))
        capture("half-poured-recipe")
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 10))
        XCTAssertEqual(recipe.label, first)

        glass.press(forDuration: 14)
        capture("poured")

        // A curious tap writes an entry, and can be taken back.
        let sip = app.buttons["home.sip"], back = app.buttons["home.takeBack"]
        XCTAssertTrue(sip.waitForExistence(timeout: 8))
        sip.tap()
        XCTAssertTrue(app.buttons["home.had"].waitForExistence(timeout: 5))
        capture("had")
        back.tap()
        XCTAssertTrue(sip.waitForExistence(timeout: 5))
        XCTAssertFalse(back.exists)

        // Drawn slowly through a full glass the finger stirs; the drink stays where it is.
        let from = glass.coordinate(withNormalizedOffset: CGVector(dx: 0.42, dy: 0.6)), to = glass.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.62))
        from.press(forDuration: 0.02, thenDragTo: to, withVelocity: 60, thenHoldForDuration: 0.1)
        capture("stirred")
        XCTAssertEqual(recipe.label, first)
    }

    /// The month opens over the first page and closes back onto it; the words at the foot are its own again at once.
    func testTheSmallMonthOpensAndComesBackToToday() {
        continueAfterFailure = false
        let app = launch(["-seed-journal"])
        let month = app.buttons["home.month"], recipe = app.buttons["home.recipe"]
        XCTAssertTrue(month.waitForExistence(timeout: 20))
        XCTAssertGreaterThanOrEqual(month.frame.height, 44)
        let glasses = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'month.' AND identifier != 'month.share'"))
        month.tap()
        XCTAssertTrue(glasses.firstMatch.waitForExistence(timeout: 20))
        capture("month")
        app.buttons["返回"].firstMatch.tap()
        XCTAssertTrue(app.buttons["month.share"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(month.isHittable)
        XCTAssertFalse(app.buttons["menus.month"].exists, "It came from today, not from the menus")
        recipe.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 10))
    }

    func testSwipingTurnsToAnotherDrinkAndPushingItUpOpensTheRecipe() {
        continueAfterFailure = false
        let app = launch()
        let recipe = app.buttons["home.recipe"]
        XCTAssertTrue(recipe.waitForExistence(timeout: 20))
        let first = recipe.label
        let glass = app.descendants(matching: .any)["home.glass"].firstMatch
        // From beside the glass: begun slowly in a wide one, a drag stirs it.
        let left = glass.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5))
        let right = glass.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5))
        right.press(forDuration: 0.01, thenDragTo: left)
        let next = app.buttons.matching(identifier: "home.recipe").matching(NSPredicate(format: "label != %@", first)).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 8))
        capture("next-drink")
        left.press(forDuration: 0.01, thenDragTo: right)
        let back = app.buttons.matching(identifier: "home.recipe").matching(NSPredicate(format: "label == %@", first)).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 8))

        glass.swipeUp()
        let close = app.buttons["detail.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 8), "Pushing the glass up opens its recipe")
        capture("pushed-up")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 8))
        XCTAssertEqual(recipe.label, first)
    }
}
