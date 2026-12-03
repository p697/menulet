import Engine
import Testing

struct PlusAccessTests {
    @Test func thirdPersonalRecipeNeedsPurchaseButEditingAlwaysWorks() {
        #expect(PlusAccess.canSaveRecipe(id: "first", existingIDs: [], purchased: false))
        #expect(PlusAccess.canSaveRecipe(id: "second", existingIDs: ["first"], purchased: false))
        #expect(!PlusAccess.canSaveRecipe(id: "third", existingIDs: ["first", "second"], purchased: false))
        #expect(PlusAccess.canSaveRecipe(id: "third", existingIDs: ["first", "second"], purchased: true))
        #expect(PlusAccess.canSaveRecipe(id: "first", existingIDs: ["first", "second", "third"], purchased: false))
    }

    @Test func aSingleEntitlementUnlocksTheTwoNamedCapabilities() {
        #expect(PlusFeature.allCases.count == 2)
        for feature in PlusFeature.allCases {
            #expect(!PlusAccess.allows(feature, purchased: false))
            #expect(PlusAccess.allows(feature, purchased: true))
        }
    }
}
