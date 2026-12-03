import XCTest
import UIKit

final class ScanFlowTests: XCTestCase {
    @MainActor func testCloudResultLeavesWaitingScreen() throws {
        guard let photo = ProcessInfo.processInfo.environment["MENULET_UI_SCAN_PHOTO"] else {
            throw XCTSkip("Requires an explicitly authorized photo and production device test")
        }
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-route", "xiaojiudan://tab/cabinet"]
        app.launchEnvironment["MENULET_UI_SCAN_PHOTO"] = photo
        app.launch()
        let edit = app.buttons["添加材料"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10), app.debugDescription)
        edit.tap()
        let scan = app.buttons["ingredient-picker-scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 5), app.debugDescription)
        scan.tap()
        app.buttons["从相册选择"].tap()
        let results = app.descendants(matching: .any)["scan-review-results"].firstMatch
        XCTAssertTrue(results.waitForExistence(timeout: 65), app.debugDescription)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "云端照片识别实际结果页面"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

final class PhotoSourceFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    @MainActor private func verify(language: String, addTitle: String, photoTitle: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-cabinet", "-app-language", language, "-route", "xiaojiudan://tab/cabinet"]
        app.launch()
        XCTAssertTrue(app.buttons[addTitle].waitForExistence(timeout: 15))
        app.buttons[addTitle].tap()
        app.buttons["ingredient-picker-scan"].tap()
        XCTAssertTrue(app.buttons[photoTitle].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["scan-consent.accept"].exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'OpenAI'")).firstMatch.exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Photo source menu " + language
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    @MainActor func testChineseSourceMenuWithoutConsentSheet() { verify(language: "zh-Hans", addTitle: "添加材料", photoTitle: "从相册选择") }
    @MainActor func testEnglishSourceMenuWithoutConsentSheet() { verify(language: "en", addTitle: "Add ingredient", photoTitle: "Choose from Photos") }
}

final class UnsupportedScanFlowTests: XCTestCase {
    @MainActor func testUnsupportedDeviceOffersManualEntryWithoutAnotherUpload() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("This case exercises unsupported App Attest on a simulator")
        #else
        continueAfterFailure = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).jpegData(withCompressionQuality: 0.8) { context in
            UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-route", "xiaojiudan://tab/cabinet"]
        app.launchEnvironment["MENULET_UI_SCAN_PHOTO"] = image.base64EncodedString()
        app.launch()
        XCTAssertTrue(app.buttons["添加材料"].waitForExistence(timeout: 15))
        app.buttons["添加材料"].tap()
        app.buttons["ingredient-picker-scan"].tap()
        let source = app.buttons["从相册选择"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: source)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        source.tap()
        XCTAssertTrue(source.waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["这台设备不支持照片识别，请手动添加材料。"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["重新识别"].exists)
        XCTAssertFalse(app.buttons["再拍一张"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Unsupported device offers manual entry"; attachment.lifetime = .keepAlways; add(attachment)
        app.buttons["手动添加"].tap()
        XCTAssertTrue(app.buttons["ingredient-picker-scan"].waitForExistence(timeout: 5))
        #endif
    }
}
