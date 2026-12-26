import UIKit
import XCTest

final class DefaultDrinkMenuFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(language: String = "zh-Hans") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-default-menus", "-app-language", language,
                               "-route", "xiaojiudan://tab/drinkMenus"]
        app.launch()
        // The leading painting opens directly. Its shelf still carries all documents and management actions.
        let cover = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        XCTAssertTrue(cover.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["menus.more"].isHittable)
        return app
    }

    @MainActor func testTappingADrinkNamePoursThatRecipeOnTheFirstPage() {
        let app = launch()
        let name = app.buttons["menus.drink.mojito"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(name.wait(for: \.isHittable, toEqual: true, timeout: 5), name.debugDescription)
        let selected = name.label
        name.tap()
        let recipe = app.buttons["home.recipe"]
        XCTAssertTrue(recipe.waitForExistence(timeout: 8))
        XCTAssertTrue(recipe.label.contains(selected))
        capture(app, "酒单_点名字倒酒")
    }

    @MainActor func testEditingViaMoreAsksAboutTheSamePreviewAsThePrint() {
        let app = launch()
        app.buttons["menus.painting"].tap()
        app.buttons["menus.more"].tap()
        app.buttons["menus.edit"].tap()
        let save = app.buttons["menus.confirm-painting"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        app.buttons["关闭"].firstMatch.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        assertValue(app.buttons["menus.painting"], "合影")
        app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"].tap()
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 5))
        app.buttons["menu.design"].tap()
        let group = app.buttons["menu.style.group"]
        XCTAssertTrue(group.waitForExistence(timeout: 5))
        XCTAssertTrue(group.isSelected)
    }

    @MainActor func testPaintingDeckDoesNotChangeSavedWorkUntilConfirmed() {
        let app = launch()
        let print = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        let style = app.buttons["menus.painting"]
        XCTAssertTrue(style.waitForExistence(timeout: 5))
        assertValue(style, "晚霞")
        capture(app, "酒单_晚霞")
        print.swipeLeft()
        assertValue(style, "合影")
        capture(app, "酒单_合影试印")
        app.buttons["menus.revert"].tap()
        assertValue(style, "晚霞")
        print.swipeUp()
        let dinner = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D102"]
        XCTAssertTrue(dinner.waitForExistence(timeout: 5))
        dinner.swipeDown()
        XCTAssertTrue(print.waitForExistence(timeout: 5))
        style.tap()
        assertValue(style, "合影")
        style.tap()
        assertValue(style, "试色")
        capture(app, "酒单_试色试印")
        for name in ["诗笺", "剪影", "长影", "晚霞", "合影", "试色"] {
            style.tap()
            assertValue(style, name)
            if ["诗笺", "剪影", "长影"].contains(name) { capture(app, "酒单_" + name) }
        }
        app.buttons["menus.share"].tap()
        XCTAssertTrue(app.buttons["menu.share-image"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menu.save-image"].isEnabled)
        app.buttons["关闭"].firstMatch.tap()
        XCTAssertTrue(app.buttons["menu.share-image"].waitForNonExistence(timeout: 5))
        app.buttons["menus.apply"].tap()
        XCTAssertTrue(app.buttons["menus.apply"].waitForNonExistence(timeout: 5))
        print.tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 5))
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.style.swatch"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menu.style.swatch"].isSelected)
    }


    @MainActor func testDuoKeepsTheCurrentMenuAndUnsavedPainting() throws {
        guard #available(iOS 27.1, *), XCUIDevice.shared.hinge != nil else { throw XCTSkip("Requires iPhone Duo") }
        let app = launch()
        let style = app.buttons["menus.painting"]
        let drawing = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        style.tap()
        // The simulator host controls the fold. Record the current position without changing it.
        assertValue(style, "合影")
        capture(app, "酒单_Duo_\(XCUIDevice.shared.orientation.rawValue)")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(drawing.frame), drawing.debugDescription)
        XCTAssertTrue(app.buttons["menus.revert"].isHittable)
        // Activate the print itself. A hit on the wrong layer must not pass this test.
        drawing.tap()
        XCTAssertTrue(app.buttons["menus.confirm-painting"].waitForExistence(timeout: 5))
        app.buttons["关闭"].firstMatch.tap()
        XCTAssertTrue(app.buttons["menus.revert"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        app.buttons["menus.revert"].tap()
        assertValue(style, "晚霞")
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor func testThreeDefaultsExportThenRenameAndDeleteAsOrdinaryMenus() {
        let app = launch()
        app.buttons["menus.more"].tap()
        app.buttons["menus.shelf"].tap()
        XCTAssertTrue(app.buttons["menus.back-to-print"].waitForExistence(timeout: 5))
        let ids = ["DC27A301-6373-4E04-983D-38A8A0B2D101", "DC27A301-6373-4E04-983D-38A8A0B2D102", "DC27A301-6373-4E04-983D-38A8A0B2D103"]
        let titles = ["海边的午后", "晚餐之后", "无酒精"]
        let menus = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.open.'"))
        XCTAssertEqual(menus.count, 3)
        capture(app, "默认酒单_酒单架")
        let create = app.buttons["menus.list-create"]
        for _ in 0..<4 where !create.isHittable { app.swipeUp() }
        XCTAssertTrue(create.isHittable)
        capture(app, "默认酒单_三份封面与新建入口")
        for _ in 0..<4 where !app.buttons["menus.create"].isHittable { app.swipeDown() }
        for (index, id) in ids.enumerated() {
            let title = titles[index]
            app.buttons["menus.open.\(id)"].tap()
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
            app.buttons["menu.drinks"].tap()
            XCTAssertTrue(app.staticTexts["酒款：\([5, 4, 6][index])"].exists)
            app.buttons["menu.design"].tap()
            XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 15))
            XCTAssertTrue(app.buttons["menu.design-done"].isEnabled)
            capture(app, "默认酒单_\(title)_图片预览")
            app.buttons["menu.design-done"].tap()
            XCTAssertTrue(app.buttons["返回"].waitForExistence(timeout: 5))
            app.buttons["返回"].tap()
        }
        app.buttons["menus.open.\(ids[0])"].tap()
        app.buttons["menu.manage"].tap(); app.buttons["编辑酒单"].tap()
        let title = app.textFields["menu.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        // Tapping a multiline title can put the insertion point at the start.
        app.buttons["清空"].firstMatch.tap()
        title.tap()
        title.typeText("Friday Home Bar")
        assertValue(title, "Friday Home Bar")
        app.buttons["menu.metadata-done"].tap()
        // The poster is a picture; the page of drinks carries the name as text.
        XCTAssertTrue(app.buttons["menu.metadata-done"].waitForNonExistence(timeout: 5))
        app.buttons["menu.drinks"].tap()
        XCTAssertTrue(app.buttons["menu.rename"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menu.rename"].label.contains("Friday Home Bar"))
        app.buttons["menu.guests"].tap()
        let close = app.buttons["guest.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        let guestTitle = app.staticTexts["guest.title"]
        XCTAssertTrue(guestTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(guestTitle.label, "Friday Home Bar")
        capture(app, "默认酒单_改名后交给朋友")
        close.tap()
        app.buttons["menu.manage"].tap(); app.buttons["删除"].tap(); app.buttons["删除"].tap()
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 5))
        XCTAssertEqual(menus.count, 2)
        app.openColours(); app.openChapter(.drinkMenus)
        XCTAssertEqual(menus.count, 2)
        XCTAssertFalse(app.buttons["menus.open.\(ids[0])"].exists)
        capture(app, "默认酒单_删除后保留另外两份")
    }

    @MainActor func testEnglishDefaultsUseLocalizedNamesAndExport() {
        let app = launch(language: "en")
        app.buttons["menus.more"].tap()
        app.buttons["menus.shelf"].tap()
        XCTAssertTrue(app.buttons["menus.back-to-print"].waitForExistence(timeout: 5))
        for title in ["An afternoon by the sea", "After dinner", "Alcohol-free"] {
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.open.' AND label CONTAINS %@", title)).firstMatch.exists)
        }
        capture(app, "默认酒单_英文列表")
        app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D102"].tap()
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.panel.layout"].waitForExistence(timeout: 15))
        capture(app, "默认酒单_英文餐后图片")
    }
}
