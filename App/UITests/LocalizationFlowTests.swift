import XCTest

final class LocalizationFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testChangesLanguageWithoutChangingTheCabinet() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "zh-Hans", "-route", "xiaojiudan://tab/journal"]
        app.launch()
        XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 10))
        app.buttons["menu.settings"].tap()
        app.buttons["settings.language"].tap()
        XCTAssertTrue(app.buttons["language.en"].waitForExistence(timeout: 5))
        app.buttons["language.en"].tap()
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 8))
        app.buttons["settings.close"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons["studio.tab.menu"].label, "Cocktails")
        // Through the system, as a widget would: opening on the app itself relaunches it and resets the language.
        XCUIDevice.shared.system.open(URL(string: "xiaojiudan://tab/cabinet")!)
        XCTAssertTrue(app.staticTexts["Gin"].firstMatch.waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "英文酒柜_切换语言保留库存"; screenshot.lifetime = .keepAlways; add(screenshot)
    }

    @MainActor func testEnglishRecipeAndMeasures() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "en", "-route", "xiaojiudan://recipe/zombie"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Zombie"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["僵尸"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "英文僵尸_配方与版本"; screenshot.lifetime = .keepAlways; add(screenshot)
    }
    @MainActor func testJapaneseRecipeAndGuidedPreparation() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "ja", "-route", "xiaojiudan://recipe/zombie"]
        app.launch()
        XCTAssertTrue(app.staticTexts["ゾンビ"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["僵尸"].exists)
        let detail = XCTAttachment(screenshot: app.screenshot())
        detail.name = "日本語_ゾンビ配方"; detail.lifetime = .keepAlways; add(detail)
        app.buttons["ガイドに沿って作る"].tap()
        XCTAssertTrue(app.buttons["follow-adjust"].waitForExistence(timeout: 8))
        let prep = XCTAttachment(screenshot: app.screenshot())
        prep.name = "日本語_準備リスト"; prep.lifetime = .keepAlways; add(prep)
        app.buttons["follow-adjust"].tap()
        XCTAssertTrue(app.buttons["measure-confirm"].waitForExistence(timeout: 8))
        let measures = XCTAttachment(screenshot: app.screenshot())
        measures.name = "日本語_材料と分量の確認"; measures.lifetime = .keepAlways; add(measures)
    }

    @MainActor func testArabicRecipeAndSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "ar", "-route", "xiaojiudan://recipe/zombie"]
        app.launch()
        XCTAssertTrue(app.staticTexts["زومبي"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["僵尸"].exists)
        let detail = XCTAttachment(screenshot: app.screenshot())
        detail.name = "阿拉伯语_配方与RTL排版"; detail.lifetime = .keepAlways; add(detail)
        // Following along comes after the ingredients.
        let follow = app.buttons["حضّر خطوة بخطوة"]
        for _ in 0..<6 where !follow.isHittable { app.swipeUp() }
        XCTAssertTrue(follow.isHittable)
        app.terminate()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "ar", "-route", "xiaojiudan://tab/journal"]
        app.launch()
        XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 10))
        app.buttons["menu.settings"].tap()
        app.buttons["settings.language"].tap()
        // The page's own heading, not the centred title above it.
        let heading = app.scrollViews.staticTexts["لغة التطبيق"].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(heading.frame.midX, app.frame.midX)
        XCTAssertTrue(app.buttons["language.en"].isHittable)
        let settings = XCTAttachment(screenshot: app.screenshot())
        settings.name = "阿拉伯语_语言选择器"; settings.lifetime = .keepAlways; add(settings)
    }

    @MainActor func testGermanLargeTextKeepsActionsReachable() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "de", "-route", "xiaojiudan://recipe/zombie",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-AppleInterfaceStyle", "Dark"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Zombie"].firstMatch.waitForExistence(timeout: 10))
        let follow = app.buttons["Geführt mixen"]
        for _ in 0..<10 where !follow.isHittable { app.swipeUp() }
        XCTAssertTrue(follow.isHittable)
        let detail = XCTAttachment(screenshot: app.screenshot())
        detail.name = "德语_最大辅助字号_操作可达"; detail.lifetime = .keepAlways; add(detail)
        follow.tap()
        XCTAssertTrue(app.buttons["follow-adjust"].waitForExistence(timeout: 8))
    }

    /// At the largest text size Chinese punctuation is set half wide on the page, while the share card keeps its
    /// designed type: the screenshots show both.
    @MainActor func testChineseLargeTextPageAndShareCard() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "zh-Hans", "-route", "xiaojiudan://recipe/cuba_libre",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.staticTexts["自由古巴"].firstMatch.waitForExistence(timeout: 10))
        let page = XCTAttachment(screenshot: app.screenshot())
        page.name = "简体中文_最大辅助字号_标点半宽"; page.lifetime = .keepAlways; add(page)
        app.buttons["recipe.share"].tap()
        let save = app.buttons["存到相册"]
        XCTAssertTrue(save.waitForExistence(timeout: 8))
        XCTAssertTrue(save.isHittable)
        let card = XCTAttachment(screenshot: app.screenshot())
        card.name = "简体中文_最大辅助字号_分享卡片保持原样"; card.lifetime = .keepAlways; add(card)
    }
}
