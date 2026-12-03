import Foundation

/// One non-consumable purchase unlocks named capabilities. New capabilities can join this policy without new products.
public enum PlusFeature: String, CaseIterable, Sendable {
    case alcoholFreeCollection
    case personalRecipes
}

public enum PlusAccess {
    public static let productID = "com.ziweiliu.xiaojiudan.plus.lifetime"
    public static let freeRecipeLimit = 2

    public static func allows(_ feature: PlusFeature, purchased: Bool) -> Bool { purchased }

    /// Existing work never becomes read-only, including after a refund or restoring a larger backup.
    public static func canSaveRecipe(id: String, existingIDs: Set<String>, purchased: Bool) -> Bool {
        purchased || existingIDs.contains(id) || existingIDs.count < freeRecipeLimit
    }
}
