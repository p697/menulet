import Screens
import SwiftUI

enum PlusSheets {
    @MainActor static var all: [GallerySheet] {
        GallerySheet.bilingual("plus-paywall") {
            Phone { PlusPaywallScreen(model: .init(reason: .alcoholFree, price: "$9.99"), actions: .init(purchase: {}, restore: {}, retry: {})) }
        }
        + GallerySheet.bilingual("plus-paywall-large-text") {
            Phone(height: 1600) {
                PlusPaywallScreen(model: .init(reason: .recipes, price: "$9.99"), actions: .init(purchase: {}, restore: {}, retry: {}))
                    .dynamicTypeSize(.accessibility3)
            }
        }
    }
}
