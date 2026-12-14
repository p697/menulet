import Catalog
import Engine
import Ink
import SwiftUI

/// A recipe slip for the landscape counter. Same running total and actual ingredients as
/// the small-screen ledger, replacing its cover illustration with the prize on serving.
struct CoastLedger: View {
    let game: CoastSession
    let compact: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if game.served, game.ready, !compact, let order = game.order {
                    Text(game.title).font(InkFont.display(28))
                    CoastKeepsake(game: game, order: order, replay: nil)
                } else {
                    if !compact {
                        if game.served && game.ready, let letter = game.letter {
                            CoastArt("seal\(letter.guest)").scaledToFit().frame(height: 96)
                            Text(CoastOrder.tr(letter.reply)).font(InkFont.item(18))
                                .multilineTextAlignment(.center)
                        } else {
                            FolioPlate(game.cup.measures.isEmpty ? "post1" : "post3")
                                .frame(height: 91)
                        }
                    }
                    Button { game.present(.formula) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "book.closed")
                                .font(.subheadline)
                            Text(game.served || game.isTrial ? game.title : CoastOrder.tr("杯中配方"))
                                .font(InkFont.headline(compact ? 18 : 24))
                                .lineLimit(1).minimumScaleFactor(0.65)
                            Image(systemName: "chevron.forward").font(.caption)
                        }
                        .foregroundStyle(BarInk.forest)
                        .frame(minHeight: 40)
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("bar.receipt")
                    rule
                    measures
                    if game.cup.ingredientCount == 0 {
                        Text(CoastOrder.tr("轻点原料，或拖到杯口"))
                            .font(InkFont.item(16)).multilineTextAlignment(.center)
                            .foregroundStyle(BarInk.brown)
                    }
                    if !compact || !game.cup.measures.isEmpty {
                        rule
                        HStack {
                            Text(game.cup.glass.name)
                            Spacer()
                            Text(CoastVolume.capacity(game.cup))
                        }
                        .font(InkFont.item(16)).foregroundStyle(BarInk.brown)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
            }
            .padding(.horizontal, compact ? 16 : 27)
            .padding(.vertical, compact ? 6 : 19)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .id(game.served)
    }

    private var rule: some View {
        VStack(spacing: 2) { Rectangle().frame(height: 0.6); Rectangle().frame(height: 0.45) }
            .foregroundStyle(BarInk.brass.opacity(0.67))
    }

    private var measures: some View {
        VStack(spacing: 3) {
            if let mint = game.cup.mint {
                row(.leaves, value: Serving.text(for: .init(Double(mint.leaves), .leaf)))
            }
            if let sugar = game.cup.sugar, let item = CoastPalette.Item.solid(sugar.key) {
                row(item, value: Serving.text(for: sugar.amount))
            }
            ForEach(game.cup.measures) { measure in
                row(.drink(measure.id), value: CoastVolume.label(measure.ml, id: measure.id))
            }
            if game.cup.hasIce || !game.cup.garnishes.isEmpty {
                let notes = (game.cup.hasIce ? [game.cup.ice.name] : []) + game.cup.garnishes.map(\.name)
                Text(notes.joined(separator: " · ")).font(InkFont.body(15)).foregroundStyle(BarInk.red)
                    .padding(.top, 4)
            }
        }
    }

    private func row(_ item: CoastPalette.Item, value: String) -> some View {
        Button { game.present(.formula) } label: {
            HStack {
                CoastIngredientArt(item: item, catalog: game.catalog).frame(width: 40, height: compact ? 36 : 46)
                Text(item.label(game.catalog)).font(InkFont.item(16)).lineLimit(2)
                Spacer()
                Text(value).font(InkFont.item(16)).lineLimit(1)
            }
            .minimumScaleFactor(0.72).contentShape(Rectangle())
        }
    }
}
