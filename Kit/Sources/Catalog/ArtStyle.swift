import Foundation

/// Shared by the app, widgets and saved artwork; unrelated to the light/dark palette.
public enum ArtStyle: String, Codable, CaseIterable, Sendable {
    case riso, watercolor
    public static let preferenceKey = "artStyle"
    public var name: String { self == .riso ? L10n.tr("手绘") : L10n.tr("水彩") }
    public init(from decoder: Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .riso
    }
}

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
