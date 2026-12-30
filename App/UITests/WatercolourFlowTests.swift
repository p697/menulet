import XCTest
import UIKit

@MainActor final class WatercolourFlowTests: XCTestCase {
    private func launch(_ options: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-reset-coast", "-skip-onboarding", "-seed-default-menus",
                               "-app-language", "zh-Hans"] + options
        app.launch()
        return app
    }

    private func keep(_ name: String, after delay: TimeInterval = 0.55) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Settle page")], timeout: delay)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.lifetime = .keepAlways
        shot.name = "Studio-" + name
        add(shot)
    }

    func testPaperNavigationAndLivePalette() {
        let app = launch(["-seed-cabinet"])
        let mix = app.buttons["home.recipe"]
        XCTAssertTrue(mix.waitForExistence(timeout: 18))
        keep("01-glass", after: 7)
        mix.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 6))
        keep("02-recipe", after: 1.1)
        app.buttons["detail.close"].tap()
        app.openColours()
        keep("03-colours")
        app.setLight("ready")
        app.buttons["colours.shelf"].tap()
        let done = app.buttons["pan.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        keep("04-ready")
        let marked = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pan.' AND identifier != 'pan.next' AND identifier != 'pan.done' AND identifier != 'pan.ice'")).firstMatch
        XCTAssertTrue(marked.isHittable)
        let initial = marked.isSelected
        marked.tap()
        XCTAssertTrue(marked.wait(for: \.isSelected, toEqual: !initial, timeout: 5))
        marked.tap()
        XCTAssertTrue(marked.wait(for: \.isSelected, toEqual: initial, timeout: 5))
        done.tap()
        app.setLight("all")
        app.buttons["colours.drinkMenus"].tap()
        XCTAssertTrue(app.buttons["chapter.back"].waitForExistence(timeout: 8))
        keep("05-menu")
        app.buttons["paper.mix"].tap()
        XCTAssertTrue(mix.waitForExistence(timeout: 6))
        app.buttons["home.counter"].tap()
        XCTAssertTrue(app.buttons["bar.close"].waitForExistence(timeout: 10))
        keep("06-empty")
        app.buttons["bar.item.lemon_juice"].tap()
        keep("07-pour", after: 0.10)
    }

    func testPickDropsForAPrintAndRemoveOneBeforeSaving() {
        let app = launch()
        app.openChapter(.drinkMenus)
        let create = app.buttons.matching(NSPredicate(format: "identifier IN {'menus.create', 'menus.list-create'}")).firstMatch
        // Over a print it is with everything else that can be done.
        if !create.waitForExistence(timeout: 6) { app.buttons["menus.more"].tap() }
        XCTAssertTrue(create.waitForExistence(timeout: 6))
        create.tap()
        XCTAssertTrue(app.buttons["menus.create-colours"].waitForExistence(timeout: 5))
        app.buttons["menus.create-colours"].tap()
        let print = app.buttons["colours.print-selection"]
        XCTAssertTrue(print.waitForExistence(timeout: 5))
        XCTAssertFalse(print.isEnabled)
        let first = app.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.68))
        first.tap()
        XCTAssertTrue(print.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        first.tap()
        XCTAssertTrue(print.wait(for: \.isEnabled, toEqual: false, timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.70, dy: 0.50)).tap()
        first.tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.35)).tap()
        XCTAssertTrue(print.label.contains("3"))
        keep("08-picked")
        print.tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 8))
        keep("09-print")
        app.buttons["menu.drinks"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menu.drink.'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 3)
    }

    func testEnteringAColourReturnsToTheSelectedGlass() {
        let app = launch()
        app.openColours()
        let point = app.coordinate(withNormalizedOffset: CGVector(dx: 0.51, dy: 0.59))
        point.press(forDuration: 2.5)
        XCTAssertTrue(app.buttons["home.recipe"].waitForExistence(timeout: 10))
        keep("10-selected", after: 1.3)
    }

    func testCurrentLayoutKeepsThePrimaryPagesReachable() {
        let app = launch(["-seed-cabinet"])
        let glass = app.buttons.matching(NSPredicate(format: "identifier IN {'home.recipe','facing.recipe'}")).firstMatch
        XCTAssertTrue(glass.waitForExistence(timeout: 15))
        keep("layout-mix", after: 6)
        app.openColours()
        keep("layout-colours")
        app.buttons["colours.drinkMenus"].firstMatch.tap()
        XCTAssertTrue(app.buttons["menus.painting"].waitForExistence(timeout: 8))
        keep("layout-art")
        app.openCounter()
        keep("layout-counter")
    }
}
