import Catalog
import Engine
import Ink
import Screens
import SwiftUI

struct CoastFormula: View {
    let game: CoastSession
    @Environment(\.dismiss) private var dismiss
    @State private var editing: IngredientID?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(game.cup.glass.name).font(InkFont.title(24))
                        Text(game.cup.ice.name).font(InkFont.body(15))
                    }
                    Spacer()
                    Text(CoastVolume.capacity(game.cup))
                        .font(InkFont.english(20))
                }
                .padding(.vertical, 6)
                ProgressView(value: min(1, game.cup.volume / game.cup.capacity))
                if game.isFree, !game.served, game.discovery != nil {
                    CoastRequest(game: game, small: true)
                }
                if let mint = game.cup.mint {
                    solid(.leaves, amount: .init(Double(mint.leaves), .leaf), remove: .leaves(0))
                }
                if let sugar = game.cup.sugar, let item = CoastPalette.Item.solid(sugar.key) {
                    solid(item, amount: sugar.amount, remove: .sugar(nil))
                }
                if game.cup.ingredientCount == 0 {
                    FolioPlate("post3").frame(height: 130).frame(maxWidth: .infinity)
                    Text(CoastOrder.tr("轻点原料，或拖到杯口")).font(InkFont.body(16)).frame(maxWidth: .infinity)
                }
                ForEach(game.cup.measures) { measure in
                    Button {
                        editing = editing == measure.id ? nil : measure.id
                    } label: {
                        HStack(spacing: 12) {
                            CoastIngredientArt(item: .drink(measure.id), catalog: game.catalog).frame(width: 48, height: 54)
                            Text(game.catalog[measure.id]?.name ?? "").font(InkFont.item(17))
                            Spacer()
                            Text(CoastVolume.label(measure.ml, id: measure.id)).font(InkFont.item(16))
                            Image(systemName: "pencil").font(.caption).foregroundStyle(BarInk.brass)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bar.measure." + measure.id.rawValue)
                    if editing == measure.id {
                        if let target = game.requested(measure.id), target != measure.ml,
                           target <= measure.ml + game.cup.remaining {
                            Button {
                                game.receive(.measure(measure.id, target))
                                editing = nil
                            } label: {
                                Label(CoastVolume.label(measure.ml) + CoastVolume.arrow + CoastVolume.label(target), systemImage: "scope")
                            }
                            .buttonStyle(CoastButton())
                            .accessibilityIdentifier("bar.measure.correct")
                        }
                        CoastMeasure(measure: measure, extra: game.cup.remaining) { qty in
                            game.receive(.measure(measure.id, qty))
                            editing = nil
                        }
                    }
                    Divider()
                }
                ForEach(game.cup.garnishes, id: \.self) { garnish in
                    HStack {
                        CoastIngredientArt(item: .garnish(garnish), catalog: game.catalog).frame(width: 48, height: 49)
                        Text(garnish.name).font(InkFont.item(17))
                        Spacer()
                        Button(role: .destructive) { game.receive(.remove(garnish)) } label: {
                            Image(systemName: "minus.circle").foregroundStyle(BarInk.red).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(L10n.tr("删除"))
                    }
                }
                if game.cup.volume > 0 {
                    let proof = CoastPigment(game.cup, catalog: game.catalog).strength
                    Text(proof.reading + (proof.isKnown ? " vol · " : " · ") + CoastOrder.tr("成杯酒精度为估算值，颜色与分层仅为示意。"))
                        .font(InkFont.caption(14)).foregroundStyle(BarInk.brown)
                    HStack {
                        Button(L10n.tr("搅拌")) { game.receive(.mix(.stir)); dismiss() }
                        Button(L10n.tr("摇和")) { game.receive(.mix(.shake)); dismiss() }
                            .disabled(game.cup.hasBubbles(in: game.catalog))
                            .opacity(game.cup.hasBubbles(in: game.catalog) ? 0.45 : 1)
                    }
                    .buttonStyle(CoastButton(prominent: false))
                }
                if !game.goalSteps.isEmpty, !game.draft.blind {
                    Divider().padding(.vertical, 10)
                    Text(game.order.map { CoastOrder.tr($0.name) } ?? game.title).font(InkFont.headline(20))
                    if let glass = game.targetGlass, let ice = game.targetIce {
                        Label(glass.name + " · " + ice.name, systemImage: "sparkles")
                            .font(InkFont.item(16)).foregroundStyle(BarInk.forest)
                            .accessibilityIdentifier("bar.goal.glass")
                    }
                    if let base = game.order?.start, let ml = base.ml {
                        HStack {
                            Image(systemName: "drop.halffull").foregroundStyle(BarInk.brass)
                            Text(label(base)).font(InkFont.item(16))
                            Spacer()
                            Text(CoastVolume.label(ml)).font(InkFont.body(15))
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("bar.goal.base")
                    }
                    ForEach(Array(game.goalSteps.enumerated()), id: \.offset) { index, step in
                        HStack {
                            Text(String(index + 1)).font(InkFont.english(18)).foregroundStyle(BarInk.red)
                            Text(label(step)).font(InkFont.item(16))
                            Spacer()
                            if let ml = step.ml { Text(CoastVolume.label(ml, id: IngredientID(step.key))).font(InkFont.body(15)) }
                            else if let sugar = game.practice?.target.sugar, sugar.key == step.key {
                                Text(Serving.text(for: sugar.amount)).font(InkFont.body(15))
                            }
                        }
                    }
                }
                if let notice = game.notice {
                    Text(notice).font(InkFont.caption()).foregroundStyle(BarInk.red)
                }
                Button(CoastOrder.tr("清空酒杯")) {
                    game.receive(.empty)
                    dismiss()
                }
                .font(InkFont.item(16)).foregroundStyle(BarInk.red)
                .frame(maxWidth: .infinity, minHeight: 50)
                .accessibilityIdentifier("bar.clear")
            }
            .padding(.horizontal, 24).padding(.bottom, 20)
        }
        .onAppear {
            if case .reduce(let id) = game.service?.correction { editing = id }
        }
    }

    private func solid(_ item: CoastPalette.Item, amount: Amount, remove: CoastCup.Move) -> some View {
        HStack(spacing: 12) {
            CoastIngredientArt(item: item, catalog: game.catalog).frame(width: 48, height: 54)
            Text(item.label(game.catalog)).font(InkFont.item(17))
            Spacer()
            Text(Serving.text(for: amount)).font(InkFont.item(16))
            Button { game.receive(remove) } label: {
                Image(systemName: "minus.circle").foregroundStyle(BarInk.red).frame(width: 44, height: 44)
            }
            .accessibilityLabel(L10n.tr("删除") + " " + item.label(game.catalog))
            .accessibilityIdentifier("bar.remove." + item.id)
        }
    }

    private func label(_ step: CoastOrder.Step) -> String {
        if step.ml != nil { return game.catalog[IngredientID(step.key)]?.name ?? step.key }
        if let item = CoastPalette.Item.solid(step.key) { return item.label(game.catalog) }
        if step.key == "muddle" { return L10n.tr("捣压") }
        if let garnish = Garnish(rawValue: step.key) { return garnish.name }
        return step.key == "ice" ? CoastOrder.tr("加冰") : L10n.tr(step.key == "stir" ? "搅拌" : "摇和")
    }
}

private struct CoastMeasure: View {
    let measure: CoastCup.Measure
    let extra: Double
    let commit: (Double) -> Void
    @State private var draft: Double
    @State private var text: String
    private let ounces: Bool

    init(measure: CoastCup.Measure, extra: Double, commit: @escaping (Double) -> Void) {
        self.measure = measure
        self.extra = extra
        self.commit = commit
        let useOz = VolumeUnit.showsOunces
        self.ounces = useOz
        _draft = State(initialValue: measure.ml)
        _text = State(initialValue: CoastVolume.reading(measure.ml, ounces: useOz))
    }

    private var value: Double? {
        guard let qty = CoastVolume.input(text, original: measure.ml, ounces: ounces), qty > 0 else { return nil }
        let maximum = measure.ml + extra
        if text == CoastVolume.reading(maximum, ounces: ounces) { return maximum }
        return qty <= maximum ? qty : nil
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button(role: .destructive) { commit(0) } label: {
                    Image(systemName: "trash").foregroundStyle(BarInk.red).frame(width: 44, height: 44)
                }.accessibilityLabel(L10n.tr("删除"))
                Spacer()
                TextField(ounces ? "oz" : "ml", text: $text)
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.decimalPad)
                    .font(InkFont.item(20))
                    .frame(width: 86, height: 40)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("bar.ml")
                    .onChange(of: text) { _, _ in
                        if let value { draft = value }
                    }
                Text(ounces ? "oz" : "ml").font(InkFont.english(18))
                Spacer()
                Button {
                    if let value { commit(value) }
                } label: {
                    Image(systemName: "checkmark.circle.fill").font(.title2)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(L10n.tr("保存"))
                .accessibilityIdentifier("bar.measure.save")
                .disabled(value == nil)
            }
            Slider(value: Binding(get: { min(measure.ml + extra, max(0, draft)) }, set: { value in
                draft = min(measure.ml + extra, max(0, ounces ? value : value.rounded()))
                text = CoastVolume.reading(draft, ounces: ounces)
            }), in: 0...max(1, measure.ml + extra))
            .accessibilityLabel(CoastOrder.tr("杯中配方"))
        }
        .padding(.horizontal, 8)
    }
}
