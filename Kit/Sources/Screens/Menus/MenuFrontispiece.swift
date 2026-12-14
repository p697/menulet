import Catalog
import Ink
import SwiftUI

extension DrinkMenu {
    /// A scene for the host's menu, derived from its drinks. No document migration or
    /// new persisted selection is needed. Keep the starter editions visually distinct.
    var frontispiece: String {
        switch id {
        case DefaultDrinkMenus.afternoon.id: return "post1"
        case DefaultDrinkMenus.afterDinner.id: return "post2"
        case DefaultDrinkMenus.zeroProof.id: return "post0"
        default:
            guard let first = drinks.first?.snapshot.recipe else { return "post3" }
            if first.flavors.contains(.citrus) || first.flavors.contains(.fruity) { return "post0" }
            if first.flavors.contains(.fizzy) || first.flavors.contains(.refreshing) { return "post1" }
            return first.method == .shake ? "post3" : "post2"
        }
    }
}
