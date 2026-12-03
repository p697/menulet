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
                                follow: { _ in }, addToParty: { _ in })
                }
            }
        }
        + GallerySheet.bilingual("party-two") { Phone(height: 3200) { PartyPreview() } }
        + GallerySheet.bilingual("party-zero") { Phone(height: 3700) { PartyPreview(includesZero: true) } }
        + [GallerySheet("party-rtl", language: "ar") {
            Phone(height: 3600) { PartyPreview(includesZero: true).environment(\.layoutDirection, .rightToLeft) }
        }]
    }
}

private struct PartyPreview: View {
    var includesZero = false
    var body: some View {
        let ids = ["tom_collins", "moscow_mule"] + (includesZero ? ["negroni", "shirley_temple"] : [])
        let recipes = ids.compactMap(Sample.catalog.recipe)
        let plan = PartyPrep.plan(recipes: recipes, guests: 8, perGuest: 1, pantry: Sample.pantry, catalog: Sample.catalog,
                                  alcoholFreeGuests: includesZero ? 2 : 0, runningLow: ["gin"])
        PartyPrepNote(plan: plan, date: Sample.date, catalog: Sample.catalog, checked: ["prepare"], toggle: { _ in }, batch: { _, _ in })
            .padding(24)
    }
}
