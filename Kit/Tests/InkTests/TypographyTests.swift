import Catalog
import Observation
import Synchronization
import Testing
@testable import Ink

struct TypographyTests {
    @Test func latinInterfacesAreSetInInstrument() {
        for language in ["en", "de", "es", "es-419", "fr-FR", "it-IT", "pt-BR", "pt-PT", "tr"] {
            L10n.$override.withValue(language) {
                #expect(InkFont.isLatin, "\(language)")
                #expect(InkFont.bodyFamily(medium: true, large: false, bold: false) == InkFont.serif)
                #expect(InkFont.bodyFamily(medium: false, large: false, bold: false) == InkFont.sans)
            }
        }
        // Their letters are not all in Instrument.
        for language in ["vi-VN", "ru-RU", "uk-UA"] {
            L10n.$override.withValue(language) {
                #expect(!InkFont.isLatin, "\(language)")
                #expect(InkFont.bodyFamily(medium: false, large: false, bold: false) == "HelveticaNeue")
            }
        }
    }

    /// Each role takes the next heavier face, as far as the script has one; Instrument Serif has only one.
    @Test func boldTextTakesTheNextHeavierFace() {
        func faces(_ language: String) -> [String] {
            L10n.$override.withValue(language) {
                [(false, false), (true, false), (false, true), (true, true)].map { InkFont.bodyFamily(medium: $0, large: false, bold: $1) }
            }
        }
        #expect(faces("en") == [InkFont.sans, InkFont.serif, InkFont.sansBold, InkFont.serif])
        #expect(faces("zh-Hans") == [InkFont.kaiRegular, InkFont.kaiMedium, InkFont.kaiMedium, InkFont.kaiMedium])
        #expect(faces("ja") == ["HiraginoSans-W3", "HiraginoSans-W6", "HiraginoSans-W6", "HiraginoSans-W7"])
        L10n.$override.withValue("zh-Hans") {
            #expect(InkFont.bodyFamily(medium: false, large: true, bold: true) == InkFont.kaiMedium + "Compact")
        }
    }

    /// A view that read the weight is redrawn when Bold Text changes, and not when the text size does.
    @Test func boldTextNotifiesWhatReadIt() {
        let settings = TextSettings(), changes = Mutex(0)
        withObservationTracking { _ = settings.isBold } onChange: { changes.withLock { $0 += 1 } }
        settings.isLarge = true
        #expect(changes.withLock { $0 } == 0)
        settings.isBold = true
        #expect(changes.withLock { $0 } == 1 && settings.isBold)
    }
}
