import Ink
import SwiftUI

/// A quiet pencil edge for the preview; exported artwork stays unchanged.
struct MenuPreviewFrame: View {
    @Environment(\.inkTheme) private var theme

    var body: some View {
        InkLine(pen: Pen(width: 0.8, wobble: 0.22, wavelength: 90, taper: 0, overshoot: 0, pressure: 0.12),
                seed: 719, color: theme.inkSoft.opacity(0.38)) { rect in
            Path(rect.insetBy(dx: 1.2, dy: 1.2))
        }
    }
}
