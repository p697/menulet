import Catalog
import Engine
import Ink
import SwiftUI

/// The title and plate open the recipe. The inline play button starts the film.
struct FeaturedDrinkCard: View {
    let drink: DrinkSummary
    let catalog: Catalog
    let open: (Recipe) -> Void
    @State private var movie: ShelfFilm?
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let recipe = drink.recipe
        let large = typeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: -12))
        layout {
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: "✳︎ " + L10n.tr("今日特选"))
                    .font(InkFont.body(14)).foregroundStyle(theme.accent).padding(.bottom, 9)
                Button { open(recipe) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        let echo = !recipe.nameEn.isEmpty && L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name)
                        Text(verbatim: echo ? recipe.nameEn : recipe.name)
                            .font(echo || InkFont.isLatin ? .custom(InkFont.serif, size: large ? 30 : 48, relativeTo: .title) : InkFont.display(29))
                            .minimumScaleFactor(0.72).lineLimit(large ? nil : 3).fixedSize(horizontal: false, vertical: true)
                        if echo { Text(verbatim: recipe.name).font(InkFont.body(20)) }
                        Text(verbatim: recipe.studioCaption)
                            .font(InkFont.body(14)).foregroundStyle(theme.inkSoft)
                    }.multilineTextAlignment(.leading).contentShape(.rect)
                }
                .accessibilityIdentifier("home.recipe")
                Button {
                    if let film = ShelfFilm(recipe, catalog: catalog) { movie = film }
                    else { open(recipe) }
                } label: {
                    HStack(spacing: 5) {
                        Image("StudioPlay").resizable().frame(width: 15, height: 15)
                        Text(L10n.tr("看调酒"))
                    }.font(InkFont.body(15)).foregroundStyle(theme.accent)
                        .frame(minHeight: 44).contentShape(.rect)
                }.accessibilityIdentifier("home.watch")
            }
            .frame(maxWidth: .infinity, alignment: .leading).zIndex(1)
            Button { open(recipe) } label: {
                FolioDrink(recipe: recipe)
                    .frame(maxWidth: large ? 155 : 234, minHeight: large ? 155 : 212, maxHeight: large ? 155 : 226)
                    .scaleEffect(large ? 1 : 1.21, anchor: .trailing)
                    .offset(x: large ? 0 : 7).contentShape(.rect)
            }.accessibilityHidden(true)
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink)
        // A name on two lines outgrows the card's usual height; keep it off the rules above and below.
        .padding(.top, 12)
        .frame(maxWidth: 560, minHeight: 220).frame(maxWidth: .infinity)
        .sheet(item: $movie) { $0.player { movie = nil } }
    }

    /// A small, accurate margin note, only when the whole recipe is a short ratio by volume.
    nonisolated static func ratio(for recipe: Recipe) -> String? {
        guard recipe.items.count <= 12 else { return nil }
        let required = recipe.items.filter { !$0.optional }
        guard (2...3).contains(required.count),
              required.allSatisfy({ $0.amount.unit == .ml && (1...1000).contains($0.amount.value) && $0.amount.value.rounded() == $0.amount.value })
        else { return nil }
        let volumes = required.map { Int($0.amount.value) }
        let divisor = volumes.reduce(0) { a, b in
            var x = a, y = b
            while y != 0 { (x, y) = (y, x % y) }
            return x
        }
        let ratio = volumes.map { $0 / divisor }
        return ratio.allSatisfy { $0 < 10 } ? ratio.map(String.init).joined(separator: ":") : nil
    }
}

/// The native plain button fires when a horizontal drag ends inside its generous
/// bounds. A tap recognizer cancels on movement, leaving the swipe to turn the page.
struct FolioActivation: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .onTapGesture { configuration.trigger() }
    }
}
