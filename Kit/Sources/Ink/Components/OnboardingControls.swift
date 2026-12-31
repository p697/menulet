import Catalog
import SwiftUI

/// A text field written on a hand-drawn line, with an optional leading symbol and trailing accessory.
///
/// In static renders (design gallery) the platform text field is replaced by plain text, since
/// `ImageRenderer` cannot draw native controls.
public struct UnderlineField<Trailing: View>: View {
    let prompt: String
    @Binding var text: String
    let label: String?
    let systemImage: String?
    let font: Font
    let focusOnAppear: Bool
    let axis: Axis
    let lines: ClosedRange<Int>
    let clearsWhileWriting: Bool
    let trailing: Trailing
    @FocusState private var isFocused: Bool
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic

    /// - Parameters:
    ///   - label: what VoiceOver calls the field; defaults to the prompt.
    ///   - clearsWhileWriting: show the cross only on the line being written, where several stand together.
    ///   - focusOnAppear: raise the keyboard as soon as the field shows, for pages whose first job is typing here.
    public init(_ prompt: String, text: Binding<String>, label: String? = nil, systemImage: String? = nil,
                font: Font = InkFont.item(17), focusOnAppear: Bool = false,
                axis: Axis = .horizontal, lines: ClosedRange<Int> = 1...1, clearsWhileWriting: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.prompt = prompt
        _text = text
        self.label = label
        self.systemImage = systemImage
        self.font = font
        self.focusOnAppear = focusOnAppear
        self.axis = axis
        self.lines = lines
        self.clearsWhileWriting = clearsWhileWriting
        self.trailing = trailing()
    }

    public var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: axis == .vertical ? .top : .center, spacing: 10) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(theme.inkSoft)
                        .accessibilityHidden(true)
                }
                field
                if !text.isEmpty, isFocused || !clearsWhileWriting {
                    Button { text = "" } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(theme.inkSoft)
                            // Drawn at the end of the line, like the accessory it stands in for; still a full-size target.
                            .frame(width: 44, height: 44, alignment: .trailing)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("清空"))
                }
                trailing
            }
            .frame(minHeight: 44)
            HandRule(seed: InkRandom.hash(prompt), color: theme.ink.opacity(0.6))
        }
    }

    @ViewBuilder private var field: some View {
        if isStatic {
            Text(text.isEmpty ? prompt : text)
                .font(font)
                .foregroundStyle(text.isEmpty ? theme.inkSoft.opacity(0.8) : theme.ink)
                .lineLimit(axis == .vertical ? nil : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            TextField(text: $text, prompt: Text(prompt).foregroundStyle(theme.inkSoft.opacity(0.8)), axis: axis) { Text(label ?? prompt) }
                .textFieldStyle(.plain)
                .lineLimit(lines)
                .font(font)
                .foregroundStyle(theme.ink)
                .tint(theme.accent)
                .autocorrectionDisabled()
                .focused($isFocused)
                .frame(maxWidth: .infinity)
                .task { if focusOnAppear { isFocused = true } }
        }
    }
}

extension UnderlineField where Trailing == EmptyView {
    public init(_ prompt: String, text: Binding<String>, label: String? = nil, systemImage: String? = nil,
                font: Font = InkFont.item(17), focusOnAppear: Bool = false,
                axis: Axis = .horizontal, lines: ClosedRange<Int> = 1...1, clearsWhileWriting: Bool = false) {
        self.init(prompt, text: text, label: label, systemImage: systemImage, font: font, focusOnAppear: focusOnAppear,
                  axis: axis, lines: lines, clearsWhileWriting: clearsWhileWriting) { EmptyView() }
    }
}

/// A soft prompt followed by an underlined link: "没看到你家那瓶？ 自己添一样".
public struct InkTextLink: View {
    let prompt: String
    let title: String
    let action: () -> Void
    @Environment(\.inkTheme) private var theme

    public init(_ prompt: String, title: String, action: @escaping () -> Void) {
        self.prompt = prompt
        self.title = title
        self.action = action
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(prompt).font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
            Button(action: action) {
                Text(title)
                    .font(InkFont.item(16))
                    .foregroundStyle(theme.ink)
                    .background(alignment: .bottom) { HandUnderline(color: theme.ink.opacity(0.5), seed: InkRandom.hash(title)).offset(y: 5) }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}
