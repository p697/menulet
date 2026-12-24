import XCTest

/// Touch the real shelf. No launch flag fills a glass or bypasses the animation.
final class CoastFlowTests: XCTestCase {
    @MainActor private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-seed-default-menus", "-reset-coast"]
        app.launch()
        return app
    }

    @MainActor private func tap(_ app: XCUIApplication, _ id: String) {
        let button = app.buttons["bar." + id].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 8), "Missing bar control \(id)")
        XCTAssertTrue(button.isHittable, "\(id) overlaps another view")
        button.tap()
    }

    @MainActor func testPaperLessonKeepsTheGlassWhenPaused() {
        let app = launch()
        app.openCounter()
        tap(app, "lessons")
        tap(app, "lesson.negroni")
        tap(app, "ice")
        tap(app, "item.gin")
        XCTAssertTrue(app.buttons["bar.contents"].exists)
        tap(app, "lessons")
        tap(app, "guide.toggle")
        XCTAssertFalse(app.buttons["bar.gauge"].exists)
        XCTAssertTrue(app.staticTexts["bar.total"].waitForExistence(timeout: 5))
        let before = app.staticTexts["bar.total"].label
        tap(app, "lessons")
        tap(app, "guide.toggle")
        XCTAssertTrue(app.buttons["bar.gauge"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["bar.total"].label, before)
        tap(app, "contents")
        XCTAssertTrue(app.buttons["bar.measure.gin"].waitForExistence(timeout: 5))
    }

    /// The counter opens on the reader's own glass; the guests are one step further, in 海岸酒馆.
    @MainActor private func open(_ app: XCUIApplication) {
        app.openCounter()
        openTavern(app)
        tap(app, "mode.switch")
        XCTAssertTrue(app.buttons["bar.guest"].waitForExistence(timeout: 8))
    }

    /// 海岸酒馆: straight from the sign over a guest's table, through the ⋯ menu on paper.
    @MainActor private func openTavern(_ app: XCUIApplication) {
        tap(app, "modes")
        if !app.buttons["bar.mode.switch"].waitForExistence(timeout: 2) { app.buttons["海岸酒馆"].firstMatch.tap() }
        XCTAssertTrue(app.buttons["bar.mode.switch"].waitForExistence(timeout: 5))
    }

    @MainActor func testCounterReturnsToTheCardAndKeepsTheUnfinishedGlass() {
        let app = launch()
        app.openCounter()
        let card = app.buttons["colours.all"]
        XCTAssertFalse(card.isHittable)
        tap(app, "item.lemon_juice")
        let total = app.staticTexts["bar.total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        let before = total.label
        tap(app, "close")
        XCTAssertTrue(app.buttons["bar.close"].waitForNonExistence(timeout: 8))
        XCTAssertTrue(card.isHittable)
        app.openCounter()
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertEqual(total.label, before)
        tap(app, "close")
    }

    @MainActor func testVioletServeSaveAndOpenRecipe() {
        let app = launch()
        open(app)
        tap(app, "item.lemon_juice")
        tap(app, "item.soda_water")
        tap(app, "item.mint")
        tap(app, "serve")
        tap(app, "save")
        tap(app, "confirmSave")
        tap(app, "save")
        XCTAssertTrue(app.buttons["detail.close"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "花影")).firstMatch.exists)
    }

    @MainActor func testWrongGlassShowsWhereToGoAndRestoresThePreparedIce() {
        let app = launch()
        open(app)
        tap(app, "glass")
        tap(app, "glass.martini")
        XCTAssertTrue(app.buttons["bar.gauge"].label.contains("海波杯"))
        tap(app, "gauge")
        let target = app.buttons["bar.glass.highball"]
        XCTAssertTrue(target.waitForExistence(timeout: 8))
        XCTAssertTrue((target.value as? String)?.contains("海波杯") == true)
        target.tap()
        XCTAssertTrue(app.buttons["bar.gauge"].label.contains("柠檬汁"))
        XCTAssertTrue(app.buttons["bar.ice"].label.contains("去冰"))
        tap(app, "undo")
        XCTAssertTrue(app.buttons["bar.gauge"].label.contains("海波杯"))
    }

    @MainActor func testLetterCanBeServedWithAlternativeIngredients() {
        let app = launch()
        open(app)
        tap(app, "modes")
        tap(app, "letters")
        tap(app, "letter.petals")
        tap(app, "item.pea_tea")
        tap(app, "item.soda_water")
        tap(app, "serve")
        let next = app.buttons["bar.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 8))
        XCTAssertTrue(next.label.contains("下一封"))
        tap(app, "album")
        let card = app.buttons["bar.postcard"]
        XCTAssertTrue(card.waitForExistence(timeout: 6))
        XCTAssertTrue((card.value as? String)?.contains("桔梗") == true)
        tap(app, "turn")
        XCTAssertTrue((card.value as? String)?.contains("蝶豆花") == true)
        tap(app, "sheet.close")
        next.tap()
        XCTAssertTrue(app.buttons["bar.wish.layers"].waitForExistence(timeout: 6))
        tap(app, "modes")
        XCTAssertTrue(app.buttons["bar.reply.petals"].waitForExistence(timeout: 5))
        tap(app, "mode.switch")
        XCTAssertTrue(app.buttons["bar.lessons"].waitForExistence(timeout: 4))
    }

    @MainActor func testArtistGetsAnotherGlassAndWaitsForTheMint() {
        let app = launch()
        app.openCounter()
        tap(app, "item.pea_tea")
        tap(app, "item.lemon_juice")
        tap(app, "serve")
        let change = app.buttons["bar.album"]
        XCTAssertTrue(change.waitForExistence(timeout: 8))
        XCTAssertTrue(change.label.contains("画家") && change.label.contains("照这杯调"), change.label)
        let visitor = XCTAttachment(screenshot: app.screenshot())
        visitor.name = "另一杯_画家的请求"; visitor.lifetime = .keepAlways; add(visitor)
        change.tap()
        let mint = app.buttons["bar.wish.mint"]
        XCTAssertTrue(mint.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["bar.wish.purple"].isSelected)
        XCTAssertTrue(app.buttons["bar.wish.zero"].isSelected)
        XCTAssertFalse(mint.isSelected)
        let copy = XCTAttachment(screenshot: app.screenshot())
        copy.name = "另一杯_留给我的薄荷"; copy.lifetime = .keepAlways; add(copy)
        tap(app, "item.mint")
        XCTAssertTrue(mint.wait(for: \.isSelected, toEqual: true, timeout: 6))
        tap(app, "serve")
        XCTAssertTrue(change.waitForExistence(timeout: 8))
        XCTAssertTrue(change.label.contains("打开回信"), change.label)
        let complete = XCTAttachment(screenshot: app.screenshot())
        complete.name = "另一杯_紫藤来信"; complete.lifetime = .keepAlways; add(complete)
        change.tap()
        XCTAssertTrue(app.buttons["bar.postcard"].waitForExistence(timeout: 6))
        tap(app, "turn")
        let back = XCTAttachment(screenshot: app.screenshot())
        back.name = "另一杯_回信里的配方"; back.lifetime = .keepAlways; add(back)
        tap(app, "sheet.close")
        tap(app, "modes")
        tap(app, "mode.switch")
        tap(app, "ledger")
        XCTAssertTrue(app.buttons["bar.measure.lemon_juice"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["bar.measure.pea_tea"].exists)
        let restored = XCTAttachment(screenshot: app.screenshot())
        restored.name = "另一杯_原杯如初"; restored.lifetime = .keepAlways; add(restored)
    }

    @MainActor func testFullFluteOffersTheActionItShows() {
        let app = launch()
        open(app)
        tap(app, "modes")
        tap(app, "letters")
        tap(app, "letter.petals")
        for key in ["pea_tea", "soda_water", "grapefruit_juice", "mint"] { tap(app, "item." + key) }
        let strip = app.buttons["bar.gauge"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS '可以出杯了'"), object: strip)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
        XCTAssertFalse(strip.label.contains("换杯"), strip.label)
        let full = XCTAttachment(screenshot: app.screenshot())
        full.name = "满杯_可以出杯"; full.lifetime = .keepAlways; add(full)
        tap(app, "item.pea_tea")
        XCTAssertTrue(strip.label.contains("换杯"), strip.label)
        strip.tap()
        XCTAssertTrue(app.buttons["bar.glass.highball"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["bar.continue"].exists)
        tap(app, "glass.highball")
        XCTAssertTrue(app.buttons["bar.wish.tea"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["bar.wish.tea"].isSelected)
    }

    @MainActor func testAFirstSwipeCanStillMakeTheTeaAndAnExtraIngredientIsNamed() {
        let app = launch()
        open(app)
        let strip = app.buttons["bar.gauge"]
        XCTAssertTrue(strip.label.contains("轻点倒一份"), strip.label)
        tap(app, "prev")
        XCTAssertTrue(app.buttons["bar.item.simple_syrup"].waitForExistence(timeout: 4))
        let number = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bar.item.'")).count
        XCTAssertGreaterThanOrEqual(number, 5)
        XCTAssertTrue(strip.label.contains("轻点这里"), strip.label)
        let other = XCTAttachment(screenshot: app.screenshot())
        other.name = "托盘_末页"; other.lifetime = .keepAlways; add(other)
        strip.tap()
        tap(app, "item.soda_water")
        tap(app, "item.mint")
        tap(app, "shelf.spirits")
        tap(app, "item.gin")
        tap(app, "serve")
        XCTAssertTrue(app.buttons["bar.resume"].waitForExistence(timeout: 8))
        XCTAssertTrue(strip.label.contains("金酒"), strip.label)
        XCTAssertFalse(strip.label.contains("多了一味"))
        let extra = XCTAttachment(screenshot: app.screenshot())
        extra.name = "花影_加了一味"; extra.lifetime = .keepAlways; add(extra)
        tap(app, "resume")
        XCTAssertTrue(strip.label.contains("先取出") && strip.label.contains("金酒"), strip.label)
        strip.tap()
        tap(app, "serve")
        XCTAssertTrue(app.buttons["bar.album"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["bar.album"].label.contains("新杯垫"))
    }

    @MainActor func testFreestyleDoesNotReplaceAnOrder() {
        let app = launch()
        open(app)
        tap(app, "item.lemon_juice")
        tap(app, "modes")
        tap(app, "mode.switch")
        tap(app, "item.orange_juice")
        tap(app, "ice")
        tap(app, "undo")
        tap(app, "ledger")
        XCTAssertTrue(app.buttons["bar.measure.orange_juice"].waitForExistence(timeout: 5))
        tap(app, "sheet.close")
        openTavern(app)
        tap(app, "mode.switch")
        tap(app, "ledger")
        XCTAssertTrue(app.buttons["bar.measure.lemon_juice"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["bar.measure.orange_juice"].exists)
    }
}

extension CoastFlowTests {
    @MainActor func testPressingMintAndReturningFromAnExactRecipeDoesNotDuplicateIt() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-reset-coast", "-route", "xiaojiudan://recipe/mojito"]
        app.launch()
        let mix = app.buttons["recipe.mix"]
        XCTAssertTrue(mix.waitForExistence(timeout: 10))
        mix.tap()
        tap(app, "item.mintLeaves")
        let tool = app.buttons["bar.mix"]
        XCTAssertTrue(tool.label.contains("捣压"))
        let above = app.coordinate(withNormalizedOffset: CGVector(dx: 0.51, dy: 0.45))
        let below = app.coordinate(withNormalizedOffset: CGVector(dx: 0.51, dy: 0.67))
        above.press(forDuration: 0.1, thenDragTo: below, withVelocity: .slow, thenHoldForDuration: 0.12)
        XCTAssertTrue(tool.label.contains("搅拌"))
        for _ in 0..<8 { tap(app, "gauge") }
        tap(app, "serve")
        let save = app.buttons["bar.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 8))
        XCTAssertTrue(save.label.contains("看配方"))
        tap(app, "album")
        XCTAssertTrue(app.buttons["bar.print.mojito"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["bar.passport.next"].exists)
        tap(app, "sheet.close")
        tap(app, "save")
        XCTAssertTrue(app.buttons["bar.close"].waitForNonExistence(timeout: 7))
        XCTAssertTrue(mix.waitForExistence(timeout: 6))
        XCTAssertEqual(mix.value as? String, "已试调")
        XCTAssertFalse(app.buttons["bar.confirmSave"].exists)
        app.buttons["detail.close"].tap()
        XCTAssertTrue(app.buttons["home.recipe"].waitForExistence(timeout: 6))
    }

    @MainActor func testFlipTheCoasterThenReplayAndRevealWithoutLosingTheGuest() {
        let app = launch()
        open(app)
        tap(app, "item.lemon_juice")
        tap(app, "item.soda_water")
        tap(app, "item.mint")
        tap(app, "serve")
        tap(app, "album")
        tap(app, "coaster.flip")
        XCTAssertTrue((app.buttons["bar.coaster.flip"].value as? String)?.contains("蝶豆花") == true)
        tap(app, "coaster.memory")
        XCTAssertTrue(app.buttons["bar.gauge"].label.contains("显示提示"))
        tap(app, "gauge")
        XCTAssertTrue(app.buttons["bar.gauge"].label.contains("柠檬汁"))
    }
}

extension CoastFlowTests {
    @MainActor func testFreestyleClueIsReversibleAndOpensTheMatchedEdition() {
        let app = launch()
        app.openCounter()
        tap(app, "next")
        tap(app, "item.gin")
        tap(app, "item.campari")
        let clue = app.buttons["bar.clue"]
        XCTAssertTrue(clue.waitForExistence(timeout: 5))
        XCTAssertTrue(clue.label.contains("甜味美思"))
        tap(app, "clue")
        let card = app.buttons["bar.discovery"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("尼格罗尼"))
        tap(app, "undo")
        XCTAssertTrue(clue.waitForExistence(timeout: 5))
        tap(app, "clue")
        if UIDevice.current.userInterfaceIdiom == .phone {
            for label in ["古典杯", "大冰块", "搅拌", "橙子片"] {
                let finish = app.buttons["bar.finish"]
                XCTAssertTrue(finish.waitForExistence(timeout: 6))
                XCTAssertTrue(finish.label.contains(label), finish.label)
                tap(app, "finish")
            }
            XCTAssertTrue(app.buttons["bar.finish"].waitForNonExistence(timeout: 5))
        }
        tap(app, "serve")
        XCTAssertTrue(app.buttons["bar.share"].waitForExistence(timeout: 6))
        tap(app, "discovery")
        XCTAssertTrue(app.buttons["recipe.mix"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "尼格罗尼")).firstMatch.exists)
    }

    @MainActor func testOldFashionedCrushesTheWetCubeBeforeAddingIce() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-skip-onboarding", "-reset-coast", "-route", "xiaojiudan://recipe/old_fashioned"]
        app.launch()
        let mix = app.buttons["recipe.mix"]
        XCTAssertTrue(mix.waitForExistence(timeout: 10))
        mix.tap()
        tap(app, "item.sugarCube")
        tap(app, "item.angostura_bitters")
        let tool = app.buttons["bar.mix"]
        XCTAssertTrue(tool.label.contains("捣压"))
        tap(app, "mix")
        XCTAssertTrue(tool.label.contains("搅拌"))
        for _ in 0..<5 { tap(app, "gauge") }
        tap(app, "serve")
        let save = app.buttons["bar.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 6))
        XCTAssertTrue(save.label.contains("看配方"))
    }
}

extension CoastFlowTests {
    @MainActor func testFreestyleGuestLeavesTheCreatorsGlassEditableAndTheirOwnTableAlone() {
        let app = launch()
        app.openCounter()
        tap(app, "item.pea_tea")
        tap(app, "item.soda_water")
        tap(app, "serve")
        XCTAssertTrue(app.buttons["bar.album"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["bar.album"].label.contains("请客"))
        tap(app, "album")
        let note = app.buttons["bar.postcard"]
        XCTAssertTrue(note.waitForExistence(timeout: 7))
        XCTAssertTrue((note.value as? String)?.contains("桔梗") == true)
        tap(app, "turn")
        XCTAssertTrue((note.value as? String)?.contains("蝶豆花") == true)
        tap(app, "sheet.close")
        tap(app, "resume")
        tap(app, "ledger")
        XCTAssertTrue(app.buttons["bar.measure.pea_tea"].waitForExistence(timeout: 7))
        XCTAssertTrue(app.buttons["bar.measure.soda_water"].exists)
    }
}

extension CoastFlowTests {
    @MainActor func testPersonalPracticeReturnsToThePrivatePageInsteadOfAnUnrelatedStamp() {
        let app = launch()
        app.openCounter()
        tap(app, "item.pea_tea")
        tap(app, "item.lemon_juice")
        tap(app, "serve")
        tap(app, "save")
        tap(app, "rename")
        let title = app.textFields["bar.name"]
        XCTAssertTrue(title.waitForExistence(timeout: 6))
        title.typeText("Violet Tide")
        XCTAssertEqual(title.value as? String, "Violet Tide")
        tap(app, "confirmSave")
        let album = app.buttons["bar.album"]
        XCTAssertTrue(album.waitForExistence(timeout: 6))
        XCTAssertTrue(album.label.contains("我的创作"))
        tap(app, "save")
        let mix = app.buttons["recipe.mix"]
        XCTAssertTrue(mix.waitForExistence(timeout: 8))
        mix.tap()
        tap(app, "gauge")
        tap(app, "gauge")
        tap(app, "serve")
        XCTAssertTrue(album.waitForExistence(timeout: 6))
        XCTAssertTrue(album.label.contains("我的创作"))
        tap(app, "album")
        let page = app.buttons["house.open"]
        XCTAssertTrue(page.waitForExistence(timeout: 7))
        XCTAssertFalse(app.buttons["house.topic.journal"].exists)
        XCTAssertFalse(app.buttons["bar.passport.next"].exists)
        page.tap()
        XCTAssertTrue(mix.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["detail.close"].isHittable)
        mix.tap()
        openTavern(app)
        tap(app, "creations")
        XCTAssertTrue(page.waitForExistence(timeout: 7))
        XCTAssertTrue(app.staticTexts["Violet Tide"].exists)
        page.tap()
        XCTAssertTrue(mix.waitForExistence(timeout: 8))
    }
}
