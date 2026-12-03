import Ink
import Screens
import SwiftUI

enum WidgetSheets {
    @MainActor static var all: [GallerySheet] {
        [GallerySheet("widgets") { WidgetBoard() },
         GallerySheet("widgets-tinted") { WidgetBoard().environment(\.inkIllustrationOutline, true) }]
    }
}

/// Small and medium widgets at iPhone 17 Pro sizes, filled and empty.
struct WidgetBoard: View {
    var body: some View {
        let pick = Sample.catalog.recipe("negroni")
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 24) {
                tile(170, 170) { TonightWidgetContent(size: .small, pick: pick, readyCount: 9, cabinetCount: 12) }
                tile(170, 170) { TonightWidgetContent(size: .small, pick: nil, readyCount: 0, cabinetCount: 0) }
            }
            tile(364, 170) { TonightWidgetContent(size: .medium, pick: pick, readyCount: 9, cabinetCount: 12) }
            tile(364, 170) { TonightWidgetContent(size: .medium, pick: nil, readyCount: 0, cabinetCount: 3) }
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
