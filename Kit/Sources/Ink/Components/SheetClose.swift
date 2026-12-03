import SwiftUI

extension View {
    /// A sheet's way out: the system's own Liquid Glass "×", where the system puts it. The sheet needs a
    /// `NavigationStack` around it to carry the toolbar.
    public func sheetCloseButton(_ close: @escaping () -> Void, identifier: String = "sheet.close") -> some View {
        toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close, action: close)
                    .accessibilityIdentifier(identifier)
            }
        }
    }

    /// Anchor discard confirmation to the actual close control, never to the full-screen content.
    public func sheetCloseButton<Actions: View, Message: View>(_ close: @escaping () -> Void,
            confirmation title: String, isPresented: Binding<Bool>,
            @ViewBuilder actions: () -> Actions, @ViewBuilder message: () -> Message) -> some View {
        toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close, action: close)
                    .accessibilityIdentifier("sheet.close")
                    .confirmationDialog(title, isPresented: isPresented, titleVisibility: .visible,
                                        actions: actions, message: message)
            }
        }
    }

    /// A sheet's "done", for one whose toolbar carries it: the system's Liquid Glass "✓", where the system puts it. A sheet
    /// whose main action is the `.ink` button at the bottom doesn't add one.
    public func sheetConfirmButton(_ confirm: @escaping () -> Void) -> some View {
        toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(role: .confirm, action: confirm)
            }
        }
    }
}

/// The same system "×" for a full-screen page that has no navigation bar to carry it.
public struct GlassCloseButton: View {
    let action: () -> Void

    public init(action: @escaping () -> Void) { self.action = action }

    public var body: some View {
        Button(role: .close, action: action)
            // Out of a toolbar the system writes its title beside the ×; the × alone is the close button.
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
    }
}
