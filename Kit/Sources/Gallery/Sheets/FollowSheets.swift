import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// 跟着调 beyond its pages (`RecipeSheets.followSheets`): the step timer, "这次换一下" and "核对用量" on paper.
enum FollowSheets {
    @MainActor static var all: [GallerySheet] {
        [
            // The negroni's 20-second stir: 8 seconds in, run out, and running while the next step is in view.
            GallerySheet("follow-timer") { Phone { FollowPreview(id: "negroni", page: .step(2), clock: .init(step: 2, seconds: 20, elapsed: 8)) } },
            GallerySheet("follow-timer-rang") { Phone { FollowPreview(id: "negroni", page: .step(2), clock: .init(step: 2, seconds: 20, elapsed: 20)) } },
            GallerySheet("follow-timer-tag") { Phone { FollowPreview(id: "negroni", page: .step(3), clock: .init(step: 2, seconds: 20, elapsed: 8)) } },
            GallerySheet("follow-timer-tag-rang") { Phone { FollowPreview(id: "negroni", page: .step(3), clock: .init(step: 2, seconds: 20, elapsed: 20)) } },
            // 尝一口: a shaken sour too sour, two mojitos built in their glasses too strong, a stirred drink just right,
            // and nothing chosen yet.
            GallerySheet("follow-taste") { Phone { FollowPreview(id: "daiquiri", page: .taste) } },
            GallerySheet("follow-taste-sour") { Phone { FollowPreview(id: "daiquiri", page: .taste, verdict: .tooSour) } },
            GallerySheet("follow-taste-sour-oz", volume: .ounces) { Phone { FollowPreview(id: "daiquiri", servings: 2, page: .taste, verdict: .tooSour) } },
            GallerySheet("follow-taste-strong") { Phone { FollowPreview(id: "mojito", servings: 2, page: .taste, verdict: .tooStrong) } },
            GallerySheet("follow-taste-right") { Phone { FollowPreview(id: "manhattan", page: .taste, verdict: .justRight) } },
            GallerySheet("follow-taste-small") { SmallPhone { FollowPreview(id: "margarita", page: .taste, verdict: .tooSweet) } },
            // Logging a daiquiri tasting sweetened, asked whether to keep the ratio.
            GallerySheet("log-tasted") { Phone(height: 1000) { TastedLogPreview() } },
            // A line to change, two gins to pick from, one missing.
            GallerySheet("measure-follow") { Phone(height: 1000) { MeasurePreview(id: "negroni", brands: ["gin": "Tanqueray"]) } },
            // The lime juice's amount being written: its units, each reading as this amount would.
            GallerySheet("measure-writing") { Phone(height: 1100) { MeasurePreview(id: "daiquiri", writing: 1) } },
            GallerySheet("measure-writing-oz", volume: .ounces) { Phone(height: 1100) { MeasurePreview(id: "daiquiri", writing: 1) } },
            // Logging two, the optional salt left out, kept as a version.
            GallerySheet("measure-log") {
                Phone(height: 1100) { MeasurePreview(id: "margarita", servings: 2, purpose: .log, skipsOptional: true, savesVersion: true) }
            },
        ]
    }
}

struct MeasurePreview: View {
    @State private var draft: MeasureDraft
    let purpose: MeasureSheet.Purpose
    let writing: Int?

    init(id: String, servings: Int = 1, brands: [String: String] = [:], purpose: MeasureSheet.Purpose = .follow, writing: Int? = nil,
         skipsOptional: Bool = false, savesVersion: Bool = false) {
        var draft = MeasureDraft(RecipeSnapshot(recipe: Sample.catalog.recipe(id)!, servings: servings, brands: brands))
        if skipsOptional { draft.skipped = Set(draft.items.filter(\.optional).map(\.id)) }
        draft.savesVersion = savesVersion
        _draft = State(initialValue: draft)
        self.purpose = purpose
        self.writing = writing
    }

    var body: some View {
        MeasureSheet(
            model: .init(purpose: purpose, catalog: Sample.catalog, pantry: Sample.pantry,
                         brands: ["gin": ["Tanqueray", "Bombay Sapphire"], "white_rum": ["Bacardí"]]),
            draft: $draft,
            actions: .init(close: {}, confirm: {}, replace: { _ in }),
            writing: writing
        )
    }
}

/// A daiquiri logged after 尝一口 added a teaspoon of syrup and a little more lime, the new ratio ticked to keep.
struct TastedLogPreview: View {
    @State private var name = ""
    @State private var draft: LogDraft
    private let tweaks: [String]

    init() {
        let base = RecipeSnapshot(recipe: Sample.catalog.recipe("daiquiri")!)
        let made = base.tasted([.add("simple_syrup", perGlass: 5), .add("lime_juice", perGlass: 5)], catalog: Sample.catalog)
        _draft = State(initialValue: LogDraft(rating: 5, date: Sample.date, snapshot: made, keepsTweaks: true))
        tweaks = LogSheet.tweaks(from: base, to: made, catalog: Sample.catalog)
    }

    var body: some View {
        LogSheet(model: .init(recipe: Sample.catalog.recipe("daiquiri"), today: Sample.date, tweaks: tweaks), name: $name, draft: $draft,
                 actions: .init(save: {}, cancel: {}, takePhoto: {}, choosePhoto: {}, removePhoto: {}, editMeasures: {}))
    }
}
