import SwiftUI

public struct FridgeIllustration: View {
    @Environment(\.inkTheme) private var theme
    public init() {}

    public var body: some View {
        Image(systemName: "refrigerator").resizable().scaledToFit()
            .foregroundStyle(theme.ink).padding(10).accessibilityHidden(true)
    }
}
