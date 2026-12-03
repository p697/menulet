import Catalog
import Foundation

extension StoredDrinkMenu {
    /// A versioned deletion receipt in the existing payload column: no CloudKit schema change is needed. Only
    /// reserved default IDs accept this value; ordinary menus continue to be physically removed.
    private static let defaultDeletion = Data("menulet:deleted-default-menu:v1".utf8)

    var isDefaultDeletion: Bool { DefaultDrinkMenus.ids.contains(identifier) && payload == Self.defaultDeletion }

    static func deletion(ofDefault id: UUID) -> StoredDrinkMenu {
        precondition(DefaultDrinkMenus.ids.contains(id))
        return StoredDrinkMenu(identifier: id, payload: defaultDeletion, modifiedAt: .now)
    }

    static func deletedDefaultIDs(in rows: [StoredDrinkMenu]) -> Set<UUID> {
        Set(rows.filter(\.isDefaultDeletion).map(\.identifier))
    }

    /// Deletion wins over a delayed initial copy or edit from another device. Remaining duplicates use the
    /// latest revision, so a newly seeded copy never replaces a user's older, edited copy.
    static func visible(in rows: [StoredDrinkMenu]) -> [StoredDrinkMenu] {
        let deleted = deletedDefaultIDs(in: rows)
        return rows.filter { !deleted.contains($0.identifier) }
            .sorted { $0.modifiedAt > $1.modifiedAt }.uniqued(by: \.identifier)
    }
}
