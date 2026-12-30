import Ink
import Screens
import SwiftUI

enum WidgetSheets {
    @MainActor static var all: [GallerySheet] {
        [GallerySheet("widgets") { WidgetBoard() },
         GallerySheet("widgets-tinted") { WidgetBoard().environment(\.inkIllustrationOutline, true) }]
    }
}

/// Small and medium widgets at iPhone 17 Pro sizes, poured and still empty.
struct WidgetBoard: View {
    var body: some View {
        let pick = Sample.catalog.recipe("negroni")
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 24) {
                tile(170, 170) { DailyGlassContent(size: .small, drink: pick, isPoured: true) }
                tile(170, 170) { DailyGlassContent(size: .small, drink: pick, isPoured: false) }
            }
            tile(364, 170) { DailyGlassContent(size: .medium, drink: pick, isPoured: true) }
            tile(364, 170) { DailyGlassContent(size: .medium, drink: pick, isPoured: false) }
        }
        .padding(30)
        .background(Color(white: 0.5))
    }

    private func tile(_ width: CGFloat, _ height: CGFloat, @ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(16)
            .frame(width: width, height: height)
            .background(PaperBackground())
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
