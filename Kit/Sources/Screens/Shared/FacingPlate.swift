import Catalog
import Engine
import Ink
import SwiftUI

/// The right-hand page of an open spread (`PaperSpread`): one drink printed large, its name beneath. It says the same
/// as the cover card on a phone, at the size a whole page allows.
struct FacingPlate: View {
    let eyebrow: String
    let recipe: Recipe
    let catalog: Catalog
    /// Offers the film under the name.
    var watches = true
    let open: () -> Void
    @State private var movie: ShelfFilm?
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Large type can outgrow the page; then it scrolls rather than shrinking the drink away.
        ViewThatFits(in: .vertical) {
            content
            InkScroll { content }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PaperBackground())
        .sheet(item: $movie) { $0.player { movie = nil } }
    }

    private var content: some View {
        let echo = !recipe.isPersonal && !recipe.nameEn.isEmpty && L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name)
        let large = typeSize.isAccessibilitySize
        return VStack(spacing: 0) {
            Button(action: open) {
                VStack(spacing: 0) {
                    Text(verbatim: "✳︎ " + eyebrow)
                        .font(InkFont.body(15)).foregroundStyle(theme.accent)
                        .padding(.bottom, 14)
                    FolioDrink(recipe: recipe)
                        .frame(maxWidth: 360, minHeight: 200, idealHeight: 340, maxHeight: 360)
                        .accessibilityHidden(true)
                    Text(verbatim: echo ? recipe.nameEn : recipe.name)
                        .font(echo || InkFont.isLatin ? .custom(InkFont.serif, size: large ? 32 : 50, relativeTo: .title) : InkFont.display(36))
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14)
                    if echo { Text(verbatim: recipe.name).font(InkFont.body(21)).padding(.top, 4) }
                    Text(verbatim: recipe.studioCaption)
                        .font(InkFont.body(15)).foregroundStyle(theme.inkSoft).padding(.top, 6)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .contentShape(.rect)
            }
            .accessibilityIdentifier("facing.recipe")
            if watches, !recipe.isPersonal {
                Button {
                    if let film = ShelfFilm(recipe, catalog: catalog) { movie = film } else { open() }
                } label: {
                    HStack(spacing: 6) {
                        Image("StudioPlay").resizable().frame(width: 16, height: 16)
                        Text(L10n.tr("看调酒"))
                    }
                    .font(InkFont.body(17)).foregroundStyle(theme.accent)
                    .padding(.horizontal, 16).frame(minHeight: 44).contentShape(.rect)
                }
                .padding(.top, 10)
                .accessibilityIdentifier("facing.watch")
            }
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink)
        .padding(.horizontal, 24).padding(.vertical, 20)
    }
}

/// The first page's drink on the facing page of an open book, beside anything browsed in 酒谱. It is the same glass, so
/// opening iPhone Duo halfway through a pour changes nothing but the room around it.
public struct DailyPlate: View {
    private let model: MenuScreen.Model
    private let date: Date
    private let today: TodayPage?
    private let counter: (() -> Void)?
    private let open: (Recipe) -> Void
    private let stage = PaintStage.shared
    @State private var scroll = PaintScroll()
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(model: MenuScreen.Model, date: Date = .now, today: TodayPage? = nil, counter: (() -> Void)? = nil, open: @escaping (Recipe) -> Void) {
        self.model = model
        self.date = date
        self.today = today
        self.counter = counter
        self.open = open
    }

    public var body: some View {
        let deck = DrinkDeck.shared.recipes(model, on: date, leading: today?.pick)
        PaintPage { page in
            DrinkFront(deck: deck, catalog: model.catalog, stage: stage, page: page, scroll: scroll, today: today, facing: true, open: open, counter: counter)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(alignment: .top) {
                    PaintBackdrop(stage: stage, drink: deck.first.flatMap { PaintDrink.of($0, catalog: model.catalog) }, page: page,
                                  area: scroll.room ?? DrinkFront.area(on: page, type: typeSize, today: today, recipe: stage.drink.flatMap { model.catalog.recipe($0.id) } ?? deck.first),
                                  fade: page.size.height, aside: DrinkFront.aside(large: typeSize.isAccessibilitySize), scroll: scroll)
                }
        }
        .environment(\.isFacingPane, true)
        .modifier(PaintOpening(stage: stage, deck: deck, catalog: model.catalog, today: today))
        .background(PaperBackground())
    }
}
