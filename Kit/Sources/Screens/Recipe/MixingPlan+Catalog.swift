import Catalog
import Engine
import Ink

extension MixingPlan {
    /// A bundled score binds ingredient indices, never translated ingredient names. Saved ratios
    /// reuse the score only while their ingredient identities, units and instructions are intact.
    static func catalogPlan(recipe: Recipe, lines: [LineMatch], catalog: Catalog) -> MixingPlan? {
        let source = recipe.sourceRecipeID ?? recipe.id
        guard let reference = catalog.recipe(source) ?? Catalog.shared.recipe(source),
            let program = PreparationProgram.bundled[source],
            program.signature == PreparationProgram.signature(for: reference),
            recipe.method == reference.method, recipe.glass == reference.glass, recipe.ice == reference.ice,
            recipe.garnish == reference.garnish,
            recipe.items.count == reference.items.count,
            zip(recipe.items, reference.items).allSatisfy({
                $0.ingredient == $1.ingredient && $0.amount.unit == $1.amount.unit
            }),
            recognizesSteps(of: recipe, reference: reference),
            lines.count == recipe.items.count, zip(lines, recipe.items).allSatisfy({ $0.item == $1 }),
            recipe.items.allSatisfy({ $0.amount.value.isFinite && $0.amount.value > 0 })
        else { return nil }
        let ingredients = makeIngredients(recipe: recipe, lines: lines, catalog: catalog)
        guard ingredients.count == lines.count else { return nil }
        var beats: [MixingStoryboard.Beat] = [
            .init(.prepare, duration: 0.7, step: nil, caption: L10n.tr("先把这些备齐"), detail: L10n.tr("看一遍，再动手"))
        ]
        for (operationIndex, operation) in program.operations.enumerated() {
            if let ingredient = operation.ingredient, !ingredients.indices.contains(ingredient) { return nil }
            guard recipe.steps.indices.contains(operation.step) else { return nil }
            let action: MixingStoryboard.Action
            let duration: Double
            var caption: String
            var detail = recipe.steps[operation.step]
            let item = operation.ingredient ?? 0
            switch operation.kind {
            case .pour:
                action = .pour(item, portion: operation.portion ?? 1, measured: operation.measured ?? false)
                duration = operation.measured == true ? 3.6 : (operation.technique == .alongSpoon ? 3.5 : 1.65)
                caption = L10n.tr("倒入{0}", ingredients[item].name)
                detail = ingredients[item].measure
            case .dose:
                let count = Int(max(1, min(12, recipe.items[item].amount.value.rounded(.up))))
                action = .dose(item, count: count)
                duration = 1.25 + Double(count) * 0.15
                caption = ingredients[item].name
                detail = ingredients[item].measure
            case .fitStrainer:
                action = .fitStrainer
                duration = 1.25
                caption = L10n.tr("过滤")
            case .add:
                // A liquid stand-in (e.g. syrup for sugar) must flow, not fall as solid pieces.
                action = ingredients[item].isSolid ? .add(item)
                    : .pour(item, portion: operation.portion ?? 1, measured: false)
                duration = ingredients[item].isSolid ? 1.25 : 1.65
                caption = ingredients[item].name
                detail = ingredients[item].measure
            case .float:
                action = .float(item)
                duration = 2.3
                caption = L10n.tr("倒入{0}", ingredients[item].name)
            case .rinse:
                action = .rinse(item)
                duration = 2.4
                caption = ingredients[item].name
            case .rim:
                action = .rim
                duration = 1.9
                caption = L10n.tr("备料")
            case .ice:
                action = .ice
                duration = 3.2
                caption = recipe.ice == .crushed && operation.target != .mixing ? L10n.tr("装满碎冰") : L10n.tr("加满冰")
            case .seal:
                action = .seal
                duration = 0.85
                caption = L10n.tr("盖紧摇酒壶")
            case .shake:
                action = .shake
                duration = MixingStoryboard.shakeDuration
                caption = Method.shake.name
            case .open:
                action = .unseal
                duration = 1.6
                let willStrain = program.operations.dropFirst(operationIndex + 1).prefix(while: { $0.kind != .seal })
                    .contains { $0.kind == .strain }
                caption = willStrain ? L10n.tr("取下壶盖，放好滤冰器") : L10n.tr("开盖")
            case .strain:
                action = .strain
                duration = 3.8
                caption = L10n.tr("过滤")
            case .dump:
                action = .dump
                duration = 3.4
                caption = L10n.tr("倒入{0}", recipe.glass.name)
            case .stir:
                action = .stir
                duration = 2.4
                caption = Method.stir.name
            case .muddle:
                action = .muddle
                duration = 1.8
                caption = Method.muddle.name
            case .blend:
                action = .blend
                duration = 2.5
                caption = Method.blend.name
            case .heat:
                action = .heat
                duration = 2.2
                caption = L10n.tr("加热")
            case .whisk:
                action = .whisk
                duration = 2.2
                caption = L10n.tr("打发")
            case .roll:
                action = .roll
                duration = 3.3
                caption = L10n.tr("滚调")
            case .rest:
                action = .rest
                duration = 1.3
                caption = L10n.tr("静置")
            case .chill:
                action = .chill
                duration = 1.1
                caption = L10n.tr("备料")
            case .returnToMixing:
                action = .returnToMixing
                duration = 2.3
                caption = L10n.tr("转移")
            case .discardIce:
                action = .discardIce
                duration = 0.9
                caption = L10n.tr("过滤")
            case .garnish:
                action = .garnish
                duration = max(1.2, Double((program.garnishes ?? recipe.garnish).count) * 0.7)
                caption = L10n.tr("放好杯饰")
            case .decant:
                guard let vessel = operation.vessel else { return nil }
                action = .decant(vessel)
                duration = 3.3
                caption = L10n.tr("过滤")
            case .prep:
                guard let technique = operation.technique else { return nil }
                action = .prep(technique)
                duration = technique == .discardMeltwater ? 3.8 : 1.8
                caption = L10n.tr("备料")
            }
            if operation.kind == .shake, source == "daiquiri" { detail = L10n.tr("动作示意 · 实际摇和 10–12 秒") }
            if operation.kind == .stir, source == "negroni" { detail = L10n.tr("动作示意 · 实际搅拌约 20 秒") }
            if [.shake, .stir].contains(operation.kind),
               let seconds = actionDuration(in: reference.canonicalSteps[operation.step]) {
                caption += " " + L10n.tr("{0} 秒", seconds)
            }
            if let slot = operation.ingredient, let portion = operation.portion {
                detail = StepAmount(recipe.items[slot].amount, portion: portion).text()
            }
            beats.append(
                .init(
                    action, duration: duration, step: operation.step, caption: caption, detail: detail,
                    target: operation.target, technique: operation.technique, quantity: operation.portion ?? 1,
                    consumedIngredient: [.prep, .rim].contains(operation.kind) ? operation.ingredient : nil))
        }
        beats.append(
            .init(
                .serve, duration: 1.6, step: program.servingStep, caption: L10n.tr("这杯，给你"),
                detail: program.servingStep.map { recipe.steps[$0] } ?? recipe.name))
        var openings = [0]
        if let process = beats.firstIndex(where: {
            [.seal, .stir, .muddle, .blend, .heat, .whisk, .roll].contains($0.action)
        }), process > 1 {
            openings.append(process)
        }
        if let transfer = beats.firstIndex(where: { [.strain, .dump, .garnish].contains($0.action) }),
            transfer > openings.last!
        {
            openings.append(transfer)
        }
        openings.append(beats.count - 1)
        var times = [0.0]
        for beat in beats { times.append(times.last! + beat.duration) }
        func stageTitle(_ beat: MixingStoryboard.Beat) -> String {
            switch beat.action {
            case .seal: return Method.shake.name
            case .stir: return Method.stir.name
            case .garnish: return L10n.tr("杯饰")
            case .dump: return L10n.tr("转移")
            case .serve: return L10n.tr("上桌")
            default: return beat.caption
            }
        }
        let stages = openings.enumerated().map { i, index in
            MixingStoryboard.Stage(
                id: i,
                title: i == 0
                    ? L10n.tr("备料")
                    : stageTitle(beats[index]),
                start: times[index],
                end: times[i + 1 < openings.count ? openings[i + 1] : beats.count])
        }
        var drink = DrinkSpec(recipe)
        drink.garnish = program.garnishes ?? recipe.garnish
        return MixingPlan(
            name: recipe.name,
            storyboard: MixingStoryboard(
                ingredients: ingredients, beats: beats, drink: drink,
                shaken: program.vessel == .shaker, stages: stages, vessel: program.vessel))
    }

    /// Recipe time remains distinct from the shorter demonstration. Parse canonical
    /// instructions once, so translations and saved unit choices cannot change it.
    static func actionDuration(in step: String) -> String? {
        guard let match = step.firstMatch(of: /(\d+)(?:\s*(?:到|至|~|～|-|–)\s*(\d+))?\s*秒/) else { return nil }
        return match.2.map { "\(match.1)–\($0)" } ?? String(match.1)
    }

    static func makeIngredients(recipe: Recipe, lines: [LineMatch], catalog: Catalog) -> [MixingStoryboard.Ingredient] {
        lines.enumerated().compactMap { index, line in
            let measure = Measure(id: index, line: line, catalog: catalog, localizeRecipeNote: !recipe.isPersonal)
            let used = measure.usedIngredient
            guard let ingredient = catalog[used] else { return nil }
            let program = PreparationProgram.bundled[recipe.sourceRecipeID ?? recipe.id]
            let liquidStandIn = used != line.item.ingredient && line.item.amount.millilitres != nil
                && [.syrup, .juice, .soda, .spirit, .liqueur, .wine, .bitters, .tea].contains(ingredient.kind)
            let solid = !liquidStandIn && (
                program?.operations.contains { $0.ingredient == index && [.add, .rim, .prep].contains($0.kind) } == true
                || line.item.amount.millilitres == nil)
            let liquid = !solid
            let vessel: VesselShape =
                liquid && [.fruit, .leaf, .jar, .egg].contains(ingredient.vessel) ? .smallBottle : ingredient.vessel
            let counted: [AmountUnit] = [.leaf, .sprig, .slice, .wedge, .cube, .scoop]
            let isCounted = counted.contains(line.item.amount.unit) || ingredient.vessel == .egg
            return .init(
                name: measure.useName, measure: Serving.text(for: line.item.amount, servings: 1), vessel: vessel,
                color: ingredient.color, millilitres: line.item.amount.millilitres ?? 0, isSolid: solid,
                identity: used.rawValue,
                pieceCount: isCounted ? Int(max(1, min(12, line.item.amount.value.rounded(.up)))) : nil,
                amount: line.item.amount)
        }
    }
}
