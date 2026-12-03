import Catalog
import Engine
import Screens
import SwiftUI

enum SearchSheets {
    @MainActor static var all: [GallerySheet] {
        GallerySheet.bilingual("search-browse") { Phone(height: 1800) { SearchBrowsePreview() } }
        + GallerySheet.bilingual("search-browse-large-text") {
            Phone(height: 2600) { SearchBrowsePreview().dynamicTypeSize(.accessibility3) }
        }
        + GallerySheet.bilingual("search-cached-results") {
            Phone { SearchBrowsePreview(query: L10n.tr("金酒") + " " + L10n.tr("青柠")) }
        }
        + GallerySheet.bilingual("search-menu-picker") { Phone { MenuPickerPreview() } }
        + GallerySheet.bilingual("search-alcohol-free-picker") { Phone { MenuPickerPreview(alcoholFree: true) } }
        + GallerySheet.bilingual("search-picker-large-text") {
            Phone { MenuPickerPreview(alcoholFree: true).dynamicTypeSize(.accessibility3) }
        }
    }
}

private struct MenuPickerPreview: View {
    var alcoholFree = false

    var body: some View {
        SearchScreen(model: .init(drinks: alcoholFree ? Sample.menu.nonAlcoholic : Sample.menu.all, catalog: Sample.catalog),
                     query: .constant(""), browse: .menu) { _ in }
    }
}

private struct SearchBrowsePreview: View {
    var query = ""
    private let menu = MenuScreen.Model(drinks: Sample.menu.all, offMenu: Sample.menu.nonAlcoholic, catalog: Sample.catalog)

    var body: some View {
        SearchScreen(model: menu, query: .constant(query)) { _ in }
    }
}
