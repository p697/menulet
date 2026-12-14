import Catalog
import Engine
import Foundation
import Testing

struct CoastTests {
    let catalog = Catalog.shared

    private func mix(_ order: CoastOrder) throws -> CoastCup {
        var cup = CoastCup(order: order)
        for (index, step) in order.steps.enumerated() {
            let progress = CoastService(order: order, cup: cup)
            #expect(progress.completed == index)
            #expect(progress.next == step)
            #expect(progress.correction == nil)
            if let ml = step.ml {
                try cup.apply(.pour(IngredientID(step.key), ml), in: catalog)
            } else if let garnish = Garnish(rawValue: step.key) {
                try cup.apply(.garnish(garnish), in: catalog)
            } else {
                switch step.key {
                case "stir": try cup.apply(.mix(.stir), in: catalog)
                case "shake": try cup.apply(.mix(.shake), in: catalog)
                case "ice": try cup.apply(.ice(order.ice), in: catalog)
                default: Issue.record("Unknown move \(step.key)")
                }
            }
            #expect(cup.isValid(in: catalog))
        }
        return cup
    }

    @Test func everyVisitCanBePlayedSavedAndRevisited() throws {
        let book = CoastOrder.all
        #expect(book.count == 12)
        #expect(Set(book.map(\.id)).count == book.count)
        var collection = CoastCollection()
        for order in book {
            #expect(CoastOrder.guests.indices.contains(order.guest))
            #expect(collection.firstUnserved == order)
            let cup = try mix(order)
            #expect(CoastService(order: order, cup: cup).ready)
            let award = collection.serve(order, cup: cup, measured: true, fromMemory: false)
            #expect(award == [.served, .measured])
            #expect(collection.serve(order, cup: cup, measured: true, fromMemory: true) == .fromMemory)
            let recipe = try #require(cup.recipe(id: "personal_test", name: order.name, catalog: catalog))
            #expect(recipe.items.count == cup.measures.count)
            #expect(abs(StrengthEstimator(catalog: catalog).estimate(recipe).abv - CoastPigment(cup, catalog: catalog).abv) < 0.00001)
            #expect(recipe.isPersonal && !recipe.steps.isEmpty)
            #expect(recipe.isNonAlcoholic == ["violet", "dawn", "orchard", "lagoon"].contains(order.id))
            #expect(try JSONDecoder().decode(Recipe.self, from: JSONEncoder().encode(recipe)) == recipe)
            let restored = CoastCup.remix(recipe, in: catalog)
            #expect(restored.cup.volume == cup.volume)
            #expect(restored.cup.technique == cup.technique, "\(order.id)")
            #expect(restored.cup.mixedCount == cup.mixedCount, "\(order.id)")
            #expect(restored.cup.layer == cup.layer)
            #expect(restored.cup.garnishes == cup.garnishes)
            #expect(restored.cup.isValid(in: catalog))
        }
        #expect(collection.servedCount == book.count)
        #expect(collection.firstUnserved == nil)
        let last = try #require(book.last)
        #expect(collection.after(last) == book.first)
    }

    @Test func purplesAndFloatsChangeWithAmountAndTechnique() throws {
        let first = try #require(CoastOrder.all.first)
        var cup = CoastCup(order: first)
        let blue = CoastPigment(cup, catalog: catalog)
        try cup.apply(.pour("lemon_juice", 8), in: catalog)
        let lilac = CoastPigment(cup, catalog: catalog)
        try cup.apply(.pour("lemon_juice", 7), in: catalog)
        let violet = CoastPigment(cup, catalog: catalog)
        #expect(blue.upper != lilac.upper)
        #expect(lilac.upper != violet.upper)
        #expect(violet.abv == 0 && violet.lower == nil)
        try cup.apply(.pour("soda_water", 60), in: catalog)
        #expect(CoastPigment(cup, catalog: catalog).fizz > 0)
        #expect(throws: CoastCup.Issue.bubbles) { try cup.apply(.mix(.shake), in: catalog) }
        let sunrise = try #require(CoastOrder.all.first(where: { $0.id == "tequila_sunrise" }))
        var layered = try mix(sunrise)
        #expect(layered.layer == "grenadine")
        #expect(CoastPigment(layered, catalog: catalog).lowerFraction < 0.5)
        try layered.apply(.mix(.stir), in: catalog)
        #expect(CoastPigment(layered, catalog: catalog).lower == nil)
        #expect(CoastService(order: sunrise, cup: layered).correction == .layer)
        let russian = try mix(#require(CoastOrder.all.first { $0.id == "white_russian" }))
        #expect(CoastPigment(russian, catalog: catalog).lowerFraction > 0.5)
    }

    @Test func curaçaoKeepsItsBlueEvenInPineappleAndCoconut() throws {
        for id in ["blue_hawaiian", "blue_lagoon", "angelo_azzurro"] {
            let recipe = try #require(catalog.recipe(id))
            let cup = CoastCup.remix(recipe, in: catalog).cup
            let color = CoastPigment(cup, catalog: catalog).upper
            let rgb = try #require(Int(color.dropFirst(), radix: 16))
            #expect((rgb & 255) > ((rgb >> 8) & 255), "\(id) \(color)")
            #expect(((rgb >> 8) & 255) > ((rgb >> 16) & 255), "\(id) \(color)")
        }
    }

    @Test func noLostLiquidOrNegativeSpace() throws {
        var cup = CoastCup()
        try cup.apply(.pour("soda_water", 316), in: catalog)
        #expect(throws: CoastCup.Issue.full) { try cup.apply(.ice(.cubes), in: catalog) }
        #expect(throws: CoastCup.Issue.full) { try cup.apply(.glass(.rocks), in: catalog) }
        #expect(throws: CoastCup.Issue.full) { try cup.apply(.pour("gin", 45), in: catalog) }
        #expect(throws: CoastCup.Issue.invalid) { try cup.apply(.measure("soda_water", -.infinity), in: catalog) }
        #expect(cup.volume == 316 && cup.glass == .highball && cup.ice == .none)
        try cup.apply(.measure("soda_water", 0), in: catalog)
        #expect(cup.measures.isEmpty)
        #expect(throws: CoastCup.Issue.empty) { try cup.apply(.garnish(.cherry), in: catalog) }
        try cup.apply(.garnish(.saltRim), in: catalog)
        #expect(cup.isValid(in: catalog))
    }

    @Test func slowPourIsContinuousAndIndependentOfRefreshRate() {
        for dose in [1.0, 10, 15, 30, 45, 90, 120] {
            var previous = 0.0
            var near = 0
            for frame in 0...600 {
                let ml = CoastFlow.heldVolume(elapsed: Double(frame) / 120, aim: dose, room: 170)
                #expect(ml >= previous && ml <= 170)
                #expect(ml - previous < 0.6)
                if CoastFlow.release(ml, aim: dose, room: 170) == dose { near += 1 }
                previous = ml
            }
            #expect(near >= 45)
        }
    }

    @Test func noCatalogRecipeProducesAnInvalidGlass() {
        for recipe in catalog.recipes {
            let sandbox = CoastCup.remix(recipe, in: catalog)
            #expect(sandbox.cup.isValid(in: catalog), "\(recipe.id)")
            #expect(sandbox.cup.volume > 0 || sandbox.simplified, "\(recipe.id)")
        }
    }

    @Test func garnishPlacementSurvivesRecipeAndDraftRoundTrips() throws {
        var cup = CoastCup()
        try cup.apply(.pour("soda_water", 120), in: catalog)
        let old = try JSONEncoder().encode(cup)
        #expect(!String(decoding: old, as: UTF8.self).contains("garnishSides"))
        #expect(try JSONDecoder().decode(CoastCup.self, from: old).garnishSides == nil)
        #expect(throws: CoastCup.Issue.invalid) { try cup.place(.olive, side: -1, in: catalog) }
        #expect(throws: CoastCup.Issue.invalid) { try cup.place(.mint, side: 0, in: catalog) }
        try cup.place(.mint, side: 1, in: catalog)
        try cup.place(.orangeSlice, side: -1, in: catalog)
        let stored = try #require(cup.recipe(id: "personal_citrus", name: "A sprig", catalog: catalog))
        let read = try JSONDecoder().decode(Recipe.self, from: JSONEncoder().encode(stored))
        #expect(read.look.garnishSides == ["mint": 1, "orangeSlice": -1])
        let remixed = CoastCup.remix(read, in: catalog).cup
        #expect(remixed.garnishes == cup.garnishes)
        #expect(remixed.garnishSides == cup.garnishSides)
        try cup.apply(.garnish(.orangeWheel), in: catalog)
        #expect(cup.garnishSides == ["mint": 1])
        try cup.apply(.remove(.mint), in: catalog)
        #expect(cup.garnishSides == nil)
        try cup.apply(.garnish(.olive), in: catalog)
        try cup.apply(.garnish(.candiedGinger), in: catalog)
        #expect(cup.garnishes == [.orangeWheel, .candiedGinger])
        #expect(cup.isValid(in: catalog))
    }

    @Test func physicalOrderIsCorrectAcrossBothPlatforms() throws {
        let scores = PreparationProgram.bundled
        let spritz = try #require(scores["spritz"])
        #expect(spritz.operations.compactMap(\.ingredient) == [0, 1, 2])
        let margarita = try #require(scores["margarita"])
        #expect(margarita.operations.prefix(2).map(\.kind) == [.chill, .rim])
        #expect(margarita.operations.filter { $0.ingredient == 0 }.map(\.kind) == [.rim])
        #expect(scores["scorpion_bowl"]?.operations.last?.kind == .dump)
        for recipe in ["boulevardier", "manhattan", "rob_roy", "vieux_carre"] {
            let score = try #require(scores[recipe])
            #expect(score.operations.first { $0.kind == .ice || $0.kind == .pour }?.kind == .ice)
        }
    }
}
