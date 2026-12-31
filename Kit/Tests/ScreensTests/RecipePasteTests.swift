import Catalog
import Engine
import Testing
@testable import Screens

struct RecipePasteTests {
    let catalog = Catalog.shared

    @Test func missingAmountDoesNotBecomeTheEditorDefault() {
        let reading = RecipeText.parse("My drink\ngin\n15 ml lemon juice", catalog: catalog)
        let draft = RecipeDraft(pasting: reading, ounces: false)
        #expect(draft.items.count == 2)
        #expect(draft.items[0].amount.isEmpty)
        #expect(!draft.isValid)
        #expect(draft.recipe(catalog: catalog) == nil)
    }

    @Test func resolvingUnknownMaterialPreservesItsAmount() {
        var draft = RecipeDraft(pasting: RecipeText.parse("My drink\n22.5 ml Mystery Bottle", catalog: catalog), ounces: false)
        #expect(!draft.isValid)
        #expect(draft.pastedLines.count == 1)
        draft.resolvePastedLine(draft.pastedLines[0].id, ingredient: "gin", ounces: false)
        #expect(draft.pastedLines.isEmpty)
        #expect(draft.isValid)
        #expect(draft.items[0].item?.amount == Amount(22.5, .ml))
        #expect(draft.recipe(catalog: catalog)?.items[0].ingredient == "gin")
    }

    @Test func choosingMaterialDoesNotInventAQuantity() {
        var draft = RecipeDraft(pasting: RecipeText.parse("My drink\nMystery Bottle", catalog: catalog), ounces: false)
        draft.resolvePastedLine(draft.pastedLines[0].id, ingredient: "gin", ounces: false)
        #expect(draft.items[0].amount.isEmpty)
        #expect(!draft.isValid)
    }

    @Test func ratioChoiceIsRequiredAndAppliesToEveryPart() {
        var draft = RecipeDraft(pasting: RecipeText.parse("My drink\n2 parts gin\n1 part Mystery Bottle", catalog: catalog), ounces: false)
        #expect(draft.items.isEmpty)
        #expect(!draft.isValid)
        draft.resolveParts(millilitres: 15, ounces: false)
        #expect(draft.items[0].item?.amount == Amount(30, .ml))
        #expect(draft.pastedLines.count == 1)
        draft.resolvePastedLine(draft.pastedLines[0].id, ingredient: "lemon_juice", ounces: false)
        #expect(draft.isValid)
        #expect(draft.items[1].item?.amount == Amount(15, .ml))
    }

    /// Where amounts read in ounces, a part is asked for in ounces too.
    @Test func aPartIsTypedInTheUnitThePageReadsIn() {
        #expect(RecipeDraft.partSize(15, ounces: false) == 15)
        var draft = RecipeDraft(pasting: RecipeText.parse("My drink\n2 parts gin\n1 part lemon juice", catalog: catalog), ounces: true)
        draft.resolveParts(millilitres: RecipeDraft.partSize(0.75, ounces: true), ounces: true)
        #expect(draft.items.map(\.amount) == ["1.5", "0.75"])
        #expect(draft.items.compactMap(\.item).map { Serving.text(for: $0.amount, ounces: true) } == ["1½ oz", "¾ oz"])
    }

    @Test func resolvingAMiddleLineKeepsPouringOrder() {
        var draft = RecipeDraft(pasting: RecipeText.parse("Layered\n20 ml gin\n15 ml Mystery Bottle\n10 ml vodka", catalog: catalog), ounces: false)
        draft.resolvePastedLine(draft.pastedLines[0].id, ingredient: "lemon_juice", ounces: false)
        #expect(draft.items.map(\.ingredient) == ["gin", "lemon_juice", "vodka"])
    }
}
