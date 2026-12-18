import Foundation

public enum AppAppearance: String, CaseIterable, Sendable {
    case system, light, dark
    public static let preferenceKey = "appAppearance"
    public var name: String {
        switch self {
        case .system: L10n.tr("跟随系统")
        case .light: L10n.tr("浅色")
        case .dark: L10n.tr("深色")
        }
    }
}
