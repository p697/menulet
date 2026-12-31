import Catalog
import Engine
import Foundation
import Ink

/// One ingredient line being written: the amount stays text while the user types it.
///
/// Where amounts read in ounces, millilitre amounts are typed in ounces and saved as millilitres. An amount left as it
/// was loaded keeps its exact millilitres, so opening a recipe in ounces never rounds it.
public struct EditableMeasure: Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var ingredient: IngredientID
    public var amount: String
    public var unit: AmountUnit = .ml
    public var optional = false
    public var note: String?
    public var brand = ""
    /// Millilitre amounts are typed in ounces.
    public let ounces: Bool
    /// The amount as loaded, and the text it was shown as.
    private var loaded: Amount?
    private var loadedText: String?
    /// Temporary clipboard order, so resolving an unknown middle line does not move it to the end of a layered drink.
    fileprivate(set) var pasteOrder: Int?

    /// The units offered when writing an amount, most used first.
    public static let units: [AmountUnit] = [.ml, .drop, .scoop, .cm, .dash, .barspoon, .tsp, .piece, .slice, .wedge, .leaf, .sprig, .pinch, .cube, .topUp]

    public init(ingredient: IngredientID, ounces: Bool = VolumeUnit.showsOunces) {
        self.ingredient = ingredient
        self.ounces = ounces
        amount = ounces ? "1" : "30"
    }

    public init(_ item: RecipeItem, brand: String = "", localizeNote: Bool = false, ounces: Bool = VolumeUnit.showsOunces) {
        ingredient = item.ingredient
        self.ounces = ounces
        if ounces && item.amount.unit.isMillilitres {
            // The bar measure the recipe page shows (45 ml reads 1.5, not 1.52); under a quarter ounce, as it is.
            let oz = item.amount.value / Serving.millilitresPerOunce
            amount = (oz < 0.25 ? oz : Serving.barMeasure(oz).value)
                .formatted(.number.grouping(.never).precision(.fractionLength(0...2)).locale(L10n.locale))
        } else {
            amount = item.amount.value.formatted(.number.grouping(.never).locale(L10n.locale))
        }
        unit = item.amount.unit
        optional = item.optional
        note = item.displayNote(localized: localizeNote)
        self.brand = brand
        loaded = item.amount
        loadedText = amount
    }

    public var value: Double? { L10n.decimal(amount) }

    /// One of `unit` as the unit picker lists it, in this line's unit even if the region changes while it is open.
    public func unitLabel(_ unit: AmountUnit) -> String { Serving.unitLabel(unit, ounces: ounces) }

    /// What the amount reads as on the recipe page when that isn't the number typed: in ounces, an amount under a
    /// quarter ounce reads in teaspoons ("≈ 1 tsp" beside "0.17").
    public var reading: String? {
        guard ounces, unit == .ml, let amount = item?.amount, amount.value < Serving.millilitresPerOunce / 4 else { return nil }
        return "≈ " + Serving.text(for: amount, ounces: true)
    }
    public var item: RecipeItem? {
        guard let value, value.isFinite, value > 0, value <= 10000 else { return nil }
        // Formatting-only edits (1.5 → 1.50, or a locale's decimal comma) are not a new pour. A top-up and a
        // measured volume also share the same stored ml; changing that instruction must not round the volume.
        let sameLoadedValue = loadedText.flatMap(L10n.decimal).map { abs($0 - value) < 0.0000001 } ?? false
        let stored = if let loaded, sameLoadedValue,
                        loaded.unit == unit || (loaded.unit.isMillilitres && unit.isMillilitres) {
            loaded.value
        } else if ounces && unit.isMillilitres {
            // To a tenth of a millilitre: 2 oz is 59.1 ml, which still reads 2 oz.
            (value * Serving.millilitresPerOunce * 10).rounded() / 10
        } else {
            value
        }
        return RecipeItem(ingredient, Amount(stored, unit), optional: optional, note: note)
    }
}

/// A recipe being written or reworked. Saving makes a personal recipe; a bundled recipe or a logged snapshot is
/// never changed.
public struct RecipeDraft: Hashable, Sendable {
    public var id = "personal_" + UUID().uuidString.lowercased()
    public var cocktailID: String?
    public var name = ""
    public var nameEn = ""
    public var versionName = L10n.tr("我的版本") {
        didSet { automaticVersionLabel = nil }
    }
    private var automaticVersionLabel: RecipeVersionLabel? = .myVersion
    public var tagline = ""
    public var items: [EditableMeasure] = []
    /// Clipboard lines waiting for a material choice or an explicit part size; never encoded into a saved recipe.
    public var pastedLines: [RecipeText.Line] = []
    /// One step per line. Left blank, saving writes the method's basic steps.
    public var steps = ""
    public var method = Method.shake
    public var glass: Glassware = .rocks
    public var ice: Ice = .cubes
    public var garnish: [Garnish] = []
    /// What the user picked for the look; the rest follows the ingredients.
    public var look = LookChoice()
    public var sourceURL = ""
    public var sourceNote = ""
    var original: Recipe?

    public init() {}

    /// Reworks `recipe` as the user's own version, or edits it when it already is theirs and `editing` is set.
    public init(_ recipe: Recipe, editing: Bool, catalog: Catalog) {
        if editing && recipe.isPersonal { id = recipe.id }
        cocktailID = recipe.cocktailID
        name = recipe.name
        nameEn = recipe.nameEn
        tagline = recipe.tagline
        versionName = editing ? recipe.versionName : L10n.tr("我的版本")
        automaticVersionLabel = editing ? recipe.generatedVersionLabel : .myVersion
        items = recipe.items.map { EditableMeasure($0, localizeNote: !recipe.isPersonal) }
        method = recipe.method
        glass = recipe.glass
        ice = recipe.ice
        garnish = recipe.garnish
        // Whatever is just what the ingredients and method make keeps following them as they change.
        look = LookChoice(recipe.look, following: suggestedLook(catalog: catalog))
        steps = recipe.steps == basicSteps(catalog: catalog) ? "" : recipe.steps.joined(separator: "\n")
        sourceURL = recipe.sourceURL ?? ""
        sourceNote = editing ? (recipe.sourceNote ?? "") : L10n.tr("个人调整；原配方参考：") + (recipe.sourceNote ?? recipe.name)
        original = recipe
    }

    /// At most this many garnishes: the glass has room for one on each side of the rim and one on top.
    public static let garnishLimit = 3

    public var hasName: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    public var isValid: Bool { hasName && !items.isEmpty && pastedLines.isEmpty && items.allSatisfy { $0.item != nil } }

    /// Replacing a draft must protect every editable field, including an unfinished source or appearance-only edit.
    /// The generated identity and untouched localized version label are defaults, not user input.
    public var hasUserInput: Bool { hasUserInput(initialGlass: .rocks, initialIce: .cubes) }

    public func hasUserInput(initialGlass: Glassware, initialIce: Ice) -> Bool {
        original != nil || cocktailID != nil
            || !name.isEmpty || !nameEn.isEmpty || !tagline.isEmpty || automaticVersionLabel != .myVersion
            || !items.isEmpty || !pastedLines.isEmpty || !steps.isEmpty
            || method != .shake || glass != initialGlass || ice != initialIce || !garnish.isEmpty || look != LookChoice()
            || !sourceURL.isEmpty || !sourceNote.isEmpty
    }

    public init(pasting reading: RecipeText.Reading, ounces: Bool = VolumeUnit.showsOunces) {
        self.init()
        name = reading.name
        sourceURL = reading.sourceURL ?? ""
        steps = reading.steps.joined(separator: "\n")
        if let method = reading.method { self.method = method }
        if let glass = reading.glass { self.glass = glass }
        if let ice = reading.ice { self.ice = ice }
        garnish = Array(reading.garnish.prefix(Self.garnishLimit))
        for line in reading.lines {
            if let ingredient = line.ingredient, line.parts == nil { append(line, ingredient: ingredient, ounces: ounces) }
            else { pastedLines.append(line) }
        }
    }

    /// Choosing or creating an unknown ingredient keeps the amount read from that same line.
    public mutating func resolvePastedLine(_ id: Int, ingredient: IngredientID, ounces: Bool = VolumeUnit.showsOunces) {
        guard let index = pastedLines.firstIndex(where: { $0.id == id }) else { return }
        pastedLines[index].ingredient = ingredient
        if pastedLines[index].parts == nil { append(pastedLines.remove(at: index), ingredient: ingredient, ounces: ounces) }
    }

    /// One part as it was typed, in millilitres.
    static func partSize(_ typed: Double, ounces: Bool) -> Double { ounces ? typed * Serving.millilitresPerOunce : typed }

    /// Ratios have no volume until the user provides one. Converting does not fill any other missing amounts.
    public mutating func resolveParts(millilitres: Double, ounces: Bool = VolumeUnit.showsOunces) {
        guard millilitres.isFinite, millilitres > 0,
              pastedLines.allSatisfy({ $0.parts == nil || $0.resolvedAmount(partMillilitres: millilitres) != nil }) else { return }
        for index in pastedLines.indices {
            guard pastedLines[index].parts != nil,
                  let amount = pastedLines[index].resolvedAmount(partMillilitres: millilitres) else { continue }
            pastedLines[index].amount = amount
            pastedLines[index].parts = nil
        }
        let resolved = pastedLines.filter { $0.ingredient != nil && $0.parts == nil }
        for line in resolved { if let ingredient = line.ingredient { append(line, ingredient: ingredient, ounces: ounces) } }
        let ids = Set(resolved.map(\.id))
        pastedLines.removeAll { ids.contains($0.id) }
    }

    private mutating func append(_ line: RecipeText.Line, ingredient: IngredientID, ounces: Bool) {
        var measure: EditableMeasure
        if let amount = line.amount { measure = EditableMeasure(RecipeItem(ingredient, amount, optional: line.optional), ounces: ounces) }
        else {
            measure = EditableMeasure(ingredient: ingredient, ounces: ounces)
            measure.amount = ""
            measure.unit = line.unit
            measure.optional = line.optional
        }
        measure.pasteOrder = line.id
        let position = items.firstIndex { ($0.pasteOrder ?? Int.max) > line.id } ?? items.endIndex
        items.insert(measure, at: position)
    }

    /// Reworking a drink from the menu, or the user's own version of one, rather than a drink of their own.
    public var isVersion: Bool { original.map { !$0.isPersonal || $0.cocktailID != $0.id } ?? false }

    /// What the ingredients make, or a glass of water before any go in.
    func suggestedLook(catalog: Catalog) -> DrinkLook {
        DrinkLook.suggested(for: items.compactMap(\.item), method: method, catalog: catalog) ?? .clear
    }

    /// What the drink looks like right now: the user's picks over what its ingredients make.
    public func displayLook(catalog: Catalog) -> DrinkLook { look.applied(to: suggestedLook(catalog: catalog)) }

    public func spec(catalog: Catalog) -> DrinkSpec {
        var preview = look
        let measures = items.compactMap(\.item)
        if !measures.contains(where: { $0.amount.unit == .topUp }) {
            let ml = measures.reduce(0.0) { amount, item in
                if catalog[item.ingredient]?.kind == .pantry && item.amount.unit != .ml { return amount }
                return amount + (item.amount.millilitres ?? 0)
            }
            preview.fill = min(0.97, ml / CoastCup.capacity(glass, ice))
        }
        return DrinkSpec(glass: glass, look: preview.applied(to: suggestedLook(catalog: catalog)),
                         ice: ice, garnish: garnish, seed: InkRandom.hash(id))
    }

    /// Adds a garnish, letting the earliest go once the rim is full; picking one already on takes it off.
    public mutating func toggle(_ item: Garnish) {
        if let index = garnish.firstIndex(of: item) {
            garnish.remove(at: index)
        } else {
            if garnish.count >= Self.garnishLimit { garnish.removeFirst() }
            garnish.append(item)
        }
        look.garnishSides = look.garnishSides?.filter { key, _ in garnish.contains { $0.rawValue == key } }
    }

    /// The source link, when there is one and it is not a web address.
    public var hasInvalidSource: Bool {
        let url = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else { return false }
        guard let parsed = URL(string: url), ["https", "http"].contains(parsed.scheme?.lowercased() ?? ""), parsed.host != nil else { return true }
        return false
    }

    public func recipe(catalog: Catalog) -> Recipe? {
        guard isValid, !hasInvalidSource else { return nil }
        let url = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let measures = items.compactMap(\.item)
        let written = steps.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var made = Recipe(id: id, name: name.trimmingCharacters(in: .whitespacesAndNewlines), nameEn: nameEn,
                      tagline: tagline.isEmpty ? L10n.tr("记下自己喜欢的配方") : tagline,
                      base: original?.base ?? measures.first(where: { catalog[$0.ingredient]?.kind == .spirit }).map { catalog.root(of: $0.ingredient) },
                      items: measures, method: method, glass: glass, ice: ice, garnish: garnish,
                      steps: written.isEmpty ? basicSteps(catalog: catalog) : written,
                      flavors: original?.flavors ?? [], look: displayLook(catalog: catalog), source: .original,
                      cocktailID: cocktailID ?? id, versionName: versionName.isEmpty ? L10n.tr("我的版本") : versionName,
                      aliases: original?.aliases ?? [], sourceURL: url.isEmpty ? nil : url,
                      sourceNote: sourceNote.isEmpty ? L10n.tr("用户自行记录的配方") : sourceNote,
                      sourceRecipeID: original.flatMap { id == $0.id ? $0.sourceRecipeID : ($0.sourceRecipeID ?? $0.id) })
        made.updateComposition(from: original, in: catalog)
        if versionName.isEmpty { made.useVersionLabel(.myVersion) }
        else if let automaticVersionLabel { made.useVersionLabel(automaticVersionLabel) }
        return made
    }

    /// The steps every drink made this way shares, for a recipe saved without its own, in the user's language.
    func basicSteps(catalog: Catalog) -> [String] {
        let iced = ice == .cubes || ice.isSinglePiece || ice == .crushed
        let strain = iced ? "滤入装好冰的杯中。" : "滤入杯中。"
        let steps: [String] = switch method {
        case .shake: ["把所有材料和冰块放进摇酒壶，用力摇约 12 秒。", strain]
        case .whipShake: ["把所有材料放进摇酒壶，先不加冰摇一遍，再加冰摇约 10 秒。", strain]
        case .stir: ["把所有材料和冰块放进调酒杯，搅拌约 20 秒。", strain]
        case .build: [iced ? "杯中加冰，依次倒入所有材料，轻轻搅一下。" : "依次把所有材料倒进杯中，轻轻搅一下。"]
        case .blend: ["把所有材料和碎冰放进搅拌机，打到顺滑。", "倒入杯中。"]
        case .layer: ["按顺序沿吧勺缓缓倒入材料，让每一层浮在上一层上面。"]
        case .muddle: ["", iced ? "加冰，倒入其余材料，轻轻搅匀。" : "倒入其余材料，轻轻搅匀。"]
        }
        // Muddling names the fruit and herbs, so they are the ones set out for that step.
        let muddled = items.compactMap { catalog[$0.ingredient] }.filter { $0.kind == .fruit || $0.kind == .herb }.map(\.name)
        var written = steps.map { $0.isEmpty
            ? (muddled.isEmpty ? L10n.tr("在杯中轻轻捣压水果或香草。") : L10n.tr("在杯中轻轻捣压{0}。", muddled.joined(separator: L10n.listSeparator)))
            : L10n.tr($0) }
        if !garnish.isEmpty { written.append(L10n.tr("用{0}装饰。", garnish.map(\.name).joined(separator: L10n.listSeparator))) }
        return written
    }

    /// Every basic step as written in the source language, for reading them back (see `FollowPlan`).
    static let basicStepSources = [
        "把所有材料和冰块放进摇酒壶，用力摇约 12 秒。", "把所有材料放进摇酒壶，先不加冰摇一遍，再加冰摇约 10 秒。",
        "把所有材料和冰块放进调酒杯，搅拌约 20 秒。", "滤入装好冰的杯中。", "滤入杯中。",
        "杯中加冰，依次倒入所有材料，轻轻搅一下。", "依次把所有材料倒进杯中，轻轻搅一下。",
        "把所有材料和碎冰放进搅拌机，打到顺滑。", "倒入杯中。", "按顺序沿吧勺缓缓倒入材料，让每一层浮在上一层上面。",
        "在杯中轻轻捣压水果或香草。", "在杯中轻轻捣压{0}。", "加冰，倒入其余材料，轻轻搅匀。", "倒入其余材料，轻轻搅匀。", "用{0}装饰。",
    ]

    /// A basic step saved in another language, back in the source language 跟着调 reads, so its tools, ice and
    /// timings still show. Names a step put in are left out; any other step comes back as it is.
    static func sourceStep(_ step: String) -> String {
        for source in basicStepSources {
            let written = L10n.tr(source)
            if !source.contains("{0}") {
                if written == step { return source }
                continue
            }
            // In the source language the names it put in are kept: they are what places those lines on the step.
            guard written != source else { continue }
            let parts = written.components(separatedBy: "{0}")
            if parts.count == 2, step.hasPrefix(parts[0]), step.hasSuffix(parts[1]), step.count > parts[0].count + parts[1].count {
                return source.replacingOccurrences(of: "{0}", with: "")
            }
        }
        return step
    }
}

/// What the user picked for a drink's look. Whatever is left nil follows the ingredients (`DrinkLook.suggested`), so
/// choosing bubbles leaves the colour changing as ingredients go in.
public struct LookChoice: Hashable, Sendable {
    /// The colours, bottom to top, and whether they lie in layers.
    public var colors: [String]?
    public var layered: Bool?
    public var opacity: Double?
    public var foam: Bool?
    public var bubbles: Bool?
    /// Kept from a drink being reworked; not offered as a choice.
    public var fill: Double?
    public var foamRise: Double?
    public var straw: Bool?
    var garnishSides: [String: Int]?
    var muddled: Bool?

    public init() {}

    /// The parts of `look` that differ from `base`.
    init(_ look: DrinkLook, following base: DrinkLook) {
        if look.colors != base.colors || look.layered != base.layered {
            colors = look.colors
            layered = look.layered
        }
        if look.opacity != base.opacity { opacity = look.opacity }
        if look.foam != base.foam { foam = look.foam }
        if look.bubbles != base.bubbles { bubbles = look.bubbles }
        if look.fill != base.fill { fill = look.fill }
        if look.foamRise != base.foamRise { foamRise = look.foamRise }
        if look.straw != base.straw { straw = look.straw }
        garnishSides = look.garnishSides
        muddled = look.muddled
    }

    func applied(to base: DrinkLook) -> DrinkLook {
        DrinkLook(colors: colors ?? base.colors, layered: layered ?? base.layered, opacity: opacity ?? base.opacity,
                  foam: foam ?? base.foam, bubbles: bubbles ?? base.bubbles, fill: fill ?? base.fill, foamRise: foamRise ?? base.foamRise, straw: straw ?? base.straw,
                  garnishSides: garnishSides, muddled: muddled)
    }
}
