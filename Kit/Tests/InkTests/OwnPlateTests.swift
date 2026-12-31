import Catalog
import CoreGraphics
import Foundation
import Testing
@testable import Ink

/// The pictures put together for drinks nobody painted.
struct OwnPlateTests {
    private static func spec(_ glass: Glassware, _ ice: Ice = .none, _ colors: [String] = ["#C8102E"], fill: Double = 0.8, _ garnish: [Garnish] = []) -> DrinkSpec {
        DrinkSpec(glass: glass, look: DrinkLook(colors: colors, opacity: 0.4, fill: fill), ice: ice, garnish: garnish, seed: 3)
    }

    /// Colours by share of the width and height, from the top left corner.
    private struct Pixels {
        let page: CGContext, w: Int, h: Int
        init(_ image: CGImage) throws {
            (w, h) = (image.width, image.height)
            page = try #require(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            page.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        func at(_ x: Double, _ y: Double) -> SIMD3<Int> {
            let p = page.data!.assumingMemoryBound(to: UInt8.self) + (min(h - 1, Int(y * Double(h))) * w + min(w - 1, Int(x * Double(w)))) * 4
            return SIMD3(Int(p[0]), Int(p[1]), Int(p[2]))
        }
    }

    /// Whatever the editor offers has a picture on white paper, whole inside its frame, with the drink where the cut says it is.
    @Test(arguments: Glassware.allCases) func everyGlassHoldsItsDrink(_ glass: Glassware) throws {
        for ice in Ice.allCases {
            let plate = try #require(OwnPlate.paint(Self.spec(glass, ice))), pixels = try Pixels(plate.image), cut = plate.cut
            #expect(plate.image.width == 840 && plate.image.height == 840 && plate.matte.width == 270)
            #expect(cut.left > 0 && cut.right < 100 && cut.top >= 0 && cut.foot < 100 && cut.left < cut.right && cut.top < cut.foot, "\(glass) \(ice)")
            for corner in [(0.01, 0.99), (0.99, 0.99), (0.01, 0.01), (0.99, 0.01)] { #expect(pixels.at(corner.0, corner.1).min() > 246, "\(glass) \(ice)") }
            let surface = try #require(cut.profile.first), floor = try #require(cut.profile.last)
            #expect(surface[0] < floor[0])
            let mask = try Pixels(plate.matte), middle = (surface[2] / 100, (surface[0] * 0.4 + floor[0] * 0.6) / 100)
            #expect(mask.at(middle.0, middle.1).x > 200, "\(glass) \(ice)")
            guard ![.copperMug, .julep, .tiki].contains(glass), ice != .sphere, ice != .bigCube else { continue }
            let drink = pixels.at(middle.0, middle.1)
            #expect(drink.x > drink.y + 50 && drink.x > drink.z + 30, "\(glass) \(ice) \(drink)")
        }
    }

    /// Every garnish changes the picture and is part of the cut, so no page cuts it off.
    @Test func everyGarnishIsPainted() throws {
        for glass in [Glassware.rocks, .coupe, .collins] {
            let bare = try #require(OwnPlate.paint(Self.spec(glass, .none, ["#F4E3C1"]), side: 420)).image.dataProvider?.data
            for garnish in Garnish.allCases {
                let plate = try #require(OwnPlate.paint(Self.spec(glass, .none, ["#F4E3C1"], [garnish]), side: 420))
                #expect(plate.image.dataProvider?.data != bare, "\(garnish)")
                #expect(plate.cut.left >= 0 && plate.cut.right <= 100 && plate.cut.top >= 0, "\(garnish) \(plate.cut.left) \(plate.cut.right) \(plate.cut.top)")
            }
        }
    }

    /// The first colour lies at the bottom, and a short pour leaves the glass above it empty.
    @Test func layersLieInOrderAndAShortPourIsShort() throws {
        let look = DrinkLook(colors: ["#7B1FA2", "#F6C445"], layered: true, opacity: 0.4, fill: 0.8)
        let plate = try #require(OwnPlate.paint(DrinkSpec(glass: .highball, look: look, ice: .none, garnish: [], seed: 3))), pixels = try Pixels(plate.image)
        let top = plate.cut.profile[0][0], foot = plate.cut.profile[plate.cut.profile.count - 1][0], x = plate.cut.profile[0][2] / 100
        let high = pixels.at(x, (top * 0.75 + foot * 0.25) / 100), low = pixels.at(x, (top * 0.2 + foot * 0.8) / 100)
        #expect(high.x > high.z + 60 && low.z > low.y + 30)
        let short = try #require(OwnPlate.paint(Self.spec(.highball, .none, ["#7B1FA2"], fill: 0.2)))
        #expect(short.cut.profile[0][0] > top + 8)
        #expect(try Pixels(short.image).at(x, (top + 4) / 100).min() > 190)
    }

    /// By lamplight the drink stays paint, and glass with nothing in it is only its edges.
    @Test func emptyGlassIsClearAtNight() throws {
        for (glass, ice) in [(Glassware.highball, Ice.none), (.rocks, .cubes), (.collins, .bigCube)] {
            let key = OwnPlate.key(Self.spec(glass, ice, ["#F4E3C1"], fill: 0.35)), cut = try #require(PaintCut.of(key)), print = try #require(NightPrint.make(key))
            let bytes = try #require(print.dataProvider?.data as Data?), surface = cut.profile[0], floor = cut.profile[cut.profile.count - 1]
            func alpha(_ y: Double) -> Int { Int(bytes[Int(y / 100 * Double(print.height)) * print.bytesPerRow + Int(surface[2] / 100 * Double(print.width)) * 4 + 3]) }
            let rim = cut.top + 8
            #expect(alpha(rim + (surface[0] - surface[1] * 0.75 - rim) * 0.3) < 70, "\(glass) \(ice)")
            #expect(alpha((surface[0] + floor[0]) / 2) > 230, "\(glass) \(ice)")
        }
    }

    /// The same recipe always has the same picture; whatever changes its look has another; nothing of the recipe is touched.
    @Test func aPictureBelongsToItsRecipe() throws {
        var recipe = try #require(Catalog.shared.recipe("negroni"))
        recipe.id = "personal_house"
        let before = recipe, key = try #require(FolioPlate.picture(recipe))
        #expect(FolioPlate.picture(recipe) == key && recipe == before && key != "negroni")
        #expect(CoastArt.master(key) != nil && CoastArt.matte(key) != nil && PaintCut.of(key) != nil)
        #expect(MenuPlate.print(key, clipped: true) != nil && NightPrint.make(key) != nil)
        recipe.name = "Another name"
        #expect(FolioPlate.picture(recipe) == key)
        recipe.look = DrinkLook(colors: ["#2E6FBF"], opacity: 0.4)
        #expect(FolioPlate.picture(recipe) != key)
        let one = try #require(OwnPlate.paint(DrinkSpec(before))?.image.dataProvider?.data), two = try #require(OwnPlate.paint(DrinkSpec(before))?.image.dataProvider?.data)
        #expect(one == two)
    }

    /// Colours nobody should have to think about: none, black, white, and text that is no colour.
    @Test(arguments: [[], ["#000000"], ["#FFFFFF"], ["amber"], ["#C8102E", "#F6C445", "#2E6FBF", "#7FB069"]]) func anyColourHasAPicture(_ colors: [String]) {
        #expect(OwnPlate.paint(Self.spec(.wine, .cubes, colors, fill: 1.4), side: 420) != nil)
        #expect(OwnPlate.paint(Self.spec(.tiki, .hot, colors, fill: 0), side: 420) != nil)
    }

    /// Lists ask for many of these; one has to be ready before anybody waits for it.
    @Test func aPictureIsMadeSoon() throws {
        let some = Self.spec(.highball, .cubes, ["#C8102E", "#F6C445"], [.limeWheel, .mint])
        _ = OwnPlate.paint(some)
        let spent = ContinuousClock().measure { for _ in 0..<4 { _ = OwnPlate.paint(some) } } / 4
        print("OWN PLATE \(spent)")
        #expect(spent < .milliseconds(600))
    }
}
