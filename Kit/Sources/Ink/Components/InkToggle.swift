import Catalog
import SwiftUI

/// A binary setting marked with a pen. The accessibility representation keeps native switch state and actions.
public struct InkToggle: View {
    let title: String
    @Binding var isOn: Bool
    @Environment(\.inkTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ title: String, isOn: Binding<Bool>) { self.title = title; _isOn = isOn }

    public var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 10) {
                TickCircle(isOn: isOn, tint: theme.accent)
                Text(title).font(InkFont.item(17)).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
        .animation(Animation.ink(.easeOut(duration: 0.25), reduceMotion: reduceMotion), value: isOn)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityRepresentation { Toggle(title, isOn: $isOn).toggleStyle(.switch) }
    }
}
