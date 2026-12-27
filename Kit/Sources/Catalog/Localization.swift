import Foundation
import Synchronization

/// One language contract for the catalog, native UI, widget and recognition service.
public enum L10n {
    public struct Language: Identifiable, Sendable {
        public let id: String
        public let name: String
    }
    public static let languages: [Language] = [
        .init(id: "en", name: "English"), .init(id: "zh-Hans", name: "简体中文"),
        .init(id: "zh-Hant", name: "繁體中文"), .init(id: "ja", name: "日本語"),
        .init(id: "ko", name: "한국어"), .init(id: "de", name: "Deutsch"),
        .init(id: "es", name: "Español (España)"), .init(id: "tr", name: "Türkçe"),
        .init(id: "fr-FR", name: "Français (France)"), .init(id: "pt-BR", name: "Português (Brasil)"),
        .init(id: "ru-RU", name: "Русский"), .init(id: "uk-UA", name: "Українська"),
        .init(id: "vi-VN", name: "Tiếng Việt"), .init(id: "th-TH", name: "ไทย"),
        .init(id: "hi-IN", name: "हिन्दी"), .init(id: "es-419", name: "Español (Latinoamérica)"),
        .init(id: "it-IT", name: "Italiano"), .init(id: "pt-PT", name: "Português (Portugal)"),
        .init(id: "ar", name: "العربية")
    ]
    public static let preferenceKey = "appLanguage"
    public static let appGroup = "group.com.ziweiliu.xiaojiudan"
    // The suite is fixed for the lifetime of this process. Share the thread-safe store,
    // while continuing to read the current language and unit on each request.
    nonisolated(unsafe) public static let defaults: UserDefaults = {
        #if DEBUG
        let testing = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        #else
        let testing = false
        #endif
        return UserDefaults(suiteName: testing ? appGroup + ".uitesting" : appGroup) ?? .standard
    }()
    /// Test/scoped rendering overrides never change the user's saved preference.
    @TaskLocal public static var override: String?
    private static let tables = Mutex<[String: [String: String]]>([:])

    public static var language: String {
        if let override { return resolve([override]) }
        if let selected = defaults.string(forKey: preferenceKey), selected != "system",
           languages.contains(where: { $0.id == selected }) { return selected }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing"), defaults.string(forKey: preferenceKey) == nil { return "zh-Hans" }
        #endif
        return resolve(Locale.preferredLanguages)
    }
    public static var locale: Locale { Locale(identifier: language) }
    public static var isChinese: Bool { language.hasPrefix("zh") }
    public static var isRTL: Bool { language == "ar" }
    /// Whether an English name should echo a title. Only beside scripts it stands apart from (Chinese, Japanese, Korean,
    /// Thai, Devanagari, Arabic, Cyrillic), and never when it would only repeat the title.
    public static func showsEnglishEcho(_ english: String, title: String? = nil) -> Bool {
        guard ["zh-Hans", "zh-Hant", "ja", "ko", "th-TH", "hi-IN", "ar", "ru-RU", "uk-UA"].contains(language) else { return false }
        return title.map { english.caseInsensitiveCompare($0) != .orderedSame } ?? true
    }
    public static var listSeparator: String {
        switch language {
        case "zh-Hans", "zh-Hant", "ja": "、"
        case "ar": "، "
        default: ", "
        }
    }
    /// Between the parts of one spoken line, e.g. "Today, October 2": Chinese "、" only joins list items.
    public static var clauseSeparator: String { isChinese ? "，" : listSeparator }

    public static func resolve(_ preferred: [String]) -> String {
        for value in preferred {
            let tag = value.replacingOccurrences(of: "_", with: "-")
            if languages.contains(where: { $0.id == tag }) { return tag }
            let parts = tag.split(separator: "-").map(String.init)
            guard let base = parts.first else { continue }
            if base == "zh" {
                if parts.contains("Hans") { return "zh-Hans" }
                if parts.contains("Hant") { return "zh-Hant" }
                return parts.contains("TW") || parts.contains("HK") || parts.contains("MO") ? "zh-Hant" : "zh-Hans"
            }
            if base == "pt" { return parts.contains("PT") ? "pt-PT" : "pt-BR" }
            if base == "es" { return parts.count == 1 || parts.contains("ES") ? "es" : "es-419" }
            if let match = languages.first(where: { $0.id.split(separator: "-").first.map(String.init) == base }) { return match.id }
        }
        return "en"
    }

    /// A missing table (zh-Hans, the source, has none) is cached too, so no lookup searches the bundle twice.
    public static func translations(for language: String) -> [String: String] {
        tables.withLock { cache in
            if let existing = cache[language] { return existing }
            let table = Bundle.module.url(forResource: "locale-" + language, withExtension: "json")
                .flatMap { try? Data(contentsOf: $0) }
                .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
            cache[language] = table
            return table
        }
    }
    public static func tr(_ source: String, _ arguments: Any...) -> String {
        substitute(translate(source, language: language), arguments.map { String(describing: $0) })
    }
    /// The catalog's own words (taglines, steps, tips, notes) in the app's language, their amounts in the reader's unit.
    public static func content(_ source: String) -> String { Serving.inline(tr(source)) }
    /// zh-Hans is the source language: its text is the key itself, never the English fallback. Elsewhere each language
    /// tries its plural form for `count`, then its plain translation, before English does the same.
    private static func translate(_ source: String, language: String, count: Double? = nil) -> String {
        guard language != "zh-Hans" else { return source }
        func lookup(_ language: String) -> String? {
            let table = translations(for: language)
            return count.flatMap { table[source + "|" + pluralCategory($0, language: language)] } ?? table[source]
        }
        return lookup(language) ?? lookup("en") ?? source
    }
    private static let placeholder = try! NSRegularExpression(pattern: #"\{(\d+)\}"#)
    /// Fills `{0}`, `{1}`… in one pass: a user value containing "{1}" must remain untouched.
    private static func substitute(_ text: String, _ arguments: [String]) -> String {
        guard !arguments.isEmpty else { return text }
        let string = text as NSString
        var result = "", start = 0
        for match in placeholder.matches(in: text, range: NSRange(location: 0, length: string.length)) {
            result += string.substring(with: NSRange(location: start, length: match.range.location - start))
            if let index = Int(string.substring(with: match.range(at: 1))), arguments.indices.contains(index) { result += arguments[index] }
            else { result += string.substring(with: match.range) }
            start = NSMaxRange(match.range)
        }
        result += string.substring(from: start)
        return result
    }
    /// Cardinal forms for the supported locales. Unit translations carry their own grammar.
    public static func pluralCategory(_ count: Double, language: String) -> String {
        let n = abs(count), integer = n.rounded(.towardZero)
        if ["ja", "ko", "zh-Hans", "zh-Hant", "th-TH", "vi-VN"].contains(language) { return "other" }
        if language == "ar" {
            if n == 0 { return "zero" }; if n == 1 { return "one" }; if n == 2 { return "two" }
            if n == integer {
                let tail = Int(n.truncatingRemainder(dividingBy: 100))
                if (3...10).contains(tail) { return "few" }
                if (11...99).contains(tail) { return "many" }
            }
            return "other"
        }
        if language == "ru-RU" || language == "uk-UA" {
            guard n == integer else { return "other" }
            let last = Int(n.truncatingRemainder(dividingBy: 10)), tail = Int(n.truncatingRemainder(dividingBy: 100))
            if last == 1 && tail != 11 { return "one" }
            if (2...4).contains(last) && !(12...14).contains(tail) { return "few" }
            return "many"
        }
        if language == "fr-FR" || language == "pt-BR" { return integer == 0 || integer == 1 ? "one" : "other" }
        if language == "hi-IN" { return integer == 0 || n == 1 ? "one" : "other" }
        return n == 1 ? "one" : "other"
    }
    /// `source` in the reader's plural form for `count`, placeholders left in. Units and count sentences are listed in
    /// docs/localization/plurals.json and translated as `source|category`. A unit without that form uses its plain
    /// translation; count sentences have no plain one, so they fall back to English's form. LocalizationTests checks
    /// every language carries every form.
    static func pluralForm(_ source: String, count: Double) -> String {
        translate(source, language: language, count: count)
    }
    /// A measure unit such as "{0} 滴": `{0}` is the amount as written, e.g. "1½". Count sentences use `count`.
    public static func plural(_ source: String, count: Double, _ formattedCount: String) -> String {
        substitute(pluralForm(source, count: count), [formattedCount])
    }
    /// A count sentence such as "一共 {0} 杯" in the reader's plural form: `{0}` is the count, `{1}`… the other
    /// arguments, as with `tr`.
    public static func count(_ source: String, _ count: Int, _ arguments: Any...) -> String {
        countPieces(source, count, arguments.map { String(describing: $0) }).joined(separator: String(count))
    }
    /// The count sentence cut where the count goes, for `CountText` to set the number between the pieces. Cut before
    /// filling the other arguments, so a name containing "{0}" stays text.
    public static func countPieces(_ source: String, _ count: Int, _ arguments: [String]) -> [String] {
        let values = [String(count)] + arguments
        return pluralForm(source, count: Double(count)).components(separatedBy: "{0}").map { substitute($0, values) }
    }

    /// Decimal-pad input may contain Arabic-Indic or Devanagari digits and a local decimal separator.
    public static func decimal(_ text: String) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).map { character -> String in
            if let digit = character.wholeNumberValue, (0...9).contains(digit) { return String(digit) }
            if character == "," || character == "٫" { return "." }
            return String(character)
        }.joined()
        guard let value = Double(normalized), value.isFinite else { return nil }
        return value
    }
    public static func searchKey(_ text: String) -> String { searchKey(text, locale: locale) }

    /// A batch of search fields can share its resolved locale.
    public static func searchKey(_ text: String, locale: Locale) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale)
            .lowercased()
    }

    public static func date(_ date: Date, template: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
}
