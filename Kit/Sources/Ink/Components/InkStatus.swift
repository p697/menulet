import SwiftUI

/// A readable status in the menu's margin. Text wraps and scales; the mark never carries meaning alone.
public struct InkStatus: View {
    public enum Mark { case check, bookmark }

    let text: String
    let mark: Mark
    @Environment(\.inkTheme) private var theme
    @ScaledMetric(relativeTo: .caption) private var markSize: CGFloat = 15

    public init(_ text: String, mark: Mark = .check) {
        self.text = text
        self.mark = mark
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Group {
                switch mark {
                case .check: HandCheck(color: theme.ink)
                case .bookmark: Image(systemName: "bookmark").resizable().scaledToFit()
                }
            }
            .frame(width: markSize, height: markSize)
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - markSize * 0.12 }
            .accessibilityHidden(true)
            Text(verbatim: text)
                .font(InkFont.caption(15))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(theme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}
