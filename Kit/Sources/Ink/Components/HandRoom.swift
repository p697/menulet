import SwiftUI

public extension View {
    /// Handwriting leans past its own width, and text is cut off at that width. This lets the last stroke be drawn whole
    /// without moving anything around it.
    func handRoom() -> some View { textRenderer(HandRoom()) }
}

private struct HandRoom: TextRenderer {
    var displayPadding: EdgeInsets { EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
    }
}
