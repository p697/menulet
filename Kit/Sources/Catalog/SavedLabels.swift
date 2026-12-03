import Foundation

/// Preset labels keep their identity in the existing String fields. Unknown values, including future formats,
/// remain readable text. Decoding old strings is a read-time upgrade; it never rewrites the store on launch.
private enum LabelCoding {
    static func encode<T: Encodable>(_ value: T, prefix: String, fallback: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(value) else { return fallback }
        return prefix + data.base64EncodedString()
    }

    static func decode<T: Decodable>(_ type: T.Type, from value: String, prefix: String) -> T? {
        guard value.hasPrefix(prefix), let data = Data(base64Encoded: String(value.dropFirst(prefix.count))) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

/// Only these seven app-provided journal tags translate. New custom text can be explicitly wrapped with `.custom`.
public enum JournalTag: Hashable, Codable, Sendable {
    public enum Preset: String, CaseIterable, Codable, Sendable {
        case justRight, sweeter, moreSour, tooStrong, tooLight, makeAgain, share

        public var source: String {
            switch self {
            case .justRight: "刚刚好"
            case .sweeter: "再甜一点"
            case .moreSour: "再酸一点"
            case .tooStrong: "酒味重了"
            case .tooLight: "淡了"
            case .makeAgain: "下次还调"
            case .share: "适合分享"
            }
        }
    }
    case preset(Preset)
    case custom(String)

    private static let prefix = "menulet:tag:v1:"
    public var text: String {
        switch self {
        case .preset(let preset): L10n.tr(preset.source)
        case .custom(let text): text
        }
    }
    public var stored: String { LabelCoding.encode(self, prefix: Self.prefix, fallback: text) }
    public init(stored value: String) {
        if let decoded = LabelCoding.decode(Self.self, from: value, prefix: Self.prefix) { self = decoded }
        else if let matches = Self.legacy[value], matches.count == 1, let preset = matches.first { self = .preset(preset) }
        else { self = .custom(value) }
    }
    public static var suggested: [String] { Preset.allCases.map { JournalTag.preset($0).stored } }

    private static let legacy: [String: Set<Preset>] = {
        var result: [String: Set<Preset>] = [:]
        for preset in Preset.allCases {
            result[preset.source, default: []].insert(preset)
            for language in L10n.languages {
                if let translated = L10n.translations(for: language.id)[preset.source] {
                    result[translated, default: []].insert(preset)
                }
            }
        }
        return result
    }()
}

/// A list note is a reason, not the sentence used to show it. The encoded value still fits StoredShoppingItem.reason.
public enum ShoppingReason: Hashable, Codable, Sendable {
    public struct Drink: Hashable, Codable, Sendable {
        public let id: String
        public let fallbackName: String
        public init(_ recipe: Recipe) { id = recipe.id; fallbackName = recipe.name }
        public var name: String { Catalog.shared.recipe(id)?.name ?? fallbackName }
    }
    /// Values, never formatted strings. Ice keeps both planning estimates because US bag sizes are rounded
    /// independently from the half-kilogram metric estimate.
    public enum PartyAmount: Hashable, Codable, Sendable {
        case ingredient(Amount)
        case grams(Double)
        case ice(kilograms: Double, pounds: Int)

        public var text: String { formatted() }
        public func formatted(ounces: Bool = VolumeUnit.showsOunces, pounds: Bool = Locale.current.measurementSystem == .us) -> String {
            let amount: String
            switch self {
            case .ingredient(let value): amount = Serving.text(for: value, ounces: ounces)
            case .grams(let value):
                amount = Measurement(value: value, unit: UnitMass.grams)
                    .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(L10n.locale))
            case .ice(let kilograms, let bags):
                amount = Measurement(value: pounds ? Double(bags) : kilograms, unit: pounds ? UnitMass.pounds : .kilograms)
                    .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(L10n.locale))
            }
            return L10n.tr("约 {0}", amount)
        }
        fileprivate var valid: Bool {
            switch self {
            case .ingredient(let amount): amount.value.isFinite && amount.value >= 0
            case .grams(let value): value.isFinite && value >= 0
            case .ice(let kilograms, let pounds): kilograms.isFinite && kilograms >= 0 && pounds >= 0
            }
        }
    }
    case runningLow
    case recipes([Drink], total: Int)
    case party([PartyAmount])
    case custom(String)

    private static let prefix = "menulet:reason:v1:"
    public static func forRecipe(_ recipe: Recipe) -> Self { .recipes([Drink(recipe)], total: 1) }
    public static func unlocking(_ recipes: [Recipe]) -> String? {
        guard !recipes.isEmpty else { return nil }
        return Self.recipes(recipes.prefix(2).map(Drink.init), total: recipes.count).stored
    }
    public var text: String {
        switch self {
        case .runningLow: L10n.tr("快用完了")
        case .recipes(let drinks, let total):
            total > drinks.count ? L10n.tr("为了{0}等 {1} 杯", drinks.map(\.name).joined(separator: L10n.listSeparator), total)
                : L10n.tr("为了{0}", drinks.map(\.name).joined(separator: L10n.listSeparator))
        case .party(let amounts): L10n.tr("朋友要来") + " · " + amounts.map(\.text).joined(separator: L10n.listSeparator)
        case .custom(let text): text
        }
    }
    public var stored: String { LabelCoding.encode(self, prefix: Self.prefix, fallback: text) }

    /// Fresh free-form reasons are explicitly literal, even when they happen to match an old app-generated sentence.
    public static func storing(_ value: String) -> String {
        if let decoded = LabelCoding.decode(Self.self, from: value, prefix: Self.prefix), decoded.valid { return value }
        return Self.custom(value).stored
    }
    public init(stored value: String) {
        if let decoded = LabelCoding.decode(Self.self, from: value, prefix: Self.prefix), decoded.valid { self = decoded }
        else { self = LegacyReason.recognize(value) ?? .custom(value) }
    }
    private var valid: Bool {
        if case .recipes(let drinks, let total) = self {
            return !drinks.isEmpty && drinks.count <= 2 && total >= drinks.count && drinks.allSatisfy { !$0.id.isEmpty && !$0.fallbackName.isEmpty }
        }
        if case .party(let amounts) = self { return !amounts.isEmpty && amounts.allSatisfy(\.valid) }
        return true
    }
}

private enum LegacyReason {
    private struct Format {
        let one: String
        let many: String
        let low: String
        let separator: String
    }
    private static let formats: [Format] = L10n.languages.map { language in
        L10n.$override.withValue(language.id) {
            Format(one: L10n.tr("为了{0}"), many: L10n.tr("为了{0}等 {1} 杯"), low: L10n.tr("快用完了"), separator: L10n.listSeparator)
        }
    }
    /// Names shared by variants resolve to their drink's default; distinct drinks sharing a name stay ambiguous.
    private static let names: [String: Set<String>] = {
        var result: [String: Set<String>] = [:]
        for recipe in Catalog.shared.drinks {
            for value in [recipe.canonicalName, recipe.nameEn] { result[value, default: []].insert(recipe.id) }
            for language in L10n.languages {
                if let value = L10n.translations(for: language.id)[recipe.canonicalName] { result[value, default: []].insert(recipe.id) }
            }
        }
        return result
    }()
    private static func drink(_ name: String) -> ShoppingReason.Drink? {
        guard let ids = names[name], ids.count == 1, let id = ids.first, let recipe = Catalog.shared.recipe(id) else { return nil }
        return ShoppingReason.Drink(recipe)
    }
    private static func drinks(_ text: String, separator: String) -> [ShoppingReason.Drink]? {
        if let one = drink(text) { return [one] }
        let parts = text.components(separatedBy: separator)
        guard parts.count == 2, let first = drink(parts[0]), let second = drink(parts[1]) else { return nil }
        return [first, second]
    }
    static func recognize(_ value: String) -> ShoppingReason? {
        var matches = Set<ShoppingReason>()
        for format in formats {
            if value == format.low { matches.insert(.runningLow) }
            if let fields = fields(value, template: format.one), let names = fields[0], let drinks = drinks(names, separator: format.separator) {
                matches.insert(.recipes(drinks, total: drinks.count))
            }
            if let fields = fields(value, template: format.many), let names = fields[0], let count = fields[1].flatMap(Int.init), count > 2,
               let drinks = drinks(names, separator: format.separator) {
                matches.insert(.recipes(drinks, total: count))
            }
        }
        return matches.count == 1 ? matches.first : nil
    }
    /// Match a complete shipped template, including reordered placeholders. Never guess from a prefix or substring.
    private static func fields(_ value: String, template: String) -> [Int: String]? {
        let placeholder = try! NSRegularExpression(pattern: #"\{([01])\}"#)
        let source = template as NSString
        let tokens = placeholder.matches(in: template, range: NSRange(location: 0, length: source.length))
        guard !tokens.isEmpty else { return nil }
        var pattern = "^", end = 0
        for token in tokens {
            pattern += NSRegularExpression.escapedPattern(for: source.substring(with: NSRange(location: end, length: token.range.location - end))) + "(.+?)"
            end = NSMaxRange(token.range)
        }
        pattern += NSRegularExpression.escapedPattern(for: source.substring(from: end)) + "$"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: value, range: NSRange(location: 0, length: (value as NSString).length)) else { return nil }
        var result: [Int: String] = [:]
        for (index, token) in tokens.enumerated() {
            guard let number = Int(source.substring(with: token.range(at: 1))) else { return nil }
            result[number] = (value as NSString).substring(with: match.range(at: index + 1))
        }
        return result
    }
}

/// Only an explicit marker identifies a generated label on a personal recipe. An old personal name is never guessed.
public enum RecipeVersionLabel: String, Codable, Sendable {
    case myVersion, goTo
    public var source: String {
        switch self { case .myVersion: "我的版本"; case .goTo: "我的常用版" }
    }
    public var text: String { L10n.tr(source) }
}

/// Legacy built-in snapshots sometimes saved a translated version label after tasting. Personal names never enter
/// this reverse lookup: without an explicit marker there is no way to tell an old default from the user's own title.
enum BuiltinVersionLabel {
    private static let sources = Set(Catalog.shared.recipes.map(\.canonicalVersionName))
    private static let aliases: [String: Set<String>] = {
        var result: [String: Set<String>] = [:]
        for source in sources {
            result[source, default: []].insert(source)
            for language in L10n.languages {
                if let value = L10n.translations(for: language.id)[source] { result[value, default: []].insert(source) }
            }
        }
        return result
    }()
    private static let suffixes = Set(L10n.languages.map { language in
        L10n.$override.withValue(language.id) { L10n.tr(" · 本次调整") }
    })
    private static func source(_ value: String) -> String? {
        if sources.contains(value) { return value }
        guard let options = aliases[value], options.count == 1 else { return nil }
        return options.first
    }
    static func unadjustedSource(_ value: String) -> String? {
        if let source = source(value) { return source }
        for suffix in suffixes where value.hasSuffix(suffix) {
            if let source = source(String(value.dropLast(suffix.count))) { return source }
        }
        return nil
    }
    static func text(_ value: String) -> String {
        if let source = source(value) { return L10n.tr(source) }
        for suffix in suffixes where value.hasSuffix(suffix) {
            if let source = source(String(value.dropLast(suffix.count))) { return L10n.tr(source) + L10n.tr(" · 本次调整") }
        }
        return value
    }
}
