import UIKit
import XCTest

final class RecipeComposerFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func openComposer(_ extra: [String] = [], record: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet"] + extra
        app.launch()
        app.writeRecipe(record: record)
        if !record { return app }
        XCTAssertTrue(app.buttons["recipe.more"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor func testWriteFromCounter() {
        let app = openComposer(record: false)
        capture(app, "counter")
        let ingredient = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bar.item.'")).firstMatch
        XCTAssertTrue(ingredient.waitForExistence(timeout: 4))
        ingredient.tap()
        let next = app.buttons["recipe.record"]
        XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: 6))
        capture(app, "poured")
        next.tap()
        let name = app.textFields["recipe-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        capture(app, "record")
        name.tap()
        name.typeText("Atelier")
        let save = app.buttons["recipe-save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Atelier"].waitForExistence(timeout: 6))
        capture(app, "saved")
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor func testPasteLivesInMenuAndProtectsTheDraft() {
        UIPasteboard.general.string = "Menu paste\n45 ml gin\n15 ml lime juice"
        let app = openComposer()
        XCTAssertFalse(app.buttons["recipe.paste"].exists)
        capture(app, "写配方_正文无粘贴按钮")
        app.buttons["recipe.more"].tap()
        let paste = app.buttons["recipe.paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        XCTAssertTrue(paste.isEnabled)
        capture(app, "写配方_原生粘贴菜单")
        paste.tap()
        assertValue(app.textFields["recipe-name"], "Menu paste")
        XCTAssertTrue(app.buttons["recipe-save"].isEnabled)
        app.buttons["recipe.more"].tap()
        paste.tap()
        XCTAssertTrue(app.buttons["替换"].waitForExistence(timeout: 5))
        // iOS 26 presents this as a popover and omits the cancel row; tapping outside dismisses it.
        app.otherElements["PopoverDismissRegion"].coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.2)).tap()
        XCTAssertTrue(app.buttons["替换"].waitForNonExistence(timeout: 5))
        assertValue(app.textFields["recipe-name"], "Menu paste")
    }

    /// Where amounts read in ounces, a recipe pasted in parts asks for ounces, and what is typed is taken as ounces.
    @MainActor func testAPartIsAskedForInOunces() {
        UIPasteboard.general.string = "Parts\n2 parts gin\n1 part lime juice"
        let app = openComposer(["-volume-unit", "oz"])
        app.buttons["recipe.more"].tap()
        XCTAssertTrue(app.buttons["recipe.paste"].waitForExistence(timeout: 5))
        app.buttons["recipe.paste"].tap()
        let part = app.textFields["一份等于多少 oz？"]
        for _ in 0..<4 where !(part.exists && part.isHittable) { app.swipeUp() }
        XCTAssertTrue(part.isHittable)
        part.tap()
        part.typeText("0.75")
        capture(app, "一份_盎司")
        app.buttons["recipe.part.done"].tap()
        XCTAssertTrue(part.waitForNonExistence(timeout: 5))
        capture(app, "一份_换算后")
        assertValue(app.buttons["金酒用量"], "1.5液盎司")
        assertValue(app.buttons["青柠汁用量"], "0.75液盎司")
    }

    @MainActor func testCategoryPickReturnsToDraftAndAppearsInRecents() {
        let app = openComposer()
        app.buttons["recipe.add-ingredient"].tap()
        XCTAssertTrue(app.buttons["按分类"].waitForExistence(timeout: 5))
        capture(app, "选择材料_常用")
        app.buttons["按分类"].tap()
        capture(app, "选择材料_分类")
        app.buttons["recipe.category.spirit"].tap()
        let gin = app.buttons["recipe.ingredient.gin"]
        XCTAssertTrue(gin.waitForExistence(timeout: 5))
        capture(app, "选择材料_基酒")
        gin.tap()
        XCTAssertTrue(app.buttons["金酒用量"].waitForExistence(timeout: 5))
        app.buttons["recipe.add-ingredient"].tap()
        XCTAssertTrue(app.staticTexts["最近选过"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["recipe.ingredient.gin"].exists)
        app.buttons["我的酒架"].tap()
        XCTAssertTrue(app.buttons["recipe.ingredient.gin"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["recipe.ingredient.absinthe"].exists)
        capture(app, "选择材料_我的酒架")
    }

    @MainActor func testSearchFromCategoryCanFindOtherKindsAndCreateMissingMaterial() {
        let app = openComposer()
        app.buttons["recipe.add-ingredient"].tap()
        app.buttons["按分类"].tap()
        app.buttons["recipe.category.spirit"].tap()
        let search = app.textFields["ink.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("lime juice")
        let lime = app.buttons["recipe.ingredient.lime_juice"]
        XCTAssertTrue(lime.waitForExistence(timeout: 5))
        lime.tap()
        XCTAssertTrue(app.buttons["青柠汁用量"].waitForExistence(timeout: 5))
        app.buttons["recipe.add-ingredient"].tap()
        app.textFields["ink.search"].tap()
        app.textFields["ink.search"].typeText("Pandan QA")
        XCTAssertTrue(app.buttons["告诉我们缺什么"].waitForExistence(timeout: 5))
        app.buttons["新建材料"].firstMatch.tap()
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value == %@", "Pandan QA")).firstMatch.waitForExistence(timeout: 5))
        capture(app, "选择材料_新建材料保留搜索词")
        // The recipe page underneath has its own 保存.
        app.buttons.matching(NSPredicate(format: "label == '保存' AND identifier != 'recipe-save'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Pandan QA用量"].waitForExistence(timeout: 5))
    }
}
