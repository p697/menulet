import Catalog
import Ink
import Screens
import SwiftUI

struct PlusPaywall: View {
    var menu: DrinkMenu?
    var dismissWhenPurchased = false
    @Environment(PlusStore.self) private var plus
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PlusPaywallScreen(model: .init(price: plus.product?.displayPrice, loading: plus.loadingProduct,
                                      busy: plus.isBusy, purchased: plus.hasPlus, unavailable: plus.productUnavailable, message: plus.message),
                          actions: .init(purchase: { Task { await plus.purchase() } },
                                         restore: { Task { await plus.restore() } },
                                         retry: { Task { await plus.loadProduct() } }, done: { dismiss() }),
                          menu: menu, catalog: menu?.catalog(merging: model.catalog) ?? model.catalog)
            .toolbarBackground(.hidden, for: .navigationBar)
            .onAppear { ProductAnalytics.capture(.paywall) }
            .task { await plus.loadProduct() }
            .onChange(of: plus.hasPlus) { _, purchased in
                if purchased, dismissWhenPurchased { dismiss() }
            }
    }
}

struct PlusPaywallSheet: View {
    /// Kept as it was asked for, so the page doesn't change on its way out.
    @State private var menu: DrinkMenu?
    @Environment(\.dismiss) private var dismiss

    init(menu: DrinkMenu? = nil) { _menu = State(initialValue: menu) }

    var body: some View {
        NavigationStack {
            PlusPaywall(menu: menu, dismissWhenPurchased: true)
                .sheetCloseButton { dismiss() }
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
        // On iPad a painting taken off the wall needs the height of a page.
        .presentationSizing(.page)
    }
}

extension View {
    /// Asks for Plus while something is waiting on it, and goes on with that once it is bought.
    func plusSheet<Wanted: Equatable>(_ wanted: Binding<Wanted?>, menu: DrinkMenu?, go: @escaping (Wanted) -> Void) -> some View {
        modifier(PlusGate(wanted: wanted, menu: menu, go: go))
    }
}

private struct PlusGate<Wanted: Equatable>: ViewModifier {
    @Binding var wanted: Wanted?
    let menu: DrinkMenu?
    let go: (Wanted) -> Void
    @Environment(PlusStore.self) private var plus
    @State private var held: Wanted?

    func body(content: Content) -> some View {
        // Remembered as the page opens: closing it may be reported twice, and the second time there is nothing left to read.
        content.onChange(of: wanted) { _, wanted in if let wanted { held = wanted } }
        .sheet(isPresented: Binding(get: { wanted != nil }, set: { if !$0 { wanted = nil } }), onDismiss: {
            guard let held else { return }
            self.held = nil
            if plus.hasPlus { go(held) }
        }) { PlusPaywallSheet(menu: menu) }
    }
}
