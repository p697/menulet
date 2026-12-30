import Catalog
import Engine
import Ink
import Screens
import SwiftUI

extension AppModel {
    /// Puts one on the shelf and says how many more drinks that makes.
    @discardableResult func shelve(_ ingredient: Ingredient) -> Int {
        let before = menu.ready.count
        add([ingredient.id])
        return max(0, menu.ready.count - before)
    }

    /// Plain swatches are reversible with one tap. A real bottle may carry a brand or a low-stock mark.
    func togglePan(_ ingredient: Ingredient, confirm: (CabinetEntry) -> Void) {
        let id = ingredient.id
        guard !Pantry.staples.contains(id) else { return }
        if let entry = cabinet.first(where: { $0.id == id }) {
            if entry.brand != nil || entry.product != nil || entry.bottles.count > 1 || entry.isRunningLow {
                confirm(entry)
            } else {
                remove([id])
            }
        } else {
            add([id], purchased: false)
        }
    }
}

private struct BottleRemoval: ViewModifier {
    @Binding var entry: CabinetEntry?
    @Environment(AppModel.self) private var model
    func body(content: Content) -> some View {
        content.alert(item: $entry) { bottle in
            Alert(title: Text(L10n.tr("拿走{0}？", bottle.displayName)),
                  message: Text(bottle.shelfEntries.map(\.displayName).joined(separator: L10n.listSeparator)),
                  primaryButton: .destructive(Text(L10n.tr("拿走"))) {
                      guard model.cabinet.first(where: { $0.id == bottle.id }) == bottle else { return }
                      model.remove([bottle.id])
                  }, secondaryButton: .cancel())
        }
    }
}

extension View {
    func confirmBottleRemoval(_ entry: Binding<CabinetEntry?>) -> some View { modifier(BottleRemoval(entry: entry)) }
}
