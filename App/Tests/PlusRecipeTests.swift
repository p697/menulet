import Catalog
import Screens
import SwiftData
import Testing
@testable import Xiaojiudan

@MainActor struct PlusRecipeTests {
    @Test func personalRecipesHaveNoLimit() throws {
        let model = AppModel(container: Store.makeContainer(inMemory: true), publishesWidgetSnapshot: false)
        let base = try #require(model.catalog.recipe("negroni"))
        for number in 1...5 { try model.savePersonalRecipe(base.personalVersion(basedOn: "version \(number)")) }
        #expect(try model.container.mainContext.fetch(FetchDescriptor<StoredRecipe>()).count == 5)
        let kept = base.personalVersion(basedOn: "from the journal")
        let draft = LogDraft(note: "keep this draft", snapshot: model.snapshot(of: base))
        #expect(model.saveLog(base, title: base.name, draft: draft, keeping: kept).saved)
        #expect(model.logs.first?.note == draft.note && model.catalog.recipe(kept.id) != nil)
    }
}
