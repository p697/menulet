import Catalog
import CoreText
import Observation
import Synchronization
import Testing
@testable import Ink

/// At accessibility sizes 霞鹜文楷 switches to its compact faces: punctuation half wide, everything else unchanged.
struct CompactPunctuationTests {
    private func advances(_ name: String, _ text: String) throws -> [CGFloat] {
        let font = CTFontCreateWithName(name as CFString, 100, nil)
        #expect(CTFontCopyPostScriptName(font) as String == name, "\(name) is not registered")
        var characters = Array(text.utf16), glyphs = [CGGlyph](repeating: 0, count: characters.count)
        try #require(CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count))
        var sizes = [CGSize](repeating: .zero, count: glyphs.count)
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &sizes, glyphs.count)
        return sizes.map(\.width)
    }

    @Test(arguments: [InkFont.kaiRegular, InkFont.kaiMedium])
    func compactFacesHalveOnlyPunctuation(face: String) throws {
        InkFonts.register()
        let punctuation = "，、。；：！）（「『《"
        #expect(try advances(face + "Compact", punctuation) == advances(face, punctuation).map { $0 / 2 })
        let rest = "乐金酒？Gin 45"
        #expect(try advances(face + "Compact", rest) == advances(face, rest))
    }

    /// Views that read a font are redrawn when the flag changes, and only when it does.
    @Test func changingTheFlagNotifiesWhatReadIt() {
        let size = TextSettings(), changes = Mutex(0)
        func watch() { withObservationTracking { _ = size.isLarge } onChange: { changes.withLock { $0 += 1 } } }
        watch()
        size.isLarge = false
        #expect(changes.withLock { $0 } == 0)
        size.isLarge = true
        #expect(changes.withLock { $0 } == 1 && size.isLarge)
    }

    @Test func largeTextSwitchesOnlyTheChineseFace() {
        L10n.$override.withValue("zh-Hans") {
            #expect(InkFont.bodyFamily(medium: false, large: false, bold: false) == InkFont.kaiRegular)
            #expect(InkFont.bodyFamily(medium: true, large: true, bold: false) == InkFont.kaiMedium + "Compact")
        }
        L10n.$override.withValue("ja") { #expect(InkFont.bodyFamily(medium: false, large: true, bold: false) == "HiraginoSans-W3") }
    }
}
