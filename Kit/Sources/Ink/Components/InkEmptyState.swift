import SwiftUI

/// A hand-drawn pause with one clear next step. The containing page owns placement; this owns type and spacing.
public struct InkEmptyState<Artwork: View, Actions: View>: View {
    let title: String
    let message: String?
    let artwork: Artwork
    let actions: Actions
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ title: String, message: String? = nil, @ViewBuilder artwork: () -> Artwork, @ViewBuilder actions: () -> Actions) {
        self.title = title; self.message = message; self.artwork = artwork(); self.actions = actions()
    }

    public var body: some View {
        VStack(spacing: 18) {
            if !typeSize.isAccessibilitySize { artwork.accessibilityHidden(true) }
            VStack(spacing: 10) {
                Text(title).font(InkFont.headline(22)).foregroundStyle(theme.ink)
                if let message { Text(message).font(InkFont.body(16)).foregroundStyle(theme.inkSoft) }
            }
            .fixedSize(horizontal: false, vertical: true)
            actions
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}
