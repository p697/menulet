import Catalog
import SwiftUI

/// Present options on the same stock as the page. Run a selection after
/// dismissal so a child flow (camera, editor, export) owns its own sheet.
public struct PaperMenu<Options: View, Trigger: View>: View {
    private let title: String
    private let options: Options
    private let trigger: Trigger
    @State private var presented = false
    @State private var pending: (() -> Void)?
    @State private var height: CGFloat = 320
    @Environment(\.inkTheme) private var theme

    public init(_ title: String = L10n.tr("更多"), @ViewBuilder content: () -> Options, @ViewBuilder label: () -> Trigger) {
        self.title = title
        options = content()
        trigger = label()
    }

    public var body: some View {
        Button { presented = true } label: {
            trigger.frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $presented, onDismiss: {
            let selection = pending
            pending = nil
            selection?()
        }) {
            VStack(spacing: 0) {
                HStack {
                    Text(title).font(InkFont.title(22)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    InkCloseButton { presented = false }
                }
                .padding(.vertical, 8)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { options }
                        .buttonStyle(OptionStyle { perform in
                            pending = perform
                            presented = false
                        })
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 + 82 }
                }
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 22)
            .background(PaperBackground())
            .presentationBackground { PaperBackground() }
            .presentationDetents([.height(min(500, max(160, height))), .large])
            .presentationDragIndicator(.hidden)
            .localizedInterface()
        }
    }
}

private struct OptionStyle: PrimitiveButtonStyle {
    let select: (@escaping () -> Void) -> Void
    @Environment(\.inkTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role) { select { configuration.trigger() } } label: {
            configuration.label
                .labelStyle(InkLabelStyle())
                .font(InkFont.item(17))
                .foregroundStyle(configuration.role == .destructive ? theme.accent : theme.ink)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) { Divider() }
        }
        .buttonStyle(.plain)
    }
}
