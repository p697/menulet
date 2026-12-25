import XCTest
import UIKit

final class SearchUIFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor func testTabletPortraitSearchLinkClosesAndReopens() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad workspace coverage")
        let previous = XCUIDevice.shared.orientation
        defer {
            if previous.isPortrait || previous.isLandscape { XCUIDevice.shared.orientation = previous }
        }
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-app-language", "ar", "-route", "xiaojiudan://tab/search"]
        app.launch()
        let field = app.textFields["ink.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        XCTAssertTrue(field.isHittable)
        app.closeSearch()
        app.openSearch()
        XCTAssertTrue(field.isHittable)
    }

    @MainActor func testSearchKeepsItsWordsAcrossARecipeAndClosesToTheCard() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet"]
        app.launch()
        app.openSearch()
        let field = app.textFields["ink.search"]
        let surface = app.otherElements["ink.search.surface"]
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertGreaterThanOrEqual(surface.frame.height, 63.5)
        let searchHeight = surface.frame.height
        capture(app, "搜索页")
        field.tap()
        field.typeText("negroni")
        XCTAssertEqual(surface.frame.height, searchHeight, accuracy: 1)
        capture(app, "搜索页_输入")
        field.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "negroni")
        let drink = app.buttons["shelf.recipe.negroni"]
        XCTAssertTrue(drink.waitForExistence(timeout: 5))
        drink.tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 5))
        XCTAssertFalse(field.isHittable)
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["detail.close"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "negroni")
        app.buttons["search.clear"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        field.typeText("gin")
        app.closeSearch()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["colours.all"].isHittable)
        app.openSearch()
        XCTAssertFalse(app.buttons["search.clear"].exists, "Closing lets the words go")
    }

    @MainActor func testFloatingIngredientSearchKeepsHeightAndCanClearResults() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet"]
        app.launch()
        app.writeRecipe()
        app.buttons["recipe.add-ingredient"].tap()
        let field = app.textFields["ink.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let height = app.otherElements["ink.search.surface"].frame.height
        XCTAssertGreaterThanOrEqual(height, 63.5)
        capture(app, "搜索_选配方材料")
        field.tap()
        field.typeText("gin")
        XCTAssertEqual(app.otherElements["ink.search.surface"].frame.height, height, accuracy: 1)
        capture(app, "搜索_选配方材料_键盘")
        XCTAssertTrue(app.buttons["recipe.ingredient.gin"].waitForExistence(timeout: 5))
        app.buttons["search.clear"].tap()
        XCTAssertTrue(app.buttons["按分类"].waitForExistence(timeout: 5))
        field.typeText("gin")
        app.buttons["recipe.ingredient.gin"].tap()
        XCTAssertTrue(app.buttons["金酒用量"].waitForExistence(timeout: 5))
    }

    @MainActor func testCabinetMaterialSearchAndCustomMaterialSearchShareTheSurface() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-route", "xiaojiudan://tab/cabinet"]
        app.launch()
        XCTAssertTrue(app.buttons["添加材料"].waitForExistence(timeout: 10))
        app.buttons["添加材料"].tap()
        let field = app.textFields["ink.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(app.otherElements["ink.search.surface"].frame.height, 63.5)
        capture(app, "搜索_添加到酒柜")
        field.tap()
        field.typeText("Pandan QA")
        let create = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Pandan QA'")).firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()
        XCTAssertTrue(app.textFields["ingredient.parent-search"].waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(app.otherElements["ingredient.parent-search.surface"].frame.height, 63.5)
        capture(app, "搜索_自建材料相当于")
    }
    @MainActor func testJournalDrinkSearchKeepsKeyboardAndSelectionWorking() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-route", "xiaojiudan://tab/journal"]
        app.launch()
        XCTAssertTrue(app.buttons["folio.journal"].waitForExistence(timeout: 10))
        app.buttons["folio.journal"].tap()
        app.buttons["记一杯"].firstMatch.tap()
        let browse = app.buttons["从酒单里挑"]
        XCTAssertTrue(browse.waitForExistence(timeout: 5))
        for _ in 0..<4 where !browse.isHittable { app.swipeUp() }
        browse.tap()
        chooseNegroni(app, screenshot: "搜索_记录选酒")
        XCTAssertTrue(app.buttons["换一杯"].waitForExistence(timeout: 5))
    }

    @MainActor func testPartyDrinkSearchKeepsKeyboardAndSelectionWorking() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet"]
        app.launch()
        app.openChapter(.tonight)
        XCTAssertTrue(app.buttons["朋友要来"].waitForExistence(timeout: 5))
        app.buttons["朋友要来"].tap()
        XCTAssertTrue(app.buttons["选择"].waitForExistence(timeout: 5))
        app.buttons["选择"].tap()
        chooseNegroni(app, screenshot: "搜索_聚会选酒")
        XCTAssertTrue(app.buttons["尼格罗尼"].waitForExistence(timeout: 5))
    }

    @MainActor private func chooseNegroni(_ app: XCUIApplication, screenshot: String) {
        let field = app.textFields["ink.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let height = app.otherElements["ink.search.surface"].frame.height
        XCTAssertGreaterThanOrEqual(height, 63.5)
        capture(app, screenshot)
        field.tap()
        field.typeText("negroni")
        XCTAssertEqual(app.otherElements["ink.search.surface"].frame.height, height, accuracy: 1)
        XCTAssertTrue(app.buttons["search.cancel"].isHittable)
        field.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        let drink = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '尼格罗尼，'")).firstMatch
        XCTAssertTrue(drink.waitForExistence(timeout: 5))
        drink.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    }

    @MainActor func testEnglishSearchAtLargestTextSizeKeepsNavigationAndFieldUsable() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-app-language", "en",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.openSearch()
        let field = app.textFields["ink.search"]
        let surface = app.otherElements["ink.search.surface"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(surface.frame.height, 95.5)
        capture(app, "搜索_英文最大字号")
        field.tap()
        field.typeText("gin")
        XCTAssertTrue(app.buttons["search.clear"].isHittable)
        XCTAssertLessThanOrEqual(surface.frame.maxX, app.frame.maxX)
        capture(app, "搜索_英文最大字号_输入")
        app.buttons["search.clear"].tap()
        XCTAssertFalse(app.buttons["search.clear"].exists)
        app.closeSearch()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["colours.all"].isHittable)
    }
}
