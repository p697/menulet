import Catalog
import CoreGraphics
import Engine
import Testing
@testable import Screens

/// What the colour card says in words.
struct ColourWallTests {
    @Test func aFewNamesStandBesideTheirDropsAndClearOfEachOther() {
        let sheet = CGRect(x: 14, y: 64, width: 362, height: 600), cell = 23.0
        for seed in 0..<400 {
            var state = UInt64(seed) &* 2_862_933_555_777_941_757 &+ 3_037_000_493
            func next(_ bound: Int) -> Int { state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int(state >> 33) % bound }
            var spots = Set<[Int]>()
            while spots.count < DropNames.few { spots.insert([next(15), next(26)]) }
            let centers = spots.sorted { ($0[1], $0[0]) < ($1[1], $1[0]) }.map { CGPoint(x: sheet.minX + (Double($0[0]) + 0.5) * cell, y: sheet.minY + (Double($0[1]) + 0.5) * cell) }
            let sizes = centers.map { _ in CGSize(width: Double(40 + next(130)), height: 20) }
            let places = DropNames.places(for: sizes, at: centers, cell: cell, sheet: sheet)
            for (index, place) in places.enumerated() {
                #expect(place.minX >= sheet.minX - 6 && place.maxX <= sheet.maxX + 6)
                let others = places.indices.filter { $0 != index && places[$0].intersects(place) }
                #expect(others.isEmpty, "seed \(seed)")
            }
        }
    }

    @Test func everydayThingsAreOfferedBeforeAnythingIsBought() {
        func stands(_ owned: Set<IngredientID>, _ gain: Int?) -> Bool { EverydayOffer.stands(ColourPantry(pantry: Pantry(owned: owned), everyday: gain)) }
        let offered = stands(["white_rum"], 8), counting = stands(["white_rum"], nil), useless = stands(["white_rum"], 0)
        let bare = stands([], nil), nearlyThere = stands(Set(Kitchen.items().dropLast(3)), 2)
        #expect(offered)
        #expect(counting, "Also while it is being counted")
        #expect(bare, "An empty shelf begins with them")
        #expect(!useless && !nearlyThere)
    }

    @Test func everyLightHasItsDrinks() throws {
        let menu = MenuBuilder(catalog: .shared).menu(for: Pantry(owned: ["gin", "tonic_water"]), includesNonAlcoholic: true)
        let model = MenuScreen.Model(drinks: menu.all, catalog: .shared)
        let lit = ColourLight.matches(model, had: ["negroni"], supply: ColourPantry(ready: menu.colourReady))
        let mine = lit[.mine], none = [lit[.liked], lit[.creations]], ready = lit[.ready]?.count ?? 0, zero = lit[.zero]?.count
        let expected = Catalog.shared.drinks.count { $0.isNonAlcoholic }
        #expect(mine == ["negroni"] && none == [[], []])
        #expect(ready > 0 && zero == expected)
    }
}
