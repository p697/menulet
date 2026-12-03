import Catalog
import Foundation
import Testing
@testable import Screens

@Suite struct SavedViewLabelsTests {
    @Test func existingViewModelsReflectLanguageChangesWithoutReloading() throws {
        let gin = try #require(Catalog.shared["gin"])
        let shopping = ShoppingEntry(ingredient: gin, reason: "为了尼格罗尼")
        let entry = LogEntry(recipeID: "negroni", title: "My title", date: .now, tags: ["刚刚好", "My own note"])
        #expect(L10n.$override.withValue("en") { shopping.reason } == "For Negroni")
        #expect(L10n.$override.withValue("zh-Hans") { shopping.reason } == "为了尼格罗尼")
        #expect(L10n.$override.withValue("en") { entry.tags } == ["Just right", "My own note"])
        #expect(L10n.$override.withValue("zh-Hans") { entry.tags } == ["刚刚好", "My own note"])
        let edited = LogDraft(tags: entry.storedTags)
        #expect(edited.tags.contains(JournalTag.preset(.justRight).stored))
        #expect(edited.tags.contains(JournalTag.custom("My own note").stored))
    }

    @Test func generatedAndUserEditedDraftVersionNamesStayDistinct() throws {
        let catalog = Catalog.shared, recipe = try #require(catalog.recipe("negroni"))
        var draft = L10n.$override.withValue("en") { RecipeDraft(recipe, editing: false, catalog: catalog) }
        let automatic = try #require(draft.recipe(catalog: catalog))
        #expect(L10n.$override.withValue("zh-Hans") { automatic.versionName } == "我的版本")
        draft.versionName = "My version"
        let custom = try #require(draft.recipe(catalog: catalog))
        #expect(custom.generatedVersionLabel == nil)
        #expect(L10n.$override.withValue("zh-Hans") { custom.versionName } == "My version")
    }
}
