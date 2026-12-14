import Catalog
import Engine
import Testing

struct CoastDiscoveryTests {
    let catalog = Catalog.shared

    private func glass(_ rows: [(IngredientID, Double)]) throws -> CoastCup {
        var cup = CoastCup(glass: .highball)
        for row in rows { try cup.apply(.pour(row.0, row.1), in: catalog) }
        return cup
    }

    @Test func oneMoreIngredientFollowsThePlayerAndNeverRewritesTheirGlass() throws {
        for portion: Double in [15, 30, 45] {
            var cup = try glass([("gin", portion), ("campari", portion)])
            let clue = try #require(CoastDiscovery.recognize(cup)?.addition)
            #expect(clue.id == "sweet_vermouth" && clue.ml == portion)
            try cup.apply(.pour(clue.id, clue.ml), in: catalog)
            let discovered = try #require(CoastDiscovery.recognize(cup))
            #expect(discovered.recipe.id == "negroni" && discovered.addition == nil && discovered.sameRatio)
        }
        let unbalanced = try glass([("gin", 10), ("campari", 110)])
        #expect(CoastDiscovery.recognize(unbalanced) == nil)
    }

    @Test func finishWithThePlayersPourAndNeverReplaceTheirChosenFruit() throws {
        for portion: Double in [15, 30, 45] {
            var cup = try glass([("gin", portion), ("campari", portion), ("sweet_vermouth", portion)])
            let moves: [CoastCup.Move] = [.glass(.rocks), .ice(.bigCube), .mix(.stir), .garnish(.orangeSlice)]
            for move in moves {
                let match = try #require(CoastDiscovery.recognize(cup))
                #expect(match.finishing == move)
                try cup.apply(move, in: catalog)
            }
            #expect(CoastDiscovery.recognize(cup)?.finishing == nil)
            #expect(cup.volume == 3 * portion)
            try cup.apply(.garnish(.grapefruitSlice), in: catalog)
            #expect(CoastDiscovery.recognize(cup)?.finishing == nil)
        }
        let large = try glass([("gin", 60), ("campari", 60), ("sweet_vermouth", 60)])
        #expect(CoastDiscovery.recognize(large)?.finishing == nil)
        let unbalanced = try glass([("gin", 15), ("campari", 30), ("sweet_vermouth", 45)])
        #expect(CoastDiscovery.recognize(unbalanced)?.finishing == nil)
    }

    @Test func anExistingDrinkTakesPriorityAndRatiosHaveToEarnTheirLabel() throws {
        let screwdriver = try glass([("vodka", 30), ("orange_juice", 60)])
        let match = try #require(CoastDiscovery.recognize(screwdriver))
        #expect(match.recipe.id == "screwdriver" && match.sameRatio && match.addition == nil)
        let other = try glass([("orange_juice", 45), ("vodka", 40)])
        let similar = try #require(CoastDiscovery.recognize(other))
        #expect(similar.recipe.id == match.recipe.id && !similar.sameRatio && similar.addition == nil)
        let full = try glass([("gin", 180), ("campari", 180)])
        #expect(CoastDiscovery.recognize(full) == nil)
    }

    @Test func aZeroProofGlassNeverReceivesAClueToAddAlcohol() throws {
        let plain = try glass([("orange_juice", 90), ("grenadine", 15)])
        #expect(CoastDiscovery.recognize(plain) == nil)
        let starter = try glass([("orange_juice", 90)])
        #expect(CoastDiscovery.recognize(starter) == nil)
        var checked = 0
        for recipe in catalog.recipes {
            let required = recipe.items.filter { !$0.optional }
            guard (2...6).contains(required.count), required.allSatisfy({ $0.amount.millilitres != nil }),
                  Set(required.map(\.ingredient)).count == required.count,
                  PreparationProgram.bundled[recipe.id]?.operations.contains(where: { $0.target == .sidecar || $0.kind == .rinse }) == false
            else { continue }
            let keys = required.map(\.ingredient)
            let candidates = CoastOrder.discoveries(for: keys)
            #expect(candidates.contains(recipe.id) && candidates.count <= 12)
            for missing in keys where keys.count > 2 {
                let present = keys.filter { $0 != missing }
                let choices = CoastOrder.discoveries(for: present)
                #expect(choices.contains(recipe.id) && choices.count <= 12)
                if present.contains(where: catalog.containsAlcohol) { continue }
                guard let cup = try? glass(present.map { ($0, 30) }) else { continue }
                if let match = CoastDiscovery.recognize(cup) { #expect(match.recipe.isNonAlcoholic) }
                checked += 1
            }
        }
        #expect(checked > 0)
    }
}
