import Catalog
import ImageIO
import SwiftUI
import Testing
@testable import Ink

@Test func fontsRegister() { InkFonts.register() }

@MainActor @Test func latinVolumeUnitsStayBesideTheirNumbersInArabicText() {
    let sentence = "املأ الكأس (نحو 2 oz) أو 1½ oz مع 7.5 ml"
    L10n.$override.withValue("ar") {
        let printed = Text.readableVolumes(in: sentence)
        #expect(printed == "املأ الكأس (نحو \u{2066}2 oz\u{2069}) أو \u{2066}1½ oz\u{2069} مع \u{2066}7.5 ml\u{2069}")
        #expect(Text.readableVolumes(in: printed) == printed)
        #expect(Text.readableVolumes(in: "6 أغصان") == "6 أغصان")
        let batch = "١٢٫٥ ml · 3⅓ oz × 2"
        let isolated = "\u{2066}١٢٫٥ ml\u{2069} · \u{2066}3⅓ oz\u{2069} × 2"
        #expect(Text.readableVolumes(in: batch) == isolated)
        #expect(Text.readableVolumes(in: isolated) == isolated)
    }
    L10n.$override.withValue("en") {
        #expect(Text.readableVolumes(in: "Top up (about 2 oz)") == "Top up (about 2 oz)")
        #expect(Text.wholeVolumes(in: "金酒 30 ml · 1½ oz") == "金酒 30\u{A0}ml · 1½\u{A0}oz")
    }
}

@Test func barToolPrintsMatchEveryVesselAndIceShape() throws {
    let ice = Ice.allCases.filter { $0 != .none && $0 != .hot }.map(BarTool.ice)
    let tools: [BarTool] = [.shaker, .strainer, .muddler, .barSpoon, .blender, .jigger, .mixingGlass]
    let cases = Glassware.allCases.map(BarTool.glass) + ice + tools
    let keys = cases.compactMap(\.printKey)
    #expect(BarTool.ice(.none).printKey == nil)
    #expect(BarTool.ice(.hot).printKey == nil)
    #expect(Set(keys).count == cases.count)
    for key in keys + ["tool-ice"] {
        let url = try #require(Bundle.drinkArt.url(forResource: key, withExtension: "webp", subdirectory: "Coast"), "\(key)")
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == image.height)
        #expect((192...512).contains(image.width))
        #expect([.first, .last, .premultipliedFirst, .premultipliedLast].contains(image.alphaInfo))
    }
}
