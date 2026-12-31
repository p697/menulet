import Catalog
import Engine
import Testing
@testable import Screens

struct FollowPlanTests {
    private func plan(_ id: String, servings: Int = 1, pantry: Pantry = Pantry()) -> FollowPlan {
        let catalog = Catalog.shared
        let recipe = catalog.recipe(id)!
        let lines = Matcher(catalog: catalog).match(recipe, pantry: pantry).lines
        return L10n.$override.withValue("zh-Hans") {
            FollowPlan(.init(recipe: recipe, strength: StrengthEstimator(catalog: catalog).estimate(recipe), servings: servings,
                             lines: lines, catalog: catalog))
        }
    }

    /// A tool somebody does not own is no dead end: a touch says what does its work at home.
    @Test func everyToolSaysWhatDoesItsWorkAtHome() {
        for recipe in Catalog.shared.recipes {
            for tool in plan(recipe.id).tools { #expect(tool.atHome != nil, "\(recipe.id): \(tool.name)") }
        }
    }

    /// Every amount turns up on a step page, not only on the prep list.
    @Test(arguments: Catalog.shared.recipes.map(\.id))
    func everyLineIsOnAStep(id: String) {
        let plan = plan(id)
        #expect(Set(plan.steps.flatMap { $0.measures.map(\.id) }) == Set(plan.measures.map(\.id)))
    }

    @Test func fruitGoesWithTheStepThatSqueezesIt() {
        // "挤一角青柠放进杯里": the lime shows on the step that uses it.
        #expect(plan("gin_tonic").steps[3].measures.map(\.name) == ["青柠"])
    }

    @Test func drinksBuiltInTheGlassShowOneGlass() {
        let plan = plan("mojito", servings: 2)
        #expect(plan.perGlass)
        #expect(plan.steps[0].note == "2 杯并排一起做，用量都按一杯写。")
        #expect(plan.steps.dropFirst().allSatisfy { $0.note == nil })
    }

    @Test func shakenDrinksAreSharedOutWhenStrained() {
        let plan = plan("daiquiri", servings: 2)
        #expect(!plan.perGlass)
        #expect(plan.steps.map(\.note) == [nil, nil, "分倒进 2 个杯子。"])
        #expect(self.plan("daiquiri").steps.allSatisfy { $0.note == nil })
    }

    @Test func blendedDrinksAreSharedOutWhenPoured() {
        #expect(plan("pina_colada", servings: 3).steps.map(\.note) == [nil, "分倒进 3 个杯子。", nil])
    }

    @Test func tastingTimerHasItsOwnPageAndDoesNotChangeThePrecedingTimer() {
        let mixing = FollowAlongScreen.StepClock(step: 1, seconds: 12)
        let repeatShake = FollowAlongScreen.StepClock(step: 1, seconds: 5, tasting: true)
        let repeatStir = FollowAlongScreen.StepClock(step: 2, seconds: 10, elapsed: 10, tasting: true)
        #expect(mixing.page == .step(1))
        #expect(repeatShake.page == .taste && !repeatShake.rang)
        #expect(repeatShake.ends.timeIntervalSince(repeatShake.started) == 5)
        #expect(repeatStir.page == .taste && repeatStir.rang)
        #expect(plan("manhattan").taste?.fixes.first { $0.verdict == .tooStrong }?.remedy == .mixLonger(seconds: 10))
        #expect(plan("daiquiri").taste?.fixes.first { $0.verdict == .tooStrong }?.remedy == .mixLonger(seconds: 5))
    }

    @Test func readsHowLongAStepTakes() {
        #expect(FollowPlan.seconds(in: "用吧勺搅拌约 20 秒，让酒体变冷变顺。") == 20)
        #expect(FollowPlan.seconds(in: "用力摇 10 到 12 秒，壶身结霜就好。") == 12)
        #expect(FollowPlan.seconds(in: "古典杯放一块大冰。") == nil)
    }

    /// 尝一口 comes before a shaken or stirred drink is strained, and once a drink built in the glass is in and mixed.
    @Test func tastedBeforeStrainingOrOnceMixed() {
        #expect(plan("daiquiri").pages == [.prep, .step(0), .step(1), .taste, .step(2), .done])
        #expect(plan("manhattan").pages == [.prep, .step(0), .step(1), .step(2), .taste, .step(3), .done])
        #expect(plan("tom_collins").pages == [.prep, .step(0), .step(1), .taste, .step(2), .step(3), .done])
        // Built: after the stir, before the garnish; the mojito's last step is its stir.
        #expect(plan("negroni").pages == [.prep, .step(0), .step(1), .step(2), .taste, .step(3), .done])
        #expect(plan("mojito", servings: 2).pages == [.prep, .step(0), .step(1), .step(2), .step(3), .taste, .done])
        #expect(plan("mojito", servings: 2).taste?.vessel == .glass)
        #expect(plan("daiquiri", servings: 2).taste?.vessel == .shaker)
    }

    @Test func notTastedOnTheWay() {
        // Egg white, blended.
        for id in ["whiskey_sour", "pina_colada"] {
            #expect(plan(id).taste == nil, "\(id)")
            #expect(!plan(id).pages.contains(.taste), "\(id)")
        }
    }

    @Test func missingMainSpiritIsNamed() {
        #expect(plan("old_fashioned").missingBase == "波本威士忌")
        #expect(plan("old_fashioned", pantry: Pantry(owned: ["bourbon"])).missingBase == nil)
    }
}

extension FollowPlanTests {
    @Test func allowForExtraSyrupPerGlassAndTreatExistingAdditionsAsUsedSpace() throws {
        let taste = FollowPlan.Taste(vessel: .glass, fixes: [], room: 5)
        let sweeten = TasteFix.Remedy.add("simple_syrup", perGlass: 5)
        #expect(!taste.needsRoom(for: sweeten, after: []))
        #expect(taste.needsRoom(for: sweeten, after: [sweeten]))
        #expect(!taste.needsRoom(for: .mixLonger(seconds: 10), after: [sweeten]))
        let catalog = Catalog.shared
        var cup = CoastCup(glass: .martini)
        for action: CoastCup.Move in [.pour("pea_tea", 60), .pour("lemon_juice", 15), .pour("gin", 30),
                                      .pour("soda_water", 75)] {
            try cup.apply(action, in: catalog)
        }
        let saved = try #require(cup.recipe(id: "personal_sky", name: "Night", catalog: catalog))
        let plan = FollowPlan(.init(recipe: saved, strength: StrengthEstimator(catalog: catalog).estimate(saved),
                                    servings: 2, lines: Matcher(catalog: catalog).match(saved, pantry: Pantry()).lines, catalog: catalog))
        #expect(plan.taste?.room == 0 && plan.taste?.needsRoom(for: sweeten, after: []) == true)
    }
}
