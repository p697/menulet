import Catalog
import SwiftUI

extension ToolbarContent {
    @ToolbarContentBuilder
    public func inkToolbarBackground(_ visibility: Visibility) -> some ToolbarContent {
        if #available(iOS 26, macOS 26, *) {
            self.sharedBackgroundVisibility(visibility)
        } else {
            self
        }
    }
}

extension View {
    @ViewBuilder public func inkGlassButton() -> some View {
        if #available(iOS 26, macOS 26, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }
}

public struct InkCloseButton: View {
    private let action: () -> Void
    public init(action: @escaping () -> Void) { self.action = action }

    public var body: some View {
        if #available(iOS 26, macOS 26, *) {
            Button(role: .close, action: action)
        } else {
            Button(L10n.tr("取消"), systemImage: "xmark", action: action).labelStyle(.iconOnly)
        }
    }
}

public struct InkConfirmButton: View {
    private let action: () -> Void
    public init(action: @escaping () -> Void) { self.action = action }

    public var body: some View {
        if #available(iOS 26, macOS 26, *) {
            Button(role: .confirm, action: action)
        } else {
            Button(L10n.tr("完成"), systemImage: "checkmark", action: action).labelStyle(.iconOnly)
        }
    }
}
