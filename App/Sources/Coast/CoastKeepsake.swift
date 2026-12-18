import Catalog
import Engine
import Ink
import SwiftUI

/// Turn the coaster over to find the guest's order, written at real serving size.
/// A second visit shares the illustration but has its own back and technique marks.
struct CoastKeepsake: View {
    let game: CoastSession
    let order: CoastOrder
    let replay: ((CoastOrder, Bool) -> Void)?
    @State private var flipped = false
    @State private var revision = 0

    private var visits: [CoastOrder] {
        CoastOrder.all.filter { $0.guest == order.guest && game.collection.stamp(for: $0).contains(.served) }
    }

    var body: some View {
        let choices = visits
        let drink = choices.indices.contains(revision) ? choices[revision] : order
        VStack(spacing: 10) {
            if choices.count > 1 {
                HStack {
                    ForEach(choices.indices, id: \.self) { i in
                        CircleChoice(CoastOrder.tr(choices[i].name), selected: revision == i) { revision = i }
                    }
                }.accessibilityLabel(CoastOrder.tr("杯垫册"))
            }
            Button {
                withAnimation(game.reduced ? nil : .easeInOut(duration: 0.63)) { flipped.toggle() }
                InkFeedback.added()
            } label: {
                ZStack {
                    CoastArt("seal\(order.guest)").scaledToFit()
                        .modifier(CoastTurn(angle: flipped ? 180 : 0))
                    reverse(drink).modifier(CoastTurn(angle: flipped ? 0 : -180))
                }
                .frame(width: 219, height: 219)
                .shadow(color: BarInk.brown.opacity(0.17), radius: 9, x: 2, y: 7)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("bar.coaster.flip")
            .accessibilityLabel(CoastOrder.tr("把杯垫翻过来"))
            .accessibilityValue(flipped ? ingredients(drink).joined(separator: L10n.listSeparator) : CoastOrder.tr(drink.name))
            Label(CoastOrder.tr("把杯垫翻过来"), systemImage: "arrow.triangle.2.circlepath")
                .font(InkFont.caption(13)).foregroundStyle(BarInk.brown)
                .accessibilityHidden(true)
            Text(CoastOrder.tr(drink.reply)).font(InkFont.item(19)).multilineTextAlignment(.center)
            HStack(spacing: 9) {
                CoastArt("guest\(order.guest)").scaledToFit().frame(width: 36, height: 36)
                Text(CoastOrder.tr(CoastOrder.guests[order.guest])).font(InkFont.caption(15))
                if replay != nil { CoastStamps(stamp: game.collection.stamp(for: drink)) }
            }
            .foregroundStyle(BarInk.brown)
            if let replay {
                HStack(spacing: 9) {
                    Button(CoastOrder.tr("重调这杯")) { replay(drink, false) }
                        .buttonStyle(CoastButton(prominent: false))
                    Button(CoastOrder.tr("凭记忆调酒")) { replay(drink, true) }
                        .buttonStyle(CoastButton())
                        .accessibilityIdentifier("bar.coaster.memory")
                }
            }
        }
        .onAppear { revision = choices.firstIndex(of: order) ?? 0 }
        .padding(.vertical, 12)
        .transition(.scale(scale: 0.86).combined(with: .opacity))
    }

    private func reverse(_ drink: CoastOrder) -> some View {
        VStack(spacing: 4) {
            Text(CoastOrder.tr(drink.name)).font(InkFont.headline(19))
                .foregroundStyle(BarInk.gilt).lineLimit(1)
                .frame(width: 131)
            Rectangle().fill(BarInk.gilt).frame(width: 86, height: 0.65)
            let lines = ingredients(drink)
            ForEach(lines.indices, id: \.self) { i in
                Text(lines[i]).font(InkFont.item(14)).lineLimit(1)
            }
            Text(drink.glass.name).font(InkFont.caption(14)).lineLimit(1).frame(width: 106)
                .foregroundStyle(BarInk.gilt)
        }
        .foregroundStyle(BarInk.ivory)
        .minimumScaleFactor(0.66)
        .frame(width: 172, height: 181)
        .frame(width: 211, height: 211)
        .background(BarInk.forest, in: Circle())
        .overlay(Circle().inset(by: 6).stroke(BarInk.gilt, lineWidth: 1))
        .overlay(Circle().inset(by: 10).stroke(BarInk.gilt.opacity(0.7), lineWidth: 0.45))
        .clipShape(Circle())
    }

    private func ingredients(_ drink: CoastOrder) -> [String] {
        ((drink.start.map { [$0] } ?? []) + drink.steps).compactMap { step in
            guard let ml = step.ml, let ingredient = game.catalog[IngredientID(step.key)] else { return nil }
            return ingredient.name + "   " + CoastVolume.label(ml)
        }
    }
}

/// Hide the face turned away from the reader throughout the animation.
struct CoastTurn: ViewModifier, Animatable {
    var angle: Double
    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        content.rotation3DEffect(.degrees(angle), axis: (0, 1, 0), perspective: 0.4)
            .opacity(abs(angle) <= 90 ? 1 : 0)
    }
}
