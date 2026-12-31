import XCTest

/// End-to-end flows a first-time user goes through. Labels are the visible Chinese text,
/// so these tests also guard the copy of the main buttons.
final class FlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchesIntoAGlassWithWhatIsAtHomeOnTheCard() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet"]
        app.launch()
        // The first page is one drink, and its button reads "配方、<name>".
        let recipe = app.buttons["home.recipe"]
        XCTAssertTrue(recipe.waitForExistence(timeout: 10))
        XCTAssertTrue(recipe.label.hasPrefix("配方"), recipe.label)
        app.openColours()
        app.setLight("ready")
        XCTAssertGreaterThan(count(in: app.buttons["colours.ready"]), 10)
    }

    @MainActor private func count(in element: XCUIElement) -> Int { Int(element.label.filter(\.isNumber)) ?? 0 }

    /// Every pan wetted is a bottle at home, and the card above counts what it makes at once.
    @MainActor
    func testNothingAtHomeFillsUpPanByPan() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding"]
        app.launch()
        app.openShelf()
        XCTAssertEqual(count(in: app.staticTexts["shelf.count"]), 0)
        app.buttons["pan.gin"].tap()
        XCTAssertTrue(app.buttons["pan.gin"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        app.buttons["shelf.part.liqueur"].tap()
        app.buttons["pan.campari"].tap()
        app.buttons["shelf.part.wine"].tap()
        app.buttons["pan.sweet_vermouth"].tap()
        XCTAssertGreaterThan(count(in: app.staticTexts["shelf.count"]), 0, "Negroni should be makeable")
        // What is in most kitchens comes before anything to buy.
        XCTAssertTrue(app.buttons["shelf.everyday"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["pan.next"].exists)
        app.buttons["shelf.everyday.skip"].tap()
        XCTAssertTrue(app.buttons["pan.next"].waitForExistence(timeout: 5), "The shelf points at the bottle that adds the most")
        app.buttons["pan.done"].tap()
        XCTAssertTrue(app.buttons["pan.done"].waitForNonExistence(timeout: 5))
        XCTAssertGreaterThan(count(in: app.buttons["colours.ready"]), 0)
    }

    /// A new user confirms their age and lands on a drink; telling it what is at home comes when they want.
    @MainActor
    func testNewUserLandsOnADrink() {
        let app = XCUIApplication()
        // A glass left at the counter by an earlier test counts as someone returning, and skips the welcome.
        app.launchArguments = ["-ui-testing", "-reset-coast"]
        app.launch()

        // Entering is itself the age confirmation, and the button says so (the age follows the simulator's region).
        let start = app.buttons.matching(NSPredicate(format: "label CONTAINS '进来坐'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        start.tap()
        XCTAssertTrue(app.buttons["home.recipe"].waitForExistence(timeout: 8), "The menu suggests a drink before the cabinet has anything")
    }

    @MainActor
    func testOpeningARecipeShowsIngredientsAndFollowAlong() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet"]
        app.launch()
        let card = app.buttons["home.recipe"]
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        card.tap()
        XCTAssertTrue(app.staticTexts["材料"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["跟着调"].exists)
        XCTAssertTrue(app.buttons["记一杯"].exists)
    }
}

final class HomeBarFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// The servings stepper is one adjustable element; its plus is the trailing end.
    @MainActor func tapPlus(on stepper: XCUIElement) {
        stepper.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    @MainActor func launch(route: String? = nil) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing", "-seed-cabinet"]
        if let route { app.launchArguments += ["-route", route] }
        app.launch(); return app
    }

    /// An earlier attempt is kept in the journal and is made again exactly as it was.
    @MainActor func testReplayUsesHistoricalMeasures() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-seed-replay"]
        app.launch()
        app.openChapter(.journal)
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS '尼格罗尼'")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()
        let replay = app.buttons["照上次再调"]
        XCTAssertTrue(replay.waitForExistence(timeout: 5))
        for _ in 0..<4 where !replay.isHittable { app.swipeUp() }
        replay.tap()
        // Straight onto the prep list, two glasses as they were made.
        let adjust = app.buttons["follow-adjust"]
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '2 杯'")).firstMatch.exists)
        let prep = XCTAttachment(screenshot: app.screenshot()); prep.name = "复现历史配方"; prep.lifetime = .keepAlways; add(prep)
        adjust.tap()
        let servings = app.descendants(matching: .any)["measure-servings"]
        XCTAssertTrue(servings.waitForExistence(timeout: 5))
        assertValue(servings, "2 杯")
        assertValue(app.buttons["金酒用量"], contains: "25")
        XCTAssertTrue(app.buttons.matching(identifier: "measure-brand").firstMatch.label.contains("Test Gin"))
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "复现历史配方_这次换一下"; shot.lifetime = .keepAlways; add(shot)
    }

    /// 跟着调 opens on its prep list, matched against the cabinet: the missing vermouth can be put on the shelf. "这次换一下"
    /// changes this drink only, and the prep list follows.
    @MainActor func testFollowAlongStartsOnTheRealCabinet() {
        let app = launch(route: "xiaojiudan://recipe/negroni")
        tapRecipeTool("recipe.follow", in: app)
        XCTAssertTrue(app.buttons["follow-adjust"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["follow.shelve.sweet_vermouth"].exists)
        XCTAssertTrue(app.buttons["开始调"].exists)
        app.buttons["follow-adjust"].tap()
        let servings = app.descendants(matching: .any)["measure-servings"]
        XCTAssertTrue(servings.waitForExistence(timeout: 5)); tapPlus(on: servings)
        assertValue(servings, "2 杯")
        let sheet = XCTAttachment(screenshot: app.screenshot()); sheet.name = "这次换一下"; sheet.lifetime = .keepAlways; add(sheet)
        app.buttons["measure-confirm"].tap()
        XCTAssertTrue(app.buttons["measure-confirm"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '2 杯'")).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor func testTastingTimerFollowsTheReaderAndStopsWithTheAdvice() {
        let app = launch(route: "xiaojiudan://follow/manhattan")
        XCTAssertTrue(app.buttons["开始调"].waitForExistence(timeout: 10))
        app.buttons["开始调"].tap()
        let next = app.buttons["下一步"]
        for _ in 0..<3 {
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }
        let strong = app.buttons["太冲"]
        XCTAssertTrue(strong.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["mixing.taste"].exists, "The glass stays in sight while it is tasted")
        strong.tap()
        let start = app.buttons["follow.taste.timer.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(start.label.contains("10"))
        start.tap()
        let stop = app.buttons["follow.taste.timer.stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "尝一口_曼哈顿_再搅十秒"
        shot.lifetime = .keepAlways
        add(shot)
        next.tap()
        let back = app.buttons["follow.timer.return"]
        XCTAssertTrue(back.waitForExistence(timeout: 4))
        back.tap()
        XCTAssertTrue(strong.waitForExistence(timeout: 5))
        app.buttons["刚好"].tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 4))
        XCTAssertFalse(start.exists)
        XCTAssertFalse(back.exists)
    }

    /// 尝一口 on the way: too sour, the syrup goes in, then just right. The log shows what changed and keeps the ratio.
    @MainActor func testTastingChangesWhatIsLogged() {
        let app = launch(route: "xiaojiudan://follow/daiquiri")
        XCTAssertTrue(app.buttons["开始调"].waitForExistence(timeout: 10)); app.buttons["开始调"].tap()
        let next = app.buttons["下一步"]
        for _ in 0..<2 { XCTAssertTrue(next.waitForExistence(timeout: 5)); next.tap() }
        XCTAssertTrue(app.buttons["太酸"].waitForExistence(timeout: 5)); app.buttons["太酸"].tap()
        let added = app.buttons["follow.taste.add"]
        XCTAssertTrue(added.waitForExistence(timeout: 5))
        XCTAssertEqual(added.label, "我加好了")
        let taste = XCTAttachment(screenshot: app.screenshot()); taste.name = "尝一口_太酸"; taste.lifetime = .keepAlways; add(taste)
        added.tap()
        let sugar = app.staticTexts["follow.taste.amount.simple_syrup"]
        XCTAssertTrue(sugar.waitForExistence(timeout: 5))
        XCTAssertTrue(sugar.label.contains("5 ml"))
        app.buttons["太酸"].tap()
        added.tap()
        XCTAssertTrue(sugar.label.contains("10 ml"))
        let correction = app.buttons["follow.taste.undo.simple_syrup"]
        XCTAssertTrue(correction.waitForExistence(timeout: 5))
        let twice = XCTAttachment(screenshot: app.screenshot())
        twice.name = "尝一口_撤回一份"; twice.lifetime = .keepAlways; add(twice)
        correction.tap()
        XCTAssertTrue(sugar.label.contains("5 ml"))
        app.buttons["刚好"].tap()
        next.tap()
        XCTAssertTrue(app.buttons["调好了"].waitForExistence(timeout: 5)); app.buttons["调好了"].tap()
        XCTAssertTrue(app.buttons["记一杯"].waitForExistence(timeout: 5))
        let changes = app.staticTexts["follow.swaps"]
        XCTAssertTrue(changes.waitForExistence(timeout: 4))
        XCTAssertTrue(changes.label.contains("糖浆 15 ml → 20 ml"))
        let glass = XCTAttachment(screenshot: app.screenshot())
        glass.name = "尝一口_调成"; glass.lifetime = .keepAlways; add(glass)
        app.buttons["记一杯"].tap()
        let keep = app.switches["log-keep-tweaks"]
        XCTAssertTrue(keep.waitForExistence(timeout: 8))
        // On the page a number and its unit are held together by a space that does not break.
        XCTAssertTrue(app.staticTexts["糖浆 15\u{A0}ml → 20\u{A0}ml"].exists)
        keep.tap()
        assertValue(keep, "1")
        let log = XCTAttachment(screenshot: app.screenshot()); log.name = "尝一口_记下这个比例"; log.lifetime = .keepAlways; add(log)
        app.buttons["记下这一杯"].tap()
        XCTAssertTrue(keep.waitForNonExistence(timeout: 5))
    }

    @MainActor func testCreateRecipeManually() {
        let app = launch()
        app.writeRecipe()
        let name = app.textFields["recipe-name"]
        // Return commits the typing (also out of a pinyin keyboard) and puts the keyboard away.
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("Home Test\n")
        app.buttons["recipe.garnish"].tap()
        XCTAssertTrue(app.buttons["柠檬皮"].waitForExistence(timeout: 5))
        app.buttons["柠檬皮"].tap()
        XCTAssertTrue(app.buttons["recipe.garnish"].waitForExistence(timeout: 5))
        // Add gin, take it away again from its amount editor (the only line, the riskiest to remove), then add it back.
        for round in 0..<2 {
            app.buttons["添加材料"].tap()
            let search = app.textFields["ink.search"]
            XCTAssertTrue(search.waitForExistence(timeout: 5)); search.tap(); search.typeText("gin")
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH '金酒'")).firstMatch.tap()
            XCTAssertTrue(app.buttons["金酒用量"].waitForExistence(timeout: 5))
            guard round == 0 else { break }
            app.buttons["金酒用量"].tap()
            XCTAssertTrue(app.buttons["删掉"].waitForExistence(timeout: 5)); app.buttons["删掉"].tap()
            XCTAssertTrue(app.buttons["金酒用量"].waitForNonExistence(timeout: 5))
        }
        let draft = XCTAttachment(screenshot: app.screenshot()); draft.name = "写配方"; draft.lifetime = .keepAlways; add(draft)
        app.buttons["recipe-save"].tap()
        // The new recipe's page opens once the composer has gone; editing it is in the ⋯ menu.
        XCTAssertTrue(app.buttons["recipe-more"].waitForExistence(timeout: 5)); app.buttons["recipe-more"].tap()
        XCTAssertTrue(app.buttons["编辑我的版本"].waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "手动配方已保存"; shot.lifetime = .keepAlways; add(shot)
    }

    /// "新建材料" while writing a recipe opens the cabinet's page: a new name goes into the recipe; for a name the
    /// catalog already has, the page offers that ingredient instead.
    @MainActor func testNewIngredientWhileWritingARecipe() {
        let app = launch()
        app.writeRecipe()
        for (typed, done, line) in [("Pandan leaves", "保存", "Pandan leaves用量"), ("Gin", "就用「金酒」", "金酒用量")] {
            XCTAssertTrue(app.buttons["添加材料"].waitForExistence(timeout: 5)); app.buttons["添加材料"].tap()
            let create = app.buttons["新建材料"].firstMatch
            XCTAssertTrue(create.waitForExistence(timeout: 5)); create.tap()
            let name = app.textFields.matching(NSPredicate(format: "placeholderValue == '比如：自泡青梅酒'")).firstMatch
            XCTAssertTrue(name.waitForExistence(timeout: 5)); name.typeText(typed)
            let page = XCTAttachment(screenshot: app.screenshot()); page.name = "写配方时新建材料：\(typed)"; page.lifetime = .keepAlways; add(page)
            // The recipe page underneath has its own 保存.
            app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != 'recipe-save'", done)).firstMatch.tap()
            XCTAssertTrue(app.buttons[line].waitForExistence(timeout: 5))
        }
    }

    @MainActor func testVersionSwitchAndSaveMyVersion() {
        let app = launch(route: "xiaojiudan://recipe/zombie")
        let version = app.buttons["recipe-version"]
        XCTAssertTrue(version.waitForExistence(timeout: 10)); version.tap()
        app.buttons["果汁摇和版"].tap()
        XCTAssertTrue(app.buttons["recipe-version"].label.contains("果汁摇和版"))
        let more = app.buttons["recipe-more"]
        more.tap(); app.buttons["存为我的版本"].tap()
        let name = app.textFields["recipe-version-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap()
        name.press(forDuration: 1)
        // Replace existing content using the standard select-all menu when offered.
        if app.menuItems["Select All"].exists { app.menuItems["Select All"].tap(); name.typeText("我的果汁版") }
        app.buttons["recipe-save"].tap()
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "个人版本"; shot.lifetime = .keepAlways; add(shot)
        more.tap(); app.buttons["编辑我的版本"].tap()
        let delete = app.buttons["删除这个版本"]
        for _ in 0..<12 where !delete.isHittable || delete.frame.maxY > app.buttons["recipe-save"].frame.minY { app.swipeUp() }
        XCTAssertTrue(delete.isHittable); delete.tap(); app.buttons["删除版本"].tap()
        XCTAssertTrue(more.waitForExistence(timeout: 5)); more.tap()
        XCTAssertTrue(app.buttons["存为我的版本"].waitForExistence(timeout: 5))
    }

    @MainActor func testLogWithoutPhotoAndAdjustTwoServings() {
        let app = launch(route: "xiaojiudan://recipe/negroni")
        tapRecipeTool("recipe.log", in: app)
        XCTAssertTrue(app.buttons["log-edit-measures"].waitForExistence(timeout: 5)); app.buttons["log-edit-measures"].tap()
        let servings = app.descendants(matching: .any)["measure-servings"]
        XCTAssertTrue(servings.waitForExistence(timeout: 5)); tapPlus(on: servings)
        assertValue(servings, "2 杯")
        XCTAssertTrue(app.buttons["measure-confirm"].isEnabled)
        app.buttons["measure-confirm"].tap()
        XCTAssertTrue(app.buttons["measure-confirm"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["log-edit-measures"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["log-edit-measures"].label.contains("2杯"), app.buttons["log-edit-measures"].label)
        app.buttons["记下这一杯"].tap()
        XCTAssertTrue(app.buttons["记一杯"].waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "无照片记录保存"; shot.lifetime = .keepAlways; add(shot)
    }

    /// A recipe's ingredient opens the same page as in the cabinet; a missing one goes on the shelf without leaving the page.
    @MainActor func testRecipeIngredientOpensItsPage() {
        let app = launch(route: "xiaojiudan://recipe/negroni")
        let shelve = app.buttons["recipe.pan.sweet_vermouth"]
        XCTAssertTrue(shelve.waitForExistence(timeout: 10))
        // Out from under the bottom bar.
        app.swipeUp()
        shelve.tap()
        XCTAssertTrue(shelve.waitForNonExistence(timeout: 8))
        let goesInto = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '能用它调的酒'")).firstMatch
        XCTAssertFalse(goesInto.exists, "putting it on the shelf doesn't open the page")
        app.buttons["recipe.ingredient.campari"].tap()
        XCTAssertTrue(goesInto.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "配方页打开材料"; shot.lifetime = .keepAlways; add(shot)
    }

    /// The first drink kept says where kept drinks go, then lets go; what is missing, named beside the drink's name,
    /// takes the list down to it.
    @MainActor func testKeepingADrinkAndFindingWhatIsMissing() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-hasKeptAFavorite", "NO", "-route", "xiaojiudan://recipe/negroni"]
        app.launch()
        let keep = app.buttons["recipe.favorite"]
        XCTAssertTrue(keep.waitForExistence(timeout: 10))
        XCTAssertEqual(keep.label, "收藏")
        keep.tap()
        let hint = app.staticTexts["喜欢"]
        XCTAssertTrue(hint.waitForExistence(timeout: 3))
        XCTAssertEqual(keep.label, "取消收藏")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "第一次收藏"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5))
        app.buttons["还差甜味美思"].tap()
        XCTAssertTrue(app.buttons["recipe.pan.sweet_vermouth"].isHittable)
    }

}

/// Amounts in ounces: read on the recipe page, and switched on from 设置.
final class OunceFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testRecipeReadsInOunces() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-volume-unit", "oz", "-route", "xiaojiudan://recipe/negroni"]
        app.launch()
        for ingredient in ["gin", "campari", "sweet_vermouth"] {
            let row = app.buttons["recipe.ingredient." + ingredient]
            XCTAssertTrue(row.waitForExistence(timeout: 10))
            // The amount follows the name; whether it is at home may follow the amount.
            XCTAssertTrue(row.label.contains("、1液盎司"), row.label)
        }
        // Nothing on the page, printed or spoken, still gives an amount in millilitres.
        let metric = app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES %@", "(?s).*\\d[ \u{A0}]?(ml|毫升).*")).firstMatch
        XCTAssertFalse(metric.exists, metric.exists ? metric.label : "")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "盎司配方"; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor func testSwitchingToOuncesInSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-route", "xiaojiudan://tab/journal"]
        app.launch()
        app.openSettings()
        let units = app.buttons["settings.volume"]
        XCTAssertTrue(units.waitForExistence(timeout: 5))
        units.tap()
        app.buttons["盎司"].firstMatch.tap()
        XCTAssertTrue(app.buttons["settings.volume"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["settings.volume"].label.contains("盎司"), app.buttons["settings.volume"].label)
        // Close the settings sheet before leaving the card.
        app.buttons["settings.close"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForNonExistence(timeout: 5))
        app.backToGlass()
        app.buttons["home.recipe"].tap()
        let ounces = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recipe.ingredient.' AND label CONTAINS '液盎司'")).firstMatch
        XCTAssertTrue(ounces.waitForExistence(timeout: 5))
        // Any drink may stand there today, and where a recipe comes from may quote millilitres: only what goes into the glass counts.
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recipe.ingredient.' AND label CONTAINS '毫升'")).firstMatch.exists)
    }
}

/// 设置 › 导出我的数据: the archive is built in the background, then handed to the share sheet.
final class DataFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// A simulator has no mail account and no mail app: writing to us falls back to the address, ready to copy.
    @MainActor func testWritingToUsFallsBackToTheAddress() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-route", "xiaojiudan://tab/journal", "-skip-onboarding"]
        app.launch()
        app.openSettings()
        let contact = app.buttons["settings.contact"]
        for _ in 0..<6 where !contact.isHittable { app.swipeUp() }
        contact.tap()
        let alert = app.alerts["写信给我们"]
        XCTAssertTrue(alert.waitForExistence(timeout: 8))
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS 'hello@menulet.app'")).firstMatch.exists)
        alert.buttons["复制地址"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
    }

    @MainActor func testExportHandsTheArchiveToTheShareSheet() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-seed-journal", "-route", "xiaojiudan://tab/journal"]
        app.launch()
        app.openSettings()
        let export = app.buttons["settings.export"]
        for _ in 0..<4 where !export.isHittable { app.swipeUp() }
        export.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 15), "the share sheet opens with the zip")
        XCTAssertTrue(app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Menulet-'")).firstMatch.exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "导出数据"; shot.lifetime = .keepAlways; add(shot)
    }
}
