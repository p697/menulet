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

@Suite struct BatchRecognitionTests {
    @Test func keepsEveryObservationInOrderIncludingUnresolvedAndRepeatedBottles() async {
        let syrup = BottleObservation(brand: "Monin", product: "Blue Curaçao", category: "syrup", labelText: "", needsReview: false)
        let orange = BottleObservation(brand: "Cointreau", product: "L'Unique", category: "orange liqueur",
                                       labelText: "COINTREAU", needsReview: true)
        let unknown = BottleObservation(brand: "", product: "", category: "unknown", labelText: "", needsReview: true)
        var conflict = orange
        conflict.category = "Lemon"
        let bottles = [syrup, orange, unknown, conflict, orange]
        let response = CloudRecognition(bottles: bottles, note: "", model: nil)
        let matches = await response.matchedBottles(in: .shared)
        #expect(matches.map(\.observation) == bottles)
        #expect(matches.map { $0.ingredient?.id } == ["blue_curacao_syrup", "triple_sec", nil, nil, "triple_sec"])
        let empty = CloudRecognition(bottles: [], note: "", model: nil)
        #expect(await empty.matchedBottles(in: .shared).isEmpty)
    }

    @Test func firstAliasByIDWinsOnlyWithinTheCurrentCatalog() async {
        func herb(_ id: IngredientID, _ alias: String) -> Ingredient {
            Ingredient(id: id, name: id.rawValue, nameEn: id.rawValue, kind: .herb, aliases: [alias], vessel: .leaf, color: "#223344")
        }
        let first = herb("custom_a", "Sweet & Súr")
        let second = herb("custom_b", "sweet-sur")
        let bottle = BottleObservation(brand: "", product: "", category: "Sweet Sur", labelText: "", needsReview: false)
        let response = CloudRecognition(bottles: [bottle, bottle], note: "", model: nil)
        let both = Catalog(ingredients: [second, first], products: [], recipes: [])
        let changed = Catalog(ingredients: [second], products: [], recipes: [])
        let initial = await response.matchedBottles(in: both)
        let next = await response.matchedBottles(in: changed)
        #expect(initial.map { $0.ingredient?.id } == [first.id, first.id])
        #expect(next.map { $0.ingredient?.id } == [second.id, second.id])
    }
}
