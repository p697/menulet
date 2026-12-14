import Catalog
import Engine
import Ink
import SwiftUI

public struct PartyPrepScreen: View {
    let catalog: Catalog
    let plan: PartyPrep.Plan
    @Binding var draft: PartyDraft
    let choose: (Bool) -> Void
    let batch: (Recipe, Int) -> Void
    let addShopping: () -> Void
    let shoppingAdded: Bool
    @Environment(\.inkTheme) private var theme

    public init(catalog: Catalog, plan: PartyPrep.Plan, draft: Binding<PartyDraft>, shoppingAdded: Bool,
                choose: @escaping (Bool) -> Void, batch: @escaping (Recipe, Int) -> Void, addShopping: @escaping () -> Void) {
        self.catalog = catalog; self.plan = plan; _draft = draft; self.choose = choose; self.batch = batch
        self.addShopping = addShopping; self.shoppingAdded = shoppingAdded
    }

    public var body: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(L10n.tr("朋友要来"), english: "Friends coming over")
                DatePicker(L10n.tr("选择日期"), selection: $draft.date, displayedComponents: .date)
                    .font(InkFont.item(18)).tint(theme.ink)
                HostingNumberStepper(title: L10n.tr("几位朋友"), value: $draft.guests, range: 1...200)
                HostingNumberStepper(title: L10n.tr("每人大概几杯"), value: $draft.perGuest, range: 1...3)
                MenuSectionHeader(L10n.tr("酒单"), english: "The menu")
                Text(L10n.tr("最多选三款；杯数会在它们之间分配。"))
                    .font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                WordFlow {
                    ForEach(draft.recipeIDs, id: \.self) { id in
                        if let recipe = catalog.recipe(id) {
                            CircleChoice(recipe.name, selected: true) { draft.recipeIDs.removeAll { $0 == id } }
                        }
                    }
                }.padding(.horizontal, -14)
                if draft.recipeIDs.count < 3 {
                    Button(L10n.tr("选择"), systemImage: "plus") { choose(false) }.buttonStyle(.inkSecondary)
                }
                MenuSectionHeader(L10n.tr("不喝酒的朋友"), english: "Alcohol-free")
                if let id = draft.alcoholFreeID, let recipe = catalog.recipe(id), recipe.isNonAlcoholic, catalog.isAlcoholFree(recipe.items) {
                    CircleChoice(recipe.name, selected: true) { draft.alcoholFreeID = nil; draft.alcoholFreeGuests = 0 }
                        .padding(.horizontal, -14)
                    HostingNumberStepper(title: L10n.tr("不喝酒的朋友"), value: $draft.alcoholFreeGuests, range: 1...max(draft.guests, 1))
                } else {
                    Button(L10n.tr("为不喝酒的朋友选一杯")) { choose(true) }.buttonStyle(.inkSecondary)
                }
                if !plan.drinks.isEmpty {
                    PartyPrepNote(plan: plan, date: draft.date, catalog: catalog, checked: draft.checked, toggle: toggle, batch: batch)
                    Button(shoppingAdded ? L10n.tr("已在清单") : L10n.tr("缺的放进购物清单"), action: addShopping)
                        .buttonStyle(.ink).disabled(shoppingAdded || (plan.shopping.isEmpty && plan.iceKG == 0))
                }
                Text(L10n.tr("下一场只存在这台设备上。"))
                    .font(InkFont.caption(14)).foregroundStyle(theme.inkSoft)
                Color.clear.frame(height: 30)
            }
            .padding(.horizontal, 24)
        }
        .background(PaperBackground())
    }

    private func toggle(_ id: String) {
        if draft.checked.contains(id) { draft.checked.remove(id) } else { draft.checked.insert(id) }
    }
}

/// The same complete note on screen and in the share image. Static export never crops to a fixed postcard height.
public struct PartyPrepNote: View {
    let plan: PartyPrep.Plan
    let date: Date
    let catalog: Catalog
    let checked: Set<String>
    let toggle: ((String) -> Void)?
    let batch: ((Recipe, Int) -> Void)?
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(plan: PartyPrep.Plan, date: Date, catalog: Catalog, checked: Set<String> = [],
                toggle: ((String) -> Void)? = nil, batch: ((Recipe, Int) -> Void)? = nil) {
        self.plan = plan; self.date = date; self.catalog = catalog; self.checked = checked; self.toggle = toggle; self.batch = batch
    }

    private var checklist: Set<String> {
        Set(plan.ingredients.map(\.id) + ["prepare", "fresh", "serve"] + (plan.iceKG > 0 ? ["ice"] : []))
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            DrinkPortraits(plan.drinks.map(\.recipe)).frame(height: 110).frame(maxWidth: .infinity)
            Text(L10n.date(date, template: "EEEMMMd")).font(InkFont.hand(26)).foregroundStyle(theme.ink)
            ForEach(plan.drinks) { drink in
                CountText("{1}，{0} 杯", count: drink.servings, drink.recipe.name)
                    .font(InkFont.item(18)).foregroundStyle(theme.ink)
            }
            MenuSectionHeader(L10n.tr("要买"), english: "To buy")
            ForEach(plan.shopping) { line in ingredient(line) }
            if plan.iceKG > 0 { checkRow("ice", title: L10n.tr("冰块"), amount: HostingText.ice(plan), accent: true) }
            let stocked = plan.ingredients.filter { !$0.shouldBuy }
            if !stocked.isEmpty {
                MenuSectionHeader(L10n.tr("酒柜"), english: "From the cabinet")
                ForEach(stocked) { line in ingredient(line) }
            }
            note(L10n.tr("数量是估算，已给水果多留 20%。酒柜只记有无，不推测剩余量。"))
            if plan.ingredients.contains(where: \.substituted) { note(L10n.tr("替代材料请先核对原配方。")) }
            MenuSectionHeader(L10n.tr("前一天"), english: "The day before")
            checkRow("prepare", title: L10n.tr("准备干净容器、杯子和冰。"))
            if plan.syrupWaterML > 0 {
                note(L10n.tr("等量白糖和水，化开后冷藏。"))
                note(L10n.tr("加水") + " · " + Serving.volume(plan.syrupWaterML))
            }
            // Juice-containing mixes stay in the day-of section; a premix entry is an action, not a storage promise.
            ForEach(plan.drinks.filter { !$0.recipe.items.contains { catalog[$0.ingredient]?.kind == .juice } }) { drink in
                batchLink(drink)
            }
            MenuSectionHeader(L10n.tr("开门前"), english: "Before guests arrive")
            checkRow("fresh", title: L10n.tr("现挤果汁并冷藏；气泡饮料上桌前再开。"))
            ForEach(plan.drinks.filter { $0.recipe.items.contains { catalog[$0.ingredient]?.kind == .juice } }) { drink in batchLink(drink) }
            note(L10n.tr("全程冷藏在 4°C 以下；易腐材料室温超过 2 小时（高于 32°C 时 1 小时）要丢弃。"))
            MenuSectionHeader(L10n.tr("客人到了"), english: "When guests arrive")
            checkRow("serve", title: L10n.tr("按配方现调，杯子不够就洗后再用。"))
            ForEach(plan.drinks) { drink in
                HStack(alignment: .firstTextBaseline) {
                    Text(drink.recipe.glass.name).font(InkFont.body(16))
                    Spacer()
                    Text(drink.servings, format: .number.locale(L10n.locale)).font(InkFont.body(16)).monospacedDigit()
                }
                .foregroundStyle(theme.inkSoft)
                if !drink.recipe.garnish.isEmpty { note(drink.recipe.garnish.map(\.name).joined(separator: L10n.listSeparator)) }
            }
            if checklist.isSubset(of: checked), !checklist.isEmpty {
                InkStatus(L10n.tr("准备好了")).confirmIn().frame(maxWidth: .infinity)
            }
        }
        .padding(18)
        .background(HandFrame(seed: 34, color: theme.ink))
        .sensoryFeedback(.selection, trigger: checked)
    }

    @ViewBuilder private func batchLink(_ drink: PartyPrep.Drink) -> some View {
        let result = Batch.plan(recipe: drink.recipe, container: .servings(drink.servings), catalog: catalog)
        if result.canBatch {
            if let batch {
                Button { batch(drink.recipe, drink.servings) } label: {
                    Label(L10n.tr("整瓶预调") + " · " + drink.recipe.name, systemImage: "arrow.forward")
                        .font(InkFont.item(17))
                }.buttonStyle(.inkQuiet)
            } else { note(L10n.tr("整瓶预调") + " · " + drink.recipe.name) }
        }
    }

    private func ingredient(_ line: PartyPrep.Line) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            checkRow(line.id, title: line.ingredient.name, amount: HostingText.amount(line), accent: line.shouldBuy)
            if line.runningLow { note(L10n.tr("可能不够")) }
        }
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text).font(InkFont.body(14)).foregroundStyle(theme.inkSoft).fixedSize(horizontal: false, vertical: true)
    }

    private func checkRow(_ id: String, title: String, amount: String? = nil, accent: Bool = false) -> some View {
        Button { toggle?(id) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                HandCheck(color: theme.ink, progress: checked.contains(id) ? 1 : 0)
                    .frame(width: 18, height: 18)
                    .overlay { if !checked.contains(id) { HandCircle(progress: 1, color: theme.inkFaint, seed: InkRandom.hash(id)) } }
                Text(verbatim: title).font(InkFont.body(16)).fixedSize(horizontal: false, vertical: true)
                    .overlay { if checked.contains(id) { HandStrike(progress: 1) } }
                if let amount {
                    Spacer(minLength: 6)
                    Text(verbatim: amount).font(InkFont.body(16)).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(accent && !checked.contains(id) ? theme.accent : theme.ink)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(toggle == nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(checked.contains(id) ? .isSelected : [])
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: checked.contains(id))
    }
}
