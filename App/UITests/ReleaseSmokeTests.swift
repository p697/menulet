import XCTest
import UIKit

/// Run only on a fresh, isolated simulator with the Release configuration.
final class ReleaseSmokeTests: XCTestCase {
    @MainActor func testReleaseIgnoresDevelopmentArgumentsAndKeepsOnboardingState() throws {
        #if DEBUG
        throw XCTSkip("Release acceptance requires the Release configuration")
        #else
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-ui-testing", "-skip-onboarding", "-seed-cabinet", "-seed-two-recipes",
                               "-route", "xiaojiudan://tab/cabinet"]
        app.launch()
        let welcome = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Let me in.'")).firstMatch
        XCTAssertTrue(welcome.waitForExistence(timeout: 15), "Release must ignore development flags on a fresh installation")
        welcome.tap()
        let tablet = UIDevice.current.userInterfaceIdiom == .pad
        let folio = app.buttons["studio.tab.journal"]
        if !tablet {
            XCTAssertTrue(folio.waitForExistence(timeout: 10))
            folio.tap()
        }
        let settings = app.buttons[tablet ? "tablet.settings" : "menu.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 5), app.debugDescription)
        let plus = app.buttons["settings.plus"]
        for _ in 0..<5 where !plus.isHittable { app.swipeUp() }
        XCTAssertTrue(plus.isHittable, app.debugDescription); plus.tap()
        XCTAssertTrue(app.buttons["plus.restore"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["One payment. No subscription."].exists)
        let purchase = app.buttons["plus.purchase"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND enabled == true"), object: purchase)
        let outcome = XCTWaiter.wait(for: [ready], timeout: 45)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Release paywall"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertFalse(app.buttons["plus.retry"].exists, "StoreKit did not return a purchasable product")
        XCTAssertEqual(outcome, .completed, "The purchase button never became available")
        XCTAssertNotNil(purchase.label.rangeOfCharacter(from: .decimalDigits), "Expected a localized price: \(purchase.label)")
        app.terminate()
        app.launch()
        XCTAssertTrue((tablet ? settings : folio).waitForExistence(timeout: 10), "A normal relaunch preserves completed onboarding")
        XCTAssertFalse(welcome.exists)
        let home = XCTAttachment(screenshot: app.screenshot())
        home.name = "Release home after relaunch"; home.lifetime = .keepAlways; add(home)
        #endif
    }
}
