import Catalog
import Foundation
import Screens

/// User-created state that stays on this device rather than entering the iCloud store.
enum LocalUserData {
    static let partyDraftKey = "nextPartyDraft.v1"
    /// How each month was chosen to be painted, for the months that are not stained glass.
    static let monthStylesKey = "month.styles.v1"
    static let shownPicksKey = "daily.shown.v1"
    static let recentSearchesKey = "recentDrinkSearches"
    static let recentRecipeIngredientsKey = "recentRecipeIngredients.v1"

    static func clear() {
        UserDefaults.standard.removeObject(forKey: "menulet.analyticsID")
        UserDefaults.standard.removeObject(forKey: partyDraftKey)
        L10n.defaults.removeObject(forKey: recentSearchesKey)
        L10n.defaults.removeObject(forKey: recentRecipeIngredientsKey)
        L10n.defaults.removeObject(forKey: CoastSession.saveKey)
        L10n.defaults.removeObject(forKey: monthStylesKey)
        L10n.defaults.removeObject(forKey: shownPicksKey)
        L10n.defaults.removeObject(forKey: EverydayOffer.answeredKey)
    }
}
