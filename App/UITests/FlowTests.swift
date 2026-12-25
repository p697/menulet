import XCTest

/// End-to-end flows a first-time user goes through. Labels are the visible Chinese text,
/// so these tests also guard the copy of the main buttons.
final class FlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchesIntoTheMenuWithTheDrinkOfTheDay() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet"]
        app.launch()
        XCTAssertTrue(app.buttons["home.recipe"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '今日特选'")).firstMatch.exists)
        XCTAssertTrue(app.buttons["home.watch"].isHittable)
        let shelf = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'shelf.recipe.'")).firstMatch
        for _ in 0..<4 where !shelf.exists { app.swipeUp() }
        XCTAssertTrue(shelf.waitForExistence(timeout: 5), "The whole menu follows the drink of the day")
    }

    /// A new user confirms their age and lands on the whole menu; telling it what's at home comes when they want.
    @MainActor
    func testNewUserBrowsesFirstThenSetsUpTheCabinet() {
        let app = XCUIApplication()
        // A glass left at the counter by an earlier test counts as someone returning, and skips the welcome.
        app.launchArguments = ["-ui-testing", "-reset-coast"]
        app.launch()

        // Entering is itself the age confirmation, and the button says so (the age follows the simulator's region).
        let start = app.buttons.matching(NSPredicate(format: "label CONTAINS '进来坐'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        start.tap()
        XCTAssertTrue(app.buttons["home.recipe"].waitForExistence(timeout: 8), "The menu suggests a drink before the cabinet has anything")

        // The cabinet is reached by its link, as from the widget.
        app.terminate()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-route", "xiaojiudan://tab/cabinet"]
        app.launch()
        let invite = app.buttons["摆上第一瓶"]
        XCTAssertTrue(invite.waitForExistence(timeout: 10))
        invite.tap()

        // An empty cabinet's picker opens on the quick-start sets; the shelves are further down.
        for name in ["金酒", "金巴利", "甜味美思"] {
            let bottle = app.buttons[name].firstMatch
            for _ in 0..<6 where !bottle.isHittable { app.swipeUp() }
            XCTAssertTrue(bottle.waitForExistence(timeout: 5), "\(name) should be offered in the picker")
            bottle.tap()
        }
        app.buttons["放进酒柜"].tap()

        // The three bottles make a Negroni and a Milano-Torino; so few that the cabinet has something to suggest.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '今晚能调 2 杯'")).firstMatch.waitForExistence(timeout: 8))
        // The kitchen is asked before the shop; putting that note away leaves the next bottle.
        XCTAssertTrue(app.buttons["收起这条"].waitForExistence(timeout: 5))
        app.buttons["收起这条"].tap()
        let next = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '下一瓶：'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '下一瓶买什么'")).firstMatch.waitForExistence(timeout: 5))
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

    @MainActor func testReplayUsesHistoricalMeasures() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-seed-replay"]
        app.launch()
        XCTAssertTrue(app.buttons["studio.tab.journal"].waitForExistence(timeout: 10))
        app.buttons["studio.tab.journal"].tap()
        app.buttons["folio.journal"].tap()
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

    /// 跟着调 opens on its prep list, matched against the cabinet: the missing vermouth has its cart. "这次换一下"
    /// changes this drink only, and the prep list follows.
    @MainActor func testFollowAlongStartsOnTheRealCabinet() {
        let app = launch(route: "xiaojiudan://recipe/negroni")
        tapRecipeTool("recipe.follow", in: app)
        XCTAssertTrue(app.buttons["follow-adjust"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["把甜味美思加入购物清单"].exists)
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
        XCTAssertTrue(app.staticTexts["糖浆 15 ml → 20 ml"].exists)
        keep.tap()
        assertValue(keep, "1")
        let log = XCTAttachment(screenshot: app.screenshot()); log.name = "尝一口_记下这个比例"; log.lifetime = .keepAlways; add(log)
        app.buttons["记下这一杯"].tap()
        XCTAssertTrue(keep.waitForNonExistence(timeout: 5))
    }

    @MainActor func testCreateRecipeManually() {
        let app = launch()
        XCTAssertTrue(app.buttons["studio.tab.journal"].waitForExistence(timeout: 12))
        app.buttons["studio.tab.journal"].tap()
        app.buttons["folio.creations"].tap()
        XCTAssertTrue(app.buttons["写配方"].waitForExistence(timeout: 10)); app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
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
        XCTAssertTrue(app.buttons["studio.tab.journal"].waitForExistence(timeout: 12))
        app.buttons["studio.tab.journal"].tap()
        app.buttons["folio.creations"].tap()
        XCTAssertTrue(app.buttons["写配方"].waitForExistence(timeout: 10)); app.buttons["写配方"].tap()
        XCTAssertTrue(app.buttons["recipe.record"].waitForExistence(timeout: 5))
        app.buttons["recipe.record"].tap()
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

    /// A recipe's ingredient opens the same page as in the cabinet; a missing one keeps its own cart button.
    @MainActor func testRecipeIngredientOpensItsPage() {
        let app = launch(route: "xiaojiudan://recipe/negroni")
        let cart = app.buttons["把甜味美思加入购物清单"]
        XCTAssertTrue(cart.waitForExistence(timeout: 10))
        // Out from under the bottom bar.
        app.swipeUp()
        cart.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == '已在清单'")).firstMatch.waitForExistence(timeout: 5))
        let goesInto = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '能用它调的酒'")).firstMatch
        XCTAssertFalse(goesInto.exists, "the cart button doesn't open the page")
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
        let hint = app.staticTexts["收进了 收藏 › 喜欢的酒"]
        XCTAssertTrue(hint.waitForExistence(timeout: 3))
        XCTAssertEqual(keep.label, "取消收藏")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "第一次收藏"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5))
        app.buttons["还差甜味美思"].tap()
        XCTAssertTrue(app.buttons["把甜味美思加入购物清单"].isHittable)
    }

    /// 今晚能调 narrows by base spirit, beside the moods; picking it again clears it.
    @MainActor func testTonightNarrowsByBaseSpirit() {
        let app = launch(route: "xiaojiudan://tab/tonight")
        let mojito = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '莫吉托，'")).firstMatch
        let ginTonic = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '金汤力，'")).firstMatch
        XCTAssertTrue(mojito.waitForExistence(timeout: 10))
        let gin = app.buttons["金酒"].firstMatch
        XCTAssertTrue(gin.exists)
        gin.tap()
        XCTAssertTrue(mojito.waitForNonExistence(timeout: 5), "a rum drink leaves the gin list")
        XCTAssertTrue(ginTonic.exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "按基酒筛选"; shot.lifetime = .keepAlways; add(shot)
        gin.tap()
        XCTAssertTrue(mojito.waitForExistence(timeout: 5))
    }

    /// Bottles picked on the shelves are marked running low together, or taken away together after a confirmation.
    @MainActor func testPickedBottlesAreMarkedAndRemovedTogether() {
        let app = launch(route: "xiaojiudan://tab/cabinet")
        let select = app.buttons["选择"]
        XCTAssertTrue(select.waitForExistence(timeout: 10)); select.tap()
        let gin = app.buttons["金酒"]
        for _ in 0..<6 where !gin.isHittable { app.swipeUp() }
        gin.tap(); app.buttons["伏特加"].tap()
        XCTAssertTrue(app.staticTexts["已选 2 样"].exists)
        app.buttons["cabinet-mark-picked"].tap()
        XCTAssertTrue(app.buttons["金酒，快用完了"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["伏特加，快用完了"].exists)

        app.buttons["选择"].tap()
        app.buttons["金酒，快用完了"].tap(); app.buttons["伏特加，快用完了"].tap()
        XCTAssertEqual(app.buttons["cabinet-mark-picked"].label, "取消快用完")
        app.buttons["cabinet-remove-picked"].tap()
        XCTAssertTrue(app.staticTexts["拿走这 2 样？"].waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "批量拿走确认"; shot.lifetime = .keepAlways; add(shot)
        app.buttons.matching(NSPredicate(format: "label == '拿走' AND identifier != 'cabinet-remove-picked'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["金酒，快用完了"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["伏特加，快用完了"].exists)
        XCTAssertTrue(app.buttons["选择"].exists, "Taking them away ends selection mode")
    }
}

/// Amounts in ounces: read on the recipe page, and switched on from 设置.
final class OunceFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testRecipeReadsInOunces() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-volume-unit", "oz", "-route", "xiaojiudan://recipe/negroni"]
        app.launch()
        XCTAssertTrue(app.staticTexts["1 oz"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["30 ml"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "盎司配方"; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor func testSwitchingToOuncesInSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-route", "xiaojiudan://tab/journal"]
        app.launch()
        XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 10))
        app.buttons["menu.settings"].tap()
        let units = app.buttons["settings.volume"]
        XCTAssertTrue(units.waitForExistence(timeout: 5))
        units.tap()
        app.buttons["盎司"].firstMatch.tap()
        XCTAssertTrue(app.buttons["settings.volume"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["settings.volume"].label.contains("盎司"), app.buttons["settings.volume"].label)
        // Close the settings sheet before switching tabs.
        app.buttons["settings.close"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForNonExistence(timeout: 5))
        app.buttons["studio.tab.menu"].tap()
        let card = app.buttons["home.recipe"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        let ounces = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' oz'")).firstMatch
        XCTAssertTrue(ounces.waitForExistence(timeout: 5))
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
        XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 10))
        app.buttons["menu.settings"].tap()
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
        XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 10))
        app.buttons["menu.settings"].tap()
        let export = app.buttons["settings.export"]
        for _ in 0..<4 where !export.isHittable { app.swipeUp() }
        export.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 15), "the share sheet opens with the zip")
        XCTAssertTrue(app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Menulet-'")).firstMatch.exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "导出数据"; shot.lifetime = .keepAlways; add(shot)
    }
}

final class VisionFlowTests: XCTestCase {
    @MainActor func testCloudPhotoRecognitionRequiresReview() throws {
        continueAfterFailure = false
        guard let token = ProcessInfo.processInfo.environment["VISION_TEST_TOKEN"] else {
            throw XCTSkip("需要本机识别网关和测试令牌；普通回归不调用付费模型。")
        }
        let app = selectCloudPhoto(token: token)
        // The cloud's bottles wait on the review, brands open to correction; nothing is stored before 放进酒柜.
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value CONTAINS[c] 'Cointreau'")).firstMatch.waitForExistence(timeout: 50))
        let keep = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '放进酒柜'")).firstMatch
        XCTAssertTrue(keep.exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "云端识酒待确认"; shot.lifetime = .keepAlways; add(shot)
        keep.tap()
        app.buttons["放进酒柜"].tap()
        XCTAssertTrue(app.staticTexts["我的酒柜"].waitForExistence(timeout: 8))
        let orange = app.buttons["橙味利口酒"]
        for _ in 0..<5 where !orange.isHittable { app.swipeUp() }
        XCTAssertTrue(orange.isHittable); orange.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'Cointreau'")).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor func testCloudFailureFallsBackToOffline() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["VISION_TEST_TOKEN"] != nil else { throw XCTSkip("需要本机识别网关") }
        let app = selectCloudPhoto(token: "invalid-test-token")
        let message = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '已为你改用手机离线识别'")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 15))
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "云端失败回退离线"; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor private func selectCloudPhoto(token: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-cabinet", "-route", "xiaojiudan://tab/cabinet"]
        app.launchEnvironment["XIAOJIUDAN_VISION_URL"] = "http://127.0.0.1:8787/v1/recognize"
        app.launchEnvironment["XIAOJIUDAN_VISION_TOKEN"] = token
        app.launch()
        XCTAssertTrue(app.buttons["添加材料"].waitForExistence(timeout: 10)); app.buttons["添加材料"].tap()
        let scan = app.buttons["ingredient-picker-scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 5)); scan.tap()
        // The source picker still offers the photo library when no camera is available.
        if app.buttons["从相册选择"].waitForExistence(timeout: 2) { app.buttons["从相册选择"].tap() }
        let photo = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        let loaded = photo.waitForExistence(timeout: 45)
        XCTAssertTrue(loaded)
        // Photos grid exposes an Image rather than an actionable accessibility element.
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        // Read on the phone first, unless the cloud was chosen before; the review offers it, asking the first time.
        let upload = app.buttons["上传照片，云端再认一次"]
        if upload.waitForExistence(timeout: 20) {
            upload.tap()
            if app.alerts["上传这次选取的照片？"].waitForExistence(timeout: 3) { app.buttons["同意并上传"].tap() }
        }
        return app
    }

}
