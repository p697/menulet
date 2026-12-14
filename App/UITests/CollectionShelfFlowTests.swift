import XCTest

final class CollectionShelfFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(_ locale: String = "zh-Hans", large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", locale]
            + (large ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        app.launch()
        let first = app.buttons["collection.tonight"]
        XCTAssertTrue(app.buttons["home.recipe"].waitForExistence(timeout: 15))
        // The letter above the shelf can leave a sliver of the cover peeking
        // over the tabs. Bring the whole row into view before dragging it.
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        let bottom = tabBar.frame.minY
        for _ in 0..<5 {
            if first.exists && first.frame.maxY <= bottom && first.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(first.waitForExistence(timeout: 3))
        XCTAssertLessThanOrEqual(first.frame.maxY, bottom)
        XCTAssertTrue(first.isHittable)
        return app
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor private func swipeShelf(_ app: XCUIApplication, forward: Bool = true, rtl: Bool = false) {
        let shelf = app.otherElements["collections.shelf"].firstMatch
        XCTAssertTrue(shelf.exists)
        let leftward = forward != rtl
        shelf.coordinate(withNormalizedOffset: CGVector(dx: leftward ? 0.85 : 0.15, dy: 0.45))
            .press(forDuration: 0.05, thenDragTo: shelf.coordinate(withNormalizedOffset: CGVector(dx: leftward ? 0.15 : 0.85, dy: 0.45)))
    }

    @MainActor func testCompactShelfScrollsToEndAndKeepsPositionAfterReturning() {
        let app = launch()
        let first = app.buttons["collection.tonight"], second = app.buttons["collection.starter"]
        XCTAssertEqual(second.frame.minX - first.frame.minX, 118, accuracy: 2)
        XCTAssertTrue(second.label.contains("新手入门"))
        XCTAssertTrue(app.buttons["collection.corner-store"].label.contains("便利店调酒"))
        capture(app, "专题_紧凑首屏_中文")
        for _ in 0..<8 where !app.buttons["collection.alcohol-free"].frame.intersects(app.frame) { swipeShelf(app) }
        // Settle at the trailing content margin even when the last cover is already partly visible.
        swipeShelf(app)
        let last = app.buttons["collection.alcohol-free"]
        XCTAssertTrue(last.isHittable)
        XCTAssertLessThanOrEqual(last.frame.maxX, app.frame.maxX - 20)
        let before = last.frame.minX
        capture(app, "专题_末尾无阴影")
        // Alcohol-free is a paid collection; use the adjacent free collection for the return path.
        app.buttons["collection.winter"].tap()
        XCTAssertTrue(app.navigationBars.buttons.firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        XCTAssertEqual(last.frame.minX, before, accuracy: 3)
        swipeShelf(app, forward: false)
        XCTAssertLessThan(app.buttons["collection.tonight"].frame.maxX, 0)
        capture(app, "专题_返回保留位置")
    }

    @MainActor func testEnglishAndGermanShelf() {
        for locale in ["en", "de"] {
            let app = launch(locale)
            capture(app, "专题_单行标题_\(locale)")
            swipeShelf(app)
            capture(app, "专题_后续标题_\(locale)")
            app.terminate()
        }
    }

    @MainActor func testArabicShelfMirrorsAndReachesEnd() {
        let app = launch("ar")
        XCTAssertGreaterThan(app.buttons["collection.tonight"].frame.midX, app.buttons["collection.starter"].frame.midX)
        capture(app, "专题_阿拉伯语_右向左")
        // Market ordering puts the corner-store cover last in some regions, before alcohol-free.
        for _ in 0..<8 where !app.buttons["collection.alcohol-free"].frame.intersects(app.frame) { swipeShelf(app, rtl: true) }
        swipeShelf(app, rtl: true)
        XCTAssertTrue(app.buttons["collection.alcohol-free"].isHittable)
        capture(app, "专题_阿拉伯语_末尾")
    }

    @MainActor func testLargestTextKeepsCoversReachable() {
        let app = launch("de", large: true)
        capture(app, "专题_德语_最大辅助字号")
        swipeShelf(app)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'collection.'")).allElementsBoundByIndex.contains(where: \.isHittable))
    }
}

extension XCUIApplication {
    /// Choose a topic from the stocked home screen without relying on swipe momentum.
    @MainActor func revealHomeCollection(_ id: String) -> XCUIElement {
        XCTAssertTrue(self.buttons["home.recipe"].waitForExistence(timeout: 10))
        // The named accessibility group contains the real horizontal scroll view.
        // Bring the whole shelf above the tab bar before swiping it sideways.
        let collections = self.otherElements["collections.shelf"].scrollViews.firstMatch
        let top = self.navigationBars.firstMatch.frame.maxY
        let bottom = self.tabBars.firstMatch.frame.minY
        for _ in 0..<4 {
            if collections.exists, collections.frame.maxY <= bottom { break }
            let start = self.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.59))
            let end = self.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.37))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.12)
        }
        XCTAssertTrue(collections.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(collections.frame.minY, top)
        XCTAssertLessThanOrEqual(collections.frame.maxY, bottom)
        XCTAssertTrue(self.buttons["collection.tonight"].isHittable)
        let cover = collections.buttons["collection.\(id)"]
        // The full frame can extend past the shelf even with a visible tap target.
        // Aim at the middle, and reverse if a flick passed the cover.
        for _ in 0..<8 {
            let bounds = collections.frame
            let target = cover.exists ? cover.frame : .zero
            let center = CGPoint(x: target.midX, y: target.midY)
            if target.width > 0, bounds.insetBy(dx: target.width / 3, dy: 0).contains(center) { break }
            let forward = target.width == 0 || target.midX > bounds.midX
            let start = collections.coordinate(withNormalizedOffset: CGVector(dx: forward ? 0.80 : 0.20, dy: 0.5))
            let end = collections.coordinate(withNormalizedOffset: CGVector(dx: forward ? 0.20 : 0.80, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.12)
        }
        XCTAssertTrue(cover.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(collections.frame.contains(CGPoint(x: cover.frame.midX, y: cover.frame.midY)))
        return cover
    }
}
