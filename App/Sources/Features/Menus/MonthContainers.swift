import Catalog
import Engine
import Screens
import SwiftUI

extension AppModel {
    func month(_ year: Int, _ month: Int) -> MonthPage {
        months.first { $0.year == year && $0.month == month } ?? MonthPage(year: year, month: month)
    }

    var thisMonth: MonthPage { let today = Day(); return month(today.year, today.month) }

    /// The picture that leads the menus. The last one stays up, under its own name, until something is poured in the new month.
    var leadingMonth: MonthPage {
        let now = thisMonth
        guard now.painted.isEmpty else { return now }
        return months.first { ($0.year, $0.month) < (now.year, now.month) && !$0.painted.isEmpty } ?? now
    }
}

struct MonthContainer: View {
    let year: Int, month: Int
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.openRecipe) private var openRecipe
    @State private var sharing = false
    @State private var rendering = false
    @Environment(\.isOpenSpread) private var isOpenSpread

    var body: some View {
        let page = model.month(year, month), today = Day()
        MonthScreen(page: page, catalog: model.catalog, isCurrent: today.year == year && today.month == month,
                    repaint: { model.repaint(page, $0) }) { glass in
            // What was drunk opens what was said about it, and the recipe is one step from there; what was only poured is a recipe.
            if let note = glass.note { router.browseDetail(.logEntry(note)) } else if let recipe = glass.recipe { openRecipe(recipe.id) }
        }
            .modifier(MenuPrintExport(menu: page.painted.isEmpty ? nil : page.painting(in: model.catalog), exporting: $rendering, showingExports: $sharing))
            // Open, the month is lettered on the picture beside the list, and the bar's own name would stand on the fold.
            .barName(isOpenSpread && !page.painted.isEmpty ? "" : L10n.date(page.first.date, template: "LLLL"))
            .paperBack()
            .toolbarBackground(.hidden, for: .navigationBar)
            .inkToolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("分享"), systemImage: "square.and.arrow.up") { sharing = true }
                        .disabled(page.painted.isEmpty || rendering).accessibilityIdentifier("month.share")
                }
            }
    }
}

struct YearContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var turned: Int?

    var body: some View {
        // In January the pictures are still last year's.
        let year = turned ?? model.months.first?.year ?? Day().year
        YearScreen(year: year, years: Set(model.months.map(\.year) + [Day().year]).sorted(),
                   pages: Dictionary(model.months.filter { $0.year == year }.map { ($0.month, $0) }, uniquingKeysWith: { first, _ in first }),
                   catalog: model.catalog, turn: { turned = $0 }) { router.push(.month($0.year, $0.month), in: .drinkMenus) }
            .navigationBarTitleDisplayMode(.inline)
            .paperBack()
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}
