import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Ink

struct NightPrintTests {
    /// By lamplight the paper is gone while the drink keeps its paint.
    @Test(arguments: ["negroni", "mint_julep", "gin_fizz", "i0", "i3", "i13", "i19", "post2"]) func thePaperGoesAndTheDrinkStays(_ key: String) throws {
        let clock = ContinuousClock.now
        let image = try #require(NightPrint.make(key))
        if ProcessInfo.processInfo.environment["NIGHT_PROOF"] != nil { print("night", key, clock.duration(to: .now)) }
        let page = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        page.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let pixels = try #require(page.data).assumingMemoryBound(to: UInt8.self)
        func alpha(_ x: Double, _ y: Double) -> Int {
            Int(pixels[(Int(y * Double(image.height)) * image.width + Int(x * Double(image.width))) * 4 + 3])
        }
        #expect(alpha(0.02, 0.02) < 12 && alpha(0.98, 0.98) < 12)
        #expect(alpha(0.5, 0.6) > 225)
        if let folder = ProcessInfo.processInfo.environment["NIGHT_PROOF"] {
            let url = URL(filePath: folder).appending(path: key + ".png") as CFURL
            let file = try #require(CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(file, image, nil)
            #expect(CGImageDestinationFinalize(file))
        }
    }

    /// Foam up to the rim hides the glass behind it; over a drink that stops short the glass is empty.
    @Test func foamIsWholeAndAnEmptyGlassIsClear() throws {
        func alpha(_ key: String, _ x: Double, _ y: Double) throws -> Int {
            let image = try #require(NightPrint.make(key))
            let page = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            page.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            let pixels = try #require(page.data).assumingMemoryBound(to: UInt8.self)
            return Int(pixels[(Int(y * Double(image.height)) * image.width + Int(x * Double(image.width))) * 4 + 3])
        }
        #expect(try alpha("espresso_martini", 0.40, 0.15) > 240)
        #expect(try alpha("bebbo", 0.45, 0.15) > 240)
        #expect(try alpha("ti_punch", 0.5, 0.35) < 160)
    }

    @Test func everyBrimmingDrinkHasAPrint() throws {
        let url = try #require(Bundle.drinkArt.url(forResource: "brimming", withExtension: "json", subdirectory: "Coast"))
        for key in try JSONDecoder().decode([String].self, from: Data(contentsOf: url)) {
            #expect(Bundle.drinkArt.url(forResource: key, withExtension: "webp", subdirectory: "Coast/pour") != nil, "\(key)")
        }
    }
}
