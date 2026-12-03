import Foundation

extension AppModel {
    /// Merge into the existing store without changing its schema or replacing its CloudKit identity.
    func restoreArchive(_ archive: DataImport.Prepared) throws -> DataImport.Counts {
        guard Store.mode != .unsaved else { throw DataImport.Failure.unsavedStore }
        let result = try DataImport.merge(archive, into: container.mainContext)
        refresh { reload() }
        return result
    }
}
