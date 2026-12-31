import Catalog
import Engine
import Ink
import SwiftUI

extension Recipe {
    /// A private painting has its own spot even when its name is shared with a classic.
    public var swatchID: String { isPersonal ? id : cocktailID }
}

/// A snapshot for one edition of the card. Alternate recipes remain reachable when a different
/// version of the drink is the one the reader can make (or the one they saved).
public struct ColourPantry {
    let ready: [String: Recipe]
    /// Those among `ready` that would come out in another colour, by drop.
    let faded: Set<String>
    let liked: [String: Recipe]
    let owned: Set<IngredientID>
    let next: BottleSuggestion?
    /// How many more drinks the everyday things would make; nil until that is known.
    let everyday: Int?

    public init(ready: [DrinkSummary] = [], favorites: [Recipe] = [], pantry: Pantry = .init(), next: BottleSuggestion? = nil,
                everyday: Int? = nil) {
        self.ready = Dictionary(ready.map { ($0.recipe.swatchID, $0.recipe) }, uniquingKeysWith: { a, _ in a })
        let pale = Set(ready.filter(\.losesColour).map(\.id))
        faded = Set(self.ready.filter { pale.contains($0.value.id) }.keys)
        liked = Dictionary(favorites.map { ($0.swatchID, $0) }, uniquingKeysWith: { a, _ in a })
        owned = pantry.owned
        self.next = next
        self.everyday = everyday
    }
}

/// The lights the card can be read in: only the drinks that belong keep their paint.
public enum ColourLight: String, CaseIterable, Sendable {
    case all, ready, mine, liked, creations, zero

    /// The card is found in the light it was left in.
    static let key = "studio.colourLight"

    /// The drinks each light keeps. `had` holds the cocktails in the journal.
    public static func matches(_ model: MenuScreen.Model, had: Set<String>, supply: ColourPantry) -> [ColourLight: Set<String>] {
        let listed = model.swatches
        return [.ready: Set(listed.filter { supply.ready[$0.swatchID] != nil }.map(\.id)),
                .mine: Set(listed.filter { had.contains($0.swatchID) }.map(\.id)),
                .liked: Set(listed.filter { supply.liked[$0.swatchID] != nil }.map(\.id)),
                .creations: model.personal,
                .zero: Set(listed.filter(\.isNonAlcoholic).map(\.id))]
    }

    var title: String {
        switch self {
        case .all: L10n.tr("全部")
        case .ready: L10n.tr("家里能调")
        case .mine: L10n.tr("喝过")
        case .liked: L10n.tr("喜欢")
        case .creations: L10n.tr("我调的")
        case .zero: L10n.tr("无酒精")
        }
    }
}
