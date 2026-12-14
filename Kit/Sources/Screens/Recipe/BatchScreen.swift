import Catalog
import Engine
import Ink
import SwiftUI

public struct BatchScreen: View {
    let recipe: Recipe
    let catalog: Catalog
    @Binding var container: Batch.Container
    let follow: (Int) -> Void
    let addToParty: ((Int) -> Void)?
    let replacesParty: () -> Bool
    @State private var pendingServings: Int?
    @Environment(\.inkTheme) private var theme

    public init(recipe: Recipe, catalog: Catalog, container: Binding<Batch.Container>, follow: @escaping (Int) -> Void,
                addToParty: ((Int) -> Void)? = nil, replacesParty: @escaping () -> Bool = { false }) {
        self.recipe = recipe; self.catalog = catalog; _container = container; self.follow = follow; self.addToParty = addToParty; self.replacesParty = replacesParty
    }

    private var servings: Binding<Int> {
        Binding(get: { if case .servings(let count) = container { count } else { 4 } }, set: { container = .servings($0) })
    }

    public var body: some View {
        let plan = Batch.plan(recipe: recipe, container: container, catalog: catalog)
        InkScroll {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(L10n.tr("整瓶预调"), english: "Batch a bottle", subtitle: recipe.name)
                containerPicker
                if case .servings = container { HostingNumberStepper(title: L10n.tr("份数"), value: servings, range: 1...24) }
                if let reason = plan.unavailable {
                    FolioDrink(recipe: recipe).frame(height: 180).frame(maxWidth: .infinity)
                    Text(Self.reason(reason)).font(InkFont.body(17)).foregroundStyle(theme.ink)
                    Button(L10n.tr("几杯并排一起做")) { follow(min(max(servings.wrappedValue, 1), 12)) }.buttonStyle(.inkSecondary)
                } else {
                    CountText("{0} 杯", count: plan.servings).font(InkFont.display()).foregroundStyle(theme.ink)
                    BatchMeasure(plan: plan, catalog: catalog).frame(height: 250).id("\(recipe.id)-\(plan.servings)-\(plan.totalML)")
                    if plan.limited { note(L10n.tr("已按 2 L 容器的容量减少杯数。")) }
                    VStack(spacing: 14) {
                        ForEach(plan.lines) { line in
                            amountRow(name: catalog[line.ingredient]?.name ?? line.ingredient.rawValue,
                                      amount: Serving.text(for: line.amount), mark: L10n.tr("倒到 {0}", Serving.volume(line.cumulativeML)))
                        }
                        if plan.waterML > 0 {
                            amountRow(name: L10n.tr("加水"), amount: L10n.tr("约 {0}", Serving.volume((plan.waterML / 5).rounded() * 5)),
                                      mark: L10n.tr("倒到 {0}", L10n.tr("约 {0}", Serving.volume((plan.totalML / 5).rounded() * 5))), accent: true)
                        }
                    }
                    Text(L10n.tr("每杯倒 {0}", L10n.tr("约 {0}", Serving.volume(plan.perGlassML.rounded()))))
                        .font(InkFont.title(24)).foregroundStyle(theme.accent)
                    note(L10n.tr("水量是估算，先试调一杯。"))
                    note(plan.shakeAtServing ? L10n.tr("上桌时加冰摇匀，再滤入杯中。") : L10n.tr("按原配方的冰和杯饰上桌。"))
                    if !plan.addAtServing.isEmpty || !recipe.garnish.isEmpty {
                        MenuSectionHeader(L10n.tr("上桌再加"), english: "At serving")
                        ForEach(Array(plan.addAtServing.enumerated()), id: \.offset) { _, item in
                            amountRow(name: catalog[item.ingredient]?.name ?? item.ingredient.rawValue,
                                      amount: Serving.text(for: item.amount), mark: nil)
                        }
                        if !recipe.garnish.isEmpty { note(recipe.garnish.map(\.name).joined(separator: L10n.listSeparator)) }
                        if plan.addAtServing.contains(where: { Batch.sparkling($0.ingredient, catalog: catalog) }) {
                            note(L10n.tr("每杯照原配方补气泡和杯饰。"))
                        }
                    }
                    note(L10n.tr("冷藏，不冷冻。预计酒精度不能保证不结冰。"))
                    if plan.hasFreshJuice { note(L10n.tr("含果汁的当天调好、当天用完。")) }
                    note(L10n.tr("全程冷藏在 4°C 以下；易腐材料室温超过 2 小时（高于 32°C 时 1 小时）要丢弃。"))
                    if let addToParty {
                        Button(L10n.tr("把这瓶放进备料单")) {
                            if replacesParty() { pendingServings = plan.servings } else { addToParty(plan.servings) }
                        }.buttonStyle(.ink)
                        .confirmationDialog(L10n.tr("这会替换本机的上一份备料单。"),
                            isPresented: Binding(get: { pendingServings != nil }, set: { if !$0 { pendingServings = nil } }),
                            titleVisibility: .visible, presenting: pendingServings) { count in
                            Button(L10n.tr("好"), role: .destructive) { addToParty(count) }
                            Button(L10n.tr("取消"), role: .cancel) {}
                        }
                    }
                }
                Color.clear.frame(height: 28)
            }
            .padding(.horizontal, 24)
        }
        .background(PaperBackground())
    }

    private var containerPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            MenuSectionHeader(L10n.tr("按容器"), english: "Container")
            WordFlow {
                ForEach([500, 750, 1_000, 2_000], id: \.self) { ml in
                    CircleChoice(Serving.volume(Double(ml)), selected: container == .millilitres(ml)) { container = .millilitres(ml) }
                }
                CircleChoice(L10n.tr("按杯数"), selected: { if case .servings = container { true } else { false } }()) { container = .servings(4) }
            }
            .padding(.horizontal, -14)
        }
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text).font(InkFont.body(15)).foregroundStyle(theme.inkSoft).fixedSize(horizontal: false, vertical: true)
    }

    private func amountRow(name: String, amount: String, mark: String?, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(name).font(InkFont.item(18)).fixedSize(horizontal: false, vertical: true)
                LeaderDots().frame(minWidth: 12)
                Text(verbatim: amount).font(InkFont.body(17)).monospacedDigit().fixedSize()
            }
            .foregroundStyle(accent ? theme.accent : theme.ink)
            if let mark { Text(mark).font(InkFont.caption(14)).foregroundStyle(theme.inkSoft) }
        }
        .accessibilityElement(children: .combine)
    }

    private static func reason(_ reason: Batch.Unavailable) -> String {
        switch reason {
        case .dairy: L10n.tr("蛋奶和奶油类需要现调。")
        case .technique: L10n.tr("这杯需要现做，不能直接整瓶预调。")
        case .amount: L10n.tr("用量不明确，先核对配方。")
        case .capacity: L10n.tr("容器装不下一杯，换个大些的。")
        }
    }
}

/// A cumulative measuring jug. Tiny bitters doses keep their exact mark in the written list below the drawing.
private struct BatchMeasure: View {
    let plan: Batch.Plan
    let catalog: Catalog
    @State private var pouredLayers = 0
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            Spacer()
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if plan.waterML > 0 { band(volume: plan.waterML, color: "#A4C6D1", layer: plan.lines.count + 1) }
                ForEach(plan.lines.reversed()) { line in band(volume: line.amount.value, color: catalog[line.ingredient]?.color ?? "#D1B075", layer: line.id + 1) }
            }
            .frame(width: 140, height: 220)
            .overlay(HandFrame(seed: 66, color: theme.ink))
            .overlay(alignment: .trailing) {
                VStack(alignment: .trailing, spacing: 18) {
                    ForEach(0..<9) { number in HandRule(seed: UInt64(number + 20), color: theme.inkSoft).frame(width: number.isMultiple(of: 2) ? 20 : 10) }
                }.padding(.trailing, 5)
            }
            .overlay(alignment: .trailing) {
                HandCircle(progress: 1, color: theme.ink, seed: 19).frame(width: 42, height: 96).offset(x: 32)
            }
            Spacer().frame(width: 32)
            Spacer()
        }
        .padding(.vertical, 12)
        .accessibilityHidden(true)
        .task {
            let count = plan.lines.count + (plan.waterML > 0 ? 1 : 0)
            if reduceMotion || isStatic { pouredLayers = count; return }
            for layer in 1...max(count, 1) {
                do { try await Task.sleep(for: .milliseconds(240)) } catch { return }
                guard !Task.isCancelled else { return }
                pouredLayers = layer
            }
        }
        .sensoryFeedback(.selection, trigger: pouredLayers) { _, _ in !isStatic && !reduceMotion }
    }

    private func band(volume: Double, color: String, layer: Int) -> some View {
        Color(hex: color).opacity(theme.isNight ? 0.45 : 0.3)
            .frame(height: 205 * volume / max(plan.totalML, 1))
            .scaleEffect(y: pouredLayers >= layer || reduceMotion || isStatic ? 1 : 0, anchor: .bottom)
            .animation(reduceMotion || isStatic ? nil : .easeOut(duration: 0.24), value: pouredLayers)
    }
}
