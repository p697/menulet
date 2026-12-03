import Catalog
import Scan
import Screens
import Testing
@testable import Xiaojiudan

struct LocalizedCloudRecognitionTests {
    private func candidate(_ observation: BottleObservation, owned: Set<IngredientID> = []) -> ScanCandidate {
        ScanCandidate(observation: observation, index: 0, catalog: .shared) { id, _ in owned.contains(id) }
    }

    @Test func reviewUsesLocalizedNameButMatchesCanonicalIngredient() {
        for name in ["君度橙味利口酒", "コアントロー", "Cointreau orange liqueur", "كوانترو"] {
            let observation = BottleObservation(brand: "Cointreau", product: "L'Unique", category: "orange liqueur",
                                                labelText: "COINTREAU L'UNIQUE 40%", needsReview: false, displayName: name)
            let bottle = candidate(observation)
            #expect(bottle.brand == name)
            #expect(bottle.ingredient?.id == "triple_sec")
            #expect(bottle.evidence == "COINTREAU L'UNIQUE 40%")
            #expect(!bottle.needsReview)
            #expect(!bottle.alreadyOwned)
        }
    }

    @Test func oldResponsesStillWorkAndUncertainResultsAreMarked() {
        let observation = BottleObservation(brand: "Cointreau", product: "L'Unique", category: "orange liqueur", labelText: "COINTREAU", needsReview: true)
        let bottle = candidate(observation, owned: ["triple_sec"])
        #expect(bottle.brand == "Cointreau · L'Unique")
        #expect(bottle.needsReview)
        #expect(bottle.alreadyOwned)
    }

    @Test func aBottleOfNoKnownKindWaitsForOne() {
        let observation = BottleObservation(brand: "Bittermens", product: "Xocolatl Mole", category: "", labelText: "BITTERMENS",
                                            needsReview: false)
        let bottle = candidate(observation)
        #expect(bottle.ingredient == nil)
        #expect(bottle.id == "cloud-0")
    }
}
