import Foundation

/// Where the reader lives, from the system region rather than the app's language: a Spanish speaker in Texas still
/// needs the American drinking age, an English speaker in Tokyo the Japanese one.
public enum Market {
    /// The system's country code, or nil when it has none or names a whole area ("001" World, "419" Latin America).
    public static var region: String? { region(of: .autoupdatingCurrent) }

    static func region(of locale: Locale) -> String? {
        guard let code = locale.region?.identifier, code.count == 2, code.allSatisfy(\.isLetter) else { return nil }
        return code
    }

    /// The legal drinking age here, or nil where copy has to say "legal drinking age" instead: the region is unknown,
    /// unlisted, or sets the age by state, province or emirate (India, Canada, the UAE).
    public static var drinkingAge: Int? { drinkingAge(in: region) }

    /// Only regions checked against their own law get a number, so no reader is ever told an age below theirs.
    static func drinkingAge(in region: String?) -> Int? {
        switch region {
        // Puerto Rico's own age is 18; it follows the mainland's 21, the stricter side.
        case "US", "PR", "GU", "AS", "MP", "MY", "ID", "LK", "KZ", "QA", "OM", "BH": 21
        case "JP", "TH", "IS", "PY", "LT": 20
        case "KR": 19
        case "CN", "TW", "HK", "MO", "VN", "PH", "SG", "AU", "NZ", "ZA", "GB", "IE", "FR", "BE", "CH", "DE", "AT", "NL", "IT",
             "ES", "PT", "PL", "RU", "UA", "TR", "MX", "BR", "AR", "CL", "CO", "PE": 18
        default: nil
        }
    }

    /// Mainland China, Taiwan, Hong Kong, Macau, Japan and Korea, whose shelves the default content was first written for.
    public static var isEastAsia: Bool { isEastAsia(region) }

    static func isEastAsia(_ region: String?) -> Bool { ["CN", "TW", "HK", "MO", "JP", "KR"].contains(region ?? "") }
}
