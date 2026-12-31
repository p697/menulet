import UIKit
import XCTest

final class DefaultDrinkMenuFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(language: String = "zh-Hans", extra: [String] = [], onWall: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-default-menus", "-app-language", language,
                               "-route", "xiaojiudan://tab/drinkMenus"] + extra
        app.launch()
        if !onWall { app.openPrint("DC27A301-6373-4E04-983D-38A8A0B2D101") }
        return app
    }

    @MainActor func testADrinkTakenUpOnThePageCanBePouredOnTheFirstPage() {
        let app = launch()
        let name = app.buttons["menus.drink.mojito"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(name.wait(for: \.isHittable, toEqual: true, timeout: 5), name.debugDescription)
        let selected = name.label
        name.tap()
        XCTAssertTrue(app.buttons["menu.pour"].waitForExistence(timeout: 5))
        XCTAssertTrue(name.isSelected)
        capture(app, "酒单_拿起一杯")
        app.buttons["menu.pour"].tap()
        let recipe = app.buttons["home.recipe"]
        XCTAssertTrue(recipe.waitForExistence(timeout: 8))
        XCTAssertTrue(recipe.label.contains(selected))
        capture(app, "酒单_点名字倒酒")
    }

    /// Where glasses overlap, where there are only names, and on plain paper: each drink is touched and put down by its own place.
    @MainActor func testADrinkIsTakenUpInEveryKindOfPainting() {
        let app = launch()
        for style in ["group", "night", "window", "dusk", "ledger", "list"] {
            app.choosePainting(style)
            app.buttons["menus.painting"].tap()
            for drink in ["mojito", "gin_tonic"] {
                let glass = app.buttons["menus.drink." + drink]
                XCTAssertTrue(glass.wait(for: \.isHittable, toEqual: true, timeout: 8), style)
                RunLoop.current.run(until: .now + 1)
                glass.tap()
                XCTAssertTrue(app.staticTexts["menu.hint"].waitForExistence(timeout: 5), style)
                XCTAssertTrue(app.staticTexts["menu.hint"].label.contains(glass.label), "\(style): \(app.staticTexts["menu.hint"].label)")
                RunLoop.current.run(until: .now + 0.8)
                capture(app, "拿起_\(style)_\(drink)")
                glass.tap()
                XCTAssertTrue(app.staticTexts["menu.hint"].waitForNonExistence(timeout: 5), style)
            }
        }
    }

    @MainActor func testALongTitleAndRightToLeft() {
        let app = launch(language: "ar")
        app.choosePainting("window")
        app.buttons["menus.painting"].tap()
        app.buttons["menus.drink.mojito"].tap()
        XCTAssertTrue(app.staticTexts["menu.hint"].waitForExistence(timeout: 5))
        RunLoop.current.run(until: .now + 0.8)
        capture(app, "阿拉伯语_拿起一杯")
        app.buttons["menus.drink.mojito"].tap()
        app.writeTitle("A very long evening with all of our old friends", clear: "مسح")
        RunLoop.current.run(until: .now + 0.8)
        capture(app, "阿拉伯语_写长标题")
        app.finishWriting()
        for style in ["window", "group", "night", "dusk"] {
            app.choosePainting(style)
            RunLoop.current.run(until: .now + 2)
            capture(app, "长标题_" + style)
        }
        // The title is taken back in one touch, the painting stays.
        app.buttons["menus.painting"].tap()
        app.buttons["menus.undo"].tap()
        XCTAssertFalse(app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"].label.contains("long evening"))
    }

    @MainActor func testEditingRightAfterASwipeKeepsThatPainting() {
        let app = launch()
        app.choosePainting("group")
        app.writeTitle("Friday")
        app.finishWriting()
        assertValue(app.buttons["menus.painting"], "合影")
        XCTAssertEqual(app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"].label, "Friday")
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
        app.buttons["menus.drink.mojito"].tap()
        XCTAssertTrue(app.buttons["menu.browse"].waitForExistence(timeout: 5))
        for _ in 0..<5 where !app.buttons["menu.browse"].isHittable { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menu.swap.'")).firstMatch.swipeLeft() }
        app.buttons["menu.browse"].tap()
        XCTAssertTrue(app.buttons["特调"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["特调"].firstMatch.tap()
        XCTAssertTrue(app.buttons["menu.pick.dry_martini"].waitForNonExistence(timeout: 5))
        let own = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menu.pick.'")).firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: 5))
        let id = own.identifier.replacingOccurrences(of: "menu.pick.", with: "")
        own.tap()
        app.buttons["menu.confirm-drinks"].tap()
        XCTAssertTrue(app.buttons["menus.drink.mojito"].waitForNonExistence(timeout: 8))
        app.writeTitle("Friday Home Bar")
        app.finishWriting()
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
        // Nothing lies before the first: pulled down, it goes back to the wall.
        menu(1).swipeDown()
        XCTAssertTrue(app.buttons["menus.more"].waitForNonExistence(timeout: 5))
        assertInSight(app.buttons["menus.create"], in: app)
    }

    /// On the outer screen of iPhone Duo `isHittable` says no of this button, though a touch opens it. Its place is asked instead.
    @MainActor private func assertInSight(_ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(app.frame.contains(element.frame) && element.frame.maxY <= app.buttons["menus.party"].frame.minY, file: file, line: line)
    }

    /// A finger that has moved the print has not tapped it.
    @MainActor func testASlowPullOnTheFirstPrintIsNoTap() {
        let app = launch()
        let print = app.buttons["menus.open.DC27A301-6373-4E04-983D-38A8A0B2D101"]
        XCTAssertTrue(print.waitForExistence(timeout: 8))
        let start = print.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 50)), withVelocity: 60, thenHoldForDuration: 0.2)
        XCTAssertFalse(app.staticTexts["menu.hint"].waitForExistence(timeout: 1.5), "No drink is taken up")
        XCTAssertTrue(print.exists, "Not far enough to go back")
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 160)), withVelocity: 120, thenHoldForDuration: 0.2)
        XCTAssertTrue(app.buttons["menus.party"].waitForExistence(timeout: 5))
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
        // Touch the print itself. A hit on the wrong layer must not pass this test.
        app.buttons["menus.drink.mojito"].tap()
        XCTAssertTrue(app.staticTexts["menu.hint"].waitForExistence(timeout: 5))
        // Touched again, it is put down.
        app.buttons["menus.drink.mojito"].tap()
        XCTAssertTrue(app.buttons["menus.add"].waitForExistence(timeout: 5))
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor func testThreeDefaultsExportThenRenameAndDeleteAsOrdinaryMenus() {
        let app = launch(onWall: true)
        let ids = ["DC27A301-6373-4E04-983D-38A8A0B2D101", "DC27A301-6373-4E04-983D-38A8A0B2D102", "DC27A301-6373-4E04-983D-38A8A0B2D103"]
        let titles = ["海边的午后", "晚餐之后", "无酒精"]
        let menus = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.cover.'"))
        XCTAssertTrue(menus.firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["几张现成的"].exists)
        assertInSight(app.buttons["menus.create"], in: app)
        capture(app, "默认酒单_酒单页")
        for (index, id) in ids.enumerated() {
            let title = titles[index]
            app.openPrint(id)
            XCTAssertEqual(app.buttons["menus.open.\(id)"].label, title)
            let drinks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.drink.'"))
            XCTAssertTrue(drinks.firstMatch.waitForExistence(timeout: 8))
            XCTAssertEqual(drinks.count, [5, 4, 6][index])
            capture(app, "默认酒单_\(title)")
            app.buttons["返回"].tap()
        }
        app.openPrint(ids[0])
        app.writeTitle("Friday Home Bar")
        assertValue(app.textFields["menu.title"], "Friday Home Bar")
        app.finishWriting()
        XCTAssertEqual(app.buttons["menus.open.\(ids[0])"].label, "Friday Home Bar")
        app.buttons["menus.more"].tap(); app.buttons["menus.delete"].tap(); app.buttons["删除"].firstMatch.tap()
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 5))
        XCTAssertEqual(menus.count, 2)
        app.openColours(); app.openChapter(.drinkMenus)
        XCTAssertEqual(menus.count, 2)
        XCTAssertFalse(app.buttons["menus.cover.\(ids[0])"].exists)
        capture(app, "默认酒单_删除后保留另外两份")
    }

    @MainActor func testEnglishDefaultsUseLocalizedNamesAndExport() {
        let app = launch(language: "en", onWall: true)
        XCTAssertTrue(app.buttons["menus.create"].waitForExistence(timeout: 15))
        capture(app, "默认酒单_英文列表")
        app.swipeUp()
        for title in ["An afternoon by the sea", "After dinner", "Alcohol-free"] {
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'menus.cover.' AND label CONTAINS %@", title)).firstMatch.waitForExistence(timeout: 5))
        }
        app.openPrint("DC27A301-6373-4E04-983D-38A8A0B2D102")
        XCTAssertTrue(app.buttons["menus.order.DC27A301-6373-4E04-983D-38A8A0B2D102"].waitForExistence(timeout: 8))
        capture(app, "默认酒单_英文餐后图片")
    }
}
