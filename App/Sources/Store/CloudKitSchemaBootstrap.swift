#if DEBUG
import CloudKit
import CoreData
import Foundation
import os
import SwiftData

/// An operator-only launch mode. It never opens default.store or inserts app models. Core Data's schema API
/// creates and removes its own representative records in Development; production deployment remains separate.
enum CloudKitSchemaBootstrap {
    static let containerIdentifier = "iCloud.com.ziweiliu.xiaojiudan"
    static let initializeArgument = "-initialize-cloudkit-schema"
    static let validateArgument = "-validate-cloudkit-schema"
    /// The operator must first inspect the signed app with codesign and verify the CloudKit environment is
    /// Development, the team is C8TM82D73W and get-task-allow is true. iOS has no public SecTask entitlement API.
    static let verifiedSigningArgument = "-cloudkit-development-signing-verified"

    enum Mode: String, Sendable {
        case validate, initialize
    }

    struct Receipt: Sendable {
        let mode: Mode
        let entityCount: Int
    }

    struct Failure: Error, Sendable {
        let stage: String
        let domain: String?
        let code: Int?

        init(_ stage: String, underlying: Error? = nil) {
            self.stage = stage
            let error = underlying.map { $0 as NSError }
            domain = error?.domain
            code = error?.code
        }

        /// Error codes help the operator diagnose signing or account failures without printing record contents,
        /// paths, account identifiers or arbitrary server error descriptions.
        var diagnostic: String {
            guard let domain, let code else { return stage }
            return "\(stage) (\(domain):\(code))"
        }
    }

    static func requestedMode(arguments: [String]) -> Mode? {
        if arguments.contains(initializeArgument) { return .initialize }
        if arguments.contains(validateArgument) { return .validate }
        return nil
    }

    static func validateLaunch(arguments: [String]) throws {
        let flags = [initializeArgument, validateArgument].filter(arguments.contains)
        guard flags.count == 1 else { throw Failure("requires-one-explicit-mode") }
        guard arguments.contains(verifiedSigningArgument) else { throw Failure("development-signing-not-verified") }
        guard !arguments.contains("-ui-testing") else { throw Failure("cannot-combine-with-ui-testing") }
    }

    static func managedObjectModel() throws -> NSManagedObjectModel {
        guard #available(iOS 26, *), let model = NSManagedObjectModel.makeManagedObjectModel(for: Store.schema) else {
            throw Failure("managed-object-model-unavailable")
        }
        return model
    }

    /// The fresh directory is generated here, never accepted as an argument. Cleanup therefore cannot reach an
    /// existing user store, even after loading or initialization fails.
    static func withTemporaryDirectory<T>(_ operation: (URL) throws -> T) throws -> T {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "Menulet-CloudKit-Schema-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let result: Result<T, Error>
        do { result = .success(try operation(directory)) }
        catch { result = .failure(error) }
        do { try FileManager.default.removeItem(at: directory) }
        catch { throw Failure("temporary-store-cleanup-failed", underlying: error) }
        return try result.get()
    }

    @concurrent
    static func run(arguments: [String]) async throws -> Receipt {
        do {
            try validateLaunch(arguments: arguments)
            guard let mode = requestedMode(arguments: arguments) else { throw Failure("no-bootstrap-request") }
            print("[CloudKitSchema] START mode=\(mode.rawValue) environment=Development userStore=unopened")
            let receipt = try withTemporaryDirectory { directory in
                // Unload, then release Core Data before removing the isolated SQLite files.
                try autoreleasepool {
                    let model = try managedObjectModel()
                    let container = NSPersistentCloudKitContainer(name: "MenuletSchemaBootstrap", managedObjectModel: model)
                    let description = NSPersistentStoreDescription(url: directory.appending(path: "schema.sqlite"))
                    let options = NSPersistentCloudKitContainerOptions(containerIdentifier: containerIdentifier)
                    options.databaseScope = .private
                    description.cloudKitContainerOptions = options
                    description.shouldAddStoreAsynchronously = false
                    description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
                    container.persistentStoreDescriptions = [description]
                    let loadingError = OSAllocatedUnfairLock<Error?>(initialState: nil)
                    var operationError: Error?
                    do {
                        container.loadPersistentStores { _, error in loadingError.withLock { $0 = error } }
                        if let error = loadingError.withLock({ $0 }) { throw Failure("temporary-store-load-failed", underlying: error) }
                        print("[CloudKitSchema] MODEL_READY entities=\(model.entities.count) temporaryStore=true")
                        do { try container.initializeCloudKitSchema(options: mode == .validate ? [.dryRun] : []) }
                        catch { throw Failure("schema-initialization-failed", underlying: error) }
                    } catch { operationError = error }

                    var unloadError: Error?
                    for store in container.persistentStoreCoordinator.persistentStores {
                        do { try container.persistentStoreCoordinator.remove(store) }
                        catch { unloadError = error }
                    }
                    if let unloadError { throw Failure("temporary-store-unload-failed", underlying: unloadError) }
                    if let operationError { throw operationError }
                    return Receipt(mode: mode, entityCount: model.entities.count)
                }
            }
            print("[CloudKitSchema] COMPLETED mode=\(mode.rawValue) entities=\(receipt.entityCount) temporaryStore=removed userStore=unopened")
            return receipt
        } catch {
            let failure = (error as? Failure) ?? Failure("bootstrap-failed", underlying: error)
            print("[CloudKitSchema] FAILED \(failure.diagnostic) userStore=unopened")
            throw failure
        }
    }
}
#endif
