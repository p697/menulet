import XCTest
import UIKit

final class TabletWorkspaceFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(route: String = "xiaojiudan://tab/menu", language: String = "zh-Hans") throws -> XCUIApplication {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad workspace coverage")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-cabinet", "-seed-journal", "-seed-menus", "-app-language", language, "-route", route]
        app.launch()
        maximize(app)
        XCTAssertTrue(app.descendants(matching: .any)["tablet.tab.menu"].firstMatch.waitForExistence(timeout: 15))
        return app
    }

    /// Window placement survives relaunches. Begin each case from a full-size workspace.
    @MainActor private func maximize(_ app: XCUIApplication) {
        let window = app.windows.firstMatch
        // The UI-test runner reports its own compatibility-sized UIScreen bounds.
        // The screenshot contains the actual iPad display pixels (all supported iPads are 2x).
        let image = XCUIScreen.main.screenshot().image.cgImage!
        let width = CGFloat(max(image.width, image.height)) / 2
        let height = CGFloat(min(image.width, image.height)) / 2
        guard window.frame.width < width - 100 else { return }
        let origin = window.frame.origin
        let target = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: width - origin.x - 6, dy: height - origin.y - 6))
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.995, dy: 0.995))
            .press(forDuration: 0.3, thenDragTo: target)
        let full = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in window.frame.width > width - 100 }, object: window)
        XCTAssertEqual(XCTWaiter.wait(for: [full], timeout: 5), .completed)
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        // A full-screen capture avoids the rotated app-window cropping bug in Simulator.
        // Let the native 0.2 s panel/rotation transition finish before taking pixels.
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Settle visual transition")], timeout: 0.6)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor func testBrowseDetailRotationAndChildFlow() throws {
        let app = try launch()
        capture(app, "iPad_01_首页横屏")
        let card = app.buttons["home.recipe"]
        XCTAssertTrue(card.waitForExistence(timeout: 10)); card.tap()
        let close = app.buttons["detail.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        XCTAssertTrue(card.isHittable, "Wide window must retain recipe browsing")
        capture(app, "iPad_02_配方双栏")
        app.buttons["tablet.settings"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 5))
        app.buttons["settings.close"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(close.isHittable)
        // Leaving the chapter closes the recipe beside it.
        app.buttons["tablet.tab.journal"].tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tablet.tab.journal"].isSelected)
        capture(app, "iPad_05_收藏横屏")
        app.buttons["tablet.tab.menu"].tap()
        XCTAssertTrue(card.wait(for: \.isHittable, toEqual: true, timeout: 5)); card.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        app.buttons["recipe.log"].tap()
        XCTAssertTrue(app.buttons["sheet.close"].waitForExistence(timeout: 5))
        app.buttons["sheet.close"].tap()
        XCTAssertTrue(app.buttons["sheet.close"].waitForNonExistence(timeout: 5))
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        capture(app, "iPad_03_配方竖屏")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(card.wait(for: \.isHittable, toEqual: true, timeout: 5)); card.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 5)); close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
    }

    /// The browser keeps working beside an open recipe, and keeps its page when the recipe closes.
    @MainActor func testSearchBesideAnOpenRecipe() throws {
        let app = try launch(route: "xiaojiudan://recipe/margarita")
        let close = app.buttons["detail.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        let search = app.buttons["menu.search"]
        XCTAssertTrue(search.isHittable)
        XCTAssertGreaterThan(close.frame.minX, search.frame.maxX)
        capture(app, "iPad_14_配方详情等宽")
        search.tap()
        let field = app.textFields["ink.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText("gin tonic\n")
        let drink = app.buttons["shelf.recipe.gin_tonic"]
        XCTAssertTrue(drink.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["recipe.log"].isHittable)
        drink.tap()
        XCTAssertTrue(app.staticTexts["金汤力"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(field.isHittable)
        XCTAssertLessThan(field.frame.maxX, close.frame.minX)
        capture(app, "iPad_15_详情旁搜索")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(close.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(field.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(field.value as? String, "gin tonic")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertTrue(drink.isHittable)
    }

    @MainActor func testMenuInspectorPersistsAcrossRotation() throws {
        let app = try launch(route: "xiaojiudan://tab/drinkMenus")
        let menu = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "menus.open.")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10)); menu.tap()
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.copy"].waitForExistence(timeout: 10)); app.buttons["menu.panel.copy"].tap()
        let field = app.textFields["menu.copy-name.gin_tonic"]
        XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "iPad Garden")
        app.buttons["menu.inspector-close"].tap()
        // The tools ride on the keyboard, so they are in place once it has gone.
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        app.buttons["menu.panel.copy"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        capture(app, "iPad_06_酒单工作台")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertEqual(field.value as? String, "iPad Garden")
        capture(app, "iPad_07_酒单竖屏")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertEqual(field.value as? String, "iPad Garden")
        app.buttons["menu.design-done"].tap()
        XCTAssertTrue(app.buttons["menu.export-actions"].isEnabled)
    }

    @MainActor func testComposerDraftSurvivesRotation() throws {
        let app = try launch()
        app.buttons["tablet.tab.journal"].tap()
        app.buttons["folio.creations"].tap()
        app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        let name = app.textFields["recipe-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10)); name.tap(); name.typeText("Twilight Garden")
        // A native navigation toolbar remains reachable with the keyboard visible.
        capture(app, "iPad_08_配方创作")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertEqual(name.value as? String, "Twilight Garden")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertEqual(name.value as? String, "Twilight Garden")
        XCTAssertTrue(app.buttons["recipe.more"].isHittable)
    }

    @MainActor func testFollowStepSurvivesRotation() throws {
        let app = try launch(route: "xiaojiudan://follow/margarita?step=2")
        XCTAssertTrue(app.buttons["follow.close"].waitForExistence(timeout: 15))
        capture(app, "iPad_09_调酒横屏")
        XCUIDevice.shared.orientation = .portrait
        let primaryReady = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: app.buttons["follow.primary"])
        XCTAssertEqual(XCTWaiter.wait(for: [primaryReady], timeout: 5), .completed)
        capture(app, "iPad_10_调酒竖屏")
        XCUIDevice.shared.orientation = .landscapeLeft
        app.buttons["follow.primary"].tap()
        XCTAssertTrue(app.buttons["follow.previous"].isHittable)
    }
    @MainActor func testWindowResizeKeepsTheSelectedRecipe() throws {
        let app = try launch(route: "xiaojiudan://recipe/margarita")
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 10))
        let window = app.windows.firstMatch
        let original = window.frame
        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 0.995, dy: 0.995))
        let smaller = window.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.85))
        corner.press(forDuration: 0.3, thenDragTo: smaller)
        let resized = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in window.frame.width < original.width - 200 }, object: window)
        XCTAssertEqual(XCTWaiter.wait(for: [resized], timeout: 5), .completed)
        capture(app, "iPad_11_窄窗口配方")
        XCTAssertTrue(app.buttons["detail.close"].isHittable)
        let follow = app.buttons["recipe.follow"]
        // The bar at the foot holds mixing and watching; following along comes after the ingredients.
        // Dragged from inside the window: a swipe on the app itself is aimed as if the app still filled the screen.
        for _ in 0..<4 where !follow.isHittable {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        }
        XCTAssertTrue(follow.isHittable)
        follow.tap()
        XCTAssertTrue(app.buttons["follow.close"].waitForExistence(timeout: 5))
        app.buttons["follow.close"].tap()
        XCTAssertTrue(app.buttons["follow.close"].waitForNonExistence(timeout: 5))
        maximize(app)
    }

    @MainActor func testEnglishAndArabicJournal() throws {
        for language in ["en", "ar"] {
            let app = try launch(route: "xiaojiudan://tab/journal", language: language)
            XCTAssertTrue(app.descendants(matching: .any)["tablet.tab.journal"].firstMatch.isHittable)
            capture(app, "iPad_12_日历_" + language)
        }
    }

    @MainActor func testWideDemonstrationRetainsPlaybackAcrossRotation() throws {
        let app = try launch(route: "xiaojiudan://recipe/margarita")
        XCTAssertTrue(app.buttons["recipe.demonstration"].waitForExistence(timeout: 10))
        app.buttons["recipe.demonstration"].tap()
        XCTAssertTrue(app.buttons["mixing.pause"].waitForExistence(timeout: 10))
        app.buttons["mixing.pause"].tap()
        let progress = app.sliders["mixing.progress"]
        progress.adjust(toNormalizedSliderPosition: 0.3)
        let position = progress.normalizedSliderPosition
        capture(app, "iPad_13_完整调酒演示")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertEqual(progress.normalizedSliderPosition, position, accuracy: 0.03)
        app.buttons["mixing.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 5))
    }

}
