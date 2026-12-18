import SwiftUI

extension PortraitLight {
    /// The most characterful colour of a drink: the most saturated of its liquid colours.
    public nonisolated static func signature(of colors: [String]) -> String {
        colors.max { RGB(hex: $0).saturation < RGB(hex: $1).saturation } ?? "#E8D5A8"
    }
}

/// Diffuse light belongs behind the portrait, within its allotted space.
public struct PortraitLight: View {
    let hex: String
    @Environment(\.inkTheme) private var theme

    public init(hex: String) { self.hex = hex }

    public var body: some View {
        GeometryReader { proxy in
            let light = RGB(hex: hex).vivid.color
            RadialGradient(colors: [light.opacity(theme.isNight ? 0.16 : 0.19), light.opacity(0)],
                           center: .center, startRadius: 0, endRadius: max(1, min(proxy.size.width, proxy.size.height) / 2))
        }.accessibilityHidden(true)
    }
}

public struct InkSwatch: View {
    let colors: [String]
    @Environment(\.inkTheme) private var theme

    public init(_ colors: [String]) { self.colors = Array(colors.prefix(3)) }

    public var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(colors.indices, id: \.self) { index in
                    Color(hex: colors[index]).frame(maxWidth: .infinity)
                }
            }
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(theme.ink.opacity(0.3), lineWidth: 0.7))
            .frame(width: proxy.size.width, height: proxy.size.height)
        }.accessibilityHidden(true)
    }
}

/// Icon + title label tuned for ink buttons. The icon leads, or trails for a "go on" arrow.
public struct InkLabelStyle: LabelStyle {
    let iconTrailing: Bool

    public init(iconTrailing: Bool = false) { self.iconTrailing = iconTrailing }

    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            if !iconTrailing { configuration.icon.font(.system(size: 14, weight: .medium)) }
            configuration.title
            if iconTrailing { configuration.icon.font(.system(size: 14, weight: .medium)) }
        }
    }
}
