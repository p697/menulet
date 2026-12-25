import Catalog
import Engine
import Ink
import SwiftUI

/// The drinks a swipe goes through on the first page: the day's own, or the colours either side of one picked on the card.
@MainActor @Observable public final class DrinkDeck {
    public static let shared = DrinkDeck()

    private var picked: [Recipe] = []
    /// A drop has just run over the page; the words come in once the first page is there.
    var isArriving = false
    @ObservationIgnored private var daily: (first: String?, count: Int, recipes: [Recipe]) = (nil, 0, [])

    func recipes(_ model: MenuScreen.Model, on date: Date) -> [Recipe] {
        guard picked.isEmpty else { return picked }
        let page = model.frontPage(on: date)
        if daily.first != page.first?.id || daily.count != page.count {
            daily = (page.first?.id, page.count, page.map(\.recipe).filter { PaintDrink.of($0, catalog: model.catalog) != nil })
        }
        return daily.recipes
    }

    /// From here on a swipe goes through `recipes`, in the order they were found.
    func follow(_ recipes: [Recipe]) { picked = recipes }
}
