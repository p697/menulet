import Foundation

/// One brief at the bar. The Android and Apple clients read the same steps and guest book.
/// A non-nil start is a prepared, iced base. Other orders start with an empty glass.
public struct CoastOrder: Codable, Sendable, Identifiable, Equatable {
    public struct Step: Codable, Sendable, Equatable {
        public let key: String
        public let ml: Double?

        public init(_ key: String, ml: Double? = nil) {
            self.key = key
            self.ml = ml
        }
    }

    public let id: String
    public let guest: Int
    public let name: String
    public let wish: String
    public let reply: String
    public let glass: Glassware
    public let ice: Ice
    public let start: Step?
    public let steps: [Step]

    public static let guests = ["花匠", "船长", "琴手", "画家", "舞者", "旅人"]
    public static let all: [Self] = resource("coast-orders") ?? []
    private static let text: [String: [String: String]] = resource("coast") ?? [:]
    private static let discoveries: [String: [String]] = resource("coast-discoveries") ?? [:]

    /// The offline score compiler emits only sets of 2–6 distinct ingredients.
    /// The ordered result is bounded even when new recipes join the catalogue.
    public static func discoveries(for ingredients: [IngredientID]) -> [String] {
        guard (2...6).contains(ingredients.count) else { return [] }
        let signature = ingredients.map(\.rawValue).sorted().joined(separator: "+")
        return discoveries[signature] ?? []
    }

    fileprivate static func resource<Value: Decodable>(_ name: String) -> Value? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    public static func tr(_ source: String) -> String {
        text[L10n.language]?[source] ?? L10n.tr(source)
    }
}

/// Open commissions specify what to make, never a fixed list of pours. Suggested
/// ingredients only put a useful starting point within reach on a small screen.
public struct CoastLetter: Codable, Sendable, Equatable, Identifiable {
    public enum Wish: String, Codable, Sendable {
        case tea, bubbles, zero, fruit, layers, ice, coffee, shake, beans, purple, mint, citrus, cream, stir

        public var name: String {
            let key = switch self {
            case .tea: "茶香"
            case .bubbles: "气泡"
            case .zero: "无酒精"
            case .fruit: "果汁"
            case .layers: "分层"
            case .ice: "冰块"
            case .coffee: "咖啡"
            case .shake: "摇和"
            case .beans: "咖啡豆"
            case .purple: "紫色"
            case .mint: "薄荷"
            case .citrus: "柑橘"
            case .cream: "奶香"
            case .stir: "搅拌"
            }
            return CoastOrder.tr(key)
        }
    }

    public let id: String
    public let guest: Int
    public let wish: String
    public let title: String
    public let request: String
    public let reply: String
    public let note: String
    public let needs: [Wish]
    public let tray: [String]

    /// One change this guest can ask for when a similar drink appears.
    /// Keys are shared by the ingredient shelf, garnishes and actions.
    public struct Twist: Codable, Equatable, Sendable {
        public let key: String
        public let line: String
    }
    public let twist: Twist

    public static let all: [Self] = CoastOrder.resource("coast-letters") ?? []
    public var glass: Glassware {
        if needs.contains(.purple) { return .nickAndNora }
        if needs.contains(.tea) { return .flute }
        if needs.contains(.shake) { return .coupe }
        if needs.contains(.cream) || needs.contains(.layers) { return .rocks }
        return .highball
    }
}
