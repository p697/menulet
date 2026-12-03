import AppIntents
import Catalog
import CoreSpotlight
import Engine
import Foundation

/// Only the bundled catalog is indexed. Private recipes, cabinet contents and journal entries never enter Spotlight.
struct RecipeEntity: IndexedEntity, URLRepresentableEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "配方")
    static let defaultQuery = RecipeQuery()
    static var urlRepresentation: URLRepresentation { "xiaojiudan://recipe/\(.id)" }

    let id: String
    let name: String
    let subtitle: String
    let aliases: [String]

    init(_ recipe: Recipe) {
        id = recipe.id
        name = recipe.name
        subtitle = recipe.tagline
        aliases = [recipe.nameEn, recipe.canonicalName] + recipe.aliases
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(subtitle)")
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = defaultAttributeSet
        attributes.title = name
        attributes.contentDescription = subtitle
        attributes.keywords = aliases
        attributes.contentURL = AppLink.recipe(id)
        return attributes
    }
}

struct RecipeQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [RecipeEntity] {
        identifiers.compactMap(Catalog.shared.recipe).map(RecipeEntity.init)
    }

    func entities(matching string: String) async throws -> [RecipeEntity] {
        let catalog = Catalog.shared
        return RecipeSearch(catalog: catalog).search(string, in: catalog.drinks).recipes.prefix(30).map(RecipeEntity.init)
    }

    func suggestedEntities() async throws -> [RecipeEntity] {
        ["negroni", "margarita", "old_fashioned", "mojito", "daiquiri", "manhattan"].compactMap(Catalog.shared.recipe).map(RecipeEntity.init)
    }
}

struct OpenRecipeIntent: OpenIntent {
    static let title: LocalizedStringResource = "查看配方"
    @Parameter(title: "酒名") var target: RecipeEntity

    func perform() async throws -> some IntentResult & OpensIntent {
        .result(opensIntent: OpenURLIntent(AppLink.recipe(target.id)))
    }
}

actor RecipeIndex {
    static let shared = RecipeIndex()
    private var indexedLanguage: String?

    /// Once per language each process lifetime. Re-donation also repairs an index the system evicted.
    func refresh() async {
        #if DEBUG
        guard !ProcessInfo.processInfo.arguments.contains("-ui-testing"),
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        #endif
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        let language = L10n.language
        guard indexedLanguage != language else { return }
        let entities = L10n.$override.withValue(language) { Catalog.shared.recipes.map(RecipeEntity.init) }
        do {
            try await CSSearchableIndex.default().indexAppEntities(entities)
            indexedLanguage = language
        } catch {
            // Indexing is optional and must never interrupt the local app. A later launch retries.
        }
    }
}
