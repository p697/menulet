import Catalog
import Engine
import Ink
import Screens
import SwiftUI

enum TonightSheets {
    @MainActor static var all: [GallerySheet] {
        GallerySheet.bilingual("tonight") { Phone { TonightPreview() } }
            + [
                GallerySheet("tonight-mood") { Phone { TonightPreview(mood: .bitter) } },
                GallerySheet("tonight-spirit") { Phone { TonightPreview(spirit: .rum) } },
                // Both at once, and a pair tonight's cabinet can't make.
                GallerySheet("tonight-mood-spirit") { Phone { TonightPreview(mood: .refreshing, spirit: .gin) } },
                GallerySheet("tonight-spirit-none") { Phone { TonightPreview(mood: .creamy, spirit: .agave) } },
            ]
            // Every drink tonight needs a swap: lemon for the Gimlet's lime, sugar for its syrup.
            + GallerySheet.bilingual("tonight-swaps") { Phone { TonightPreview(owned: ["gin", "lemon_juice", "sugar"]) } }
            // Nothing to make yet, only drinks one bottle away; the kitchen would help.
            + GallerySheet.bilingual("tonight-almost") { Phone { TonightPreview(owned: ["gin", "lime_juice"], kitchen: true) } }
            // Nothing ready and nothing one bottle away, with the kitchen to try; then without it.
            + GallerySheet.bilingual("tonight-empty") { Phone { TonightEmptyPreview(kitchen: true) } }
            // Not a bottle at home: no list of what one more would make.
            + GallerySheet.bilingual("tonight-no-bottles") { Phone { TonightPreview(owned: []) } }
            + [GallerySheet("tonight-empty-bare") { Phone { TonightEmptyPreview(kitchen: false) } }]
    }
}

/// `owned`: a cabinet of its own instead of the sample's. `kitchen`: 翻翻冰箱 would add drinks to it.
struct TonightPreview: View {
    var owned: Set<IngredientID>?
    var kitchen = false
    @State var mood: Mood?
    @State var spirit: DrinkFamily?

    init(owned: Set<IngredientID>? = nil, kitchen: Bool = false, mood: Mood? = nil, spirit: DrinkFamily? = nil) {
        self.owned = owned
        self.kitchen = kitchen
        _mood = State(initialValue: mood)
        _spirit = State(initialValue: spirit)
    }

    var body: some View {
        let menu = owned.map { MenuBuilder(catalog: Sample.catalog).menu(for: Pantry(owned: $0), on: Sample.date) } ?? Sample.menu
        TonightScreen(
            model: .init(ready: menu.ready, almost: menu.almost, catalog: Sample.catalog, cabinetIsEmpty: owned?.isEmpty == true),
            mood: $mood,
            spirit: $spirit,
            actions: .init(open: { _ in }, addToShoppingList: { _ in }, openKitchen: kitchen ? {} : nil, openCabinet: {})
        )
    }
}

/// A cabinet that makes nothing and has nothing one bottle away.
struct TonightEmptyPreview: View {
    let kitchen: Bool

    var body: some View {
        TonightScreen(model: .init(ready: [], almost: [], catalog: Sample.catalog), mood: .constant(nil), spirit: .constant(nil),
                      actions: .init(open: { _ in }, addToShoppingList: { _ in }, openKitchen: kitchen ? {} : nil, openCabinet: {}))
    }
}
