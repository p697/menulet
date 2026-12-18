import Catalog
import SwiftUI

public struct InkSearchField: View {
    let prompt: String
    let label: String
    let identifier: String
    @Binding var text: String
    let focus: FocusState<Bool>.Binding?
    @FocusState private var localFocus: Bool
    @ScaledMetric(relativeTo: .body) private var scaledHeight = InkSearchStyle.height
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic

    public init(_ prompt: String, text: Binding<String>, label: String? = nil, identifier: String = "ink.search",
                focus: FocusState<Bool>.Binding? = nil) {
        self.prompt = prompt
        self.label = label ?? prompt
        self.identifier = identifier
        _text = text
        self.focus = focus
    }

    private var textColor: Color { theme.ink }
    private var secondaryColor: Color { theme.inkSoft }

    public var body: some View {
        HStack(spacing: 12) {
            Image("StudioFind").renderingMode(.template).resizable().frame(width: 20, height: 20)
                .foregroundStyle(textColor)
                .accessibilityHidden(true)
            field
            if !text.isEmpty {
                Button {
                    text = ""
                    (focus ?? $localFocus).wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 19))
                        .foregroundStyle(secondaryColor)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("清空"))
                .accessibilityIdentifier("search.clear")
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, text.isEmpty ? 18 : 6)
        .frame(minHeight: InkSearchStyle.height(for: scaledHeight))
        .background(theme.paper, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.ink.opacity(0.22), lineWidth: 0.8) }
        .contentShape(.rect)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier + ".surface")
        .onTapGesture { (focus ?? $localFocus).wrappedValue = true }
    }

    @ViewBuilder private var field: some View {
        if isStatic {
            Text(text.isEmpty ? prompt : text)
                .font(InkFont.body(17))
                .foregroundStyle(text.isEmpty ? secondaryColor : textColor)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            TextField(text: $text, prompt: Text(prompt).foregroundStyle(secondaryColor)) {
                Text(label)
            }
            .font(InkFont.body(17))
            .foregroundStyle(textColor)
            .tint(theme.accent)
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .submitLabel(.search)
            .focused(focus ?? $localFocus)
            .onSubmit { (focus ?? $localFocus).wrappedValue = false }
            .accessibilityIdentifier(identifier)
            .frame(maxWidth: .infinity)
        }
    }
}

public enum InkSearchStyle {
    public static let height: CGFloat = 64
    public static func height(for scaledHeight: CGFloat) -> CGFloat { min(max(height, scaledHeight), 96) }
}

public struct InkSearchBar: View {
    let prompt: String
    @Binding var text: String
    let label: String?
    let focus: FocusState<Bool>.Binding?
    @FocusState private var localFocus: Bool

    public init(_ prompt: String, text: Binding<String>, label: String? = nil, focus: FocusState<Bool>.Binding? = nil) {
        self.prompt = prompt; _text = text; self.label = label; self.focus = focus
    }

    private var activeFocus: FocusState<Bool>.Binding { focus ?? $localFocus }

    public var body: some View {
        HStack(spacing: 12) {
            InkSearchField(prompt, text: $text, label: label, focus: activeFocus)
            if activeFocus.wrappedValue {
                Button {
                    text = ""
                    activeFocus.wrappedValue = false
                } label: {
                    Image(systemName: "xmark")
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("结束搜索"))
                .accessibilityIdentifier("search.cancel")
            }
        }
    }
}

extension View {
    /// A paper search field pinned above the keyboard.
    public func inkSearchBar(_ prompt: String, text: Binding<String>, label: String? = nil,
                             focus: FocusState<Bool>.Binding? = nil, edge: VerticalEdge = .bottom) -> some View {
        safeAreaInset(edge: edge, spacing: 0) {
            InkSearchBar(prompt, text: text, label: label, focus: focus)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
    }
}
