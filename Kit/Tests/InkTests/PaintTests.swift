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

    @Test func aFingerRestingOnAFullGlassCountsNothing() async throws {
        let stage = try await stage("negroni")
        stage.finish()
        run(stage, seconds: 6)
        let fills = stage.fills
        stage.hold()
        run(stage, seconds: 0.6)
        #expect(!stage.hasLanded)
        stage.release()
        run(stage, seconds: 4)
        #expect(stage.poured == 1 && stage.fills == fills && !stage.isEmptying)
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

    /// Turns the page and lets the next glass come to rest.
    private func turn(_ stage: PaintStage, to id: String, entrance: PaintStage.Entrance = .wet, rest: Double = 6) async throws {
        stage.turn(to: try drink(id), direction: 1, entrance: entrance)
        for _ in 0..<400 where stage.isTurning {
            stage.step(1 / 60)
            try await Task.sleep(for: .milliseconds(10))
        }
        run(stage, seconds: rest)
    }

    @Test func aGlassNobodyPouredComesBackEmpty() async throws {
        let stage = try await stage("negroni")
        try await turn(stage, to: "bramble")
        #expect(stage.poured == 1)
        try await turn(stage, to: "negroni", entrance: .waiting)
        #expect(stage.drink?.id == "negroni" && stage.poured == 0 && stage.fills == 0)
        stage.settle(still: true)
        stage.turn(to: try drink("bramble"), direction: 1)
        #expect(stage.poured == 1)
        stage.turn(to: try drink("negroni"), direction: -1, entrance: .waiting)
        #expect(stage.poured == 0, "Without motion it waits too")
    }

    /// The finger's way says little about a glass that is still sliding: where it stands and where it is going decide.
    @Test func anArrivingGlassDrawnToTheMiddleStays() async throws {
        let stage = try await stage("negroni")
        try await turn(stage, to: "bramble", rest: 0)
        #expect(stage.pose.x > 0.5, "It comes in from the right")
        let from = stage.pose.x
        stage.drag(0)
        #expect(stage.pose.x == from, "Caught, it stands where it was")
        for n in 1...8 { stage.drag(-(from - 0.05) * Double(n) / 8); stage.step(1 / 60) }
        #expect(stage.endDrag(-(from - 0.05), speed: -1.5) == nil, "Drawn to its place it is not thrown out again")
        run(stage, seconds: 3)
        #expect(stage.drink?.id == "bramble" && abs(stage.pose.x) < 0.001)
    }

    @Test func aLeavingGlassCanBeCaught() async throws {
        let stage = try await stage("negroni"), next = try drink("bramble")
        stage.turn(to: next, direction: 1)
        for _ in 0..<8 { stage.step(1 / 60) }
        let out = stage.pose.x
        #expect(out < -0.05 && out > -0.9)
        stage.drag(0)
        #expect(!stage.isTurning && stage.pose.x == out)
        #expect(stage.endDrag(0.02, speed: 2) == nil)
        run(stage, seconds: 3)
        #expect(stage.drink?.id == "negroni" && abs(stage.pose.x) < 0.001, "Drawn back, it stays")

        // Let go the way it was going, it goes on to the same drink; thrown again, it asks for the one after.
        for (offset, speed, asks) in [(0.0, -1.0, false), (-0.25, -3.0, true)] {
            stage.turn(to: next, direction: 1)
            for _ in 0..<10 { stage.step(1 / 60) }
            stage.drag(0)
            stage.drag(offset)
            let way = stage.endDrag(offset, speed: speed)
            #expect((way == 1) == asks)
            #expect(stage.isTurning && stage.heading?.id == next.id)
            stage.drag(0)
            stage.endDrag(0.3, speed: 6)
            run(stage, seconds: 3)
        }
    }

    /// A flick may reach the page as a single event, before the glass has moved at all.
    @Test func aFlickTurnsEvenWhereTheGlassHasNotFollowed() async throws {
        let stage = try await stage("negroni")
        for (offset, speed, way) in [(0.5, 0.0, -1.0), (-0.5, 0, 1), (0.1, 2, -1)] {
            stage.drag(offset)
            #expect(stage.endDrag(offset, speed: speed) == way)
        }
        stage.drag(0.3)
        #expect(stage.endDrag(0.3, speed: -2) == nil, "Thrown back at the last moment")
        stage.drag(0.1)
        #expect(stage.endDrag(0.1, speed: 0.1) == nil)
    }

    /// What is said under a full glass waits for the last of the fruit.
    @Test(arguments: ["mojito", "negroni", "bramble"]) func theWordsWaitForTheLastGarnish(_ id: String) async throws {
        let stage = try await stage(id)
        stage.hold()
        var calls = 0, busy = false
        for _ in 0..<(30 * 60) {
            stage.step(1 / 60)
            let now = stage.isBusy
            if stage.poured >= 0.999, busy, !now { calls += 1; #expect(stage.fills == 1) }
            if stage.poured >= 0.999, stage.fills == 0 { #expect(now, "Full, and still at work") }
            if stage.poured >= 0.999 { stage.release() }
            busy = now
        }
        #expect(calls == 1 && stage.fills == 1)
    }
}
