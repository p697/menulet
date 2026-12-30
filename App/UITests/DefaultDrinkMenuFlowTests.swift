import UIKit
import XCTest

final class DefaultDrinkMenuFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(language: String = "zh-Hans", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-default-menus", "-app-language", language,
                               "-route", "xiaojiudan://tab/drinkMenus"] + extra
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

    @MainActor func testEditingRightAfterASwipeKeepsThatPainting() {
        let app = launch()
        app.choosePainting("group")
        app.buttons["menus.more"].tap()
        app.buttons["menus.edit"].tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 5))
        app.buttons["menu.design"].tap()
        let group = app.buttons["menu.style.group"]
        XCTAssertTrue(group.waitForExistence(timeout: 5))
        XCTAssertTrue(group.isSelected)
    }

    @MainActor func testASwipeBetweenPaintingsIsTheChoice() {
        let app = launch()
        let print = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        let style = app.buttons["menus.painting"]
        XCTAssertTrue(style.waitForExistence(timeout: 5))
        assertValue(style, "晚霞")
        capture(app, "酒单_晚霞")
        print.swipeLeft()
        assertValue(style, "合影")
        XCTAssertFalse(app.buttons["menus.apply"].exists || app.buttons["menus.revert"].exists)
        capture(app, "酒单_合影")
        // Turning to the next menu straight away must not lose the painting just chosen.
        print.swipeUp()
        let dinner = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D102"]
        XCTAssertTrue(dinner.waitForExistence(timeout: 5))
        for (id, name) in [("light", "长影"), ("window", "彩窗"), ("lily", "睡莲"), ("dots", "点彩"),
                           ("woodcut", "木刻"), ("engraving", "铜版"), ("crayon", "蜡笔"), ("memphis", "孟菲斯"), ("impasto", "一笔"),
                           ("field", "色域"), ("poem", "诗笺"), ("tower", "叠罗汉"), ("mobile", "悬"), ("shape", "几何"), ("ledger", "长单"),
                           ("night", "夜场"), ("curtain", "色幕"), ("dusk", "晚霞"), ("group", "合影"),
                           ("swatch", "试色")] {
            app.choosePainting(id)
            assertValue(style, name)
            // Long enough for the paint to be made and to dry.
            RunLoop.current.run(until: .now + 1.5)
            capture(app, "酒单_" + name)
        }
        app.buttons["menus.share"].tap()
        XCTAssertTrue(app.buttons["menu.share-image"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menu.save-image"].isEnabled)
        app.buttons["关闭"].firstMatch.tap()
        XCTAssertTrue(app.buttons["menu.share-image"].waitForNonExistence(timeout: 5))
        // A name in the middle of the print leads to its drink, so editing starts from the menu here.
        app.buttons["menus.more"].tap()
        app.buttons["menus.edit"].tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 5))
        app.buttons["menu.design"].tap()
        XCTAssertTrue(app.buttons["menu.style.swatch"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menu.style.swatch"].isSelected)
    }

    /// The window is cut from the pictures of its drinks. Swap one for a drink of the reader's own, retitle it, and it is still the same window.
    @MainActor func testAWindowTakesAnotherDrinkAndANewTitle() {
        let app = launch(extra: ["-seed-two-recipes"])
        let style = app.buttons["menus.painting"]
        XCTAssertTrue(style.waitForExistence(timeout: 5))
        app.choosePainting("window")
        assertValue(style, "彩窗")
        XCTAssertTrue(app.buttons["menus.drink.mojito"].waitForExistence(timeout: 8))
        capture(app, "彩窗_原来的酒")
        app.buttons["menus.more"].tap()
        app.buttons["menus.edit"].tap()
        XCTAssertTrue(app.buttons["menu.drinks"].waitForExistence(timeout: 5))
        app.buttons["menu.drinks"].tap()
        let mojito = app.buttons["menu.drink.mojito"]
        XCTAssertTrue(mojito.waitForExistence(timeout: 5))
        mojito.swipeLeft()
        app.buttons["删除"].firstMatch.tap()
        XCTAssertTrue(mojito.waitForNonExistence(timeout: 5))
        app.buttons["menu.add-drinks"].tap()
        XCTAssertTrue(app.buttons["特调"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["特调"].firstMatch.tap()
        XCTAssertTrue(app.buttons["menu.pick.dry_martini"].waitForNonExistence(timeout: 5))
        let own = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menu.pick.'")).firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: 5))
        let id = own.identifier.replacingOccurrences(of: "menu.pick.", with: "")
        own.tap()
        app.buttons["menu.confirm-drinks"].tap()
        XCTAssertTrue(app.buttons["menu.rename"].waitForExistence(timeout: 5))
        app.buttons["menu.rename"].tap()
        let title = app.textFields["menu.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        app.buttons["清空"].firstMatch.tap()
        title.tap(); title.typeText("Friday Home Bar")
        app.buttons["menu.metadata-done"].tap()
        XCTAssertTrue(app.buttons["menu.metadata-done"].waitForNonExistence(timeout: 5))
        app.buttons["返回"].firstMatch.tap()
        XCTAssertTrue(style.waitForExistence(timeout: 5))
        assertValue(style, "彩窗")
        XCTAssertTrue(app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"].wait(for: \.label, toEqual: "Friday Home Bar", timeout: 5))
        XCTAssertFalse(app.buttons["menus.drink.mojito"].exists)
        XCTAssertTrue(app.buttons["menus.drink.\(id)"].waitForExistence(timeout: 8))
        capture(app, "彩窗_换酒改名后")
        app.buttons["menus.share"].tap()
        XCTAssertTrue(app.buttons["menu.save-image"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menu.save-image"].isEnabled)
    }

    @MainActor func testChoosingAPaintingLeavesTheMenusInTheirPlaces() {
        let app = launch()
        func menu(_ number: Int) -> XCUIElement { app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D10\(number)"] }
        menu(1).swipeUp()
        XCTAssertTrue(menu(2).waitForExistence(timeout: 5))
        app.choosePainting("group")
        // Long enough for the choice to be kept.
        RunLoop.current.run(until: .now + 1.6)
        menu(2).swipeUp()
        XCTAssertTrue(menu(3).waitForExistence(timeout: 5))
        menu(3).swipeDown()
        XCTAssertTrue(menu(2).waitForExistence(timeout: 5))
        menu(2).swipeDown()
        XCTAssertTrue(menu(1).waitForExistence(timeout: 5))
    }

    @MainActor func testCurrentLayoutKeepsTheMenuAndItsPainting() {
        let app = launch()
        let style = app.buttons["menus.painting"]
        let drawing = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        app.choosePainting("group")
        // The simulator host controls the fold. Record the current position without changing it.
        assertValue(style, "合影")
        capture(app, "酒单_当前布局_\(XCUIDevice.shared.orientation.rawValue)")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(drawing.frame), drawing.debugDescription)
        // Activate the print itself. A hit on the wrong layer must not pass this test.
        drawing.tap()
        XCTAssertTrue(app.buttons["menu.design"].waitForExistence(timeout: 5))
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
