import UIKit
import XCTest

/// 酒架: what is at home, as pans of paint. A photo wets the pans it is sure of and asks about the rest.
@MainActor final class ShelfFlowTests: XCTestCase {
    private func launch(_ arguments: [String] = ["-seed-cabinet"], environment: [String: String] = [:]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-app-language", "zh-Hans", "-route", "xiaojiudan://tab/cabinet"] + arguments
        app.launchEnvironment.merge(environment) { $1 }
        app.launch()
        XCTAssertTrue(app.buttons["pan.done"].waitForExistence(timeout: 20), "The link opens the shelf")
        return app
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private var picture: String {
        UIGraphicsImageRenderer(size: CGSize(width: 60, height: 80)).jpegData(withCompressionQuality: 0.8) { context in
            UIColor.brown.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 60, height: 80))
        }.base64EncodedString()
    }

    private func choosePhoto(_ app: XCUIApplication) {
        app.buttons["shelf.camera"].tap()
        let library = app.buttons["shelf.choose"]
        XCTAssertTrue(library.waitForExistence(timeout: 5))
        XCTAssertTrue(library.wait(for: \.isHittable, toEqual: true, timeout: 5))
        library.tap()
    }

    func testAPhotoWetsItsPansAndAsksAboutTheRest() {
        let reading = """
        {"note":"","bottles":[
        {"brand":"Cointreau","product":"Cointreau","category":"triple sec","labelText":"COINTREAU","needsReview":false},
        {"brand":"Campari","product":"Campari","category":"campari","labelText":"CAMPARI","needsReview":false},
        {"brand":"Martini","product":"Rosso","category":"sweet vermouth","labelText":"MARTINI ROSSO","needsReview":true}]}
        """
        let app = launch(environment: ["MENULET_UI_SCAN_PHOTO": picture, "MENULET_UI_SCAN_RESULT": reading])
        choosePhoto(app)
        // The sure one is on the shelf already, beside the one that stood there; the unsure one is asked about.
        XCTAssertTrue(app.staticTexts["shelf.found"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["pan.triple_sec"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        let guess = app.buttons["shelf.guess"]
        XCTAssertTrue(guess.waitForExistence(timeout: 5))
        capture("酒架_拍照认出来的")
        guess.tap()
        XCTAssertTrue(app.buttons["pan.sweet_vermouth"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        XCTAssertTrue(guess.waitForNonExistence(timeout: 5))
        // A wrong one is a tap away from leaving again, without a question.
        app.buttons["pan.triple_sec"].tap()
        XCTAssertTrue(app.buttons["pan.triple_sec"].wait(for: \.isSelected, toEqual: false, timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        app.buttons["pan.done"].tap()
        XCTAssertTrue(app.buttons["pan.gin"].waitForExistence(timeout: 5), "Back to the whole shelf")
        capture("酒架_看全部")
    }

    func testADeviceThatCannotReadPhotosSaysSoAndLeavesTheShelfToTheHand() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("This case exercises unsupported App Attest on a simulator")
        #else
        let app = launch(environment: ["MENULET_UI_SCAN_PHOTO": picture])
        choosePhoto(app)
        XCTAssertTrue(app.staticTexts["这台设备不支持照片识别，请手动添加材料。"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["重试"].exists)
        capture("酒架_不支持识别")
        app.buttons["pan.done"].tap()
        XCTAssertTrue(app.buttons["pan.gin"].waitForExistence(timeout: 5))
        #endif
    }

    /// A pan is one tap in and one tap out; a bottle with a brand written on it asks before it goes.
    func testOnlyABottleWithSomethingToLoseAsksBeforeLeaving() {
        let app = launch(["-seed-brand-bottles"])
        let vodka = app.buttons["pan.vodka"], tequila = app.buttons["pan.tequila"]
        XCTAssertTrue(vodka.isSelected)
        tequila.tap()
        XCTAssertTrue(tequila.wait(for: \.isSelected, toEqual: true, timeout: 5))
        tequila.tap()
        XCTAssertTrue(tequila.wait(for: \.isSelected, toEqual: false, timeout: 5))
        vodka.tap()
        let question = app.alerts.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        capture("酒架_拿走有品牌的")
        question.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        // Put away, the row of pans runs off the page and leaves the header where it was.
        app.buttons["pan.done"].tap()
        XCTAssertTrue(app.buttons["colours.shelf"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["colours.search"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertLessThanOrEqual(app.buttons["colours.shelf"].frame.width, app.frame.width)
        capture("酒架_收起")
    }

    func testEverydayThingsGoInTogetherAndAListOpens() {
        let app = launch([])
        app.buttons["shelf.part.kitchen"].tap()
        let everyday = app.buttons["shelf.everyday"]
        XCTAssertTrue(everyday.waitForExistence(timeout: 5))
        everyday.tap()
        XCTAssertTrue(everyday.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["pan.lemon"].isSelected)
        capture("酒架_家里都有")
        // One tap put them there, one tap takes them back.
        app.buttons["shelf.everyday.undo"].tap()
        XCTAssertTrue(everyday.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["pan.lemon"].isSelected)
        app.buttons["shelf.camera"].tap()
        let list = app.buttons["shelf.import"]
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        XCTAssertTrue(list.wait(for: \.isHittable, toEqual: true, timeout: 5))
        list.tap()
        XCTAssertTrue(app.buttons["sheet.close"].waitForExistence(timeout: 8))
        capture("酒架_搬过来")
    }
}
