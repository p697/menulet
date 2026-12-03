import Catalog
import Engine
import Ink
import Screens
import SwiftUI

enum MixingSheets {
    @MainActor static var all: [GallerySheet] {
        let films:[GallerySheet] = ["dry_martini", "daiquiri", "negroni", "mojito", "new_york_sour", "pisco_sour", "manhattan"].flatMap { id in
            [0.0, 1.5, 2.4, 7.3, 7.5, 7.6, 7.8, 8.0, 8.5, 9.0, 10.0, 10.8, 11.5, 12.2, 13.2, 14.5, 16.0, 17.0, 18.3, 20.2].flatMap { time in
                GallerySheet.bilingual("mixing-\(id)-\(Int(time * 10))") {
                    let recipe = Sample.catalog.recipe(id)!
                    let lines = Matcher(catalog: Sample.catalog).match(recipe, pantry: Sample.pantry).lines
                    let plan = MixingPlan(recipe: recipe, lines: lines, catalog: Sample.catalog)!
                    return Phone {
                        MixingPreviewScreen(plan: plan, initialTime: min(time, plan.storyboard.duration), close: {}, follow: {})
                    }
                }
            }
        }
        let layouts:[GallerySheet]=[
            GallerySheet("mixing-small-phone") {
                let recipe=Sample.catalog.recipe("mojito")!
                let plan=MixingPlan(recipe:recipe,lines:Matcher(catalog:Sample.catalog).match(recipe,pantry:Sample.pantry).lines,catalog:Sample.catalog)!
                return Phone(height:667,width:320) {
                    MixingPreviewScreen(plan:plan,initialTime:12,close:{},follow:{})
                }
            },
            GallerySheet("mixing-large-type") {
                let recipe=Sample.catalog.recipe("coquito")!
                let plan=MixingPlan(recipe:recipe,lines:Matcher(catalog:Sample.catalog).match(recipe,pantry:Sample.pantry).lines,catalog:Sample.catalog)!
                return Phone {
                    MixingPreviewScreen(plan:plan,initialTime:5,close:{},follow:{})
                        .environment(\.dynamicTypeSize,.accessibility2)
                }
            },

        ]
        return films+layouts
    }
}
