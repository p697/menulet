import Catalog
import Testing
@testable import Screens

@Suite struct ScanReviewTests {
    @Test func removalExcludesOnlyThatBottleAndUndoPreservesEdits() throws {
        let gin = try #require(Catalog.bundled()["london_dry_gin"])
        let first = ScanCandidate(id: "first", ingredient: gin, brand: "A", evidence: "A", alreadyOwned: false)
        let second = ScanCandidate(id: "second", ingredient: gin, brand: "B", evidence: "B", alreadyOwned: false)
        let candidates = [first, second]
        var choices = ReviewChoices()
        choices.brands[first.id] = "Corrected brand"
        choices.remove(first.id)
        #expect(choices.visible(from: candidates).map(\.id) == [second.id])
        #expect(choices.chosen(from: candidates, ticksUnsure: false).map(\.id) == [second.id])
        choices.remove(second.id)
        #expect(choices.visible(from: candidates).isEmpty)
        #expect(choices.chosen(from: candidates, ticksUnsure: false).isEmpty)
        choices.undoRemoval()
        #expect(choices.visible(from: candidates).map(\.id) == [second.id])
        choices.undoRemoval()
        #expect(choices.chosen(from: candidates, ticksUnsure: false).map(\.brand) == ["Corrected brand", "B"])
    }

    @Test func uncertainAndUnknownBottlesStillRequireConfirmationAfterUndo() throws {
        let gin = try #require(Catalog.bundled()["london_dry_gin"])
        let unsure = ScanCandidate(id: "unsure", ingredient: gin, brand: "A", evidence: "A", alreadyOwned: false, needsReview: true)
        let unknown = ScanCandidate(id: "unknown", ingredient: nil, brand: "B", evidence: "B", alreadyOwned: false)
        let owned = ScanCandidate(id: "owned", ingredient: gin, brand: "C", evidence: "C", alreadyOwned: true)
        let candidates = [unsure, unknown, owned]
        var choices = ReviewChoices()
        for candidate in candidates {
            choices.remove(candidate.id)
            choices.undoRemoval()
        }
        #expect(choices.chosen(from: candidates, ticksUnsure: false).isEmpty)
        choices.pick(gin, for: unsure.id)
        choices.pick(gin, for: unknown.id)
        choices.remove(unknown.id)
        // A category-picker callback arriving after removal must not re-add the bottle.
        choices.pick(gin, for: unknown.id)
        #expect(choices.chosen(from: candidates, ticksUnsure: false).map(\.id) == [unsure.id])
        choices.undoRemoval()
        #expect(choices.chosen(from: candidates, ticksUnsure: false).map(\.id) == [unsure.id, unknown.id])
    }

    @Test func listImportKeepsItsExistingSelectionRules() throws {
        let gin = try #require(Catalog.bundled()["london_dry_gin"])
        let unsure = ScanCandidate(ingredient: gin, brand: nil, evidence: "gin", alreadyOwned: false, needsReview: true)
        var choices = ReviewChoices()
        #expect(choices.chosen(from: [unsure], ticksUnsure: true).count == 1)
        choices.toggle(unsure.id)
        #expect(choices.chosen(from: [unsure], ticksUnsure: true).isEmpty)
    }
}
