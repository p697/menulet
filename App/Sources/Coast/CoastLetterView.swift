import Catalog
import Engine
import Ink
import SwiftUI

/// Three wishes are a brief, not a recipe. A tap reveals a relevant ingredient;
/// the drink remains yours to invent.
struct CoastLetterView: View {
    let game: CoastSession
    let letter: CoastLetter
    let small: Bool

    var body: some View {
        let matched = game.matched
        VStack(spacing: 4) {
            Button { game.present(game.served && game.ready ? .reply : .guests) } label: {
                HStack(spacing: 9) {
                    CoastArt((game.served && game.ready ? "seal" : "guest") + String(letter.guest))
                        .scaledToFit().frame(width: small ? 41 : 56, height: small ? 41 : 56)
                    Text(CoastOrder.tr(game.served && game.ready ? letter.reply : letter.wish))
                        .font(InkFont.item(small ? 14 : 16))
                        .lineLimit(3).multilineTextAlignment(.leading).minimumScaleFactor(0.73)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "envelope.open").foregroundStyle(BarInk.brass)
                }
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(BarInk.chalk.opacity(0.86), in: RoundedRectangle(cornerRadius: 18))
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("bar.letter")
            HStack(spacing: 6) {
                ForEach(letter.needs, id: \.self) { wish in
                    let met = matched?.met.contains(wish) == true
                    Button { suggest(wish) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: met ? "checkmark.seal.fill" : "circle")
                                .font(.footnote)
                            Text(wish.name).font(InkFont.item(14))
                        }
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(met ? BarInk.ivory : BarInk.brown)
                        .padding(.horizontal, 9)
                        .frame(minWidth: 68, minHeight: 30)
                        .background(met ? BarInk.forest : BarInk.chalk.opacity(0.89), in: Capsule())
                        .overlay(Capsule().stroke(BarInk.brass.opacity(0.73), lineWidth: 0.7))
                        .frame(minHeight: 40)
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(met ? .isSelected : [])
                    .accessibilityIdentifier("bar.wish." + wish.rawValue)
                    .animation(game.reduced ? nil : .easeInOut(duration: 0.23), value: met)
                }
            }
        }
        .frame(maxWidth: 423)
        .padding(.horizontal, 18)
    }

    private func suggest(_ wish: CoastLetter.Wish) {
        let catalog = game.catalog
        func example(_ ids: [IngredientID]) -> String {
            ids.compactMap { catalog[$0]?.name }.joined(separator: " · ")
        }
        let line = switch wish {
        case .tea: example(["jasmine_tea", "pea_tea"])
        case .bubbles: example(["soda_water", "tonic_water"])
        case .zero: L10n.tr("无酒精")
        case .fruit: example(["orange_juice", "grapefruit_juice"])
        case .layers: CoastOrder.tr("最后沿杯壁缓缓倒入红石榴糖浆，不要搅拌。")
        case .ice: CoastOrder.tr("加冰")
        case .coffee: example(["coffee", "espresso"])
        case .shake: CoastOrder.tr("左右划动摇壶，或轻点摇和")
        case .beans: Garnish.coffeeBeans.name
        case .purple: example(["pea_tea", "lemon_juice"])
        case .mint: Garnish.mint.name
        case .citrus: example(["lemon_juice", "lime_juice"])
        case .cream: example(["milk", "cream"])
        case .stir: CoastOrder.tr("轻点搅拌，或沿杯口画圈")
        }
        game.selectShelf(.tray)
        game.notify(line)
    }
}

struct CoastStamps: View {
    let stamp: CoastCollection.Stamp
    var large = false
    var body: some View {
        HStack(spacing: large ? 15 : 7) {
            mark(.served, "checkmark.seal.fill", "照着客人的心愿调一杯。")
            mark(.measured, "hand.point.up.left.fill", "手法")
            mark(.fromMemory, "star.fill", "记忆")
        }
        .accessibilityElement(children: .combine)
    }

    private func mark(_ bit: CoastCollection.Stamp, _ symbol: String, _ label: String) -> some View {
        let earned = stamp.contains(bit)
        return Image(systemName: symbol)
            .font(.system(size: large ? 18 : 13, weight: .medium))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(earned ? (bit == .measured ? BarInk.brass : bit == .served ? BarInk.forest : BarInk.red) : BarInk.brown.opacity(0.27))
            .accessibilityLabel(CoastOrder.tr(label))
            .accessibilityValue(earned ? CoastOrder.tr("已收藏") : "")
    }
}
