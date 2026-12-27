import Catalog
import Foundation

/// Quick "what do I feel like tonight" filters. Each one is a plain predicate over recipe facts.
public enum Mood: String, CaseIterable, Sendable, Identifiable {
    case refreshing, sweetSour, bitter, fruity, creamy, fizzy, tea, gentle, strong

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .refreshing: L10n.tr("清爽")
        case .sweetSour: L10n.tr("酸甜")
        case .bitter: L10n.tr("微苦")
        case .fruity: L10n.tr("果香")
        case .creamy: L10n.tr("奶香")
        case .fizzy: L10n.tr("有气泡")
        case .tea: L10n.tr("茶感")
        case .gentle: L10n.tr("低度")
        case .strong: L10n.tr("烈一点")
        }
    }

    public func matches(_ recipe: Recipe, strength: Strength) -> Bool {
        let flavors = recipe.flavors
        switch self {
        case .refreshing: return flavors.contains(.refreshing)
        case .sweetSour: return flavors.contains(.sour) && (flavors.contains(.sweet) || flavors.contains(.fruity) || flavors.contains(.citrus))
        case .bitter: return flavors.contains(.bitter)
        case .fruity: return flavors.contains(.fruity) || flavors.contains(.tropical)
        case .creamy: return flavors.contains(.creamy) || flavors.contains(.coffee) || flavors.contains(.chocolate)
        case .fizzy: return flavors.contains(.fizzy) || recipe.look.bubbles
        case .tea: return flavors.contains(.tea)
        // Low in alcohol, not without it.
        case .gentle: return strength.isKnown && !recipe.isNonAlcoholic && strength.abv < 0.1
        case .strong: return strength.isKnown && strength.abv >= 0.2
        }
    }
}
