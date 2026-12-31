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
    /// The day's drink as it was put on that page.
    @ObservationIgnored var placed: String?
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

    /// Whether the day's drink has yet to come onto the page. It comes with its day, and again when the day is given another one,
    /// but only in place of the glass it stood in for: still empty, and with no hand on it.
    func awaits(_ first: PaintDrink, today: TodayPage?, on stage: PaintStage) -> Bool {
        guard let drink = stage.drink, opened == today?.day else { return true }
        return today?.isOpen == true && drink.id == placed && first.id != placed && stage.isUntouched
    }

    /// From here on a swipe goes through `recipes`, in the order they were found.
    func follow(_ recipes: [Recipe]) { picked = recipes; viewing = nil }
}
