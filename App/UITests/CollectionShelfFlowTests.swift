import XCTest

final class CollectionShelfFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(_ locale: String = "zh-Hans", large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", locale]
            + (large ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        app.launch()
        let first = app.buttons["collection.tonight"]
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        for _ in 0..<5 where !first.isHittable { app.swipeUp() }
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
