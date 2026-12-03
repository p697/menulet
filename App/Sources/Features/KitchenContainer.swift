import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// One opening of 翻翻冰箱, over the cabinet as it was then: what it adds stays put while the sheet closes over a
/// cabinet that has just changed.
struct KitchenRaid: Identifiable {
    let id = UUID()
    let advisor: KitchenAdvisor

    @MainActor init(_ model: AppModel) {
        advisor = KitchenAdvisor(catalog: model.catalog, pantry: model.pantry)
    }
}

/// How many more drinks the whole kitchen would make with the cabinet, so a page offers 翻翻冰箱 only when it helps.
/// Pages ask on every redraw; the answer is kept for the last cabinet asked about, since only the cabinet changes it.
@MainActor
final class KitchenGain {
    private var last: (pantry: Pantry, gain: Int)?

    func callAsFunction(_ model: AppModel) -> Int {
        if let last, last.pantry == model.pantry { return last.gain }
        let advisor = KitchenAdvisor(catalog: model.catalog, pantry: model.pantry)
        let gain = advisor.advice(circling: Set(advisor.items)).gained
        last = (model.pantry, gain)
        return gain
    }
}

/// 翻翻冰箱 as a sheet. What is circled goes into the cabinet; nothing comes out.
struct KitchenContainer: View {
    let raid: KitchenRaid
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            KitchenScreen(
                model: .init(advisor: raid.advisor, catalog: model.catalog),
                actions: .init(add: { ids in
                    model.add(ids)
                    dismiss()
                }, close: { dismiss() })
            )
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
    }
}
