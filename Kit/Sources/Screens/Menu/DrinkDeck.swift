import Catalog
import Engine
import Ink
import SwiftUI

/// The drinks a swipe goes through on the first page: the day's own, or the colours either side of one picked on the card.
@MainActor @Observable public final class DrinkDeck {
    public static let shared = DrinkDeck()

    private var picked: [Recipe] = []
    /// A day looked back at from the month's row; its glass is not today's.
    var viewing: Day?
    /// The day the first page was last set for.
    @ObservationIgnored var opened: Day?
    /// A drop has just run over the page; the words come in once the first page is there.
    var isArriving = false
    @ObservationIgnored private var daily: (first: String?, count: Int, recipes: [Recipe]) = (nil, 0, [])

    func recipes(_ model: MenuScreen.Model, on date: Date, leading: Recipe? = nil) -> [Recipe] {
        guard picked.isEmpty else { return picked }
        let page = model.frontPage(on: date), first = leading?.id ?? page.first?.id
        if daily.first != first || daily.count != page.count {
            let rest = page.map(\.recipe).filter { $0.id != leading?.id }
            daily = (first, page.count, ((leading.map { [$0] } ?? []) + rest).filter { PaintDrink.of($0, catalog: model.catalog) != nil })
        }
        return daily.recipes
    }

    /// From here on a swipe goes through `recipes`, in the order they were found.
    func follow(_ recipes: [Recipe]) { picked = recipes; viewing = nil }
}
