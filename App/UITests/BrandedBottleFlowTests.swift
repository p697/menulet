import XCTest

final class BrandedBottleFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(language: String = "zh-Hans", dark: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-brand-bottles", "-app-language", language,
                               "-route", "xiaojiudan://tab/cabinet", "-appAppearance", dark ? "dark" : "light"]
        app.launch()
        XCTAssertTrue(app.buttons["cabinet-bottle-bourbon|美格"].waitForExistence(timeout: 15))
        return app
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor func testAllTenBottlesAndSelectedBrandDetail() {
        let app = launch()
        capture(app, "brand-shelf-light-top")
        let bombay = app.buttons["cabinet-bottle-london_dry_gin|孟买蓝宝石"]
        for _ in 0..<4 where !bombay.isHittable { app.swipeUp() }
        XCTAssertTrue(bombay.isHittable)
        XCTAssertTrue(app.buttons["cabinet-bottle-london_dry_gin|添加利"].exists)
        bombay.tap()
        XCTAssertTrue(app.buttons["管理品牌"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["孟买蓝宝石"].firstMatch.exists)
        capture(app, "brand-bombay-detail")
        app.buttons["管理品牌"].tap()
        XCTAssertTrue(app.buttons["brand-add-bombay_sapphire"].waitForExistence(timeout: 5))
        capture(app, "brand-picker")
    }

    @MainActor func testShelfBottomAndEnglish() {
        for language in ["zh-Hans", "en"] {
            let app = launch(language: language)
            capture(app, "brand-shelf-\(language)-top")
            app.swipeUp()
            capture(app, "brand-shelf-\(language)-bottom")
            XCTAssertTrue(app.buttons["cabinet-bottle-angostura_bitters|安格斯特拉苦精"].exists)
            app.terminate()
        }
    }

    @MainActor func testDarkShelf() {
        let app = launch(dark: true)
        capture(app, "brand-shelf-dark-top")
        app.swipeUp()
        capture(app, "brand-shelf-dark-bottom")
    }

    @MainActor func testExpandedLibraryCanScrollThroughEveryBrand() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-all-brand-bottles", "-app-language", "zh-Hans",
                               "-route", "xiaojiudan://tab/cabinet", "-appAppearance", "light"]
        app.launch()
        let bottles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cabinet-bottle-'"))
        XCTAssertTrue(bottles.firstMatch.waitForExistence(timeout: 30))
        capture(app, "library-394-top")
        var seen = Set<String>()
        // One snapshot a page: asking each bottle in turn takes minutes on a shelf this long.
        let page = app.frame
        func read(_ element: XCUIElementSnapshot) {
            if element.identifier.hasPrefix("cabinet-bottle-"), page.contains(CGPoint(x: element.frame.midX, y: element.frame.midY)) {
                seen.insert(element.identifier)
            }
            element.children.forEach(read)
        }
        for index in 0..<80 {
            read(try app.snapshot())
            if index == 24 { capture(app, "library-394-middle") }
            if seen.count == 394 { break }
            app.swipeUp()
        }
        read(try app.snapshot())
        capture(app, "library-394-bottom")
        XCTAssertEqual(seen.count, 394, "Every distinct brand remains reachable on the long shelf")
    }

    @MainActor func testNewBatchAtShelfSizeInBothAppearances() {
        let ids = "dalmore_12,martell_cordon_bleu,ricard_pastis,cloudy_bay_sauvignon_blanc,whispering_angel_rose,heineken_original,guinness_draught,kronenbourg_1664_blanc,red_bull_original,dr_pepper_original,bundaberg_ginger_beer,evian_water"
        for (language, dark) in [("zh-Hans", false), ("zh-Hans", true), ("en", false)] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing", "-seed-brand-products", ids, "-app-language", language,
                                   "-route", "xiaojiudan://tab/cabinet", "-appAppearance", dark ? "dark" : "light"]
            app.launch()
            let bottles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cabinet-bottle-'"))
            XCTAssertTrue(bottles.firstMatch.waitForExistence(timeout: 20))
            capture(app, "new-bottles-\(language)-\(dark ? "dark" : "light")-top")
            app.swipeUp()
            capture(app, "new-bottles-\(language)-\(dark ? "dark" : "light")-bottom")
            app.terminate()
        }
    }
}
