import Catalog
import Engine
import Foundation
import Testing
@testable import Xiaojiudan

@MainActor struct CoastSessionTests {
    private let catalog = Catalog.shared

    private func session(_ run: (CoastSession, UserDefaults) throws -> Void) throws {
        let name = "test-coast-" + UUID().uuidString
        let storage = try #require(UserDefaults(suiteName: name))
        defer { storage.removePersistentDomain(forName: name) }
        storage.set(false, forKey: "mixingSoundEnabled")
        let game = CoastSession(catalog: catalog, owned: [], defaults: storage)
        defer { game.leave() }
        try run(game, storage)
    }

    @Test func writingDoesNotReplaceTheUnfinishedCounter() throws {
        try session { game, storage in
            game.freestyle()
            game.tap(.drink("lemon_juice"))
            let original = try #require(storage.data(forKey: CoastSession.saveKey))
            let editor = CoastSession(catalog: catalog, owned: [], writing: true, defaults: storage)
            #expect(editor.isFree && editor.cup.volume == 0)
            let empty = editor.cup
            #expect(!editor.recipeDraft(in: catalog).hasUserInput(initialGlass: empty.glass, initialIce: empty.ice))
            editor.receive(.pour("gin", 30))
            editor.settle()
            let recipe = try #require(editor.personalRecipe(id: "personal_draft", name: "Proof", in: catalog))
            #expect(recipe.items.first?.ingredient == "gin")
            #expect(recipe.items.first?.amount.millilitres == 30)
            editor.undo()
            #expect(editor.cup.volume == 0)
            editor.receive(.leaves(6))
            editor.settle()
            let page = editor.recipeDraft(in: catalog)
            #expect(page.hasUserInput(initialGlass: empty.glass, initialIce: empty.ice))
            #expect(page.items.first?.ingredient == "mint")
            #expect(page.items.first?.unit == .leaf)
            #expect(page.items.first?.amount == "6")
            editor.leave()
            #expect(storage.data(forKey: CoastSession.saveKey) == original)
        }
    }

    @Test func lessonsKeepTheDrinkAndItsHistorySeparateFromFreeMixing() throws {
        try session { game, storage in
            game.freestyle()
            game.tap(.drink("lemon_juice"))
            let original = game.cup
            let recipe = try #require(catalog.recipe("negroni"))
            game.startLesson(recipe)
            #expect(game.usesPaper && game.cup.volume == 0 && !game.cup.hasIce)
            #expect(game.goalSteps.count == 6 && game.hint?.key == "ice")
            game.receive(.ice(game.goalIce))
            game.receive(.pour("gin", 10))
            let partial = game.cup
            game.setGuidance(false)
            #expect(game.cup == partial && game.practice == nil)
            game.tap(.drink("campari"))
            game.undo()
            #expect(game.cup == partial && game.practice == nil)
            let restored = CoastSession(catalog: catalog, owned: [], defaults: storage)
            #expect(restored.cup == partial && restored.practice == nil)
            restored.setGuidance(true)
            #expect(restored.cup == partial && restored.portion(for: "gin") == 20)
            try finish(restored)
            #expect(restored.completedPractice && restored.cup.volume == 90)
            restored.freestyle()
            #expect(restored.cup == original)
            restored.leave()
        }
    }

    @Test func eachLessonStartsEmptyAndCanBeFinishedUsingOnlyItsHints() throws {
        try session { game, _ in
            for id in ["negroni", "gin_tonic", "tequila_sunrise"] {
                game.startLesson(try #require(catalog.recipe(id)))
                #expect(game.cup.volume == 0 && game.hint?.key == "ice")
                try finish(game)
                #expect(game.completedPractice)
            }
        }
    }

    @Test func thePaintBoxKeepsItsOrderAndTheArtworkFollowsOnlyTheMatchedEdition() throws {
        try session { game, storage in
            game.freestyle()
            #expect(game.cup.glass == .rocks)
            let first = Array(game.shelfPage(slots: 10).visible)
            #expect(first.contains(.drink("gin")) && first.contains(.drink("campari")))
            #expect(first.contains(.drink("sweet_vermouth")))
            #expect(Set(game.palette.pans).count == game.palette.pans.count)
            for id: IngredientID in ["gin", "campari", "sweet_vermouth"] {
                game.tap(.drink(id))
                #expect(game.referencePlate == nil)
                game.settle()
                #expect(Array(game.shelfPage(slots: 10).visible) == first)
            }
            #expect(game.referencePlate == "negroni")
            #expect(game.previewsOriginal)
            #expect(!game.cup.hasIce && game.cup.garnishes.isEmpty)
            game.tap(.garnish(.orangeSlice))
            game.settle()
            #expect(game.referencePlate == "negroni")
            game.tap(.garnish(.mint))
            game.settle()
            #expect(game.referencePlate == nil)
            game.undo()
            #expect(game.referencePlate == "negroni")
            game.receive(.glass(.highball))
            game.settle()
            #expect(game.referencePlate == nil)
            let next = CoastSession(catalog: catalog, owned: [], defaults: storage)
            defer { next.leave() }
            #expect(next.cup == game.cup && next.cup.glass == .highball)
        }
    }

    @Test func aDeliberateTapFinishesOnePortionButACancelledPressAddsNothing() throws {
        try session { game, _ in
            game.freestyle()
            let before = game.cup
            let first = try #require(game.hold("gin"))
            game.cancelGesture(first)
            #expect(game.cup == before)
            let aim = game.portion(for: "gin")
            let second = try #require(game.hold("gin"))
            let motion = try #require(game.movie)
            game.release(second, at: motion.start + CoastFlow.approach / 2)
            game.settle()
            #expect(game.cup.amount("gin") == aim)
            game.undo()
            #expect(game.cup == before)
        }
    }

    @Test func holdingAPanGrowsTheLayerAndReleaseStopsThePour() throws {
        try session { game, _ in
            game.freestyle()
            game.tap(.drink("orange_juice"))
            game.settle()
            let start = game.cup
            let hand = try #require(game.hold("grenadine"))
            let movie = try #require(game.movie)
            let first = movie.frame(at: movie.start + CoastFlow.approach + 0.06, catalog: catalog)
            let later = movie.frame(at: movie.start + CoastFlow.approach + 0.75, catalog: catalog)
            #expect(first.lowerColor != nil && first.lowerFraction > 0)
            #expect(later.fill > first.fill && later.lowerFraction > first.lowerFraction)
            #expect(game.cup == start)
            game.release(hand, at: movie.start + CoastFlow.approach + 0.06)
            let released = try #require(game.movie)
            let captured = game.cup.amount("grenadine")
            #expect(captured == 1 && game.cup.layer == "grenadine")
            #expect(released.amount(at: released.duration) == captured)
            #expect(released.amount(at: released.duration + 15) == captured)
            game.settle()
            game.receive(.mix(.stir))
            #expect(CoastPigment(game.cup, catalog: catalog).lower == nil)
            game.undo()
            #expect(game.cup.layer == "grenadine")
            game.undo()
            #expect(game.cup == start)
        }
    }

    @Test func aSecondAttemptStartsWithTheTitleOfThisGlassOnly() throws {
        try session { game, _ in
            game.freestyle()
            game.tap(.drink("lemon_juice"))
            game.tap(.drink("soda_water"))
            game.tap(.garnish(.mint))
            game.settle()
            game.serve()
            game.present(.save)
            game.editTitle("Blue Hour")
            game.keepTitle(game.enteredTitle)
            game.sheet = nil
            game.resume()
            game.tap(.garnish(.mint))
            game.tap(.garnish(.mint))
            game.settle()
            game.serve()
            game.present(.save)
            #expect(game.enteredTitle == "Blue Hour")
            game.sheet = nil
            game.goOn()
            game.tap(.drink("gin"))
            game.settle()
            game.serve()
            game.present(.save)
            #expect(game.enteredTitle.isEmpty)
        }
    }

    @Test func interruptedSaveRemembersOnlyTheEditorsTitleForThisDraft() throws {
        try session { game, storage in
            game.freestyle()
            game.tap(.drink("pea_tea"))
            game.keepTitle("  Blue Hour  ")
            game.tap(.drink("lemon_juice"))
            game.settle()
            #expect(game.linkedRecipe == nil && game.draft.pendingTitle == "Blue Hour")
            #expect(game.title != "Blue Hour")
            game.changeMode()
            #expect(game.draft.pendingTitle == nil)
            let next = CoastSession(catalog: catalog, owned: [], defaults: storage)
            defer { next.leave() }
            next.freestyle()
            #expect(next.draft.pendingTitle == "Blue Hour")
            next.receive(.empty)
            #expect(next.draft.pendingTitle == nil)
            next.undo()
            #expect(next.draft.pendingTitle == "Blue Hour")
            next.keepTitle(String(repeating: "青", count: 75))
            #expect(next.draft.pendingTitle?.count == 60)
            next.keepTitle(" ")
            #expect(next.draft.pendingTitle == nil)
            next.keepTitle("Blue Hour")
            let recipe = try #require(next.personalRecipe(id: "personal_blue", name: "Blue Hour", in: catalog))
            next.didSave(recipe)
            #expect(next.title == "Blue Hour" && next.draft.pendingTitle == nil)
            next.goOn()
            #expect(next.draft.pendingTitle == nil && next.draft.name.isEmpty)
        }
    }

    @Test func anUnexpectedAdditionCanBeRemovedWithoutStartingAgain() throws {
        try session { game, _ in
            let first = game.shelfPage(slots: 5)
            #expect(first.visible.first?.id == "lemon_juice")
            game.changeShelfPage(-1, count: first.pages)
            let last = game.shelfPage(slots: 5)
            #expect(last.visible.count == 5 && last.visible.last?.id == "simple_syrup")
            game.tap(.drink("gin"))
            #expect(game.service?.correction == .extra)
            #expect(game.recovery?.name == catalog["gin"]?.name)
            let extra = game.cup
            game.receive(try #require(game.recovery?.move))
            #expect(game.cup.amount("gin") == 0 && game.cup.amount("pea_tea") == 90)
            #expect(game.hint?.key == "lemon_juice")
            #expect(game.shelfPage(slots: 5).page == 0)
            game.undo()
            #expect(game.cup == extra)
            let original = try #require(catalog.recipe("negroni"))
            game.practice(original)
            game.receive(.leaves(3))
            #expect(game.recovery?.move == .leaves(0))
            game.receive(.leaves(0))
            game.tap(.sugarCube)
            #expect(game.recovery?.move == .sugar(nil))
        }
    }

    @Test func fastTapAndUndoOwnTheirGlass() throws {
        try session { game, storage in
            #expect(game.order?.id == "violet")
            game.tap(.drink("lemon_juice"))
            game.tap(.drink("soda_water"))
            game.tap(.garnish(.mint))
            #expect(game.cup.volume == 165 && game.ready)
            game.undo()
            #expect(game.cup.volume == 165 && game.cup.garnishes.isEmpty)
            game.changeMode()
            game.tap(.drink("gin"))
            game.changeMode()
            #expect(game.cup.volume == 165 && game.visiting)
            game.tap(.garnish(.mint))
            game.settle()
            game.serve()
            #expect(game.award == .served)
            game.leave()
            let fresh = CoastSession(catalog: catalog, owned: [], defaults: storage)
            #expect(fresh.order?.id == "dawn")
            #expect(fresh.collection.servedCount == 1)
            fresh.changeMode()
            #expect(fresh.cup.amount("gin") == 30)
            fresh.leave()
        }
    }

    @Test func threeWishesStillNeedEnoughLiquidAndTheCupStaysEditable() throws {
        try session { game, _ in
            game.read(try #require(CoastLetter.all.first { $0.id == "encore" }))
            game.receive(.pour("espresso", 30))
            game.receive(.mix(.shake))
            game.receive(.garnish(.coffeeBeans))
            game.settle()
            #expect(game.matched?.met.count == 3 && !game.ready)
            game.serve()
            #expect(!game.served && game.notice == game.letterShortfall && game.letterShortfall != nil)
            #expect(game.cup.volume == 30 && game.cup.garnishes == [.coffeeBeans])
            game.receive(.pour("cream", 15))
            game.settle()
            game.serve()
            #expect(game.served && game.ready && game.fulfilled.contains("encore"))
        }
    }

    @Test func aWrongGlassCanBeRecoveredOrUndoneInOneMove() throws {
        try session { game, _ in
            let order = try #require(game.order)
            game.receive(.pour("lemon_juice", 23))
            let original = game.cup
            game.receive(.glass(.martini))
            let wrong = game.cup
            #expect(wrong.ice == .none && game.service?.correction == .glass)
            #expect(game.targetGlass == .highball && game.targetIce == .cubes)
            game.receive(.glass(.highball))
            #expect(game.cup == original && game.service?.correction == .reduce("lemon_juice"))
            game.undo()
            #expect(game.cup == wrong)
            game.choose(order, blind: true)
            game.receive(.glass(.martini))
            #expect(game.targetGlass == nil && game.targetIce == nil)
            game.choose(try #require(CoastOrder.all.first { $0.id == "gin_tonic" }))
            game.receive(.glass(.coupe))
            game.receive(.glass(.highball))
            #expect(game.cup.ice == .none && game.hint?.key == "ice")
        }
    }

    @Test func unfinishedLettersAndGuestDrinksSurviveSwitchingAndClosing() throws {
        try session { game, storage in
            let violet = try #require(game.order)
            let other = try #require(CoastOrder.all.last)
            let musician = try #require(CoastLetter.all.first { $0.id == "encore" })
            let flower = try #require(CoastLetter.all.first)
            game.tap(.drink("lemon_juice"))
            let purple = game.cup
            game.choose(violet, blind: true, restart: false)
            #expect(game.cup != purple && game.draft.blind)
            game.tap(.drink("gin"))
            game.choose(other, restart: false)
            game.read(musician)
            game.receive(.pour("espresso", 30))
            game.receive(.mix(.shake))
            game.receive(.garnish(.coffeeBeans))
            game.receive(.pour("cream", 20))
            let coffee = game.cup
            #expect(game.ready && game.inProgress(musician))
            game.read(flower)
            #expect(game.cup.volume == 0 && !game.canUndo)
            game.tap(.drink("pea_tea"))
            game.leave()
            let next = CoastSession(catalog: catalog, owned: [], defaults: storage)
            defer { next.leave() }
            next.read(musician)
            #expect(next.cup == coffee && next.ready && !next.canUndo)
            next.serve()
            next.read(flower)
            #expect(next.cup.volume > 0 && !next.inProgress(musician))
            next.read(musician)
            #expect(next.cup.volume == 0 && next.fulfilled.contains(musician.id))
            next.choose(violet, restart: false)
            #expect(next.cup == purple && !next.canUndo && !next.draft.blind)
            next.choose(violet, blind: true, restart: false)
            #expect(next.cup.amount("gin") == 30 && next.draft.blind)
            next.choose(violet)
            #expect(next.cup == CoastCup(order: violet))
        }
    }

    @Test func recentlyStartedTrialsResumeWithoutCreditingUnfinishedDrinks() throws {
        try session { game, storage in
            let mojito = try #require(catalog.recipe("mojito"))
            game.practice(mojito)
            game.tap(.leaves)
            game.receive(.muddle)
            game.leave()
            let next = CoastSession(catalog: catalog, owned: [], recipe: mojito, defaults: storage)
            defer { next.leave() }
            #expect(next.cup.mint?.pressed == true)
            next.practice(try #require(catalog.recipe("gin_tonic")))
            next.receive(.ice(.cubes))
            next.practice(mojito)
            #expect(next.cup.mint?.pressed == true && !next.canUndo && next.book.marks.isEmpty)
            try finish(next)
            next.practice(mojito)
            #expect(next.cup.mint == nil && next.book.marks.count == 1)
        }
    }

    @Test func clearingEvenTheFirstMoveAfterRelaunchCanBeUndone() throws {
        try session { game, storage in
            game.choose(try #require(CoastOrder.all.first { $0.id == "negroni" }))
            game.receive(.ice(.bigCube))
            game.tap(.drink("gin"))
            game.tap(.drink("campari"))
            game.leave()
            let next = CoastSession(catalog: catalog, owned: [], defaults: storage)
            defer { next.leave() }
            #expect(next.cup.volume == 60 && !next.canUndo)
            next.receive(.empty)
            #expect(next.cup.volume == 0 && next.canUndo)
            next.undo()
            #expect(next.cup == game.cup && next.service?.completed == 3)
        }
    }

    @Test func switchingToFreestylePreservesTheDrinkButReplayResetsIt() throws {
        try session { game, _ in
            let order = try #require(game.order)
            try finish(game)
            let purple = game.cup
            game.changeMode()
            game.tap(.drink("gin"))
            game.changeMode()
            #expect(game.cup == purple && game.ready)
            game.choose(order, restart: false)
            #expect(game.cup == CoastCup(order: order) && !game.ready)
        }
    }

    @Test func draggingIceAddsACubeAndOnlyATapRemovesIt() throws {
        try session { game, _ in
            game.freestyle()
            game.reduced = true
            let start = game.cup
            let shelf = CGPoint(x: 32, y: 676)
            game.reach.glassFrame = CGRect(x: -14, y: 138, width: 420, height: 520)
            game.pickUp(.ice, at: shelf)
            let rim = try #require(game.reach.target?.rim)
            let inside = CGPoint(x: rim.midX, y: rim.midY)
            game.drop(.ice, at: shelf)
            #expect(game.cup == start && !game.canUndo)
            for _ in 0..<2 {
                game.pickUp(.ice, at: shelf)
                game.drop(.ice, at: inside)
                #expect(game.cup.ice == .bigCube && game.reach.item == nil)
            }
            game.tap(.ice)
            #expect(game.cup == start)
            game.undo()
            #expect(game.cup.ice == .bigCube)
            game.undo()
            #expect(game.cup == start && !game.canUndo)
        }
    }

    @Test func missedDropsAreFreeAndMovingMintIsUndoable() throws {
        try session { game, storage in
            game.reduced = true
            let shelf = CGPoint(x: 192, y: 690)
            let item = CoastPalette.Item.garnish(.mint)
            let bounds = CGRect(x: -14, y: 138, width: 420, height: 520)
            let rim = AtelierFrame.rim(for: game.cup.glass, in: bounds)
            game.reach.glassFrame = bounds
            let start = game.cup
            game.pickUp(item, at: shelf)
            game.drop(item, at: CGPoint(x: 8, y: rim.midY))
            #expect(game.cup == start && !game.canUndo && game.reach.item == nil)
            game.pickUp(item, at: shelf)
            let left = CGPoint(x: rim.minX, y: rim.midY)
            game.reach.move(item, to: left)
            #expect(game.reach.preview?.garnishSides?["mint"] == -1)
            #expect(game.cup == start && game.hold("soda_water") == nil)
            game.drop(item, at: left)
            #expect(game.cup.garnishSides?["mint"] == -1 && game.draft.byHand)
            game.pickUp(item, at: shelf)
            game.drop(item, at: CGPoint(x: rim.maxX, y: rim.midY))
            #expect(game.cup.garnishes == [.mint] && game.cup.garnishSides?["mint"] == 1)
            game.undo()
            #expect(game.cup.garnishSides?["mint"] == -1)
            let fresh = CoastSession(catalog: catalog, owned: [], defaults: storage)
            #expect(fresh.cup.garnishSides?["mint"] == -1)
            game.pickUp(item, at: shelf)
            game.settle()
            game.drop(item, at: CGPoint(x: rim.maxX, y: rim.midY))
            #expect(game.cup.garnishSides?["mint"] == -1)
            game.tap(item)
            #expect(game.cup == start)
        }
    }

    @Test func shakeFollowsTheGripAndCommitsOnlyOnceOnRelease() throws {
        try session { game, _ in
            game.changeMode()
            game.receive(.pour("espresso", 40))
            game.settle()
            let before = game.cup
            game.shake(x: 0.9, y: 0)
            #expect(game.movie?.phase == .shaking)
            #expect(game.cup == before)
            game.cancelGesture()
            #expect(game.movie == nil && game.cup == before)
            game.shake(x: 0.86, y: 0)
            game.shake(x: -0.75, y: 0.14)
            #expect(game.shookByHand)
            let held = try #require(game.movie)
            #expect(!game.needsCrownSpace && held.shakeTransfer.isInfinite)
            game.finishShake()
            let decant = try #require(game.movie)
            #expect(decant.id == held.id && decant.duration.isFinite)
            #expect(game.cup.technique == .shake && game.draft.byHand)
            game.finishShake()
            game.undo()
            #expect(game.cup == before && !game.draft.byHand)
            game.receive(.pour("soda_water", 30))
            game.settle()
            game.shake(x: 1, y: 0)
            #expect(game.movie == nil && game.notice == CoastCup.Issue.bubbles.message)
        }
    }

    @Test func discoveriesBelongToFreestyleAndDoNotManufactureStamps() throws {
        try session { game, storage in
            game.changeMode()
            game.tap(.drink("gin"))
            game.tap(.drink("campari"))
            game.settle()
            let clue = try #require(game.discovery?.addition)
            #expect(clue.id == "sweet_vermouth" && clue.ml == 30)
            game.accept(clue)
            game.accept(clue)
            game.settle()
            #expect(game.cup.volume == 90 && game.discovery?.recipe.id == "negroni")
            #expect(game.discovery?.sameRatio == true && game.linkedRecipe == nil)
            game.serve()
            #expect(game.book.marks.isEmpty)
            game.resume()
            // The ice and garnish that serving put in come off first, on their own.
            #expect(game.cup.hasIce)
            game.undo()
            #expect(!game.cup.hasIce && game.cup.garnishes.isEmpty && game.cup.volume == 90)
            game.undo()
            #expect(game.discovery?.addition == clue)
            let fresh = CoastSession(catalog: catalog, owned: [], defaults: storage)
            #expect(fresh.discovery?.addition == clue)
            game.changeMode()
            game.accept(clue)
            #expect(game.discovery == nil && game.cup.amount("sweet_vermouth") == 0)
        }
    }

    @Test func aSecondFingerCannotStealThePour() throws {
        try session { game, _ in
            let first = try #require(game.hold("lemon_juice"))
            #expect(game.hold("gin") == nil)
            game.release(UUID())
            game.aim(0.9, owner: UUID())
            #expect(game.movie?.x == 0)
            #expect(game.movie?.phase == .holding)
            game.release(first)
            #expect(game.cup.amount("gin") == 0)
            #expect(game.cup.amount("lemon_juice") > 0)
            game.undo()
            #expect(game.cup.volume == 90)
        }
    }

    @Test func counterReturnsToTheSameStackAndHandsOffToRecipes() {
        let router = Router()
        router.show(.menu, at: .colours)
        router.openBar()
        #expect(router.tab == .menu && router.barTarget != nil)
        #expect(router.isPresentingChildFlow)
        router.barTarget = nil
        router.coverDismissed()
        #expect(!router.isPresentingChildFlow && router.paths[.menu] == [.colours])
        router.openBar()
        router.visitRecipeFromBar("mojito")
        router.coverDismissed()
        #expect(router.tab == .menu && !router.isPresentingChildFlow)
        #expect(router.detailTarget?.route == .recipe("mojito"))
    }

    @Test func modeSwitchDoesNotSpillOrConfuseACover() {
        let router = Router()
        router.selectTab(.drinkMenus)
        router.selectTab(.counter)
        #expect(router.tab == .drinkMenus)
        #expect(router.barTarget != nil)
        router.visitRecipeFromBar("personal_example")
        #expect(router.detailTarget == nil)
        router.coverDismissed()
        #expect(router.detailTarget?.route == .recipe("personal_example"))
    }

    @Test func invalidPersistedDraftCannotCrashOrInheritADanglingIngredient() throws {
        try session { game, store in
            game.changeMode()
            game.tap(.drink("gin"))
            let data = try #require(store.data(forKey: CoastSession.saveKey))
            let invalid = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"gin\"", with: "\"custom_deleted\"")
            store.set(Data(invalid.utf8), forKey: CoastSession.saveKey)
            let next = CoastSession(catalog: catalog, owned: [], defaults: store)
            #expect(next.cup.volume == 0)
            next.leave()
        }
    }
}

extension CoastSessionTests {
    @Test func letterAndOrderRemainSeparateAfterTheWholeSet() throws {
        try session { game, store in
            game.reduced = true
            for order in CoastOrder.all {
                game.choose(order)
                try finish(game)
                #expect(game.award.contains(.served))
                #expect(game.finishedSet == (order == CoastOrder.all.last))
            }
            #expect(game.collection.servedCount == CoastOrder.all.count)
            game.read(try #require(CoastLetter.all.first))
            game.tap(.drink("pea_tea"))
            game.tap(.drink("tonic_water"))
            game.settle()
            game.serve()
            #expect(game.fulfilled == ["petals"] && !game.finishedSet)
            game.leave()
            let reopened = CoastSession(catalog: catalog, owned: [], defaults: store)
            #expect(reopened.collection.servedCount == 12)
            #expect(reopened.fulfilled == ["petals"])
            #expect(reopened.letter?.id == "horizon")
            reopened.leave()
        }
    }

    @Test func aPostcardRestoresOnlyTheLatestSuccessfulVersionOfItsOwnCup() throws {
        try session { game, defaults in
            let first = try #require(CoastLetter.all.first)
            game.read(first)
            #expect(game.reply(to: first) == nil)
            game.tap(.drink("pea_tea"))
            game.tap(.drink("soda_water"))
            game.place(.mint, side: -1)
            game.settle()
            let original = game.cup
            game.serve()
            #expect(game.reply(to: first) == original)
            #expect(game.book.replies[first.id] == original)
            game.nextLetter()
            let other = try #require(game.letter)
            #expect(game.reply(to: other) == nil)
            #expect(game.book.nextLetter == other)
            game.read(first, restart: true)
            game.tap(.drink("orange_juice"))
            game.settle()
            game.serve()
            #expect(!game.ready && game.reply(to: first) == original)
            game.leave()
            let fresh = CoastSession(catalog: catalog, owned: [], defaults: defaults)
            defer { fresh.leave() }
            let house = CoastPassport(defaults: defaults)
            house.readLetters(in: catalog)
            #expect(house.nextLetter == other && house.replies == [first.id: original])
            house.clear()
            #expect(house.replies.isEmpty && house.nextLetter == first)
            #expect(fresh.reply(to: first)?.garnishSides == ["mint": -1])
            fresh.read(first, restart: true)
            fresh.tap(.drink("jasmine_tea"))
            fresh.tap(.drink("tonic_water"))
            fresh.settle()
            fresh.serve()
            #expect(fresh.reply(to: first) == fresh.cup && fresh.cup != original)
            #expect(fresh.fulfilled == ["petals"])
        }
    }

    @Test func invalidOrUnfinishedCupsCannotEnterThePrivateBook() throws {
        try session { game, defaults in
            let first = try #require(CoastLetter.all.first)
            var invalid = CoastSession.Journal()
            _ = invalid.answer(first, with: CoastCup())
            defaults.set(try JSONEncoder().encode(invalid), forKey: CoastSession.saveKey)
            game.book.readLetters(in: catalog)
            #expect(game.book.replies.isEmpty && game.book.nextLetter == first)
            defaults.set(Data(repeating: 0, count: CoastSession.Journal.byteLimit + 1), forKey: CoastSession.saveKey)
            game.book.readLetters(in: catalog)
            #expect(game.book.replies.isEmpty)
        }
    }

    @Test func guideNeverRecommendsStirringAWantedLayerOrRemovingIceFromAnEmptyMartiniGlass() throws {
        try session { game, _ in
            let sunrise = try #require(catalog.recipe("tequila_sunrise"))
            game.practice(sunrise)
            game.receive(.ice(.cubes))
            game.tap(.drink("tequila"))
            game.tap(.drink("orange_juice"))
            game.tap(.drink("grenadine"))
            #expect(game.hint == nil && game.recovery?.move == .measure("grenadine", 0))
            let original = game.cup
            game.receive(try #require(game.recovery?.move))
            #expect(game.hint?.key == "stir")
            game.undo()
            #expect(game.cup == original)
            game.receive(try #require(game.recovery?.move))
            try finish(game)
            #expect(game.cup.layerNote != nil && game.ready)
            game.freestyle()
            game.receive(.glass(.martini))
            game.receive(.pour("pea_tea", game.cup.capacity))
            game.tap(.drink("soda_water"))
            #expect(game.offerLargerGlass)
            #expect(game.notice == CoastOrder.tr("这只杯子装不下了"))
        }
    }

    @Test func anActualPracticeStampsTheBookButAReadyMadeGlassDoesNot() throws {
        try session { game, store in
            let mojito = try #require(catalog.recipe("mojito"))
            game.tap(.drink("lemon_juice"))
            game.practice(mojito)
            game.togglePractice()
            game.settle()
            game.serve()
            #expect(game.linkedRecipe == mojito.id)
            #expect(!game.completedPractice && game.book.seen.isEmpty)
            game.resume()
            game.togglePractice()
            #expect(game.cup.volume == 0 && game.hint?.key == "mintLeaves")
            game.tap(.leaves)
            game.pressMint(depth: 0.45)
            game.liftMuddler()
            #expect(game.cup.mint?.pressed == false && game.cup.volume == 0)
            game.pressMint(depth: 1)
            game.liftMuddler()
            #expect(game.cup.mint?.pressed == true && game.draft.byHand)
            try finish(game)
            #expect(game.linkedRecipe == mojito.id)
            #expect(game.newMark && game.completedPractice)
            #expect(game.book.seen == ["mojito"] && game.book.marks.first?.byHand == true)
            #expect(game.collection.servedCount == 0)
            #expect(game.personalRecipe(id: "personal_duplicate", name: "Mine", in: catalog) == nil)
            let related = try #require(game.nextPractice)
            game.goOn()
            #expect(game.draft.template == related.id)
            #expect(game.cup.volume == 0 && game.isTrial)
            game.practice(mojito)
            try finish(game)
            #expect(game.book.marks.count == 1 && !game.newMark && game.book.marks.first?.byHand == true)
            game.resume()
            game.receive(.measure("white_rum", 36))
            let made = try #require(game.personalRecipe(id: "personal_coast", name: "My Mojito", in: catalog))
            #expect(made.cocktailID == mojito.cocktailID && made.sourceRecipeID == mojito.id)
            #expect(made.items.first?.ingredient == "mint")
            #expect(made.items.first { $0.ingredient == "white_rum" }?.amount.value == 36)
            game.settle()
            game.serve()
            game.leave()
            let fresh = CoastSession(catalog: catalog, owned: [], defaults: store)
            #expect(fresh.visiting && fresh.cup.amount("lemon_juice") == 15)
            #expect(fresh.book.seen == ["mojito"])
            fresh.leave()
        }
    }

    @Test func aRelatedRecipeRespectsAlcoholFreeChoicesAndEditionLimits() throws {
        try session { game, store in
            let book = game.book
            let zero = try #require(catalog.recipes.first { $0.isNonAlcoholic })
            #expect(book.record(zero.id, byHand: false))
            #expect(book.suggestion(after: zero.id)?.isNonAlcoholic == true)
            #expect(!book.record("personal_apple", byHand: true))
            #expect(book.record("mojito", byHand: true))
            #expect(!book.record("mojito_sugar", byHand: false))
            let entry = try #require(book.marks.first)
            #expect(entry.recipe == "mojito_sugar" && entry.id == "mojito" && entry.byHand)
            #expect(CoastPassport(defaults: store).seen == book.seen)
            book.clear()
            #expect(CoastPassport(defaults: store).marks.isEmpty)
        }
    }

    @Test func editingDoesNotSilentlyChangeAnOunceOrTinyDose() throws {
        for ml in [0.05, 0.4, 1.6, 14.5, 30, 140, 180, 430] {
            for useOz in [true, false] {
                let text = CoastVolume.reading(ml, ounces: useOz)
                #expect(CoastVolume.input(text, original: ml, ounces: useOz) == ml)
            }
        }
        #expect(CoastVolume.input("١٫٥", original: 30, ounces: true) == 44.36)
        #expect(CoastVolume.input("1.0e8", original: 12, ounces: false) == nil)
        VolumeUnit.$override.withValue(.ounces) {
            #expect(CoastVolume.label(0).contains("0 oz"))
            L10n.$override.withValue("ar") {
                let cup = CoastCup(glass: .coupe)
                let label = CoastVolume.capacity(cup)
                #expect(label == CoastVolume.isolated(CoastVolume.label(0) + " / " + CoastVolume.label(cup.capacity)))
                #expect(CoastVolume.capacity(cup, live: true).hasPrefix("\u{2066}"))
                #expect(CoastVolume.capacity(cup, live: true).hasSuffix("\u{2069}"))
            }
        }
    }

    @Test func sugarAndMintKeepSeparateMeasuresAndReplayAfterRestoringTheDraft() throws {
        try session { game, storage in
            game.practice(try #require(catalog.recipe("mojito_sugar")))
            game.tap(.leaves)
            game.tap(.sugarSpoon)
            game.tap(.drink("lime_juice"))
            #expect(game.prefersMuddler && game.cup.sugar?.amount == Amount(2, .tsp))
            game.pressMint(depth: 0.9)
            game.liftMuddler()
            game.leave()
            let next = CoastSession(catalog: catalog, owned: [], defaults: storage)
            defer { next.leave() }
            #expect(next.cup.sugar?.pressed == true && next.draft.byHand)
            #expect(next.cup.mint?.pressed == true && next.cup.volume == 20)
            try finish(next)
            #expect(next.completedPractice)
            next.practice(try #require(catalog.recipe("old_fashioned")))
            next.tap(.sugarCube)
            next.tap(.drink("angostura_bitters"))
            #expect(next.prefersMuddler && next.cup.volume == 1.6)
            next.undo()
            #expect(next.cup.sugar != nil && next.cup.volume == 0)
            try finish(next)
            #expect(next.completedPractice && next.book.marks.count == 2)
        }
    }

    @Test func aFinishSuggestionRequiresTheCurrentGlassAndNeverRecordsAPracticeStamp() throws {
        try session { game, _ in
            game.changeMode()
            // Start in the wrong glass to exercise the transfer suggestion.
            game.receive(.glass(.highball))
            game.tap(.drink("gin"))
            game.tap(.drink("campari"))
            game.accept(try #require(game.discovery?.addition))
            game.acceptFinishing(.mix(.stir))
            #expect(game.cup.technique == nil)
            for _ in 0..<4 {
                game.acceptFinishing(try #require(game.discovery?.finishing))
            }
            #expect(game.cup.glass == .rocks && game.cup.ice == .bigCube && game.cup.volume == 90)
            #expect(game.cup.garnishes == [.orangeSlice])
            game.undo()
            #expect(game.cup.garnishes.isEmpty)
            game.acceptFinishing(.garnish(.orangeSlice))
            game.settle()
            game.serve()
            #expect(game.ready && game.book.marks.isEmpty && game.collection.servedCount == 0)
        }
    }

    @Test func serveOwnsTheGlassEvenWhileTheLastTapIsBeingDrawn() throws {
        try session { game, defaults in
            game.tap(.drink("lemon_juice"))
            game.tap(.drink("soda_water"))
            game.tap(.garnish(.mint))
            let original = game.cup
            game.serve()
            #expect(game.movie != nil && !game.canUndo)
            game.tap(.drink("gin"))
            game.receive(.empty)
            game.undo()
            game.circle(turns: 1)
            game.present(.formula)
            #expect(game.hold("gin") == nil && game.sheet == nil && game.cup == original)
            game.settle()
            #expect(game.served && game.award == .served && game.collection.servedCount == 1)
            game.leave()
            let fresh = CoastSession(catalog: catalog, owned: [], defaults: defaults)
            #expect(fresh.order?.id == "dawn" && fresh.collection.servedCount == 1)
            fresh.leave()
        }
    }

    @Test func aSavedSprigTravelsToTheSameSideFromAnEmptyGlass() throws {
        try session { game, _ in
            game.freestyle()
            game.receive(.pour("soda_water", 90))
            game.place(.mint, side: 1)
            let saved = try #require(game.personalRecipe(id: "personal_mint", name: "M", in: catalog))
            game.practice(saved)
            game.tap(.drink("soda_water"))
            game.settle()
            game.tap(.garnish(.mint))
            #expect(game.movie?.after.garnishSides == ["mint": 1])
            #expect(game.ready && game.cup.garnishSides == ["mint": 1])
            game.place(.mint, side: -1)
            #expect(game.cup.garnishSides == ["mint": -1])
        }
    }

    @Test func onlyAnExplicitOfferEarnsAPostcardAndTheVisitorsOwnDraftWaits() throws {
        try session { game, defaults in
            let florist = try #require(CoastLetter.all.first { $0.id == "petals" })
            game.read(florist)
            game.receive(.pour("jasmine_tea", 55))
            game.freestyle()
            game.tap(.drink("pea_tea"))
            game.tap(.drink("lemon_juice"))
            game.tap(.drink("soda_water"))
            game.place(.mint, side: -1)
            let glass = game.cup
            game.settle()
            game.serve()
            #expect(game.admirer == florist && game.postcard == nil)
            #expect(game.fulfilled.isEmpty && game.reply(to: florist) == nil)
            game.resume()
            #expect(game.admirer == nil && game.book.replies.isEmpty)
            game.serve()
            game.offerTaste()
            #expect(game.postcard == florist && game.sheet == .reply)
            #expect(game.title == CoastOrder.tr(florist.title))
            #expect(game.reply(to: florist) == glass && game.book.replies[florist.id] == glass)
            #expect(game.isFree && game.cup == glass && game.collection.servedCount == 0 && game.book.marks.isEmpty)
            game.sheet = nil
            game.resume()
            game.tap(.drink("lime_juice"))
            game.settle()
            game.serve()
            #expect(game.admirer?.id == "indigo")
            game.offerTaste()
            #expect(game.fulfilled == ["petals", "indigo"])
            #expect(game.reply(to: florist) == glass)
            game.leave()
            let fresh = CoastSession(catalog: catalog, owned: [], defaults: defaults)
            #expect(fresh.reply(to: florist) == glass)
            fresh.read(florist)
            #expect(fresh.cup.amount("jasmine_tea") == 55 && fresh.cup.measures.count == 1)
            fresh.leave()
        }
    }

    @Test func aSecondGlassForThePainterIsAPrivateCopyUntilServed() throws {
        try session { game, storage in
            game.freestyle()
            game.tap(.drink("pea_tea"))
            game.tap(.drink("lemon_juice"))
            game.keepTitle("At my table")
            game.settle()
            let original = game.draft
            game.serve()
            let artist = try #require(game.variation)
            #expect(artist.id == "indigo" && game.admirer == nil)
            game.offerTaste()
            #expect(game.fulfilled.isEmpty && game.sheet == nil)
            game.makeVariation()
            #expect(game.letter == artist && !game.ready && !game.served)
            #expect(game.draft == CoastSession.Draft(cup: original.cup))
            #expect(!game.canUndo && game.matched?.met.count == 2)
            #expect(game.reply(to: artist) == nil && game.book.replies.isEmpty)
            game.freestyle()
            #expect(game.draft == original && game.canUndo)
            game.serve()
            #expect(game.variation?.id == "petals")
            game.read(artist)
            game.tap(.garnish(.mint))
            #expect(game.ready && game.fulfilled.isEmpty)
            game.settle()
            game.serve()
            #expect(game.reply(to: artist)?.garnishes == [.mint])
            game.freestyle()
            #expect(game.draft == original)
            game.leave()
            let next = CoastSession(catalog: catalog, owned: [], defaults: storage)
            defer { next.leave() }
            #expect(next.draft == original && next.fulfilled == [artist.id])
            next.serve()
            #expect(next.variation?.id == "petals")
        }
    }

    @Test func leavingTheGuestsTableLeadsBackToTheFinishedDrink() throws {
        try session { game, storage in
            game.freestyle()
            #expect(!game.returnToFinished())
            game.tap(.drink("pea_tea"))
            game.tap(.drink("lemon_juice"))
            game.keepTitle("At my table")
            game.settle()
            game.serve()
            let original = game.draft, artist = try #require(game.variation)
            #expect(!game.returnToFinished(), "Nothing to come back from")
            game.makeVariation()
            game.tap(.ice)
            game.settle()
            let table = game.draft
            #expect(game.returnToFinished())
            #expect(game.isFree && game.served && game.draft == original && game.variation == artist)
            // Over to the same table again: the glass there is as it was left, its undo too.
            game.makeVariation()
            #expect(game.letter == artist && game.draft == table && game.canUndo)
            game.tap(.garnish(.mint))
            game.settle()
            game.serve()
            #expect(game.fulfilled == [artist.id])
            #expect(game.returnToFinished())
            #expect(game.served && game.draft == original && game.variation != artist)
            game.resume()
            #expect(game.canUndo)
            // Closed at a guest's table, one's own glass still has its way back the next time.
            game.leave()
            let next = CoastSession(catalog: catalog, owned: [], book: game.book, defaults: storage)
            defer { next.leave() }
            next.freestyle()
            #expect(next.draft == original && next.canUndo)
            next.undo()
            #expect(next.cup.amount("lemon_juice") == 0 && next.cup.amount("pea_tea") > 0)
        }
    }

    @Test func servingAndTradingUpNeverShareTheSamePrompt() throws {
        try session { game, _ in
            let florist = try #require(CoastLetter.all.first { $0.id == "petals" })
            game.read(florist)
            for id: IngredientID in ["pea_tea", "soda_water", "grapefruit_juice"] { game.tap(.drink(id)) }
            game.settle()
            #expect(game.ready && game.cup.volume == game.cup.capacity)
            #expect(game.offersService && !game.offerLargerGlass)
            game.tap(.drink("jasmine_tea"))
            #expect(!game.offersService && game.offerLargerGlass)
            #expect(!game.served && game.fulfilled.isEmpty)
        }
    }

    @Test func aShortGlassAndAnAlcoholicVariationCannotClaimTheFloristsInvitation() throws {
        try session { game, _ in
            game.freestyle()
            game.receive(.pour("jasmine_tea", 20))
            game.receive(.pour("soda_water", 10))
            game.settle()
            game.serve()
            #expect(game.admirer == nil)
            game.resume()
            game.tap(.drink("gin"))
            game.settle()
            game.serve()
            game.offerTaste()
            #expect(game.admirer == nil && game.sheet == nil && game.fulfilled.isEmpty)
            let virgin = try #require(catalog.recipe("virgin_mojito"))
            game.practice(virgin)
            game.tap(.drink("gin"))
            #expect(game.title == CoastOrder.tr("我的特调"))
        }
    }

    private func finish(_ game: CoastSession) throws {
        for _ in 0..<20 {
            guard let step = game.hint else { break }
            switch step.key {
            case "ice": game.receive(.ice(game.goalIce))
            case "stir": game.receive(.mix(.stir))
            case "shake": game.receive(.mix(.shake))
            case "mintLeaves": game.tap(.leaves)
            case "sugarCube": game.tap(.sugarCube)
            case "sugarSpoon": game.tap(.sugarSpoon)
            case "muddle": game.receive(.muddle)
            default:
                if step.ml != nil { game.tap(.drink(IngredientID(step.key))) }
                else { game.tap(.garnish(try #require(Garnish(rawValue: step.key)))) }
            }
        }
        try #require(game.ready)
        game.settle()
        game.serve()
    }
}
