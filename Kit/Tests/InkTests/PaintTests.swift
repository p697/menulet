import Catalog
import Foundation
import Testing
@testable import Ink

/// Pouring a drink is painting it. These hold the paint to the recipe and the glass to its cut.
@MainActor struct PaintTests {
    private let catalog = Catalog.shared

    @Test func everyPrintHasACutToFill() {
        let printed = catalog.recipes.filter { FolioPlate.original(for: $0) != nil }
        #expect(!printed.isEmpty)
        for recipe in printed {
            guard let drink = PaintDrink.of(recipe, catalog: catalog) else { Issue.record("\(recipe.id) has no cut"); continue }
            #expect(zip(drink.levels, drink.levels.dropFirst()).allSatisfy { $0 >= $1 }, "\(recipe.id) fills upwards")
            #expect(drink.cut.profile.contains { $0[1] > 1 }, "\(recipe.id) has room for a drink")
            #expect(drink.cut.top < drink.cut.foot)
            // A tumbler has a base as thick as its kind of glass and no more: the drink stands in it and never hangs above.
            if let kind = [Glassware.highball: 3.0...12, .collins: 3...12, .rocks: 2...18, .shot: 8...18][recipe.glass], let floor = drink.cut.profile.last {
                let base = drink.cut.foot - floor[0] - floor[3] * floor[1]
                #expect(kind.contains(base), "\(recipe.id) stands \(base) above the table")
            }
            // The narrow page of a closed iPhone Duo: no garnish runs into the upright name.
            let page = CGRect(x: 0, y: 122, width: 366, height: 290), stand = PaintStand(drink, in: page, fade: 0, aside: 46)
            #expect(stand.center.x + (drink.cut.right / 100 - 0.5) * stand.side <= page.maxX - 45, "\(recipe.id) leaves its name alone")
            #expect(drink.paints.count == recipe.items.filter { !$0.optional }.count)
            #expect(Bundle.drinkArt.url(forResource: recipe.id, withExtension: "webp", subdirectory: "Coast/pour") != nil, "\(recipe.id)")
        }
    }

    @Test func paintGoesInByTheRecipe() throws {
        let negroni = try #require(catalog.recipe("negroni"))
        let drink = try #require(PaintDrink.of(negroni, catalog: catalog))
        #expect(drink.index(at: 0) == 0)
        #expect(drink.index(at: 0.5) == 1)
        #expect(drink.index(at: 1) == 2)
        #expect(abs(drink.share(of: 1, poured: 0.5) - 0.5) < 0.01)
        #expect(drink.share(of: 2, poured: 0.5) == 0)
        #expect(PaintDrink.positions(of: negroni.items, in: drink).count == drink.paints.count)
    }

    private func drink(_ id: String) throws -> PaintDrink {
        let recipe = try #require(catalog.recipe(id))
        return try #require(PaintDrink.of(recipe, catalog: catalog))
    }

    private func stage(_ id: String) async throws -> PaintStage {
        let stage = PaintStage(cells: 12)
        stage.show(try drink(id), entrance: .pencil)
        for _ in 0..<400 where stage.sheet == nil { try await Task.sleep(for: .milliseconds(20)) }
        _ = try #require(stage.sheet)
        return stage
    }

    private func run(_ stage: PaintStage, seconds: Double) {
        for _ in 0..<Int(seconds * 60) where !stage.step(1 / 60) { return }
    }

    @Test func holdingPoursAndLettingGoWaits() async throws {
        let stage = try await stage("negroni")
        #expect(stage.poured == 0)
        stage.hold()
        run(stage, seconds: 4)
        #expect(stage.pouring != nil)
        stage.release()
        run(stage, seconds: 1)
        let half = stage.poured
        #expect(half > 0.2 && half < 0.8)
        #expect(stage.pouring == nil)
        run(stage, seconds: 6)
        #expect(stage.poured == half)
        #expect(stage.step(1 / 60) == false, "A glass left alone stops the clock")

        stage.hold()
        run(stage, seconds: 9)
        #expect(stage.poured == 1)
        #expect(stage.isPractised)
        stage.release()
        run(stage, seconds: 8)
        #expect(stage.step(1 / 60) == false)

        // Held again, a finished drink starts over.
        stage.hold()
        run(stage, seconds: 2)
        #expect(stage.poured > 0 && stage.poured < 0.4)
        stage.finish()
        #expect(stage.poured == 1)
        #expect(stage.isPractised)
    }

    @Test func choosingAMenuNamePoursAgainAndHonoursReducedMotion() async throws {
        let stage = try await stage("negroni")
        let selected = try drink("negroni")
        stage.pourFromMenu(selected, reduceMotion: false)
        run(stage, seconds: 12)
        #expect(stage.poured == 1)
        stage.pourFromMenu(selected, reduceMotion: false)
        #expect(stage.poured == 0)
        run(stage, seconds: 2)
        #expect(stage.poured > 0 && stage.poured < 1)
        stage.pourFromMenu(selected, reduceMotion: true)
        #expect(stage.poured == 1)
        #expect(stage.pouring == nil)
    }

    @Test func onlyAGlassFilledByHandCounts() async throws {
        let stage = try await stage("negroni")
        #expect(stage.fills == 0)
        // Full on arrival, or poured by the page: nobody did that.
        stage.pourFromMenu(try drink("negroni"), reduceMotion: false)
        run(stage, seconds: 16)
        #expect(stage.poured == 1 && stage.fills == 0)
        stage.show(try drink("bramble"), entrance: .waiting)
        try await Task.sleep(for: .milliseconds(400))
        #expect(stage.poured == 0)
        stage.finish()
        #expect(stage.fills == 1)
        stage.finish()
        #expect(stage.fills == 1)
    }

    @Test func aWaitingGlassIsEmptyWithReducedMotionToo() async throws {
        let stage = PaintStage()
        stage.appear(still: true)
        stage.show(try drink("negroni"), entrance: .waiting)
        #expect(stage.poured == 0)
    }

    @Test func turningBringsInAFinishedDrink() async throws {
        let stage = try await stage("negroni")
        let next = try drink("bramble")
        stage.turn(to: next, direction: 1)
        #expect(stage.isTurning)
        for _ in 0..<400 where stage.isTurning {
            stage.step(1 / 60)
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(stage.drink?.id == "bramble")
        run(stage, seconds: 6)
        #expect(stage.poured == 1)
        #expect(abs(stage.pose.x) < 0.001)
        #expect(stage.step(1 / 60) == false)
    }
}
