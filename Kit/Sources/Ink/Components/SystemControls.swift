import Catalog
import SwiftUI

extension View {
    // Branch at the view level. Availability checks inside ToolbarContentBuilder
    // can leave unresolved SwiftUI symbols when linking optimized device builds.
    @ViewBuilder public func inkToolbar<Items: ToolbarContent>(
        @ToolbarContentBuilder items: () -> Items
    ) -> some View {
        if #available(iOS 26, macOS 26, *) {
            toolbar { items().sharedBackgroundVisibility(.hidden) }
        } else {
            toolbar { items() }
        }
    }
}

private struct PaperAction: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Button(action: action) {
            Group {
                if symbol == "xmark", CoastArt.available {
                    Image("StudioClose").renderingMode(.template).resizable().frame(width: 22, height: 22)
                } else {
                    Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                }
            }
                .foregroundStyle(theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

public struct InkCloseButton: View {
    private let action: () -> Void
    public init(action: @escaping () -> Void) { self.action = action }

    public var body: some View {
        PaperAction(title: L10n.tr("关闭"), symbol: "xmark", action: action)
    }
}

public struct InkConfirmButton: View {
    private let action: () -> Void
    public init(action: @escaping () -> Void) { self.action = action }

    public var body: some View {
        PaperAction(title: L10n.tr("完成"), symbol: "checkmark", action: action)
    }
}

private struct PaperBack: ViewModifier {
    let enabled: Bool
    let action: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme

    func body(content: Content) -> some View {
        #if os(iOS)
        content.navigationBarBackButtonHidden()
            .inkToolbar {
                if enabled {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { if let action { action() } else { dismiss() } } label: {
                            Image("StudioBack").renderingMode(.template).resizable()
                                .frame(width: 22, height: 22)
                                .flipsForRightToLeftLayoutDirection(true)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain).foregroundStyle(theme.ink)
                        .accessibilityLabel(L10n.tr("返回"))
                        .accessibilityIdentifier("page.back")
                    }
                }
            }
        #else
        content
        #endif
    }
}

public extension View {
    /// `action` goes back a step inside the page instead of leaving it.
    func paperBack(enabled: Bool = true, action: (() -> Void)? = nil) -> some View { modifier(PaperBack(enabled: enabled, action: action)) }
}
