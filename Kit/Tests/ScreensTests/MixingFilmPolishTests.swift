import AVFAudio
import Catalog
import Engine
import Foundation
import Testing
@testable import Ink
@testable import Screens

struct MixingFilmPolishTests {
    private func board(_ id: String) throws -> MixingStoryboard {
        let recipe = try #require(Catalog.shared.recipe(id))
        return try #require(MixingPlan(recipe: recipe,
            lines: Matcher(catalog: .shared).match(recipe, pantry: Pantry()).lines, catalog: .shared)).storyboard
    }

    @Test func aMeasuredIngredientKeepsOneCaptionThroughoutItsEntirePour() throws {
        try L10n.$override.withValue("zh-Hans") {
            try VolumeUnit.$override.withValue(.millilitres) {
                let b = try board("daiquiri"), captions = MixingCaptions(b)
                #expect(captions.cues.first?.text == "")
                for i in b.beats.indices {
                    guard let ingredient = b.beats[i].action.ingredient else { continue }
                    let expected = b.ingredients[ingredient].name + " " + b.ingredients[ingredient].measure.replacingOccurrences(of: " ml", with: " 毫升")
                    for fraction in [0.01, 0.3, 0.6, 0.99] {
                        #expect(captions.cue(at: b.start(of: i) + b.beats[i].duration * fraction).current.text == expected)
                    }
                }
                let seal = try #require(b.beats.firstIndex { $0.action == .seal })
                let shake = try #require(b.beats.firstIndex { $0.action == .shake })
                #expect(captions.cue(at: b.start(of: seal)).current == captions.cue(at: b.start(of: shake)).current)
                #expect(captions.cue(at: b.start(of: shake)).current.text.contains("10–12"))
            }
        }
    }

    @Test func topUpsStayNaturalWhileSplitMeasuredAmountsRespectOunces() throws {
        try L10n.$override.withValue("en") {
            try VolumeUnit.$override.withValue(.ounces) {
                let b = try board("mojito"), captions = MixingCaptions(b)
                var split = 0
                for i in b.beats.indices {
                    guard case .pour(let item, let portion, _) = b.beats[i].action, portion != 1 else { continue }
                    split += 1
                    let last = !b.beats.dropFirst(i + 1).contains { $0.action.ingredient == item }
                    let expected = b.ingredients[item].name + " " + L10n.tr(last ? "加满" : "少许")
                    #expect(captions.cue(at: b.start(of: i)).current.text == expected)
                    #expect(!expected.contains("毫升"))
                }
                #expect(split > 0)
                let measured = MixingStoryboard(ingredients: b.ingredients, beats: [
                    .init(.pour(1, portion: 0.5, measured: true), duration: 3.6, step: 0, caption: "")
                ], drink: b.drink, shaken: false)
                #expect(MixingCaptions(measured).cues.first?.text == b.ingredients[1].name + " " + Serving.volume(10))
            }
        }
    }

    @Test func allRecipesDescribeOnlyTheCurrentActionAndDeduplicateHandlingCaptions() throws {
        try L10n.$override.withValue("zh-Hans") {
            for recipe in Catalog.shared.recipes {
                let b = try board(recipe.id), captions = MixingCaptions(b)
                #expect(!captions.cues.isEmpty)
                #expect(zip(captions.cues, captions.cues.dropFirst()).allSatisfy { $0.text != $1.text && $0.start < $1.start })
                for i in b.beats.indices {
                    let beat = b.beats[i]
                    switch beat.action {
                    case .prep, .rim, .chill:
                        let text = captions.cue(at: b.start(of: i)).current.text
                        #expect(!text.isEmpty && text.count <= 10, "\(recipe.id): \(text)")
                        #expect(!text.contains("，") && !text.contains("。"), "No recipe paragraphs in action captions")
                        #expect(text != "备料", "Name the actual preparation action")
                    default: break
                    }
                }
            }
        }
    }

    @Test func meltwaterDoesNotRepeatIceOrStirringAndHotGlassesAreNotChilled() throws {
        try L10n.$override.withValue("zh-Hans") {
            var drainingRecipes = 0
            for recipe in Catalog.shared.recipes {
                let b = try board(recipe.id), captions = MixingCaptions(b)
                for i in b.beats.indices where b.beats[i].action == .prep(.discardMeltwater) {
                    drainingRecipes += 1
                    for progress in [0.0, 0.4, 0.99] {
                        #expect(captions.cue(at: b.start(of: i) + b.beats[i].duration * progress).current.text == "倒掉化出的水")
                    }
                }
            }
            #expect(drainingRecipes >= 4)
            for (recipe, expected) in [("hot_toddy", "温杯"), ("ramos_gin_fizz", "冰镇杯子"),
                                       ("margarita", "杯口蘸盐"), ("brandy_crusta", "杯口蘸糖"),
                                       ("white_russian", "轻打奶油"), ("thai_iced_tea", "滤掉残渣")] {
                #expect(try MixingCaptions(board(recipe)).cues.contains { $0.text == expected }, "\(recipe)")
            }
        }
    }

    @Test func preparationCaptionsAreLocalizedIndependentlyOfRecipeParagraphs() throws {
        for language in L10n.languages {
            try L10n.$override.withValue(language.id) {
                let b = try board("oolong_hai"), captions = MixingCaptions(b)
                let index = try #require(b.beats.firstIndex { $0.action == .prep(.discardMeltwater) })
                let text = captions.cue(at: b.start(of: index)).current.text
                #expect(text == L10n.tr("倒掉化出的水"))
                #expect(text != b.beats[index].detail)
                if !L10n.isChinese { #expect(text != "倒掉化出的水") }
            }
        }
    }

    @Test func completeBarNeverDisappearsAndLabelsHandOffContinuously() throws {
        let b = try board("daiquiri")
        let keys = ["glass", "shaker", "lid", "jigger", "spoon", "strainer", "bottle.0", "rack.0", "ice.bucket"]
        for t in stride(from: 0.0, through: b.duration, by: 0.07) {
            let emphasis = MixingEmphasis(board: b, time: t)
            #expect(keys.allSatisfy { (0.64...1.00001).contains(emphasis.opacity($0)) })
        }
        for i in b.beats.indices.dropFirst() {
            let before = MixingEmphasis(board: b, time: b.start(of: i) - 0.00001)
            let after = MixingEmphasis(board: b, time: b.start(of: i) + 0.00001)
            #expect(keys.allSatisfy { abs(before.opacity($0) - after.opacity($0)) < 0.001 })
        }
        let finish = MixingEmphasis(board: b, time: b.duration)
        #expect(finish.opacity("glass") == 1)
        #expect(finish.opacity("bottle.0") == 0.64)
    }

    @Test func foleyFollowsVisibleStreamsAndContactRatherThanTheStartOfTheAction() throws {
        let b = try board("daiquiri"), score = MixingSoundScore(b)
        #expect(!score.cues.isEmpty)
        for cue in score.cues where cue.asset.hasPrefix("pour-") || cue.asset == "strain" {
            let motion = MixingMotion.sample(b, at: cue.start + 0.01)
            #expect(motion.streams.contains { $0.strength > 0.02 })
        }
        for cue in score.cues where cue.asset.hasPrefix("ice-") {
            let before = MixingMotion.sample(b, at: cue.start - 1.0 / 30).ice.filter(\.landed).count
            let after = MixingMotion.sample(b, at: cue.start + 1.0 / 30).ice.filter(\.landed).count
            #expect(after > before)
        }
        let finish = b.duration
        #expect(score.active(at: finish).isEmpty)
        #expect(score.active(at: .nan).isEmpty)
        // Seeking is stateless: no skipped contact events are replayed.
        let now = score.cues[score.cues.count / 2].start + 0.02
        _ = score.active(at: finish)
        #expect(score.active(at: now) == score.cues.filter { $0.start <= now && $0.end > now })
    }

    @Test func dryShakeDoesNotPlayIceAndEveryTechniqueHasBoundedCues() throws {
        for id in ["daiquiri", "negroni", "mojito", "pisco_sour", "ramos_gin_fizz", "coquito", "b52", "pina_colada", "sazerac", "lava_flow"] {
            let b = try board(id), score = MixingSoundScore(b)
            #expect(Set(score.cues.map(\.id)).count == score.cues.count)
            for cue in score.cues {
                #expect(cue.start >= 0 && cue.duration > 0 && cue.end <= b.duration + 0.000001)
            }
            if id == "pisco_sour" {
                let dry = try #require(b.beats.firstIndex { $0.action == .shake })
                #expect(score.active(at: b.start(of: dry) + b.beats[dry].duration / 2).isEmpty)
                #expect(score.cues.filter { $0.asset == "shake" }.count == 1)
            }
        }
    }

    @MainActor @Test func bundledFoleyCanBeDecodedWithoutTheDemoOrANetworkConnection() throws {
        let names = (1...4).map { "pour-\($0)" } + (1...5).map { "ice-\($0)" } + ["stir", "shake", "strain", "seal", "unseal"]
            + ["drop", "crush", "sprinkle", "finish"]
        for name in names {
            let url = try #require(MixingSoundPlayer.resourceURL(name))
            let audio = try AVAudioPlayer(contentsOf: url)
            #expect(audio.duration > 0.03 && audio.duration < 6)
        }
    }
}
