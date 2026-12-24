import XCTest

/// Full-film playback, technique families, controls and the transition into the real recipe steps.
/// Only accessibility identifiers and numeric slider positions are used, so the same flows work in any UI language.
final class MixingFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor func testDaiquiriPreviewControlsAndClose() {
        checkPreview(recipe: "daiquiri")
    }

    @MainActor func testNegroniPreviewControlsAndClose() {
        checkPreview(recipe: "negroni")
    }

    @MainActor func testMojitoPreviewControlsAndClose() {
        checkPreview(recipe: "mojito")
    }

    @MainActor func testMeltwaterCaptionOnlyDescribesDraining() {
        let app = launch(recipe: "oolong_hai", referenceIngredients: true)
        openPreview(app)
        pausePreview(app)
        app.buttons["mixing.stage.1"].tap()
        app.buttons["mixing.play"].tap()
        // TimelineView's live accessibility snapshot can lag the rendered text.
        // Let the 2.4-second stir finish, then inspect the settled paused frame.
        let elapsed = XCTestExpectation(description: "Advance from stirring to draining")
        elapsed.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [elapsed], timeout: 3), .completed)
        app.buttons["mixing.pause"].tap()
        let caption = app.descendants(matching: .any).matching(identifier: "mixing.caption").firstMatch
        XCTAssertEqual(caption.label, "倒掉化出的水")
        attach(app, named: "乌龙嗨_倒掉化出的水_单动作字幕")
        app.buttons["mixing.close"].tap()
    }

    @MainActor func testSimpleCaptionsAndPersistentSoundControl() {
        let app = launch(recipe: "daiquiri", referenceIngredients: true)
        openPreview(app)
        pausePreview(app)
        let sound = app.buttons["mixing.sound"]
        XCTAssertTrue(sound.isHittable)
        if sound.label == "开启音效" { sound.tap() }
        sound.tap()
        XCTAssertEqual(sound.label, "开启音效")
        let progress = app.sliders["mixing.progress"]
        // UIKit's slider snaps very small requested positions back to zero.
        progress.adjust(toNormalizedSliderPosition: 0.2)
        XCTAssertGreaterThan(progress.normalizedSliderPosition, 0.02)
        assertPaused(progress)
        let caption = app.descendants(matching: .any).matching(identifier: "mixing.caption").firstMatch
        XCTAssertTrue(caption.label.contains("毫升"))
        XCTAssertFalse(caption.label.contains("倒入"))
        let text = caption.label
        assertPaused(progress)
        XCTAssertEqual(caption.label, text)
        app.buttons["mixing.stage.1"].tap()
        XCTAssertTrue(caption.label.contains("摇和"), "A paused seek must display the new caption immediately")
        progress.adjust(toNormalizedSliderPosition: 0.2)
        attach(app, named: "完整吧台_简洁用量_静音")
        app.buttons["mixing.play"].tap()
        assertAdvances(progress)
        pausePreview(app)
        app.buttons["mixing.close"].tap()
        openPreview(app)
        XCTAssertEqual(app.buttons["mixing.sound"].label, "开启音效")
        app.buttons["mixing.sound"].tap()
        XCTAssertEqual(app.buttons["mixing.sound"].label, "关闭音效")
        app.buttons["mixing.close"].tap()
        XCTAssertTrue(app.sliders["mixing.progress"].waitForNonExistence(timeout: 5))
    }

    /// Capture real playback, without scrubbing between frames, for reviewing pours, tools, and the final serve.
    @MainActor func testContinuousPreviewsReachTheirFinishedGlass() {
        for recipe in ["daiquiri", "negroni", "mojito"] {
            let app = launch(recipe: recipe)
            openPreview(app)
            pausePreview(app)
            let progress = app.sliders["mixing.progress"]
            progress.adjust(toNormalizedSliderPosition: 0)
            attach(app, named: recipe + "_连续播放_0.0s")
            holdForVideoBoundary()
            let began = Date()
            app.buttons["mixing.play"].tap()
            for offset in [2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 15.0, 18.0] {
                let remaining = offset - Date().timeIntervalSince(began)
                if remaining > 0 {
                    let elapsed = XCTestExpectation(description: "Reach the next real playback frame")
                    elapsed.isInverted = true
                    XCTAssertEqual(XCTWaiter.wait(for: [elapsed], timeout: remaining), .completed)
                }
                let actual = String(format: "%.1f", Date().timeIntervalSince(began))
                attach(app, named: recipe + "_连续播放_" + actual + "s")
            }
            XCTAssertTrue(
                app.buttons["mixing.replay"].waitForExistence(timeout: 20),
                "The finite preview should finish on its own")
            XCTAssertEqual(progress.normalizedSliderPosition, 1, accuracy: 0.01)
            attach(app, named: recipe + "_连续播放_终帧")
            holdForVideoBoundary()
            app.buttons["mixing.close"].tap()
            XCTAssertTrue(progress.waitForNonExistence(timeout: 5))
        }
    }

    /// Each family plays continuously; these screenshots are review evidence, not a claim that a
    /// finished slider is visual acceptance. The raw simulator recording is reviewed separately.
    @MainActor func testTechniqueFamiliesPlayTheirCompleteFilm() {
        for recipe in [
            "manhattan", "b52", "pina_colada", "pisco_sour", "sazerac", "virgin_mary", "mulled_wine",
            "new_york_sour",
            "porn_star_martini", "coquito", "tom_and_jerry", "ramos_gin_fizz", "lava_flow", "horchata",
        ] {
            playCompleteFilm(recipe: recipe)
        }
    }

    @MainActor func testLayeredBlenderFilmCompletes() {
        playCompleteFilm(recipe: "lava_flow")
    }

    @MainActor func testPassionFruitGarnishFilmCompletes() { playCompleteFilm(recipe: "porn_star_martini_iba", referenceIngredients: true) }
    @MainActor func testUmbrellaGarnishFilmCompletes() { playCompleteFilm(recipe: "blue_hawaii", referenceIngredients: true) }
    @MainActor func testOnionGarnishFilmCompletes() { playCompleteFilm(recipe: "gibson", referenceIngredients: true) }
    @MainActor func testSaltRimFilmCompletes() { playCompleteFilm(recipe: "margarita", referenceIngredients: true) }

    @MainActor func testMintJulepFilmCompletes() { playCompleteFilm(recipe: "mint_julep", referenceIngredients: true) }
    @MainActor func testMojitoSmallIngredientsFilmCompletes() { playCompleteFilm(recipe: "mojito", referenceIngredients: true) }
    @MainActor func testCaipirinhaFilmCompletes() { playCompleteFilm(recipe: "caipirinha", referenceIngredients: true) }
    @MainActor func testGinBasilSmashFilmCompletes() { playCompleteFilm(recipe: "gin_basil_smash", referenceIngredients: true) }

    @MainActor func testCosmopolitanFilmCompletes() {
        playCompleteFilm(recipe: "cosmopolitan")
    }

    @MainActor func testStirredMartiniFilmCompletes() {
        playCompleteFilm(recipe: "dry_martini")
    }

    @MainActor func testFreshServingIceFlowCompletes() {
        playCompleteFilm(recipe: "new_york_sour")
    }

    @MainActor private func playCompleteFilm(recipe: String, referenceIngredients: Bool = false) {
        let app = launch(recipe: recipe, referenceIngredients: referenceIngredients)
        openPreview(app)
        pausePreview(app)
        let progress = app.sliders["mixing.progress"]
        progress.adjust(toNormalizedSliderPosition: 0)
        attach(app, named: recipe + "_连续播放_0.0s")
        holdForVideoBoundary()
        app.buttons["mixing.play"].tap()
        for sample in 1...3 {
            let elapsed = XCTestExpectation(description: "Continuous film sample")
            elapsed.isInverted = true
            XCTAssertEqual(XCTWaiter.wait(for: [elapsed], timeout: 5), .completed)
            attach(app, named: recipe + "_连续播放_" + String(sample * 5) + "s")
        }
        XCTAssertTrue(app.buttons["mixing.replay"].waitForExistence(timeout: 65))
        XCTAssertEqual(progress.normalizedSliderPosition, 1, accuracy: 0.01)
        attach(app, named: recipe + "_连续播放_终帧")
        holdForVideoBoundary()
        app.buttons["mixing.close"].tap()
    }

    /// MP4 creation timestamps have one-second precision. Leave stable opening/closing
    /// frames around the screenshot timestamps so a review clip cannot include dismissing the sheet.
    @MainActor private func holdForVideoBoundary() {
        let hold = XCTestExpectation(description: "Keep a stable review boundary")
        hold.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [hold], timeout: 1.2), .completed)
    }

    @MainActor func testLongCaptionsKeepControlsInOnePlace() {
        let app = launch(recipe: "coquito")
        openPreview(app)
        pausePreview(app)
        let progress = app.sliders["mixing.progress"]
        progress.adjust(toNormalizedSliderPosition: 0.05)
        let baseline = progress.frame.minY
        XCTAssertLessThan(progress.frame.maxY, app.frame.maxY - 20)
        for position in [0.25, 0.5, 0.75, 0.95] {
            progress.adjust(toNormalizedSliderPosition: position)
            XCTAssertEqual(progress.frame.minY, baseline, accuracy: 1)
        }
        attach(app, named: "长配方字幕与播放控件布局")
    }

    /// Use the actual simulator accessibility setting; the app does not contain a test-only
    /// Reduce Motion override. Restore the setting through the same Settings UI afterwards.
    @MainActor func testReducedMotionKeepsTheFinishedFrameAndStageNavigation() {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        settings.launch()
        let reduce = settings.switches["Reduce Motion"]
        if !reduce.exists {
            let accessibility = settings.staticTexts["Accessibility"]
            if accessibility.exists {
                for _ in 0..<7 where !accessibility.isHittable { settings.swipeUp() }
                accessibility.tap()
            }
            let motion = settings.staticTexts["Motion"]
            XCTAssertTrue(motion.waitForExistence(timeout: 5))
            motion.tap()
        }
        XCTAssertTrue(reduce.waitForExistence(timeout: 5))
        let wasEnabled = (reduce.value as? String) == "1"
        if !wasEnabled { reduce.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }
        let enabled = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == '1'"), object: reduce)
        XCTAssertEqual(
            XCTWaiter.wait(for: [enabled], timeout: 5), .completed,
            "Confirm the system setting before testing the app")
        attach(settings, named: "系统减少动态效果已开启")
        addTeardownBlock {
            await MainActor.run {
                let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
                settings.activate()
                let toggle = settings.switches["Reduce Motion"]
                if toggle.waitForExistence(timeout: 5), (toggle.value as? String == "1") != wasEnabled {
                    toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
                    let restored = XCTNSPredicateExpectation(
                        predicate: NSPredicate(format: "value == %@", wasEnabled ? "1" : "0"), object: toggle)
                    XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 5), .completed)
                }
                settings.terminate()
            }
        }
        let app = launch(recipe: "daiquiri")
        openPreview(app)
        let progress = app.sliders["mixing.progress"]
        XCTAssertEqual(progress.normalizedSliderPosition, 1, accuracy: 0.01)
        XCTAssertFalse(app.buttons["mixing.play"].exists)
        XCTAssertFalse(app.buttons["mixing.pause"].exists)
        app.buttons["mixing.stage.1"].tap()
        XCTAssertLessThan(progress.normalizedSliderPosition, 1)
        assertPaused(progress)
        attach(app, named: "系统减少动态效果保留阶段导航")
    }

    @MainActor func testArabicPreviewKeepsReadableCaptionsAndControls() {
        for recipe in ["daiquiri", "coquito"] {
            let app = launch(recipe: recipe, language: "ar")
            openPreview(app)
            pausePreview(app)
            let progress = app.sliders["mixing.progress"]
            progress.adjust(toNormalizedSliderPosition: 0.6)
            XCTAssertLessThan(progress.frame.maxY, app.frame.maxY - 20)
            XCTAssertEqual(players(in: app).count, 1)
            attach(app, named: recipe + "_阿拉伯语预览")
            app.buttons["mixing.close"].tap()
        }
    }

    /// Leaving the app pauses at its current position; returning must not silently play or consume background time.
    @MainActor func testPreviewPausesAcrossBackgroundAndForeground() {
        let app = launch(recipe: "daiquiri")
        openPreview(app)
        pausePreview(app)
        let progress = app.sliders["mixing.progress"]
        progress.adjust(toNormalizedSliderPosition: 0.15)
        app.buttons["mixing.play"].tap()
        XCTAssertTrue(app.buttons["mixing.pause"].waitForExistence(timeout: 3))
        let beforeBackground = progress.normalizedSliderPosition

        XCUIDevice.shared.press(.home)
        let backgrounded = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in app.state != .runningForeground }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [backgrounded], timeout: 5), .completed)
        // A deliberate background interval exposes a wall-clock jump when playback isn't paused on scene changes.
        let staysInBackground = XCTestExpectation(description: "Allow the app to remain backgrounded")
        staysInBackground.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [staysInBackground], timeout: 4), .completed)
        app.activate()

        XCTAssertTrue(
            app.buttons["mixing.play"].waitForExistence(timeout: 5),
            "Returning should leave the demonstration paused")
        XCTAssertFalse(app.buttons["mixing.pause"].exists)
        XCTAssertTrue(progress.waitForExistence(timeout: 3))
        // Allow transition overhead, but never the four seconds spent in the background (about a third of the film).
        XCTAssertLessThan(progress.normalizedSliderPosition - beforeBackground, 0.2)
        assertPaused(progress)
        app.buttons["mixing.play"].tap()
        assertAdvances(progress)
        attach(app, named: "动画回到前台后继续播放")
    }

    /// Moving from the preview into preparation closes the preview before presenting the follow-along cover.
    /// Only the current step may expose a player; a long text step may omit its scene.
    @MainActor func testPreviewHandsOffToFollowAlongAndStepPlayersStayScoped() {
        let app = launch(recipe: "negroni")
        openPreview(app)
        let follow = app.buttons["mixing.follow"]
        XCTAssertTrue(follow.waitForExistence(timeout: 5))
        follow.tap()
        XCTAssertTrue(app.buttons["follow-adjust"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["mixing.close"].exists)
        XCTAssertFalse(
            app.sliders["mixing.progress"].exists,
            "The full preview must be dismissed before following the recipe")

        let primary = app.buttons["follow.primary"]
        XCTAssertTrue(primary.waitForExistence(timeout: 3))
        primary.tap()
        assertStep(0, in: app)
        for _ in 0..<3 {
            primary.tap()
            // The three measured ingredients can occupy the available height; StepPage then keeps the text only.
            assertStep(1, in: app, filmRequired: false)
            primary.tap()
            assertStep(2, in: app)
            app.buttons["follow.previous"].tap()
            assertStep(1, in: app, filmRequired: false)
            app.buttons["follow.previous"].tap()
            assertStep(0, in: app)
        }
        attach(app, named: "跟调来回翻页后只保留当前动作控件")

        app.buttons["follow.close"].tap()
        // iOS confirmationDialog exposes the action and its nested SwiftUI label as matching buttons.
        let end = app.sheets.buttons.matching(identifier: "follow.end").firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: 5))
        end.tap()
        XCTAssertTrue(app.buttons["recipe.demonstration"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["follow.primary"].exists)
        XCTAssertFalse(app.buttons["mixing.pause"].exists)
        XCTAssertFalse(app.buttons["mixing.play"].exists)

        // Opening a fresh preview after exiting the step player still gives a single, working set of controls.
        openPreview(app)
        pausePreview(app)
        XCTAssertEqual(players(in: app).count, 1)
        app.sliders["mixing.progress"].adjust(toNormalizedSliderPosition: 0.2)
        app.buttons["mixing.play"].tap()
        assertAdvances(app.sliders["mixing.progress"])
    }

    @MainActor func testRecipeExposesFilmAndJournalWithoutHeroButton() {
        let app = launch(recipe: "cosmopolitan")
        XCTAssertTrue(app.buttons["recipe.demonstration"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["recipe.follow"].isHittable, "Following along is visible without scrolling")
        for id in ["recipe.log", "recipe.demonstration"] {
            for _ in 0..<5 where !app.buttons[id].isHittable { app.swipeUp() }
            XCTAssertTrue(app.buttons[id].isHittable, id)
        }
        attach(app, named: "配方首屏_大都会")
        XCTAssertFalse(app.buttons["recipe.hero-demonstration"].exists)
        app.buttons["recipe.demonstration"].tap()
        XCTAssertTrue(app.sliders["mixing.progress"].waitForExistence(timeout: 5))
        app.buttons["mixing.close"].tap()
        XCTAssertTrue(app.buttons["recipe.log"].waitForExistence(timeout: 5))
        app.buttons["recipe.log"].tap()
        XCTAssertTrue(app.buttons["log-edit-measures"].waitForExistence(timeout: 5))
        attach(app, named: "首屏记一杯仍然可用")
    }

    @MainActor func testFullFilmReturnsToPrepAndRunningStepTimer() {
        let app = launch(recipe: "negroni")
        XCTAssertTrue(app.buttons["recipe.follow"].waitForExistence(timeout: 10))
        app.buttons["recipe.follow"].tap()
        let prep = app.buttons["follow.prep-demonstration"]
        XCTAssertTrue(prep.waitForExistence(timeout: 5))
        XCTAssertTrue(prep.isHittable)
        attach(app, named: "备料页_完整演示入口")
        prep.tap()
        XCTAssertTrue(app.sliders["mixing.progress"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["mixing.follow"].exists, "Nested preview must not start a second guide")
        app.buttons["mixing.close"].tap()
        XCTAssertTrue(prep.waitForExistence(timeout: 5))
        app.buttons["follow.primary"].tap()
        assertStep(0, in: app)
        app.buttons["follow.primary"].tap()
        app.buttons["follow.primary"].tap()
        assertStep(2, in: app)
        let start = app.buttons["follow.timer.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let stop = app.buttons["follow.timer.stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 3))
        let originalTimerLabel = stop.label
        app.buttons["follow.demonstration"].tap()
        XCTAssertTrue(app.sliders["mixing.progress"].waitForExistence(timeout: 5))
        pausePreview(app)
        attach(app, named: "步骤中打开完整演示")
        app.buttons["mixing.close"].tap()
        assertStep(2, in: app)
        XCTAssertTrue(stop.waitForExistence(timeout: 3), "The timer must stay running through the sheet")
        XCTAssertNotEqual(stop.label, originalTimerLabel, "The real countdown continues during the demo")
        attach(app, named: "返回原步骤_计时继续")
        stop.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 3))
    }

    @MainActor func testFinishedFilmOffersReplayAndFollow() {
        let app = launch(recipe: "gin_rickey")
        openPreview(app)
        let slider = app.sliders["mixing.progress"]
        let playingFollow = app.buttons["mixing.follow"]
        XCTAssertTrue(playingFollow.isHittable)
        XCTAssertGreaterThan(playingFollow.frame.minY, slider.frame.maxY)
        let playingFollowFrame = playingFollow.frame
        attach(app, named: "金瑞奇播放中_居中酒名与底部跟调")
        let follow = app.buttons["mixing.finished-follow"]
        XCTAssertTrue(follow.waitForExistence(timeout: 35), "Natural completion should expose the next action")
        XCTAssertTrue(follow.isHittable)
        XCTAssertFalse(app.buttons["mixing.follow"].exists, "Only the bottom follow action remains at the end")
        let replay = app.buttons["mixing.replay"]
        XCTAssertTrue(replay.isHittable)
        XCTAssertGreaterThan(replay.frame.minY, slider.frame.maxY)
        XCTAssertLessThan(replay.frame.maxY, follow.frame.minY)
        XCTAssertEqual(follow.frame.minY, playingFollowFrame.minY, accuracy: 1)
        XCTAssertFalse(app.buttons["mixing.play"].exists, "No duplicate replay beside the progress slider")
        let progressFrame = slider.frame
        XCTAssertGreaterThanOrEqual(replay.frame.minY - app.staticTexts["动作示意"].frame.maxY, 12)
        attach(app, named: "金瑞奇播完_底部重播与跟调")
        replay.tap()
        XCTAssertTrue(app.buttons["mixing.pause"].waitForExistence(timeout: 3))
        // Freeze the short film before geometry queries, which can outlast playback on a busy host.
        pausePreview(app)
        XCTAssertFalse(follow.exists)
        XCTAssertTrue(app.buttons["mixing.follow"].isHittable, "Replaying keeps the bottom follow action available")
        XCTAssertFalse(replay.exists)
        XCTAssertLessThan(slider.normalizedSliderPosition, 0.5)
        XCTAssertEqual(slider.frame.minY, progressFrame.minY, accuracy: 1)
        XCTAssertEqual(slider.frame.minX, progressFrame.minX, accuracy: 1)
        // Slider drags stop short of the endpoint on iOS; play the final seconds to finish naturally.
        slider.adjust(toNormalizedSliderPosition: 0.9)
        app.buttons["mixing.play"].tap()
        XCTAssertTrue(follow.waitForExistence(timeout: 8))
        follow.tap()
        XCTAssertTrue(app.buttons["follow.prep-demonstration"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.sliders["mixing.progress"].exists)
    }

    @MainActor func testNestedFullFilmReplaysFromBottomAndReturnsToPrep() {
        let app = launch(recipe: "gin_rickey")
        XCTAssertTrue(app.buttons["recipe.follow"].waitForExistence(timeout: 10))
        app.buttons["recipe.follow"].tap()
        let prep = app.buttons["follow.prep-demonstration"]
        XCTAssertTrue(prep.waitForExistence(timeout: 5))
        prep.tap()
        let replay = app.buttons["mixing.replay"]
        XCTAssertTrue(replay.waitForExistence(timeout: 25))
        XCTAssertTrue(replay.isHittable)
        XCTAssertGreaterThan(replay.frame.minY, app.sliders["mixing.progress"].frame.maxY)
        XCTAssertFalse(app.buttons["mixing.follow"].exists)
        XCTAssertFalse(app.buttons["mixing.finished-follow"].exists)
        // The underlying guide's offscreen step players may remain in XCTest's hierarchy.
        // Only visible, hittable controls belong to the presented film.
        XCTAssertTrue(players(in: app).isEmpty)
        attach(app, named: "跟调内完整演示_底部重播")
        replay.tap()
        XCTAssertTrue(app.buttons["mixing.pause"].waitForExistence(timeout: 3))
        XCTAssertLessThan(app.sliders["mixing.progress"].normalizedSliderPosition, 0.5)
        app.buttons["mixing.close"].tap()
        XCTAssertTrue(prep.waitForExistence(timeout: 5))
    }

    @MainActor func testEntryLayoutInLongLanguagesAndLargeText() {
        for (language, large) in [("de", false), ("ar", false), ("zh-Hans", true)] {
            let app = launch(recipe: "long_island_iced_tea", language: language, largeText: large)
            let watch = app.buttons["recipe.demonstration"]
            XCTAssertTrue(watch.waitForExistence(timeout: 10))
            attach(app, named: "配方入口_" + language + (large ? "_大字号" : ""))
            for _ in 0..<8 where !watch.isHittable { app.swipeUp() }
            XCTAssertTrue(watch.isHittable)
            watch.tap()
            XCTAssertTrue(app.sliders["mixing.progress"].waitForExistence(timeout: 5))
            attach(app, named: "完整演示_" + language + (large ? "_大字号" : ""))
            app.buttons["mixing.follow"].tap()
            XCTAssertTrue(app.buttons["follow.prep-demonstration"].waitForExistence(timeout: 8))
            app.buttons["follow.primary"].tap()
            let full = app.buttons["follow.demonstration"]
            XCTAssertTrue(full.waitForExistence(timeout: 5))
            XCTAssertTrue(full.isHittable)
            XCTAssertLessThan(full.frame.height, large ? 130 : 80, "The full-demo label must not collapse into a vertical column")
            attach(app, named: "跟调入口_" + language + (large ? "_大字号" : ""))
            full.tap()
            XCTAssertTrue(app.sliders["mixing.progress"].waitForExistence(timeout: 5))
        }
    }

    @MainActor private func launch(recipe: String, language: String = "zh-Hans", largeText: Bool = false, referenceIngredients: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-testing", "-seed-cabinet", "-skip-onboarding",
            "-route", "xiaojiudan://recipe/" + recipe, "-app-language", language,
        ]
        if referenceIngredients { app.launchArguments.removeAll { $0 == "-seed-cabinet" } }
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        return app
    }

    @MainActor private func openPreview(_ app: XCUIApplication) {
        let demonstration = app.buttons["recipe.demonstration"]
        XCTAssertTrue(demonstration.waitForExistence(timeout: 10))
        for _ in 0..<5 where !demonstration.isHittable { app.swipeUp() }
        XCTAssertTrue(demonstration.isHittable, "The full film opens from the heading of the steps")
        demonstration.tap()
        XCTAssertTrue(app.sliders["mixing.progress"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["mixing.close"].exists)
        let title = app.staticTexts["mixing.title"]
        XCTAssertTrue(title.isHittable)
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertEqual(title.frame.midY, app.buttons["mixing.close"].frame.midY, accuracy: 3)
    }

    @MainActor private func pausePreview(_ app: XCUIApplication) {
        let pause = app.buttons["mixing.pause"]
        if pause.waitForExistence(timeout: 2) { pause.tap() }
        XCTAssertTrue(app.buttons["mixing.play"].waitForExistence(timeout: 3))
    }

    @MainActor private func checkPreview(recipe: String) {
        let app = launch(recipe: recipe)
        openPreview(app)
        pausePreview(app)
        let progress = app.sliders["mixing.progress"]
        progress.adjust(toNormalizedSliderPosition: 0.2)
        assertPaused(progress)

        app.buttons["mixing.play"].tap()
        XCTAssertTrue(app.buttons["mixing.pause"].waitForExistence(timeout: 3))
        assertAdvances(progress)
        app.buttons["mixing.pause"].tap()
        XCTAssertTrue(app.buttons["mixing.play"].waitForExistence(timeout: 3))
        assertPaused(progress)

        // Scrubbing is independent of playback and can move in either direction without restarting the film.
        // XCTest synthesizes a drag, whose final pixel can vary; verify movement and pause state, not exact seek precision.
        let beforeForwardSeek = progress.normalizedSliderPosition
        progress.adjust(toNormalizedSliderPosition: 0.65)
        XCTAssertGreaterThan(progress.normalizedSliderPosition, beforeForwardSeek + 0.1)
        assertPaused(progress)
        let afterForwardSeek = progress.normalizedSliderPosition
        progress.adjust(toNormalizedSliderPosition: 0.2)
        XCTAssertLessThan(progress.normalizedSliderPosition, afterForwardSeek - 0.15)
        assertPaused(progress)
        let stages = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'mixing.stage.'"))
        XCTAssertEqual(stages.count, 4)
        for stage in stages.allElementsBoundByIndex {
            XCTAssertTrue(stage.isHittable, "Normal text sizes should show every stage without scrolling")
        }
        XCTAssertLessThan(
            progress.frame.maxY, app.frame.maxY - 20, "Playback controls must remain on screen")

        // A stage is a seek inside one continuous film and must preserve the current playback state.
        app.buttons["mixing.stage.2"].tap()
        XCTAssertTrue(app.buttons["mixing.stage.2"].isSelected)
        assertPaused(progress)
        let laterStage = progress.normalizedSliderPosition
        app.buttons["mixing.stage.1"].tap()
        XCTAssertTrue(app.buttons["mixing.stage.1"].isSelected)
        XCTAssertLessThan(progress.normalizedSliderPosition, laterStage)
        assertPaused(progress)
        app.buttons["mixing.play"].tap()
        assertAdvances(progress)
        app.buttons["mixing.stage.0"].tap()
        XCTAssertTrue(
            app.buttons["mixing.pause"].exists, "Selecting a stage while playing must keep playing")
        assertAdvances(progress)
        pausePreview(app)
        XCTAssertEqual(players(in: app).count, 1)
        attach(app, named: recipe + "_演示暂停及进度控制")

        app.buttons["mixing.close"].tap()
        XCTAssertTrue(app.sliders["mixing.progress"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["recipe.demonstration"].exists)
    }

    @MainActor private func assertStep(
        _ index: Int, in app: XCUIApplication, filmRequired: Bool = true
    ) {
        let step = app.descendants(matching: .any)["follow.step.\(index)"].firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 5))
        let film = app.descendants(matching: .any)["mixing.step.\(index)"].firstMatch
        if filmRequired { XCTAssertTrue(film.waitForExistence(timeout: 5)) }
        if film.exists {
            XCTAssertTrue(film.isHittable)
            XCTAssertEqual(
                players(in: app).count, 1, "Offscreen steps must not expose their animation controls")
        } else {
            XCTAssertEqual(
                players(in: app).count, 0, "Text-only steps must not retain another step's controls")
        }
        XCTAssertFalse(
            app.sliders["mixing.progress"].exists, "Step excerpts do not retain the full-preview slider")
    }

    @MainActor private func players(in app: XCUIApplication) -> [XCUIElement] {
        app.buttons.matching(
            NSPredicate(format: "identifier == 'mixing.play' OR identifier == 'mixing.pause'")
        )
        .allElementsBoundByIndex.filter(\.isHittable)
    }

    @MainActor private func assertAdvances(_ progress: XCUIElement) {
        let start = progress.normalizedSliderPosition
        let moved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "normalizedSliderPosition > %f", Double(start + 0.025)),
            object: progress)
        XCTAssertEqual(
            XCTWaiter.wait(for: [moved], timeout: 3), .completed, "Playing should advance the film")
    }

    @MainActor private func assertPaused(_ progress: XCUIElement) {
        let stopped = progress.normalizedSliderPosition
        let moves = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "normalizedSliderPosition > %f", Double(stopped + 0.01)),
            object: progress)
        moves.isInverted = true
        XCTAssertEqual(
            XCTWaiter.wait(for: [moves], timeout: 1.2), .completed,
            "Paused frames must not keep advancing")
    }

    @MainActor private func attach(_ app: XCUIApplication, named name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
