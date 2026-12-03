import Catalog
import Engine
import Foundation
import Ink

// What 跟着调 shows, worked out from the recipe text: which lines each step pours, the tool it uses, how full the glass
// is after it, and what changes when making more than one.

/// One recipe line, resolved for display.
struct Measure: Hashable, Identifiable {
    let id: Int
    let ingredient: IngredientID
    /// The recipe's own ingredient: what the prep list and the recipe page call it.
    let name: String
    /// What actually goes in, as the step pages call it: the stand-in when one is used, "自制糖浆" when one has to be
    /// made first, or the step's own word for it ("方糖").
    var useName: String
    let amount: Amount
    let status: LineStatus
    let optional: Bool
    /// Under the line on the prep list, worded like the recipe page.
    let prepNote: String?
    /// Under the line on a step page, where the big name is already the stand-in.
    let stepNote: String?
    /// A stand-in that has to be made before starting, e.g. "用白砂糖做糖浆：白糖和热水 1:1 化开即可。"
    let makeAhead: String?

    /// Stand-in notes that are a recipe ("白糖和热水 1:1 化开") rather than a trade-off ("酸感更圆润").
    private static let makingWords = ["化开", "煮", "泡", "萃", "放凉", "稀释", "兑", "榨"]

    init(id: Int, line: LineMatch, catalog: Catalog, localizeRecipeNote: Bool = true) {
        let name = catalog[line.item.ingredient]?.name ?? line.item.ingredient.rawValue
        let itemNote = line.item.displayNote(localized: localizeRecipeNote)
        var useName = name, prepNote = line.detailNote(catalog: catalog, localizeRecipeNote: localizeRecipeNote), stepNote = itemNote
        var makeAhead: String?
        switch line.status {
        case .substitute(let id, let note):
            let stand = catalog[id]?.name ?? id.rawValue
            if let note, Self.makingWords.contains(where: note.contains) {
                useName = L10n.tr("自制{0}", name)
                prepNote = Self.joined(L10n.tr("用{0}自制", stand), itemNote)
                stepNote = Self.joined(L10n.tr("备料时用{0}做好的", stand), itemNote)
                makeAhead = L10n.tr("用{0}做{1}：{2}", stand, name, L10n.content(note))
            } else {
                useName = stand
                stepNote = Self.joined(L10n.tr("代替{0}", name) + (note.map { " · \(L10n.content($0))" } ?? ""), itemNote)
            }
        case .missing, .uncertain:
            stepNote = Self.joined(itemNote, L10n.tr("先确认已备齐"))
        case .have, .optionalMissing:
            break
        }
        self.id = id
        ingredient = line.item.ingredient
        self.name = name
        self.useName = useName
        amount = line.item.amount
        status = line.status
        optional = line.item.optional
        self.prepNote = prepNote
        self.stepNote = stepNote
        self.makeAhead = makeAhead
    }

    /// What VoiceOver reads for the line, matching what the row shows.
    func spoken(onStep: Bool, servings: Int, perGlass: Bool = false) -> String {
        let amount = perGlass
            ? L10n.tr("每杯 {0}，共 {1} 杯", Serving.text(for: amount, servings: 1, spoken: true), servings)
            : Serving.text(for: amount, servings: servings, spoken: true)
        var parts = [onStep ? useName : name, amount]
        if status == .missing, !onStep { parts.append(L10n.tr("家里没有")) }
        if let tag { parts.append(tag) }
        if let note = onStep ? stepNote : prepNote { parts.append(note) }
        return parts.joined(separator: L10n.listSeparator)
    }

    /// Said beside the name.
    var tag: String? { optional ? L10n.tr("可省略") : nil }

    /// The same line, named the way a step names it when that is a different word for it ("方糖" for "白砂糖"),
    /// not just a shorter one ("咖啡" for "浓缩咖啡") or a stand-in's.
    func called(_ word: String?) -> Measure {
        guard let word, useName == name, !name.contains(word) else { return self }
        var copy = self
        copy.useName = word
        return copy
    }

    private static func joined(_ parts: String?...) -> String? {
        let parts = parts.compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: L10n.isChinese ? "。" : " · ")
    }
}

/// Everything the pages show, worked out once from the model.
struct FollowPlan {
    struct Step: Hashable {
        let text: String
        let measures: [Measure]
        let tool: BarTool
        /// The serving glass once this step is done. Nil while it is still empty, which includes while the drink is
        /// in a shaker or blender; the finished drink on the last step.
        let glass: DrinkSpec?
        /// Said under the step when making more than one: side by side, or how to split the shaker.
        let note: String?
        /// "搅拌约 20 秒": how long the step wants, for its timer.
        let seconds: Int?
    }

    /// What a step says, read once: its words without the "don't" clauses, whether ice goes in, and the tool it names
    /// or implies (nil when it only pours or sets out the glass).
    struct Reading {
        let said: String
        let ice: Bool
        let tool: BarTool?

        init(_ step: String, recipe: Recipe) {
            said = FollowPlan.affirmative(step)
            ice = FollowPlan.mentionsIce(said)
            tool = FollowPlan.tool(said: said, ice: ice, recipe: recipe)
        }
    }

    /// A recipe line a step names, and the word it uses when that word is the ingredient's own.
    struct Mention: Hashable {
        let line: Int
        let word: String?
    }

    let measures: [Measure]
    let tools: [BarTool]
    let steps: [Step]
    /// Stand-ins to make before starting.
    let makeAhead: [String]
    /// More than one drink, each made in the glass it is served in: the steps show one glass's worth.
    let perGlass: Bool
    /// The main spirit, when it's missing: the drink can't really be made without it.
    let missingBase: String?
    /// Names the text may use that must stay on one line: ingredients, their stand-ins and families, glasses, tools, ice.
    let names: [String]
    /// The pages in order: prep, each step with 尝一口 among them, done. Just the prep page when there are no steps.
    let pages: [FollowAlongScreen.Page]
    /// "尝一口", when the drink is one to taste and adjust on the way.
    let taste: Taste?

    struct Taste {
        /// Where the drink is when it is tasted.
        let vessel: TasteFix.Vessel
        /// What each word on the page does, "just right" last.
        let fixes: [TasteFix.Fix]
    }

    init(_ model: FollowAlongScreen.Model) {
        let recipe = model.recipe
        let servings = max(model.servings, 1)
        let measures = model.lines.enumerated().map { Measure(id: $0, line: $1, catalog: model.catalog, localizeRecipeNote: !recipe.isPersonal) }
        // A personal recipe's steps are in the user's language; the basic ones read as their source.
        let source = recipe.isPersonal ? recipe.canonicalSteps.map(RecipeDraft.sourceStep) : recipe.canonicalSteps
        let mentions = Self.assign(source, lines: model.lines, catalog: model.catalog)
        let readings = source.map { Reading($0, recipe: recipe) }
        let total = measures.compactMap(\.amount.millilitres).reduce(0, +)
        // Built, muddled and layered drinks, and stirred ones served on ice, are made in the glass they're served in.
        let buildsInGlass = (recipe.method == .build || recipe.method == .muddle || recipe.method == .layer
            || (recipe.method == .stir && recipe.ice != .none))
            && !source.contains { $0.contains("调酒杯") || $0.contains("搅拌杯") }
        let perGlass = buildsInGlass && servings > 1
        // Made in one shaker or blender for everyone, then shared out.
        let serve = buildsInGlass || servings == 1 ? nil : Self.serveStep(readings)
        var poured = 0.0
        var iced = false
        var steps: [Step] = []
        for (index, (text, mentioned)) in zip(recipe.steps, mentions).enumerated() {
            let used = mentioned.map { measures[$0.line].called(L10n.language == "zh-Hans" ? $0.word : nil) }
            let millilitres = used.compactMap(\.amount.millilitres)
            iced = iced || readings[index].ice
            if buildsInGlass { poured += millilitres.reduce(0, +) }
            let glass = index == recipe.steps.count - 1
                ? DrinkSpec(recipe)
                : poured > 0 ? Self.partial(recipe, fraction: total > 0 ? poured / total : 1, iced: iced) : nil
            let note: String? = if perGlass, index == 0 {
                L10n.tr("{0} 杯并排一起做，用量都按一杯写。", servings)
            } else if index == serve {
                L10n.tr("分倒进 {0} 个杯子。", servings)
            } else {
                nil
            }
            let tool = readings[index].tool ?? (millilitres.isEmpty ? .glass(recipe.glass) : .jigger)
            steps.append(Step(text: text, measures: used, tool: tool, glass: glass, note: note, seconds: Self.seconds(in: source[index])))
        }
        self.measures = measures
        self.steps = steps
        self.perGlass = perGlass
        makeAhead = measures.compactMap(\.makeAhead)
        tools = Self.tools(for: recipe, readings: readings)
        missingBase = recipe.base.flatMap { base in
            measures.first { $0.status.blocksMaking && model.catalog.lineage(of: $0.ingredient).contains(base) }?.name
        }
        names = Self.names(lines: model.lines, catalog: model.catalog)
        // Tasted in the shaker or mixing glass before it is strained, or in the glass once everything is in and mixed.
        let vessel: TasteFix.Vessel = buildsInGlass ? .glass : recipe.method == .shake ? .shaker : .mixingGlass
        let fixes = TasteFix.fixes(for: recipe, catalog: model.catalog, vessel: vessel)
        let mixing: Set<BarTool> = [.barSpoon, .muddler, .shaker]
        let tasted = fixes.isEmpty ? nil : buildsInGlass
            ? steps.lastIndex { !$0.measures.isEmpty || mixing.contains($0.tool) }
            : Self.serveStep(readings).flatMap { $0 > 0 ? $0 - 1 : nil }
        taste = tasted.map { _ in Taste(vessel: vessel, fixes: fixes) }
        pages = steps.isEmpty ? [.prep] : [.prep] + steps.indices.flatMap { $0 == tasted ? [.step($0), .taste] : [.step($0)] } + [.done]
    }

    /// Which recipe lines each step uses.
    ///
    /// A line belongs to the first step that names it (by name, alias or a more general name, longest match first,
    /// so "咖啡利口酒" never also counts as "咖啡"). A step that says "材料" or "三种酒" takes every line,
    /// or only the ones not yet used when it says "其余" / "剩下". A line no step names still goes somewhere, so its
    /// amount is never left on the prep list alone: with the step that names the fruit a juice comes from ("挤一角青柠"
    /// for 青柠汁), or else with the first step that uses anything.
    static func assign(_ steps: [String], lines: [LineMatch], catalog: Catalog) -> [[Mention]] {
        var terms: [(term: String, line: Int, own: Bool)] = []
        for (index, line) in lines.enumerated() {
            for (depth, id) in catalog.lineage(of: line.item.ingredient).enumerated() {
                guard let ingredient = catalog[id] else { continue }
                for term in [ingredient.canonicalName] + ingredient.aliases where term.count >= 2 { terms.append((term, index, depth == 0)) }
            }
        }
        terms.sort { $0.term.count > $1.term.count }
        func names(_ line: Int, in step: String) -> Bool {
            terms.contains { $0.line == line && step.localizedCaseInsensitiveContains($0.term) }
        }
        // A top-up ("补满苏打水") belongs on the step that fills the glass, even if an earlier step adds a splash.
        var fillStep: [Int: Int] = [:]
        for line in lines.indices where lines[line].item.amount.unit == .topUp {
            fillStep[line] = steps.lastIndex { $0.contains("满") && names(line, in: $0) }
        }
        var used = Set<Int>()
        var assigned = steps.enumerated().map { index, step in
            var picked: [Mention]
            // "所有材料倒进摇酒壶" brings everything in; "让材料混匀" only stirs what is already there.
            let addsAll = (step.contains("材料") || step.contains("种酒")) && ["倒", "放", "加", "摇"].contains { step.contains($0) }
            if addsAll {
                let rest = ["其余", "剩下", "其他"].contains { step.contains($0) }
                picked = lines.indices.filter { !rest || !used.contains($0) }.map { Mention(line: $0, word: nil) }
            } else {
                var text = step
                var found = Set<Int>()
                var words: [Int: String] = [:]
                for (term, line, own) in terms where text.localizedCaseInsensitiveContains(term) {
                    if found.insert(line).inserted, own { words[line] = term }
                    text = text.replacingOccurrences(of: term, with: String(repeating: "_", count: term.count), options: .caseInsensitive)
                }
                picked = found.filter { line in
                    if let fill = fillStep[line] { return fill == index }
                    return !used.contains(line)
                }.sorted().map { Mention(line: $0, word: words[$0]) }
            }
            used.formUnion(picked.map(\.line))
            return picked
        }
        guard !steps.isEmpty else { return assigned }
        for line in lines.indices where !used.contains(line) {
            let fruit = catalog[lines[line].item.ingredient].flatMap { $0.canonicalName.hasSuffix("汁") && $0.canonicalName.count > 2 ? String($0.canonicalName.dropLast()) : nil }
            let target = fruit.flatMap { fruit in steps.firstIndex { $0.contains(fruit) } }
                ?? assigned.firstIndex { !$0.isEmpty } ?? 0
            assigned[target].append(Mention(line: line, word: nil))
            assigned[target].sort { $0.line < $1.line }
        }
        return assigned
    }

    /// The step that takes the drink out of the shaker, mixing glass or blender: where it is shared out between glasses.
    static func serveStep(_ readings: [Reading]) -> Int? {
        let vessels: Set<BarTool> = [.shaker, .mixingGlass, .blender]
        guard let vessel = readings.firstIndex(where: { $0.tool.map(vessels.contains) == true }) else { return readings.indices.last }
        return readings.indices.first {
            $0 > vessel && (readings[$0].tool == .strainer || readings[$0].said.contains(/倒[进入][^，。；]*杯/))
        } ?? readings.indices.last
    }

    /// "搅拌约 20 秒" → 20, "摇 10 到 12 秒" → 12: the time a step asks for, if any.
    static func seconds(in step: String) -> Int? {
        guard let match = step.firstMatch(of: /(\d+)(?:\s*(?:到|至|~|～|-)\s*(\d+))?\s*秒/),
              let value = Int(match.2 ?? match.1), (3...300).contains(value) else { return nil }
        return value
    }

    static func names(lines: [LineMatch], catalog: Catalog) -> [String] {
        var names = Set(Glassware.allCases.map(\.name) + Ice.allCases.map(\.name))
        names.formUnion([BarTool.shaker, .strainer, .muddler, .barSpoon, .blender, .jigger, .mixingGlass].map(\.name))
        for line in lines {
            var ids = catalog.lineage(of: line.item.ingredient)
            if case .substitute(let stand, _) = line.status { ids.append(stand) }
            for id in ids {
                guard let ingredient = catalog[id] else { continue }
                names.formUnion(([ingredient.name] + ingredient.aliases).filter { $0.count >= 2 })
            }
        }
        return names.sorted()
    }

    /// The step with its "don't" clauses taken out, so "让它沉到杯底，不要搅" never draws a spoon.
    static func affirmative(_ step: String) -> String {
        step.replacing(/特别|分别|区别|个别|告别|类别|级别/, with: "")
            .replacing(/(不要|不用|不必|不需要|无需|切勿|勿|别|不(?=[加放搅摇滤捣倒]))[^，。；！？,.;!?]*/, with: "")
    }

    /// Whether ice goes in, from what a step says (`affirmative`); a chilled glass ("冰过的杯子") or straining it out
    /// doesn't count.
    static func mentionsIce(_ said: String) -> Bool {
        said.replacing(/冰[过镇好箱冻]|冰杯|滤掉冰|滤冰|去冰/, with: "").contains("冰")
    }

    /// The tool to draw for a step, from what it says (`affirmative`); nil when it only pours or sets out the glass.
    ///
    /// A tool the step names wins ("沿吧勺倒入"), then what the hands do (摇、捣、滤、搅), then the vessel, then ice.
    static func tool(said text: String, ice: Bool, recipe: Recipe) -> BarTool? {
        let named: [(word: String, tool: BarTool)] = [
            ("搅拌机", .blender), ("摇酒壶", .shaker), ("雪克壶", .shaker), ("摇壶", .shaker), ("滤冰器", .strainer),
            ("捣棒", .muddler), ("吧勺", .barSpoon), ("量酒器", .jigger), ("量杯", .jigger),
        ]
        if let tool = named.first(where: { text.contains($0.word) })?.tool { return tool }
        if recipe.method == .blend, ["打到", "打匀", "打成", "搅打"].contains(where: text.contains) { return .blender }
        if text.contains("摇") { return .shaker }
        if text.contains("捣") || text.contains("压碎") { return .muddler }
        if text.contains("滤") { return .strainer }
        if text.contains("搅") || text.contains("提拉") { return .barSpoon }
        if text.contains("调酒杯") || text.contains("搅拌杯") { return .mixingGlass }
        if ice { return .ice(recipe.ice == .none || recipe.ice == .hot ? .cubes : recipe.ice) }
        return nil
    }

    /// What to set out before starting: the glass, ice, the tools the method and steps call for, and a jigger.
    static func tools(for recipe: Recipe, readings: [Reading]) -> [BarTool] {
        var tools: [BarTool] = [.glass(recipe.glass)]
        if let ice = recipe.workingIce { tools.append(.ice(ice)) }
        var needed: Set<BarTool> = switch recipe.method {
        case .shake, .whipShake: [.shaker, .strainer]
        case .stir: recipe.ice == .none ? [.mixingGlass, .barSpoon, .strainer] : [.barSpoon]
        case .muddle: [.muddler, .barSpoon]
        case .blend: [.blender]
        case .build, .layer: [.barSpoon]
        }
        for case let tool? in readings.map(\.tool) {
            switch tool {
            case .glass, .ice: continue
            default: needed.insert(tool)
            }
        }
        let order: [BarTool] = [.shaker, .mixingGlass, .strainer, .muddler, .barSpoon, .blender]
        tools += order.filter(needed.contains)
        if recipe.items.contains(where: { $0.amount.unit == .ml }) { tools.append(.jigger) }
        return tools
    }

    /// The drink so far: part of its volume, ice once it has gone in, and no garnish, foam or fizz yet.
    static func partial(_ recipe: Recipe, fraction: Double, iced: Bool) -> DrinkSpec {
        let look = recipe.look
        let fraction = min(fraction, 1)
        return DrinkSpec(glass: recipe.glass,
                         look: DrinkLook(colors: look.colors, layered: look.layered, opacity: look.opacity, foam: false,
                                         bubbles: look.bubbles && fraction > 0.99, fill: look.fill * fraction),
                         ice: iced ? recipe.ice : .none, garnish: [], seed: InkRandom.hash(recipe.id))
    }
}

extension BarTool {
    var name: String {
        switch self {
        case .shaker: L10n.tr("摇酒壶")
        case .strainer: L10n.tr("滤冰器")
        case .muddler: L10n.tr("捣棒")
        case .barSpoon: L10n.tr("吧勺")
        case .blender: L10n.tr("搅拌机")
        case .jigger: L10n.tr("量酒器")
        case .mixingGlass: L10n.tr("调酒杯")
        case .glass(let glass): glass.name
        case .ice(let ice): ice.name
        }
    }
}
