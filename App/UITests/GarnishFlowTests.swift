import XCTest

final class GarnishFlowTests: XCTestCase {
    @MainActor func testComposerGarnishesStaySelectableInCombinations() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-skip-onboarding", "-app-language", "zh-Hans"]
        app.launch()
        XCTAssertTrue(app.buttons["写配方"].waitForExistence(timeout: 10))
        app.buttons["写配方"].tap()
        XCTAssertTrue(app.textFields["recipe-name"].waitForExistence(timeout: 5))
        app.buttons["果片"].tap()
        try select("西柚片", in: app)
        app.buttons["点缀"].tap()
        try select("樱桃", in: app)
        for title in ["盐边", "小纸伞", "百香果", "鸡尾酒洋葱"] {
            try select(title, in: app)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "杯饰组合_" + title; shot.lifetime = .keepAlways; add(shot)
            app.buttons[title].tap()
            XCTAssertFalse(app.buttons[title].isSelected)
        }
    }

    @MainActor private func select(_ title: String, in app: XCUIApplication) throws {
        let target = app.buttons[title]
        let rows = app.scrollViews.allElementsBoundByIndex.filter { $0.frame.height < 210 && $0.frame.width > 250 }
        let tray = try XCTUnwrap(rows.first)
        // Offscreen SwiftUI buttons can throw on isHittable; inspect their actual frame first.
        for _ in 0..<16 {
            let bounds = target.frame
            let visible = tray.frame.insetBy(dx: 10, dy: 0)
            if visible.contains(CGPoint(x: bounds.midX, y: bounds.midY)) { break }
            if bounds.midX < visible.minX { tray.swipeRight() } else { tray.swipeLeft() }
        }
        XCTAssertTrue(tray.frame.contains(CGPoint(x: target.frame.midX, y: target.frame.midY)), title)
        target.tap()
        XCTAssertTrue(target.wait(for: \.isSelected, toEqual: true, timeout: 3))
    }
}
