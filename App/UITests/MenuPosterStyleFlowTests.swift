import XCTest

final class MenuPosterStyleFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    @MainActor func testEveryTemplateAndPaperRemainEditableInTheSameCanvas() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-menus", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        let menu = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.open.")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 15)); menu.tap()
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.style"].waitForExistence(timeout: 10))
        app.buttons["menu.panel.style"].tap()
        for style in ["dusk", "group", "swatch", "poem", "cut", "light", "window", "lily", "dots", "woodcut", "engraving", "crayon", "memphis", "signature", "signatureList", "handwritten", "gilded", "cellar", "list"] {
            let button = app.buttons["menu.style." + style]
            // A flick can run past the one looked for; a short drag moves about one print at a time.
            let row = app.scrollViews["menu.appearance"]
            for _ in 0..<8 where !button.isHittable {
                row.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.4))
                    .press(forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)), withVelocity: .slow, thenHoldForDuration: 0.2)
            }
            XCTAssertTrue(button.isHittable); button.tap()
            XCTAssertTrue(button.isSelected)
        }
        let paper = app.buttons["牛皮纸"]
        for _ in 0..<5 where !paper.isHittable { app.scrollViews["menu.design-inspector"].swipeUp() }
        XCTAssertTrue(paper.isHittable); paper.tap()
        app.buttons["menu.design-done"].tap(); app.buttons["menu.design"].tap()
        app.buttons["menu.panel.style"].tap()
        for _ in 0..<5 where !paper.isHittable { app.scrollViews["menu.design-inspector"].swipeUp() }
        XCTAssertTrue(paper.isSelected)
    }

    /// A menu printed in an older style only tries a painting on. It is kept or taken back by the reader's own word.
    @MainActor func testAnOlderPrintTriesAPaintingBeforeKeepingIt() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-menus", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        XCTAssertTrue(app.buttons["menus.more"].wait(for: \.isHittable, toEqual: true, timeout: 15))
        app.buttons["menus.more"].tap(); app.buttons["menus.edit"].tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 8)); app.buttons["menu.design"].tap()
        let old = app.buttons["menu.style.signature"], row = app.scrollViews["menu.appearance"]
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        for _ in 0..<18 where !old.isHittable {
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.4))
                .press(forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(old.isHittable); old.tap()
        app.buttons["menu.design-done"].tap()
        XCTAssertTrue(app.buttons["返回"].waitForExistence(timeout: 5)); app.buttons["返回"].tap()

        let style = app.buttons["menus.painting"]
        XCTAssertTrue(style.wait(for: \.isHittable, toEqual: true, timeout: 8))
        let original = style.value as? String
        app.choosePainting("dusk")
        XCTAssertTrue(app.buttons["menus.revert"].waitForExistence(timeout: 5) && app.buttons["menus.apply"].exists)
        RunLoop.current.run(until: .now + 1.5)
        app.buttons["menus.revert"].tap()
        XCTAssertTrue(app.buttons["menus.revert"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(style.value as? String, original)

        app.choosePainting("dusk")
        let tried = style.value as? String
        XCTAssertNotEqual(tried, original)
        app.buttons["menus.more"].tap(); app.buttons["menus.edit"].tap()
        let keep = app.buttons["menus.confirm-painting"]
        XCTAssertTrue(keep.waitForExistence(timeout: 5) && app.buttons["menus.discard-painting"].exists)
        keep.tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 8))
        app.buttons["返回"].tap()
        XCTAssertTrue(style.wait(for: \.isHittable, toEqual: true, timeout: 8))
        XCTAssertEqual(style.value as? String, tried)
        XCTAssertFalse(app.buttons["menus.revert"].exists)
    }
}
