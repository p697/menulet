import Catalog
import SwiftUI

/// Present options on the same stock as the page. Run a selection after
/// dismissal so a child flow (camera, editor, export) owns its own sheet.
///
/// In a toolbar, use a plain icon button with `paperMenu(isPresented:)` on the page instead: a custom view keeps
/// iPhone Duo from moving the button into its vertical bar.
public struct PaperMenu<Options: View, Trigger: View>: View {
    private let title: String
    private let options: Options
    private let trigger: Trigger
    @State private var presented = false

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
        .paperMenu(title, isPresented: $presented) { options }
    }
}

extension View {
    /// The options of a `PaperMenu`, opened by a control elsewhere on the page.
    public func paperMenu<Options: View>(_ title: String = L10n.tr("更多"), isPresented: Binding<Bool>,
                                         @ViewBuilder options: () -> Options) -> some View {
        modifier(PaperMenuSheet(title: title, presented: isPresented, options: options()))
    }
}

private struct PaperMenuSheet<Options: View>: ViewModifier {
    let title: String
    @Binding var presented: Bool
    let options: Options
    @State private var pending: (() -> Void)?
    @State private var height: CGFloat = 320
    @Environment(\.inkTheme) private var theme

    func body(content: Content) -> some View {
        content.sheet(isPresented: $presented, onDismiss: {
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
                // In a stack of its own: a button style's label would stand a bare divider upright.
                .overlay(alignment: .bottom) { VStack(spacing: 0) { Divider() } }
        }
        .buttonStyle(.plain)
    }
}
