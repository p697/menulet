import Catalog
import Foundation
import Testing
@testable import Scan

@Suite struct CloudRecognitionTests {
    @Test func syrupCannotMapToAlcoholicCuracao() {
        let bottle = BottleObservation(brand: "Monin", product: "Blue Curacao", category: "nonalcoholic syrup", labelText: "Le Sirop de MONIN", needsReview: false)
        #expect(bottle.suggestedIngredient(in: .shared) == "blue_curacao_syrup")
    }
    @Test func specificBrandIsNotLostUnderGenericCategory() {
        let bottle = BottleObservation(brand: "Nonino", product: "Amaro Nonino", category: "Amaro", labelText: "NONINO QUINTESSENTIA", needsReview: false)
        #expect(bottle.suggestedIngredient(in: .shared) == "amaro_nonino")
    }
    @Test func unknownBottleStaysUnresolved() {
        let bottle = BottleObservation(brand: "", product: "", category: "unknown", labelText: "", needsReview: true)
        #expect(bottle.suggestedIngredient(in: .shared) == nil)
    }
    @Test func languageDoesNotChangeMatchingAndOldPayloadsDecode() throws {
        let data = Data(#"{"bottles":[{"brand":"Cointreau","product":"L'Unique","category":"orange liqueur","labelText":"COINTREAU","needsReview":false}],"note":""}"#.utf8)
        let old = try JSONDecoder().decode(CloudRecognition.self, from: data)
        #expect(old.bottles[0].displayName == nil)
        for language in L10n.languages {
            L10n.$override.withValue(language.id) {
                #expect(old.bottles[0].suggestedIngredient(in: .shared) == "triple_sec")
            }
        }
    }
}
