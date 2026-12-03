import Catalog
import SwiftUI
import Testing
@testable import Ink

@MainActor @Suite struct DrinkServingTests {
    @Test func oldSavedLooksDecodeWithoutARaisedHead() throws {
        let data = Data(##"{"colors":["#F6F2E6"],"foam":true}"##.utf8)
        let look = try JSONDecoder().decode(DrinkLook.self, from: data)
        #expect(look.foam && look.foamRise == 0 && !look.straw)
        let ramos = try #require(Catalog.shared.recipe("ramos_gin_fizz"))
        let restored = try JSONDecoder().decode(DrinkLook.self, from: JSONEncoder().encode(ramos.look))
        #expect(restored == ramos.look && restored.foamRise > 0 && restored.straw)
    }

    @Test func raisedFoamGrowsContinuouslyAndRemainsAttachedToTheDrink() throws {
        var spec = DrinkSpec(try #require(Catalog.shared.recipe("ramos_gin_fizz")))
        let geometry = GlassGeometry.make(spec.glass)
        var previousY: CGFloat?
        for p in stride(from: 0.70, through: 1.0, by: 0.002) {
            spec.pour = p
            guard let head = DrinkFoam.crown(spec: spec, geometry: geometry) else { continue }
            let bounds = head.body.boundingRect
            #expect(bounds.minY.isFinite && bounds.height > 0)
            let surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * p
            #expect(bounds.maxY >= surface)
            #expect(head.body.contains(head.top.center), "The elliptical top must not punch a hole in the foam")
            if let y = previousY { #expect(abs(y - bounds.minY) < 1) }
            previousY = bounds.minY
        }
        spec.pour = 1
        let head = try #require(DrinkFoam.crown(spec: spec, geometry: geometry))
        #expect(head.top.center.y < geometry.rim.center.y - 12)
        spec.pour = 0.65
        #expect(DrinkFoam.crown(spec: spec, geometry: geometry) == nil)
    }

    @Test func strawEntersTheFoamAndFitsDuringItsWholeArrival() throws {
        let spec = DrinkSpec(try #require(Catalog.shared.recipe("ramos_gin_fizz")))
        let geometry = GlassGeometry.make(spec.glass)
        let crown = try #require(DrinkFoam.crown(spec: spec, geometry: geometry))
        let straw = try #require(DrinkStraw.shape(spec: spec, geometry: geometry))
        #expect(crown.cap.contains(straw.contact.center))
        #expect(straw.contact.center.x < crown.top.center.x)
        #expect(straw.mouth.center.y < crown.top.center.y - 12)
        #expect(straw.stem.boundingRect.maxY < geometry.rim.center.y,
                "Only the exposed segment is drawn; no dark stripe runs through the creamy drink")
        let frame = DrinkFraming.transform(spec)
        for p in stride(from: 0.0, through: 1.0, by: 0.05) {
            let bounds = straw.bounds.offsetBy(dx: -0.8 * (1 - p), dy: -8 * (1 - p)).applying(frame)
            #expect(bounds.minY >= 0 && bounds.minX > 0 && bounds.maxX < 100)
        }
        var plain = spec
        plain.look = DrinkLook(colors: ["#F6F2E6"], foam: true)
        #expect(DrinkStraw.shape(spec: plain, geometry: geometry) == nil)
    }

    @Test func foamReliefSurvivesTheSmallPhoneHeroScale() throws {
        let spec = DrinkSpec(try #require(Catalog.shared.recipe("ramos_gin_fizz")))
        let framing = DrinkFraming.transform(spec)
        // Detail hero shrinks to 190 pt. On the user's 3x iPhone the dark arc must
        // retain about one physical pixel, rather than the old subpixel filled sliver.
        let pixels = DrinkFoamMaterial.reliefWidth * (190 / 140) * framing.a * 3
        #expect(pixels >= 0.85 && pixels < 1.5)
        let marks = InkGeometry.polylines(of: DrinkFoamMaterial.side.shade, spacing: 0.2)
        #expect(marks.count > 200)
        #expect(marks.allSatisfy { !$0.closed && $0.points.count >= 2 })
        let crown = try #require(DrinkFoam.crown(spec: spec, geometry: GlassGeometry.make(spec.glass)))
        #expect(crown.cap != crown.top.path)
        #expect(crown.cap.contains(crown.top.center))
    }

    @Test func layeredDrinksHaveEllipticalInterfacesWithoutUnpaintedSeams() throws {
        for id in ["white_russian", "b52", "new_york_sour"] {
            guard let recipe = Catalog.shared.recipe(id), recipe.look.layered else { continue }
            let layout = DrinkLayout(spec: DrinkSpec(recipe), size: CGSize(width: 100, height: 140))
            #expect(layout.layerSurfaces.count == recipe.look.colors.count - 1)
            for boundary in layout.layerSurfaces {
                #expect(boundary.ellipse.rx > 5 && boundary.ellipse.ry > 0.5)
                #expect(abs(boundary.ellipse.ry / boundary.ellipse.rx - layout.geometry.rim.ry / layout.geometry.rim.rx) < 0.0001)
            }
            let liquid = try #require(layout.liquid)
            let bands = layout.bands, surfaces = layout.layerSurfaces
            for y in stride(from: layout.surfaceY + 6, to: layout.geometry.liquidBottom - 1, by: 1.0) {
                for x in stride(from: 20.0, to: 80.0, by: 1.0) {
                    let point = CGPoint(x: x, y: y)
                    if liquid.contains(point) {
                        #expect(bands.contains { $0.path.contains(point) }
                                || surfaces.contains { $0.ellipse.path.contains(point) }, "\(id): \(point)")
                    }
                }
            }
        }
    }

    @Test func catalogGarnishesAndFoamStayInsideTheirFixedEntryFrame() {
        for recipe in Catalog.shared.recipes {
            var spec = DrinkSpec(recipe)
            let bounds = DrinkFraming.bounds(spec)
            let frame = DrinkFraming.transform(spec)
            let fitted = bounds.applying(frame)
            #expect(fitted.minX >= -0.001 && fitted.maxX <= 100.001, "\(recipe.id)")
            #expect(fitted.minY >= -0.001 && fitted.maxY <= 140.001, "\(recipe.id)")
            spec.pour = 0.3; spec.garnishDrop = 0.4
            #expect(DrinkFraming.transform(spec) == frame, "Entry must not resize the glass")
        }
    }

    @Test func requestedServingStylesKeepRecipesAndArtworkInAgreement() throws {
        let fizz = try #require(Catalog.shared.recipe("gin_fizz"))
        #expect(fizz.ice == .cubes && fizz.look.fill >= 0.88)
        for id in ["zombie", "zombie_fruit"] {
            let recipe = try #require(Catalog.shared.recipe(id))
            #expect(recipe.glass == .tiki && recipe.garnish.contains(.pineapple) && recipe.garnish.contains(.mint))
            let g = GlassGeometry.make(recipe.glass)
            let anchors = recipe.garnish.enumerated().map {
                MixingGarnishGeometry.placement($0.element, index: $0.offset, garnishes: recipe.garnish, geometry: g, surface: g.rim.center.y)
            }
            #expect(anchors[0].x < g.rim.center.x && anchors[1].x > g.rim.center.x)
        }
    }
}
