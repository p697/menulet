import SwiftUI

extension View {
    /// The paper close control needs a
    /// `NavigationStack` around it to carry the toolbar.
    public func sheetCloseButton(_ close: @escaping () -> Void, identifier: String = "sheet.close") -> some View {
        inkToolbar {
            ToolbarItem(placement: .cancellationAction) {
                InkCloseButton(action: close)
                    .accessibilityIdentifier(identifier)
            }
        }
    }

    /// Anchor discard confirmation to the actual close control, never to the full-screen content.
    public func sheetCloseButton<Actions: View, Message: View>(_ close: @escaping () -> Void,
            confirmation title: String, isPresented: Binding<Bool>,
            @ViewBuilder actions: () -> Actions, @ViewBuilder message: () -> Message) -> some View {
        inkToolbar {
            ToolbarItem(placement: .cancellationAction) {
                InkCloseButton(action: close)
                    .accessibilityIdentifier("sheet.close")
                    .confirmationDialog(title, isPresented: isPresented, titleVisibility: .visible,
                                        actions: actions, message: message)
            }
        }
    }

    /// A sheet
    /// whose main action is the `.ink` button at the bottom doesn't add one.
    public func sheetConfirmButton(_ confirm: @escaping () -> Void) -> some View {
        inkToolbar {
            ToolbarItem(placement: .confirmationAction) {
                InkConfirmButton(action: confirm)
            }
        }
    }
}

public typealias PaperCloseButton = InkCloseButton
