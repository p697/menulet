import Ink
import Screens
import SwiftUI

struct PlusPaywall: View {
    var reason: PlusPaywallScreen.Reason = .general
    var dismissWhenPurchased = false
    @Environment(PlusStore.self) private var plus
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PlusPaywallScreen(model: .init(reason: reason, price: plus.product?.displayPrice, loading: plus.loadingProduct,
                                      busy: plus.isBusy, purchased: plus.hasPlus, unavailable: plus.productUnavailable, message: plus.message),
                          actions: .init(purchase: { Task { await plus.purchase() } },
                                         restore: { Task { await plus.restore() } },
                                         retry: { Task { await plus.loadProduct() } }, done: { dismiss() }))
            .toolbarBackground(.hidden, for: .navigationBar)
            .onAppear { ProductAnalytics.capture(.paywall) }
            .task { await plus.loadProduct() }
            .onChange(of: plus.hasPlus) { _, purchased in
                if purchased, dismissWhenPurchased { dismiss() }
            }
    }
}

struct PlusPaywallSheet: View {
    var reason: PlusPaywallScreen.Reason = .general
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            PlusPaywall(reason: reason, dismissWhenPurchased: true)
                .sheetCloseButton { dismiss() }
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
    }
}
