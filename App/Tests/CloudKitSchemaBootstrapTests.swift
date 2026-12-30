#if DEBUG
import Foundation
import Testing
@testable import Xiaojiudan

@MainActor
@Suite struct CloudKitSchemaBootstrapTests {
    @Test func generatedModelContainsAllEightTypesAndOptionalFields() throws {
        let model = try CloudKitSchemaBootstrap.managedObjectModel()
        let names = Set(model.entities.compactMap(\.name))
        #expect(names == ["StoredItem", "StoredCustomIngredient", "StoredShoppingItem", "StoredFavorite", "StoredLog", "StoredRecipe", "StoredRecipePreference", "StoredDrinkMenu", "StoredPour"])
        let custom = try #require(model.entitiesByName["StoredCustomIngredient"])
        #expect(custom.attributesByName["parentID"]?.isOptional == true)
        #expect(custom.attributesByName["abv"]?.isOptional == true)
        #expect(model.entitiesByName["StoredDrinkMenu"]?.attributesByName["payload"] != nil)
        let log = try #require(model.entitiesByName["StoredLog"])
        #expect(log.attributesByName["recipeSnapshot"]?.isOptional == true)
        #expect(log.attributesByName["photo"]?.isOptional == true)
    }

    @Test func bootstrapNeedsOneExplicitModeAndVerifiedDevelopmentSigning() throws {
        let bootstrap = CloudKitSchemaBootstrap.self
        #expect(bootstrap.requestedMode(arguments: []) == nil)
        #expect(bootstrap.requestedMode(arguments: [bootstrap.verifiedSigningArgument]) == nil)
        #expect(throws: CloudKitSchemaBootstrap.Failure.self) { try bootstrap.validateLaunch(arguments: [bootstrap.initializeArgument]) }
        #expect(throws: CloudKitSchemaBootstrap.Failure.self) {
            try bootstrap.validateLaunch(arguments: [bootstrap.initializeArgument, bootstrap.validateArgument, bootstrap.verifiedSigningArgument])
        }
        #expect(throws: CloudKitSchemaBootstrap.Failure.self) {
            try bootstrap.validateLaunch(arguments: [bootstrap.validateArgument, bootstrap.verifiedSigningArgument, "-ui-testing"])
        }
        try bootstrap.validateLaunch(arguments: [bootstrap.validateArgument, bootstrap.verifiedSigningArgument])
        try bootstrap.validateLaunch(arguments: [bootstrap.initializeArgument, bootstrap.verifiedSigningArgument])
    }

    @Test func temporaryFilesAreIsolatedAndCleanedOnSuccessAndFailure() throws {
        var directories: [URL] = []
        try CloudKitSchemaBootstrap.withTemporaryDirectory { directory in
            directories.append(directory)
            #expect(directory.deletingLastPathComponent().standardizedFileURL == FileManager.default.temporaryDirectory.standardizedFileURL)
            try Data("temporary".utf8).write(to: directory.appending(path: "schema.sqlite"))
        }
        #expect(throws: CocoaError.self) {
            try CloudKitSchemaBootstrap.withTemporaryDirectory { directory in
                directories.append(directory)
                try Data("temporary".utf8).write(to: directory.appending(path: "schema.sqlite"))
                throw CocoaError(.fileWriteOutOfSpace)
            }
        }
        #expect(directories.count == 2 && directories[0] != directories[1])
        #expect(directories.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
    }
}
#endif
