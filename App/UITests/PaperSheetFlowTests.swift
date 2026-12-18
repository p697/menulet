import UIKit
import XCTest

/// This route only opens and closes drafts/pickers. Device runs keep the user's real preferences and data intact.
final class PaperSheetFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testMaterialSheetPaperAtRestAfterScrollingAndReturning() throws {
        let app = XCUIApplication()
        #if targetEnvironment(simulator)
        app.launchArguments = ["-ui-testing", "-skip-onboarding"]
        #endif
        app.launch()
        XCTAssertTrue(app.buttons["studio.tab.journal"].waitForExistence(timeout: 12))
        app.buttons["studio.tab.journal"].tap()
        app.buttons["folio.creations"].tap()
        XCTAssertTrue(app.buttons["写配方"].waitForExistence(timeout: 10))
        app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
        XCTAssertTrue(app.buttons["recipe.add-ingredient"].waitForExistence(timeout: 5))
        app.buttons["recipe.add-ingredient"].tap()
        XCTAssertTrue(app.buttons["按分类"].waitForExistence(timeout: 5))
        try checkPaper(app, title: "选一种材料", name: "材料_初始")
        app.swipeUp()
        try checkPaper(app, title: "选一种材料", name: "材料_滚动")
        app.buttons["按分类"].tap()
        app.buttons["recipe.category.spirit"].tap()
        try checkPaper(app, title: "基酒", name: "材料_分类")
        app.swipeUp()
        try checkPaper(app, title: "基酒", name: "材料_分类滚动")
        app.navigationBars["基酒"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["按分类"].waitForExistence(timeout: 5))
        try checkPaper(app, title: "选一种材料", name: "材料_分类返回")
        app.navigationBars["选一种材料"].buttons["sheet.close"].tap()
        XCTAssertTrue(app.buttons["recipe.add-ingredient"].waitForExistence(timeout: 5))
        app.buttons["sheet.close"].tap()
    }

    @MainActor func testLanguageSheetPaperWithoutChangingTheLanguage() throws {
        let app = XCUIApplication()
        #if targetEnvironment(simulator)
        app.launchArguments = ["-ui-testing", "-skip-onboarding"]
        #endif
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["配方"].waitForExistence(timeout: 10))
        app.buttons["studio.tab.journal"].tap()
        app.buttons["menu.settings"].tap()
        XCTAssertTrue(app.buttons["settings.language"].waitForExistence(timeout: 5))
        app.buttons["settings.language"].tap()
        try checkPaper(app, title: "应用语言", name: "语言_初始")
        app.swipeUp()
        try checkPaper(app, title: "应用语言", name: "语言_滚动")
        app.navigationBars["应用语言"].buttons["sheet.close"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 5))
        // Dismissing a child sheet leaves settings open; swiping the outer sheet releases its routing gate.
        let close = app.buttons["settings.close"]
        let header = app.navigationBars.containing(.button, identifier: "settings.close").firstMatch
            .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        header.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        app.buttons["menu.settings"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 5))
        app.buttons["settings.close"].tap()
    }

    @MainActor private func checkPaper(_ app: XCUIApplication, title: String, name: String) throws {
        let bar = app.navigationBars[title]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        // A blank patch between the close/back control and title must retain the page's grain, not a flat material.
        let image = try XCTUnwrap(screenshot.image.cgImage)
        let scale = CGFloat(image.width) / app.frame.width
        let frame = bar.frame
        let patch = CGRect(x: frame.minX + frame.width * 0.25, y: frame.midY - 8, width: 10, height: 16)
            .applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        let crop = try XCTUnwrap(image.cropping(to: patch))
        var pixels = [UInt8](repeating: 0, count: crop.width * crop.height * 4)
        let context = try XCTUnwrap(CGContext(data: &pixels, width: crop.width, height: crop.height,
            bitsPerComponent: 8, bytesPerRow: crop.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
        let values = stride(from: 0, to: pixels.count, by: 4).map { Double(pixels[$0]) }
        let mean = values.reduce(0, +) / Double(values.count)
        let deviation = sqrt(values.reduce(0) { $0 + pow($1 - mean, 2) } / Double(values.count))
        XCTAssertGreaterThan(deviation, 0.75, "\(name): 顶部纸张纹理被系统背景覆盖，标准差 \(deviation)")
    }
}
