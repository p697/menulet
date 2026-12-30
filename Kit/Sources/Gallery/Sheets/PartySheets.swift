import Catalog
import Engine
import Screens
import SwiftUI

enum PartySheets {
    @MainActor static var all: [GallerySheet] {
        ["negroni", "manhattan", "dry_martini", "paloma", "whiskey_sour"].flatMap { id in
            GallerySheet.bilingual("batch-" + id) {
                Phone(height: 2300) {
                    BatchScreen(recipe: Sample.catalog.recipe(id)!, catalog: Sample.catalog, container: .constant(.millilitres(750)),
                                follow: { _ in })
                }
            }
        }
    }
}
