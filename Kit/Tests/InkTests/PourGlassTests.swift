import Catalog
import Foundation
import Testing
@testable import Ink

/// A glass is filled in one order, by things that fall: ice, bottles, fruit, and then its picture.
struct PourGlassTests {
    private func glass(_ id: String) async throws -> PourGlass {
        let recipe = try #require(Catalog.shared.recipe(id)), drink = await PaintDrink.of(recipe, catalog: .shared)
        return PourGlass(try #require(drink), cells: 12)
    }

    /// Seconds until `done`, or nil.
    @discardableResult private func run(_ glass: PourGlass, held: Bool, most: Double, until done: () -> Bool = { false }) -> Double? {
        for frame in 0..<Int(most * 60) {
            if done() { return Double(frame) / 60 }
            // The page stops its clock at the first false, so nothing after it would be seen.
            guard glass.step(1 / 60, held: held, auto: false) else { return done() ? Double(frame) / 60 : nil }
        }
        return done() ? most : nil
    }

    /// Every fourth drink that does not keep its ice to itself.
    @concurrent private static func astray(_ drinks: [PaintDrink], _ lane: Int) async -> [String] {
        stride(from: lane, to: drinks.count, by: 4).compactMap { n in
            let glass = PourGlass(drinks[n], cells: 8)
            glass.hold(at: nil)
            for _ in 0..<150 {
                _ = glass.step(1 / 60, held: true, auto: false)
                for lump in glass.ice where lump.isIn {
                    let beside = hypot(lump.at.x - glass.middle(lump.at.y), lump.at.z) + lump.half - glass.halfWidth(lump.at.y)
                    guard beside < 0.03, lump.at.y < 1 else { return drinks[n].id }
                }
            }
            return glass.poured > 0 ? nil : drinks[n].id
        }
    }

    /// Lumps that land in one another must not throw each other out, however many come at once.
    @MainActor @Test func iceStaysInsideTheGlass() async {
        let drinks = Catalog.shared.recipes.compactMap { PaintDrink.of($0, catalog: .shared) }.filter(\.hasIce)
        #expect(drinks.count > 200)
        async let a = Self.astray(drinks, 0), b = Self.astray(drinks, 1), c = Self.astray(drinks, 2), d = Self.astray(drinks, 3)
        let astray = await a + b + c + d
        #expect(astray.isEmpty, "\(astray)")
    }

    /// Ten bottles take no longer than a finger can be held down for.
    @Test func aLongRecipeIsPouredInOneBreath() async throws {
        for id in ["zombie", "long_island_iced_tea", "singapore_sling"] {
            let glass = try await glass(id)
            glass.hold(at: nil)
            #expect(run(glass, held: true, most: 10.5) { glass.poured >= 1 } != nil, "\(id)")
        }
    }

    @MainActor @Test func everyPrintWasMeasured() {
        for recipe in Catalog.shared.recipes {
            guard let drink = PaintDrink.of(recipe, catalog: .shared) else { continue }
            let rest = drink.rest
            #expect(PaintRest.all[recipe.id] != nil, "\(recipe.id)")
            #expect(rest.colours.count == 16 && rest.rim.count == 4 && rest.rim[2] > 0.03, "\(recipe.id)")
            #expect(rest.fruit.count <= 4 && rest.fruit.allSatisfy { $0[0] < $0[2] && $0[1] < $0[3] }, "\(recipe.id)")
            #expect(drink.hasIce == ![.none, .hot].contains(recipe.ice) && drink.ice.count <= 16, "\(recipe.id)")
            #expect(drink.washes.count <= 12, "\(recipe.id)")
        }
    }

    @Test func iceComesBeforeTheFirstBottleAndFruitAfterTheLast() async throws {
        let glass = try await glass("negroni")
        #expect(!glass.ice.contains { $0.isIn } && glass.wash == 0 && !glass.fruit.contains { $0.isOn })
        glass.hold(at: nil)
        try #require(run(glass, held: true, most: 1) { glass.isIcing } != nil)
        #expect(glass.poured == 0)
        try #require(run(glass, held: true, most: 3) { glass.poured > 0 } != nil)
        #expect(glass.ice.allSatisfy { $0.isIn } && glass.gate == 0)
        try #require(run(glass, held: true, most: 12) { glass.poured >= 1 } != nil)
        #expect(!glass.fruit.contains { $0.isOn } && glass.gate == 0)
        glass.release()
        try #require(run(glass, held: false, most: 8) { glass.gate >= 1 && glass.loose == 0 } != nil)
        #expect(glass.fruit.allSatisfy { $0.isOn && $0.up == 0 })
        #expect(glass.drain().contains(.chime))
    }

    @Test func theLastDropsFallByThemselves() async throws {
        let glass = try await glass("singapore_sling")
        glass.hold(at: nil)
        try #require(run(glass, held: true, most: 12) { glass.poured > 0.98 } != nil)
        glass.release()
        #expect(run(glass, held: false, most: 6) { glass.gate >= 1 } != nil)
    }

    @Test func aTapPutsTheIceInAndTheClockStops() async throws {
        let glass = try await glass("gin_tonic")
        #expect(glass.tap())
        try #require(run(glass, held: false, most: 6) { glass.ice.allSatisfy { $0.isIn } && !glass.isIcing } != nil)
        #expect(glass.poured == 0)
        run(glass, held: false, most: 6)
        #expect(glass.step(1 / 60, held: false, auto: false) == false)
        // Straight up there is nothing to put in, and a drop shows that it pours.
        let straight = try await self.glass("adonis")
        #expect(straight.tap() == false)
    }

    @Test func theIceOutlastsTheDrink() async throws {
        let glass = try await glass("old_fashioned")
        glass.full(painted: true)
        #expect(glass.step(1 / 60, held: false, auto: false) == false)
        glass.hold(at: nil)
        try #require(run(glass, held: true, most: 3) { glass.poured == 0 } != nil)
        #expect(glass.ice.allSatisfy { $0.isIn })
        try #require(run(glass, held: true, most: 2) { glass.poured > 0 } != nil)
        try #require(run(glass, held: true, most: 12) { glass.poured >= 1 } != nil)
        // The finger is still down: the picture comes up under it all the same, and is not drunk again.
        try #require(run(glass, held: true, most: 10) { glass.gate >= 1 && glass.loose == 0 } != nil)
        run(glass, held: true, most: 3)
        #expect(glass.poured >= 1 && glass.loose == 0)
        #expect(glass.ice.allSatisfy { abs($0.at.x - $0.home.x) < 0.03 && abs($0.at.y - $0.home.y) < 0.03 }, "Back where the picture has it")
    }

    /// A finger that lay on the finished picture and went away again, or on to pull or to turn the page, has poured nothing.
    @Test(arguments: [0.1, 0.5, 0.9, 1.3]) func aRestingFingerLosesNothing(_ seconds: Double) async throws {
        let glass = try await glass("negroni")
        glass.full(painted: true)
        glass.hold(at: nil)
        run(glass, held: true, most: seconds) { glass.hasLanded }
        try #require(!glass.hasLanded)
        glass.release()
        run(glass, held: false, most: 4)
        #expect(glass.poured == 1 && glass.gate == 1 && !glass.isReturning)
        #expect(glass.fruit.allSatisfy { $0.isOn && $0.there == 1 })
        #expect(!glass.isOwn, "It is still not one's own to stir")
    }

    @Test func whatOneHasPouredIsOnesOwn() async throws {
        let glass = try await glass("negroni")
        #expect(!glass.isOwn && !glass.hasLanded)
        glass.hold(at: nil)
        try #require(run(glass, held: true, most: 6) { glass.poured > 0.1 } != nil)
        #expect(glass.isOwn && glass.hasLanded)
        glass.release()
        let left = glass.poured
        run(glass, held: false, most: 2)
        #expect(glass.poured >= left && glass.poured < 0.5, "Once something is in, it stays")
        glass.empty()
        #expect(!glass.isOwn)
    }

    @MainActor @Test func twoGlassesAreFilledOneAfterTheOther() throws {
        let recipe = try #require(Catalog.shared.recipe("pickleback")), drink = try #require(PaintDrink.of(recipe, catalog: .shared))
        #expect(drink.side(at: 0) == 0 && drink.side(at: 0.95) == 1)
        let first = drink.marks[0], full = drink.levels.last ?? 0
        #expect(drink.sides(first * 0.5).1 > 1, "The second is still empty")
        #expect(abs(drink.sides(first).0 - full) < 0.001 && abs(drink.sides(1).1 - full) < 0.001)
        #expect(abs(drink.sides(1).0 - full) < 0.001)
    }

    /// Layers lie where the picture has them, and go in from the bottom up.
    @MainActor @Test func layersLieWhereThePictureHasThem() throws {
        func of(_ id: String) throws -> PaintDrink {
            let recipe = try #require(Catalog.shared.recipe(id))
            return try #require(PaintDrink.of(recipe, catalog: .shared))
        }
        let shot = try of("b52")
        #expect(shot.floats == [false, true, true])
        for id in ["irish_coffee", "new_york_sour", "dark_n_stormy", "espresso_tonic"] {
            let drink = try of(id)
            #expect(drink.floats.last == true && drink.floats.dropLast().allSatisfy { !$0 }, "\(id)")
            // Nothing jumps up at the end: the lower layer fills its part of the glass by itself.
            #expect(drink.height(drink.marks[drink.marks.count - 2]) > 0.3, "\(id)")
        }
        // Cream runs down into the coffee instead of lying on it.
        let russian = try of("white_russian")
        #expect(russian.floats.allSatisfy { !$0 } && russian.met(1) == 1 && russian.met(0.1) == 0)
        let negroni = try of("negroni")
        #expect(negroni.met(0.5) == nil)
    }

    @Test func aStirredDrinkComesToRest() async throws {
        let glass = try await glass("negroni")
        glass.full(painted: true)
        for k in 0..<40 { glass.stir(0.5, glass.level + 0.06, k % 20 < 10 ? 1.2 : -1.2, 0); _ = glass.step(1 / 60, held: false, auto: false) }
        #expect(glass.loose > 0 && glass.water.energy > 0)
        #expect(run(glass, held: false, most: 8) { glass.loose == 0 } != nil)
        run(glass, held: false, most: 3)
        #expect(glass.step(1 / 60, held: false, auto: false) == false)
    }

    /// Every kind of ice and glass is filled within the time a hand has patience for, and lies still afterwards.
    @Test(arguments: ["mojito", "moscow_mule", "godfather", "b52", "irish_coffee", "miami_vice", "scorpion_bowl", "tequila_sunrise", "margarita", "pousse_cafe"])
    func everyKindOfDrinkIsPouredToTheEnd(_ id: String) async throws {
        guard Catalog.shared.recipe(id) != nil else { return }
        let glass = try await glass(id)
        glass.hold(at: nil)
        try #require(run(glass, held: true, most: 15) { glass.poured >= 1 } != nil)
        glass.release()
        try #require(run(glass, held: false, most: 10) { glass.gate >= 1 && glass.loose == 0 } != nil)
        run(glass, held: false, most: 5)
        #expect(glass.step(1 / 60, held: false, auto: false) == false)
    }

    @Test func withoutMotionNothingFalls() async throws {
        let glass = try await glass("singapore_sling")
        glass.isStill = true
        glass.hold(at: nil)
        run(glass, held: true, most: 1)
        #expect(glass.ice.allSatisfy { $0.isIn })
        // What will float later lies at the bottom until there is something to float in.
        var above = 0.0
        #expect(run(glass, held: true, most: 12) {
            for lump in glass.ice where glass.poured > 0.05 { above = max(above, glass.level - lump.at.y - lump.half * 1.8) }
            return glass.poured >= 1
        } != nil)
        #expect(above < 0.12, "Ice stands \(above) over the drink")
        #expect(glass.ice.allSatisfy { abs($0.at.x - $0.home.x) < 0.001 && abs($0.at.y - $0.home.y) < 0.001 })
        #expect(run(glass, held: false, most: 4) { glass.gate >= 1 } != nil)
    }
}
