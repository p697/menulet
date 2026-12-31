import Catalog
import Engine
import Foundation
import Ink
import Testing
@testable import Xiaojiudan

@MainActor struct CoastTrialTests {
    private let base = Catalog.shared

    private func withStorage(_ run: (UserDefaults) throws -> Void) throws {
        let key = "test-coast-trial-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        defaults.set(false, forKey: "mixingSoundEnabled")
        try run(defaults)
    }

    private func including(_ own: Recipe) -> Catalog {
        Catalog(ingredients: Array(base.ingredients.values), products: base.products, recipes: base.recipes + [own])
    }

    @Test func aPanStrokeFollowsTheRisingDrinkAndSteersWithoutMovingThePan() throws {
        let bounds = CGRect(x: -14, y: 125, width: 418, height: 540)
        for glass in CoastCup.glasses {
            let before = CoastCup(glass: glass)
            let ml = before.capacity * 0.4
            var after = before
            try after.apply(.pour("lemon_juice", ml), in: base)
            var pour = CoastMotion(before: before, after: after, move: .pour("lemon_juice", ml), start: 0)
            let stream = CoastStream(movie: pour, bounds: bounds)
            let first = stream.landing(at: CoastFlow.approach)
            let last = stream.landing(at: pour.duration)
            let rim = AtelierFrame.rim(for: glass, in: bounds)
            #expect(last.y < first.y && last.y > rim.midY)
            #expect(last.x == bounds.midX)
            pour.x = 1
            let right = CoastStream(movie: pour, bounds: bounds).landing(at: pour.duration)
            #expect(right.x > last.x && right.x < rim.maxX)
        }
    }

    @Test func thePreviewDoesNotAddIceOrGarnishToTheActualDrink() throws {
        try withStorage { defaults in
            let game = CoastSession(catalog: base, owned: [], defaults: defaults)
            game.freestyle()
            for id: IngredientID in ["gin", "campari", "sweet_vermouth"] { game.tap(.drink(id)) }
            game.settle()
            #expect(game.referencePlate == "negroni" && game.previewsOriginal)
            #expect(game.cup.ice == .none && game.cup.garnishes.isEmpty)
            game.tap(.ice)
            game.receive(.mix(.stir))
            game.tap(.garnish(.orangeSlice))
            game.settle()
            #expect(game.referencePlate == "negroni" && !game.previewsOriginal)
            game.leave()
        }
    }

    @Test func servingPutsTheLastIceAndGarnishInTheGlassAndCanTakeThemBack() throws {
        try withStorage { defaults in
            let game = CoastSession(catalog: base, owned: [], defaults: defaults)
            game.freestyle()
            for id: IngredientID in ["gin", "campari", "sweet_vermouth"] { game.tap(.drink(id)) }
            game.settle()
            let poured = game.cup, recipe = try #require(base.recipe("negroni"))
            #expect(game.wanting == [recipe.ice.name] + recipe.garnish.map(\.name))
            game.serve()
            #expect(game.finishedPlate == "negroni")
            #expect(game.cup.ice == recipe.ice && game.cup.garnishes == recipe.garnish && game.cup.measures == poured.measures)
            // What is saved is what is in the glass.
            let saved = try #require(game.personalRecipe(id: "personal_test", name: "Mine", in: base))
            #expect(saved.ice == recipe.ice && saved.garnish == recipe.garnish)
            game.keepTitle("Mine")
            game.leaveAsPoured()
            #expect(game.draft.pendingTitle == "Mine")
            #expect(game.served && game.cup == poured && game.finishedPlate == nil && game.completed == nil)
            game.resume()
            #expect(game.cup == poured && !game.served)
            game.leave()
        }
    }

    /// Taking the garnish back can leave a guest's letter unanswered; one who stays must still like the glass that is there.
    @Test func aGuestIsOnlyTreatedToTheGlassThatIsThere() throws {
        try withStorage { defaults in
            var finished = 0, treated = 0
            for recipe in base.recipes where FolioPlate.original(for: recipe) != nil {
                let (cup, simplified) = CoastCup.remix(recipe, in: base)
                guard !simplified, cup.glass == recipe.glass else { continue }
                let game = CoastSession(catalog: base, owned: [], defaults: defaults)
                game.freestyle()
                game.receive(.empty)
                game.receive(.glass(cup.glass))
                for measure in cup.measures { game.receive(.pour(measure.id, measure.ml)) }
                game.settle()
                game.serve()
                guard game.completed != nil else { game.leave(); continue }
                finished += 1
                game.leaveAsPoured()
                if let guest = game.admirer {
                    #expect(CoastLetterMatch(guest, cup: game.cup, catalog: base).ready, "\(recipe.id)")
                    game.offerTaste()
                    treated += 1
                    #expect(game.reply(to: guest) == game.cup && !game.canLeaveAsPoured)
                }
                game.leave()
                defaults.removeObject(forKey: CoastSession.saveKey)
            }
            #expect(finished > 5, "\(finished) finished, \(treated) treated")
        }
    }

    @Test func servingNeverFinishesAGlassTheMakerChanged() throws {
        try withStorage { defaults in
            for change: CoastCup.Move in [.garnish(.mint), .glass(.highball), .measure("gin", 45)] {
                let game = CoastSession(catalog: base, owned: [], defaults: defaults)
                game.freestyle()
                game.receive(.empty)
                for id: IngredientID in ["gin", "campari", "sweet_vermouth"] { game.tap(.drink(id)) }
                game.settle()
                game.receive(change)
                game.settle()
                let mine = game.cup
                game.serve()
                #expect(game.served && game.cup == mine && game.completed == nil && game.finishedPlate == nil)
                game.leave()
            }
        }
    }

    @Test func aServedVariationWaitsUntilExplicitlySaved() throws {
        try withStorage { defaults in
            let original = try #require(base.recipe("negroni"))
            let first = CoastSession(catalog: base, owned: [], recipe: original, defaults: defaults)
            first.togglePractice()
            first.receive(.measure("gin", 31))
            first.settle()
            first.serve()
            first.keepTitle("One more")
            let edited = first.cup
            #expect(first.served && !first.completedPractice && first.draft.protectsVariation)
            first.leave()

            let again = CoastSession(catalog: base, owned: [], recipe: original, defaults: defaults)
            #expect(again.cup == edited && again.linkedRecipe == nil && again.practice == nil)
            #expect(again.book.marks.isEmpty && again.draft.pendingTitle == "One more")
            again.startLesson(original)
            #expect(again.cup == edited)
            again.tap(.drink("lemon_juice"))
            again.serve() // leave while the last pour still has a splash
            let withLemon = again.cup
            #expect(withLemon.amount("lemon_juice") > 0)
            again.leave()

            let last = CoastSession(catalog: base, owned: [], recipe: original, defaults: defaults)
            #expect(last.cup == withLemon)
            last.serve()
            let saved = try #require(last.personalRecipe(id: "personal_once", name: "One more", in: base))
            last.didSave(saved)
            #expect(last.linkedRecipe == saved.id && last.draft.delivered == true)
            last.leave()
            let fresh = CoastSession(catalog: including(saved), owned: [], recipe: original, defaults: defaults)
            #expect(fresh.cup.volume == 0 && fresh.practice != nil && fresh.draft.pendingTitle == nil)
            fresh.leave()
        }
    }

    @Test func aLegacyServedButUnsavedTrialIsRecoveredOnlyWhenItWasChanged() throws {
        try withStorage { defaults in
            let recipe = try #require(base.recipe("negroni"))
            let target = try #require(CoastPractice(recipe, catalog: base)?.target)
            for ml in [30.0, 31.0] {
                var old = CoastSession.Journal()
                var cup = target
                try cup.apply(.measure("gin", ml), in: base)
                old.trial = .init(cup: cup, template: recipe.id, improvised: true, delivered: true)
                defaults.set(try JSONEncoder().encode(old), forKey: CoastSession.saveKey)
                let game = CoastSession(catalog: base, owned: [], recipe: recipe, defaults: defaults)
                if ml == 30 {
                    #expect(game.cup.volume == 0 && game.practice != nil)
                } else {
                    #expect(game.cup == cup && game.draft.protectsVariation)
                }
                game.leave()
            }
        }
    }

    @Test func aRevisedPersonalRecipeCannotRewriteOrClaimAnUnfinishedVariation() throws {
        try withStorage { defaults in
            var source = try #require(base.recipe("negroni"))
            source.id = "personal_test"
            source.name = "House"
            let catalog = including(source)
            let trial = CoastSession(catalog: catalog, owned: [], recipe: source, defaults: defaults)
            trial.togglePractice()
            trial.receive(.measure("gin", 22))
            let before = trial.cup
            trial.serve()
            trial.leave()

            let ginTonic = try #require(base.recipe("gin_tonic"))
            let other = CoastSession(catalog: catalog, owned: [], recipe: ginTonic, defaults: defaults)
            other.tap(.ice)
            other.leave()
            let same = CoastSession(catalog: catalog, owned: [], recipe: source, defaults: defaults)
            #expect(same.cup == before && same.draft.protectsVariation)
            same.leave()

            source.name = "House II"
            source.glass = .highball
            let current = including(source)
            let changed = CoastSession(catalog: current, owned: [], recipe: source, defaults: defaults)
            #expect(changed.cup == before && changed.linkedRecipe == nil && changed.practice == nil)
            let saved = try #require(changed.personalRecipe(id: "personal_edit", name: "Own", in: current))
            #expect(saved.sourceRecipeID == nil)
            changed.clearGlass()
            changed.leave()
            let fresh = CoastSession(catalog: current, owned: [], recipe: source, defaults: defaults)
            #expect(fresh.cup.volume == 0 && fresh.cup.glass == .highball && fresh.title == "House II")
            fresh.leave()
        }
    }

    /// The counter pours a hurricane into a wine glass. That is its own affair: the recipe keeps its glass, and so does
    /// a version of it saved here, until somebody takes another.
    @Test func theGlassOfARecipeSurvivesTheCounter() throws {
        for (glass, ice) in [(Glassware.hurricane, Ice.crushed), (.snifter, .none), (.teacup, .hot), (.copperMug, .cubes), (.coupe, .none)] {
            // The shelf holds only so many trials; each glass begins with an empty one.
            try withStorage { defaults in
                var source = try #require(base.recipe("negroni"))
                source.id = "personal_\(glass.rawValue)"
                source.glass = glass
                source.ice = ice
                let catalog = including(source)

                let look = CoastSession(catalog: catalog, owned: [], recipe: source, defaults: defaults)
                look.leave()
                #expect(catalog.recipe(source.id) == source)

                let game = CoastSession(catalog: catalog, owned: [], recipe: source, defaults: defaults)
                game.togglePractice()
                #expect(game.personalRecipe(id: "personal_same", name: "Same", in: catalog) == nil, "the book has it already")
                game.receive(.measure("gin", 22))
                game.settle()
                let saved = try #require(game.personalRecipe(id: "personal_mine", name: "Mine", in: catalog))
                #expect(saved.glass == glass && saved.ice == ice && saved.sourceRecipeID == source.id)
                #expect(catalog.recipe(source.id) == source)

                let shelf = Catalog(ingredients: Array(base.ingredients.values), products: base.products, recipes: base.recipes + [source, saved])
                let again = CoastSession(catalog: shelf, owned: [], recipe: saved, defaults: defaults)
                again.togglePractice()
                again.receive(.measure("gin", 18))
                again.settle()
                #expect(again.personalRecipe(id: "personal_more", name: "More", in: shelf)?.glass == glass)
                again.leave()

                game.receive(.glass(.highball))
                game.settle()
                #expect(game.personalRecipe(id: "personal_tall", name: "Tall", in: catalog)?.glass == .highball)
                game.leave()
            }
        }
    }

    @Test func aMissingSourceLeavesAnEditableTrialAndTheFreestyleCupIntact() throws {
        try withStorage { defaults in
            var source = try #require(base.recipe("negroni"))
            source.id = "personal_away"
            source.name = "House"
            let catalog = including(source)
            let first = CoastSession(catalog: catalog, owned: [], defaults: defaults)
            first.freestyle()
            first.tap(.drink("lime_juice"))
            let free = first.cup
            first.practice(source)
            first.togglePractice()
            first.receive(.measure("gin", 22))
            first.settle()
            first.serve()
            first.keepTitle("One more")
            let revised = first.cup
            first.leave()

            let offline = CoastSession(catalog: base, owned: [], defaults: defaults)
            #expect(offline.isFree && offline.cup == free)
            #expect(offline.recoverableTrials.first?.cup == revised)
            let other = try #require(base.recipe("gin_tonic"))
            offline.practice(other)
            offline.tap(.ice)
            let second = offline.cup
            offline.leave()

            let again = CoastSession(catalog: base, owned: [], defaults: defaults)
            let waiting = try #require(again.recoverableTrials.first)
            #expect(waiting.pendingTitle == "One more")
            again.recoverTrial(source.id)
            #expect(again.isTrial && !again.canRemix && again.cup == revised)
            #expect(again.linkedRecipe == nil && again.recoverableTrials.isEmpty)
            again.receive(.measure("gin", 25))
            let edited = again.cup
            let copy = try #require(again.personalRecipe(id: "personal_copy", name: "Copy", in: base))
            #expect(copy.sourceRecipeID == nil)
            again.freestyle()
            #expect(again.cup == free)
            again.practice(other)
            #expect(again.cup == second && again.recoverableTrials.first?.cup == edited)
            again.leave()

            let synced = CoastSession(catalog: catalog, owned: [], recipe: source, defaults: defaults)
            #expect(synced.cup == edited && synced.draft.pendingTitle == "One more")
            #expect(synced.recoverableTrials.isEmpty && synced.linkedRecipe == nil)
            synced.freestyle()
            #expect(synced.cup == free)
            synced.leave()
        }
    }

    @Test func missingSourcesDoNotRevivePreviewsOrInvalidIngredients() throws {
        let original = try #require(base.recipe("negroni"))
        let target = try #require(CoastPractice(original, catalog: base)?.target)
        var draft = CoastSession.Draft(cup: target, template: "personal_missing", trialSource: target)
        let preview = draft.validateTrial(in: base)
        #expect(!preview)
        try draft.cup.apply(.measure("gin", 21), in: base)
        let data = try JSONEncoder().encode(draft)
        let invalid = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"gin\"", with: "\"custom_deleted\"")
        var broken = try JSONDecoder().decode(CoastSession.Draft.self, from: Data(invalid.utf8))
        let invalidAccepted = broken.validateTrial(in: base)
        let variationAccepted = draft.validateTrial(in: base)
        #expect(!invalidAccepted && variationAccepted)
        #expect(draft.protectsVariation && draft.improvised == true)
    }

    @Test func aFullShelfCannotSilentlyDiscardTheFirstVariation() throws {
        try withStorage { defaults in
            let game = CoastSession(catalog: base, owned: [], defaults: defaults)
            let ids = ["negroni", "gin_tonic", "mojito", "old_fashioned", "daiquiri"]
            #expect(ids.count == CoastSession.Journal.trialLimit + 1)
            for id in ids {
                game.practice(try #require(base.recipe(id)))
                game.setGuidance(false)
                game.receive(.pour("lemon_juice", 6))
                game.serve()
                game.settle()
                #expect(game.draft.protectsVariation)
            }
            let sixth = try #require(base.recipe("tequila_sunrise"))
            game.practice(sixth)
            #expect(game.pendingTrial?.id == sixth.id && game.draft.template == ids.last)
            game.clearGlass()
            #expect(game.pendingTrial == nil && game.draft.template == sixth.id && game.cup.volume == 0)
            game.leave()
            let first = try #require(base.recipe("negroni"))
            let restored = CoastSession(catalog: base, owned: [], recipe: first, defaults: defaults)
            #expect(restored.cup.amount("lemon_juice") == 6)
            #expect((defaults.data(forKey: CoastSession.saveKey)?.count ?? .max) <= CoastSession.Journal.byteLimit)
            restored.leave()
        }
    }
}
