import Catalog
import Screens
import SwiftData
import Testing
@testable import Xiaojiudan

@MainActor struct PlusRecipeTests {
    @Test func savingThirdRecipeIsAtomicAndExistingRecipesRemainEditable() throws {
        let model = AppModel(container: Store.makeContainer(inMemory: true), publishesWidgetSnapshot: false)
        let base = try #require(model.catalog.recipe("negroni"))
        let first = base.personalVersion(basedOn: "first"), second = base.personalVersion(basedOn: "second")
        let third = base.personalVersion(basedOn: "third")
        try model.savePersonalRecipe(first)
        try model.savePersonalRecipe(second)
        #expect(throws: AppModel.PersonalRecipeLimit.self) { try model.savePersonalRecipe(third) }
        #expect(model.catalog.recipe(third.id) == nil)
        #expect(try model.container.mainContext.fetch(FetchDescriptor<StoredRecipe>()).count == 2)
        try model.savePersonalRecipe(third, hasPlus: true)
        try model.savePersonalRecipe(first, hasPlus: false)
        #expect(model.catalog.recipe(first.id) != nil)
        #expect(try model.container.mainContext.fetch(FetchDescriptor<StoredRecipe>()).count == 3)
    }

    @Test func blockedGoToVersionPreservesJournalAndCanRetryAfterPurchase() throws {
        let model = AppModel(container: Store.makeContainer(inMemory: true), publishesWidgetSnapshot: false)
        let base = try #require(model.catalog.recipe("daiquiri"))
        for name in ["first", "second"] { try model.savePersonalRecipe(base.personalVersion(basedOn: name)) }
        let third = base.personalVersion(basedOn: "third")
        let draft = LogDraft(rating: 4, note: "keep this draft", snapshot: model.snapshot(of: base))
        let blocked = model.saveLog(base, title: base.name, draft: draft, keeping: third)
        #expect(!blocked.saved && blocked.requiresPlus)
        #expect(model.logs.isEmpty && model.catalog.recipe(third.id) == nil)
        let saved = model.saveLog(base, title: base.name, draft: draft, keeping: third, hasPlus: true)
        #expect(saved.saved && model.logs.count == 1)
        #expect(model.logs.first?.note == draft.note)
        // Ordinary drink logs have no limit; this purchase only gates saving personal recipes.
        for _ in 0..<4 { #expect(model.saveLog(base, title: base.name, draft: draft).saved) }
        #expect(model.logs.count == 5)
    }
}
