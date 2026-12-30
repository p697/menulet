import Catalog
import Foundation
import Scan
import Screens
import Testing
@testable import Xiaojiudan

struct LocalizedCloudRecognitionTests {
    private func candidate(_ observation: BottleObservation, owned: Set<IngredientID> = []) -> ScanCandidate {
        let ingredient = observation.suggestedIngredient(in: .shared).flatMap { Catalog.shared[$0] }
        return ScanCandidate(observation: observation, index: 0, ingredient: ingredient) { id, _ in owned.contains(id) }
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

    private func reading(_ bottles: String) throws -> CloudRecognition {
        try JSONDecoder().decode(CloudRecognition.self, from: Data(#"{"note":"","bottles":[\#(bottles)]}"#.utf8))
    }

    private static let cointreau = #"{"brand":"Cointreau","product":"L'Unique","category":"orange liqueur","labelText":"COINTREAU","needsReview":false}"#
    private static let blurred = #"{"brand":"Old Label","product":"","category":"","labelText":"OLD","needsReview":true}"#

    @Test @MainActor func aPhotoPutAwayAddsNothingAndTheNextOneFillsTheShelf() async throws {
        let model = AppModel(container: Store.makeContainer(inMemory: true), publishesWidgetSnapshot: false)
        let reading = try reading(Self.cointreau)
        let scan = ShelfScan(model)
        scan.match(reading)
        let pending = try #require(scan.mapping)
        scan.stop()
        await pending.value
        #expect(scan.fresh.isEmpty)
        #expect(!model.pantry.owned.contains("triple_sec"))

        scan.match(reading)
        await scan.mapping?.value
        #expect(scan.fresh == ["triple_sec"])
        #expect(model.pantry.owned.contains("triple_sec"))

        // Seen again it is known, and stays when tapped: only this photo's own finds come off without a question.
        let second = ShelfScan(model)
        second.match(reading)
        await second.mapping?.value
        #expect(second.fresh.isEmpty)
        #expect(second.known == ["triple_sec"])
        #expect(!second.undo("triple_sec"))
        #expect(scan.undo("triple_sec"))
        #expect(!model.pantry.owned.contains("triple_sec"))
    }

    @Test @MainActor func anUnsureBottleIsAskedAboutBeforeItGoesOnTheShelf() async throws {
        let model = AppModel(container: Store.makeContainer(inMemory: true), publishesWidgetSnapshot: false)
        let scan = ShelfScan(model)
        scan.match(try reading(Self.blurred + "," + Self.blurred))
        await scan.mapping?.value
        #expect(scan.unsettled.count == 2)
        #expect(model.pantry.owned.isEmpty)
        scan.answer(nil)
        #expect(model.pantry.owned.isEmpty)
        scan.answer(Catalog.shared["london_dry_gin"])
        #expect(scan.unsettled.isEmpty)
        #expect(scan.fresh == ["london_dry_gin"])
        #expect(model.pantry.owned == ["london_dry_gin"])
    }

    @Test func aBottleOfNoKnownKindWaitsForOne() {
        let observation = BottleObservation(brand: "Bittermens", product: "Xocolatl Mole", category: "", labelText: "BITTERMENS",
                                            needsReview: false)
        let bottle = candidate(observation)
        #expect(bottle.ingredient == nil)
        #expect(bottle.id == "cloud-0")
    }
}
