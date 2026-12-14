import Catalog
import Foundation

/// User-created state that stays on this device rather than entering the iCloud store.
enum LocalUserData {
    static let partyDraftKey = "nextPartyDraft.v1"
    static let recentSearchesKey = "recentDrinkSearches"
    static let recentRecipeIngredientsKey = "recentRecipeIngredients.v1"

    static func clear() {
        UserDefaults.standard.removeObject(forKey: "menulet.analyticsID")
        UserDefaults.standard.removeObject(forKey: partyDraftKey)
        L10n.defaults.removeObject(forKey: recentSearchesKey)
        L10n.defaults.removeObject(forKey: recentRecipeIngredientsKey)
        L10n.defaults.removeObject(forKey: CoastSession.saveKey)
    }
}
