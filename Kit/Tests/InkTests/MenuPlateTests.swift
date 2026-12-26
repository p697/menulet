import Catalog
import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Ink

struct MenuPlateTests {
    @Test func everyPrintedRecipeHasATransparentCutWithItsOwnID() throws {
        let bundle = Bundle.drinkArt
        let recorded = try #require(bundle.urls(forResourcesWithExtension: "webp", subdirectory: "Coast/cuts"))
        let expected = Set(Catalog.shared.recipes.compactMap { FolioPlate.original(for: $0) })
        #expect(!expected.isEmpty)
        #expect(Set(recorded.map { $0.deletingPathExtension().lastPathComponent }) == expected)
        let withAlpha: [CGImageAlphaInfo] = [.premultipliedFirst, .premultipliedLast, .first, .last]
        for url in recorded {
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            #expect(properties[kCGImagePropertyPixelHeight] as? Int == 560, "\(url.lastPathComponent)")
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(withAlpha.contains(image.alphaInfo), "\(url.lastPathComponent)")
        }
    }
}
