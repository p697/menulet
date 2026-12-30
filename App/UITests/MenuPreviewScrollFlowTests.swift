import XCTest

/// A menu longer than the screen has to come up under a finger to its last drink and the imprint, and stay there.
final class MenuPreviewScrollFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-default-menus", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        app.openPrint("DC27A301-6373-4E04-983D-38A8A0B2D101")
        let menu = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        XCTAssertTrue(menu.waitForExistence(timeout: 15)); menu.tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor private func printed(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'menu.design-canvas' AND label == %@", label)).firstMatch
    }

    /// Drags slowly and holds, so nothing but the finger moves the page.
    @MainActor private func drag(_ page: XCUIElement, by distance: CGFloat) {
        let start = page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: distance < 0 ? 0.8 : 0.2))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .slow, thenHoldForDuration: 0.4)
    }

    /// In as many drags as the distance takes and one to spare: a page that keeps springing back can still creep to its end.
    @MainActor private func bringUp(_ element: XCUIElement, in page: XCUIElement) {
        let step = page.frame.height * 0.4, distance = element.frame.maxY - page.frame.maxY
        guard distance > 0 else { return }
        for _ in 0..<Int((distance / (step - 20)).rounded(.up)) + 1 where element.frame.maxY > page.frame.maxY { drag(page, by: -step) }
    }

    @MainActor private func readToTheEnd(_ app: XCUIApplication, last drink: String, _ name: String,
                                         file: StaticString = #filePath, line: UInt = #line) {
        let page = app.descendants(matching: .any)["menu.image-preview"].firstMatch
        let last = printed(drink, in: app), imprint = printed("小酒单", in: app)
        XCTAssertTrue(last.waitForExistence(timeout: 5), file: file, line: line)
        capture(app, name + "_开头")
        bringUp(last, in: page)
        XCTAssertTrue(page.frame.contains(last.frame), "\(last.frame) is outside \(page.frame)", file: file, line: line)
        XCTAssertTrue(last.isHittable, file: file, line: line)
        bringUp(imprint, in: page)
        // Longer than any bounce: a page that springs back has not been read.
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Settle")], timeout: 0.8)
        capture(app, name + "_末尾")
        XCTAssertLessThanOrEqual(imprint.frame.maxY, page.frame.maxY, "The imprint is still cut off", file: file, line: line)
        XCTAssertGreaterThanOrEqual(imprint.frame.minY, page.frame.minY, file: file, line: line)
    }

    @MainActor func testFiveDrinksScrollToTheLastOneAndTheImprint() {
        readToTheEnd(launch(), last: "代基里", "酒单滚动_五杯")
    }

    /// At full width the page is longer than the screen on every device.
    @MainActor func testActualSizeFollowsTheFingerToTheEnd() {
        let app = launch()
        app.buttons["menu.design"].tap()
        let fit = app.buttons["menu.preview-fit"]
        XCTAssertTrue(fit.waitForExistence(timeout: 5)); fit.tap()
        XCTAssertTrue(app.buttons["适合整页"].waitForExistence(timeout: 5))
        let close = app.buttons["menu.inspector-close"]
        if close.exists { close.tap() }
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Settle")], timeout: 0.6)
        let page = app.descendants(matching: .any)["menu.image-preview"].firstMatch
        let first = printed("阿佩罗气泡", in: app), viewport = page.frame, before = first.frame.minY
        drag(page, by: -90)
        XCTAssertEqual(page.frame, viewport, "Scrolling must not resize the page it scrolls")
        let moved = before - first.frame.minY
        XCTAssertGreaterThan(moved, 50); XCTAssertLessThan(moved, 100, "The page ran ahead of the finger")
        readToTheEnd(app, last: "代基里", "酒单滚动_实际大小")
    }
}
