import Catalog
import Engine
import Foundation
import Testing

struct CoastPracticeTests {
    let catalog = Catalog.shared

    @Test func everyOfferedPracticeCanFinishExactlyAsPictured() throws {
        var exercises = 0
        var exact = 0
        for recipe in catalog.recipes {
            guard let practice = CoastPractice(recipe, catalog: catalog) else {
                Issue.record("Missing exercise \(recipe.id)")
                continue
            }
            exercises += 1
            if !practice.simplified { exact += 1 }
            #expect(practice.steps.count <= CoastCup.limit + CoastCup.garnishLimit + 4)
            _ = try rehearse(practice, id: recipe.id)
        }
        print("Coast exercises \(exercises), without simplifications \(exact), recipes \(catalog.recipes.count)")
        #expect(exercises == catalog.recipes.count && exact >= 270)
    }

    private func rehearse(_ practice: CoastPractice, id: String) throws -> CoastCup {
        var cup = practice.empty
        for step in practice.steps {
            let next = CoastService(practice: practice, cup: cup)
            #expect(next.correction == nil, "\(id) \(step)")
            #expect(next.next == step, "\(id) \(step)")
            let move: CoastCup.Move
            if let dose = step.ml { move = .pour(IngredientID(step.key), dose) }
            else if step.key == "mintLeaves" { move = .leaves(practice.target.mint?.leaves ?? 6) }
            else if step.key == practice.target.sugar?.key { move = .sugar(practice.target.sugar?.amount) }
            else if step.key == "muddle" { move = .muddle }
            else if step.key == "ice" { move = .ice(practice.target.ice) }
            else if let garnish = Garnish(rawValue: step.key) { move = .garnish(garnish) }
            else { move = .mix(step.key == "stir" ? .stir : .shake) }
            try cup.apply(move, in: catalog)
            cup = practice.finish(cup)
        }
        #expect(cup.isValid(in: catalog))
        #expect(CoastService(practice: practice, cup: cup).ready, "\(id)")
        #expect(cup == practice.target, "\(id)")
        return cup
    }

    @Test func allLateFloatsAndCarbonatedTopUpsCanBeRecoveredWithoutLosingTheBase() throws {
        var corrections = 0
        for recipe in catalog.recipes {
            let practice = try #require(CoastPractice(recipe, catalog: catalog))
            let target = practice.target
            var cup = practice.empty
            for row in target.measures { try cup.apply(.pour(row.id, row.ml), in: catalog) }
            let service = CoastService(practice: practice, cup: cup)
            if let layer = target.layer, target.technique != nil {
                #expect(service.setAside == .measure(layer, 0), "\(recipe.id)")
            } else if target.technique == .shake && cup.hasBubbles(in: catalog) {
                #expect(service.setAside != nil, "\(recipe.id)")
            } else { continue }
            guard let move = service.setAside else { continue }
            try cup.apply(move, in: catalog)
            #expect(cup.measures.count == target.measures.count - 1)
            #expect(cup.measures.allSatisfy { target.amount($0.id) == $0.ml })
            corrections += 1
        }
        #expect(corrections > 0)
    }

    @Test func anEarlyGrenadinePourIsRecoverableEvenAfterStirringAndGarnishing() throws {
        let source = try #require(catalog.recipe("tequila_sunrise"))
        let practice = try #require(CoastPractice(source, catalog: catalog))
        var cup = practice.empty
        try cup.apply(.ice(practice.target.ice), in: catalog)
        for row in practice.target.measures { try cup.apply(.pour(row.id, row.ml), in: catalog) }
        let early = CoastService(practice: practice, cup: cup)
        #expect(early.correction == .layer && early.setAside == .measure("grenadine", 0))
        try cup.apply(.mix(.stir), in: catalog)
        try cup.apply(.garnish(.orangeSlice), in: catalog)
        let blended = CoastService(practice: practice, cup: cup)
        #expect(!blended.ready && blended.completed < practice.steps.count)
        try cup.apply(try #require(blended.setAside), in: catalog)
        #expect(CoastService(practice: practice, cup: cup).next?.key == "grenadine")
        try cup.apply(.pour("grenadine", practice.target.amount("grenadine")), in: catalog)
        #expect(CoastService(practice: practice, cup: cup).ready)
        #expect(practice.finish(cup) == practice.target)
    }

    @Test func aSolidUnderIceAndAnEarlySodaPourBothHaveAnExit() throws {
        for id in ["mojito", "mojito_sugar", "old_fashioned"] {
            let recipe = try #require(catalog.recipe(id))
            let exercise = try #require(CoastPractice(recipe, catalog: catalog))
            var cup = exercise.empty
            try cup.apply(.ice(exercise.target.ice), in: catalog)
            let hint = CoastService(practice: exercise, cup: cup)
            #expect(hint.setAside == .ice(.none))
            try cup.apply(try #require(hint.setAside), in: catalog)
            #expect(cup == exercise.empty)
        }
        let ramos = try #require(catalog.recipe("ramos_gin_fizz"))
        let fizz = try #require(CoastPractice(ramos, catalog: catalog))
        var cup = fizz.empty
        try cup.apply(.pour("soda_water", fizz.target.amount("soda_water")), in: catalog)
        #expect(CoastService(practice: fizz, cup: cup).setAside == .measure("soda_water", 0))
    }

    @Test func wetTheSugarBeforeMuddlingAndKeepTheRinseOutOfTheDrink() throws {
        for id in ["old_fashioned", "sazerac", "sazerac_iba", "champagne_cocktail", "mojito_sugar", "mint_julep"] {
            let recipe = try #require(catalog.recipe(id))
            let exercise = try #require(CoastPractice(recipe, catalog: catalog))
            let cup = exercise.target
            let rows = exercise.steps.map(\.key)
            let sugar = try #require(cup.sugar)
            #expect(cup.amount("sugar") == 0)
            #expect(sugar.amount == recipe.items.first { $0.ingredient == "sugar" }?.amount)
            if id == "old_fashioned" {
                #expect(rows.prefix(5) == ["sugarCube", "angostura_bitters", "muddle", "ice", "bourbon"])
                #expect(!exercise.simplified && sugar.pressed)
            } else if id == "champagne_cocktail" {
                #expect(!sugar.pressed && !rows.contains("muddle") && !exercise.simplified)
            } else if id.hasPrefix("sazerac") {
                #expect(rows.prefix(3) == ["sugarCube", "peychauds_bitters", "muddle"])
                #expect(cup.amount("pastis") == 0 && cup.amount("absinthe") == 0)
                #expect(sugar.pressed && exercise.simplified && exercise.hasRinse)
            } else {
                let water = id == "mojito_sugar" ? "lime_juice" : "water"
                #expect(rows.prefix(5) == ["mintLeaves", "sugarSpoon", water, "muddle", "ice"])
                #expect(cup.mint?.pressed == true && sugar.pressed)
            }
        }
    }

    @Test func drySugarIsAnIngredientButNeverSpillsAndNeverAddsToTheLiquidMeasure() throws {
        var cup = CoastCup(glass: .rocks)
        try cup.apply(.sugar(Amount(1, .cube)), in: catalog)
        #expect(cup.canMuddle && cup.volume == 0 && cup.ingredientCount == 1)
        #expect(throws: CoastCup.Issue.ice) { try cup.apply(.glass(.martini), in: catalog) }
        #expect(throws: CoastCup.Issue.ice) { try cup.apply(.sugar(Amount(.infinity, .cube)), in: catalog) }
        try cup.apply(.pour("angostura_bitters", 1.6), in: catalog)
        try cup.apply(.muddle, in: catalog)
        try cup.apply(.ice(.bigCube), in: catalog)
        #expect(throws: CoastCup.Issue.sugar) { try cup.apply(.sugar(Amount(2, .tsp)), in: catalog) }
        try cup.apply(.pour("bourbon", 45), in: catalog)
        try cup.apply(.mix(.stir), in: catalog)
        #expect(cup.volume == 46.6 && cup.sugar?.pressed == true)
        let saved = try #require(cup.recipe(id: "personal_dash", name: "My cube", catalog: catalog))
        #expect(saved.items.map(\.amount).prefix(2) == [Amount(1, .cube), Amount(2, .dash)])
        let replay = try #require(CoastPractice(saved, catalog: catalog))
        #expect(replay.target.sugar == cup.sugar && replay.target.technique == .stir)
        #expect(replay.steps.map(\.key).prefix(4) == ["sugarCube", "angostura_bitters", "muddle", "ice"])
        try cup.apply(.sugar(nil), in: catalog)
        #expect(cup.ingredientCount == 2 && cup.volume == 46.6)
    }

    @Test func practiceUsesThePrintedGarnishesButNeverMixesInTheChaser() throws {
        for key in ["pickleback", "porn_star_martini", "porn_star_martini_iba"] {
            let recipe = try #require(catalog.recipe(key))
            let practice = try #require(CoastPractice(recipe, catalog: catalog))
            let companion = try #require(PreparationProgram.bundled[key]?.operations.first { $0.target == .sidecar }?.ingredient)
            let liquid = recipe.items[companion].ingredient
            #expect(practice.hasSidecar && practice.simplified)
            #expect(practice.target.amount(liquid) == 0)
            #expect(!practice.steps.contains { $0.key == liquid.rawValue })
        }
        for (id, garnish) in [("bywater", Garnish.cherry), ("michelada", .saltRim), ("black_manhattan", .cherry),
                              ("mosquito", .candiedGinger), ("bloody_caesar", .limeWedge)] {
            var recipe = try #require(catalog.recipe(id))
            let practice = try #require(CoastPractice(recipe, catalog: catalog))
            #expect(practice.target.garnishes.contains(garnish))
            #expect(!practice.hasSidecar)
            if id == "bywater" { #expect(!practice.target.garnishes.contains(.orangeTwist)) }
            recipe.items[0] = RecipeItem(recipe.items[0].ingredient, Amount(13, .ml))
            #expect(CoastCup.remix(recipe, in: catalog).cup.garnishes == recipe.garnish)
        }
    }

    @Test func handednessDoesNotCountAsChangingTheRecipe() throws {
        let recipe = try #require(catalog.recipe("mojito"))
        let practice = try #require(CoastPractice(recipe, catalog: catalog))
        var cup = practice.target
        try cup.place(.mint, side: 1, in: catalog)
        let completed = practice.finish(cup)
        #expect(completed.garnishSides == ["mint": 1])
        #expect(practice.target.sameRecipe(as: completed))
        #expect(CoastService(practice: practice, cup: completed).ready)
    }

    @Test func aVariationShouldNotShowCompletedWithoutAStamp() throws {
        let ramos = try #require(catalog.recipe("ramos_gin_fizz"))
        let fizz = try #require(CoastPractice(ramos, catalog: catalog))
        var glass = fizz.target
        try glass.apply(.garnish(.mint), in: catalog)
        #expect(CoastService(practice: fizz, cup: glass).correction == .extra)
        try glass.apply(.remove(.mint), in: catalog)
        try glass.apply(.ice(.cubes), in: catalog)
        #expect(CoastService(practice: fizz, cup: glass).correction == .ice)
        try glass.apply(.ice(.none), in: catalog)
        #expect(CoastService(practice: fizz, cup: glass).ready)
        let original = try #require(catalog.recipe("mojito"))
        let mojito = try #require(CoastPractice(original, catalog: catalog))
        var reversed = mojito.target
        try reversed.apply(.remove(.limeWheel), in: catalog)
        try reversed.apply(.garnish(.limeWheel), in: catalog)
        #expect(mojito.finish(reversed) == mojito.target)
    }

    @Test func oversizeBeerUsesARealHalfMeasure() throws {
        for id in ["michelada", "boilermaker"] {
            let source = try #require(catalog.recipe(id))
            let sample = try #require(CoastPractice(source, catalog: catalog))
            #expect(sample.half)
            #expect(sample.target.amount("beer") == (id == "michelada" ? 250 : 235))
            #expect(sample.target.measures.count == source.items.count)
            if id == "michelada" {
                let stir = try #require(sample.steps.firstIndex { $0.key == "stir" })
                let beer = try #require(sample.steps.firstIndex { $0.key == "beer" })
                #expect(stir < beer && sample.target.hasIce)
            }
        }
    }

    @Test func hintsExplainSmallDosesAndOnlyOneGarnishFitsEachSlot() throws {
        #expect(CoastService.tolerance(0.1) < 0.1)
        var cup = CoastCup(glass: .martini)
        try cup.apply(.garnish(.saltRim), in: catalog)
        try cup.apply(.garnish(.sugarRim), in: catalog)
        try cup.apply(.pour("gin", 55), in: catalog)
        try cup.apply(.garnish(.lemonTwist), in: catalog)
        try cup.apply(.garnish(.olive), in: catalog)
        try cup.apply(.garnish(.onion), in: catalog)
        #expect(cup.garnishes == [.sugarRim, .lemonTwist, .onion])
        #expect(throws: CoastCup.Issue.limit) { try cup.apply(.garnish(.mint), in: catalog) }
        #expect(throws: CoastCup.Issue.ice) { try cup.apply(.ice(.bigCube), in: catalog) }
        #expect(cup.isValid(in: catalog))
    }

    @Test func holdingStopsAsTheLastDropFillsTheGlass() {
        for dose in [0.1, 1, 6, 15, 75, 120] {
            for fraction in [0.01, 0.7, 0.85, 0.98, 1, 1.01, 1.15, 1.3, 2.4] {
                let target = dose * fraction
                let time = CoastFlow.time(to: target, aim: dose)
                let amount = CoastFlow.heldVolume(elapsed: time, aim: dose, room: 420)
                #expect(abs(amount - target) < 0.0001)
            }
        }
    }
}

extension CoastPracticeTests {
    @Test func fizzCrownRespondsOnlyToAShakenBaseAndMeasuredSoda() throws {
        let recipe = try #require(catalog.recipe("ramos_gin_fizz"))
        let trial = try #require(CoastPractice(recipe, catalog: catalog))
        var cup = trial.empty
        for row in trial.target.measures where row.id != "soda_water" {
            try cup.apply(.pour(row.id, row.ml), in: catalog)
        }
        #expect(CoastPigment(cup, catalog: catalog).crown == nil)
        try cup.apply(.mix(.shake), in: catalog)
        #expect(CoastPigment(cup, catalog: catalog).crown == 0)
        for volume in 1...30 {
            try cup.apply(.pour("soda_water", 1), in: catalog)
            let tint = CoastPigment(cup, catalog: catalog)
            #expect(tint.crown == Double(volume) / 30)
        }
        let souvenir = try #require(cup.recipe(id: "personal_ramos", name: "Crown", catalog: catalog))
        #expect(souvenir.look.foamRise > 0 && souvenir.look.straw)
        let restored = CoastCup.remix(souvenir, in: catalog).cup
        #expect(CoastPigment(restored, catalog: catalog).crown == 1)
        try cup.apply(.mix(.stir), in: catalog)
        #expect(CoastPigment(cup, catalog: catalog).crown == nil)
    }
}

extension CoastPracticeTests {
    @Test func personalGarnishesKeepTheirOrderEvenWhenAllThreeWereTapped() throws {
        var original = CoastCup(glass: .martini)
        for step: CoastCup.Move in [.pour("pea_tea", 60), .pour("lemon_juice", 15),
                                    .pour("gin", 30), .pour("soda_water", 75),
                                    .garnish(.limeWheel), .garnish(.mint), .garnish(.orangeSlice)] {
            try original.apply(step, in: catalog)
        }
        #expect(original.garnishSides == nil && original.garnishes.count == 3)
        let made = try #require(original.recipe(id: "personal_fog", name: "Purple Fog", catalog: catalog))
        let copy = try JSONDecoder().decode(Recipe.self, from: JSONEncoder().encode(made))
        #expect(CoastCup.remix(copy, in: catalog).cup.garnishes == original.garnishes)
        let guide = try #require(CoastPractice(copy, catalog: catalog))
        let replay = try rehearse(guide, id: made.id)
        #expect(replay.garnishes == original.garnishes)
        #expect(replay.volume == 180 && replay.glass == .martini)
    }

    /// Whatever the counter pours into, the version saved there is served as the recipe says, and the next one after it too.
    @Test func aVersionKeepsTheGlassAndIceOfItsRecipe() throws {
        for glass in Glassware.allCases {
            for ice in [Ice.none, .cubes, .crushed, .hot] {
                var recipe = try #require(catalog.recipe("negroni"))
                recipe.id = "personal_\(glass.rawValue)"
                (recipe.glass, recipe.ice) = (glass, ice)
                for round in 1...2 {
                    let practice = try #require(CoastPractice(recipe, catalog: catalog))
                    var cup = practice.target
                    try cup.apply(.measure("gin", 20 + Double(round)), in: catalog)
                    recipe = try #require(cup.recipe(id: "personal_\(round)", name: "Mine", catalog: catalog, served: practice.served(cup)))
                    #expect(recipe.glass == glass && recipe.ice == ice, "\(glass) \(ice) \(round)")
                }
                let practice = try #require(CoastPractice(recipe, catalog: catalog))
                var other = practice.target
                let chosen: Glassware = other.glass == .highball ? .collins : .highball
                try other.apply(.glass(chosen), in: catalog)
                #expect(practice.served(other).glass == chosen)
            }
        }
    }

    @Test func everySimulatedCupKeepsItsTechniqueWhenSavedAndRehearsedFromEmpty() throws {
        for recipe in catalog.recipes {
            let brewed = try #require(CoastPractice(recipe, catalog: catalog)).target
            let saved = try #require(brewed.recipe(id: "personal_" + recipe.id, name: "Reprise", catalog: catalog))
            let data = try JSONEncoder().encode(saved)
            let copy = try JSONDecoder().decode(Recipe.self, from: data)
            let guide = try #require(CoastPractice(copy, catalog: catalog))
            let replay = try rehearse(guide, id: copy.id)
            #expect(replay.technique == brewed.technique, "\(copy.id)")
            #expect(replay.mixedCount == brewed.mixedCount, "\(copy.id)")
            #expect(replay.layer == brewed.layer, "\(copy.id)")
            #expect(replay.garnishes == brewed.garnishes, "\(copy.id)")
            #expect(replay.garnishSides == brewed.garnishSides, "\(copy.id)")
            let before = CoastPigment(brewed, catalog: catalog), after = CoastPigment(replay, catalog: catalog)
            #expect(before.foam == after.foam && before.crown == after.crown, "\(copy.id)")
            #expect(replay.mint == brewed.mint && replay.sugar == brewed.sugar, "\(copy.id)")
            #expect(replay.ice == brewed.ice && replay.glass == brewed.glass, "\(copy.id)")
            #expect(abs(replay.volume - brewed.volume) < 0.0001, "\(copy.id)")
        }
    }

    @Test func aRimDoesNotInterfereWithTheMuddlerOrSavedFruitPlacement() throws {
        for rim in [Garnish.saltRim, .sugarRim] {
            var cup = CoastCup()
            for action: CoastCup.Move in [.sugar(Amount(1, .cube)), .pour("lime_juice", 15),
                                          .muddle, .pour("white_rum", 45), .garnish(rim)] {
                try cup.apply(action, in: catalog)
            }
            try cup.place(.mint, side: 1, in: catalog)
            let recipe = try #require(cup.recipe(id: "personal_herbs", name: "Mint & lime", catalog: catalog))
            let guide = try #require(CoastPractice(recipe, catalog: catalog))
            var replay = try rehearse(guide, id: recipe.id)
            #expect(replay.sugar?.pressed == true && replay.garnishSides == ["mint": 1])
            try replay.place(.mint, side: -1, in: catalog)
            #expect(guide.finish(replay).garnishSides == ["mint": -1])
        }
    }

    @Test func aSplashThatBlendsTheFloatStaysBlendedInTheSavedRecipe() throws {
        var cup = CoastCup()
        try cup.apply(.pour("coffee", 60), in: catalog)
        try cup.apply(.pour("milk", 30), in: catalog)
        #expect(cup.layer == "milk")
        try cup.apply(.pour("coffee", 30), in: catalog)
        let saved = try #require(cup.recipe(id: "personal_latte", name: "Latte", catalog: catalog))
        let guide = try #require(CoastPractice(saved, catalog: catalog))
        let replay = try rehearse(guide, id: saved.id)
        #expect(cup.layer == nil && replay.layer == nil && replay.amount("coffee") == 90)
    }

    @Test func aPendingCreamOrSyrupIsNotAlwaysAFinalFloat() throws {
        for id in ["ramos_gin_fizz", "jack_rose", "tequila_sunrise", "white_russian"] {
            let source = try #require(catalog.recipe(id))
            let guide = try #require(CoastPractice(source, catalog: catalog))
            let key = id == "ramos_gin_fizz" || id == "white_russian" ? "cream" : "grenadine"
            var cup = guide.empty
            for step in guide.steps.prefix(while: { $0.key != key }) {
                if let value = step.ml { try cup.apply(.pour(IngredientID(step.key), value), in: catalog) }
                else if step.key == "ice" { try cup.apply(.ice(guide.target.ice), in: catalog) }
                else if step.key == "stir" { try cup.apply(.mix(.stir), in: catalog) }
            }
            let service = CoastService(practice: guide, cup: cup)
            #expect(service.next?.key == key, "\(id)")
            #expect(service.nextIsFloat == (id == "tequila_sunrise" || id == "white_russian"), "\(id)")
        }
    }
}
