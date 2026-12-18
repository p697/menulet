import Catalog
import Engine
import Ink
import SwiftUI

/// "这次换一下" before following along, "核对用量" before logging: this one drink's measures on paper. How many glasses,
/// each line's amount (tap it to write another and pick its unit), the bottle it comes from, something else in its
/// place, an optional line left out, and whether to keep it all as the user's own version. Nothing here changes the
/// recipe or the cabinet.
///
/// Present it in a `NavigationStack`, which carries the close button.
public struct MeasureSheet: View {
    public enum Purpose: Sendable {
        /// Before following along: the confirm button starts.
        case follow
        /// What went into a drink being logged.
        case log
    }

    public struct Model {
        public var purpose: Purpose
        /// Knows the drink's own ingredients too.
        public var catalog: Catalog
        /// What is at home (and what the user swapped in before), so each line is marked as on the recipe page.
        public var pantry: Pantry
        /// Brands in the cabinet, by ingredient: the menu each line picks its bottle from.
        public var brands: [IngredientID: [String]]
        /// Why keeping the user's version didn't work.
        public var error: String?

        public init(purpose: Purpose, catalog: Catalog, pantry: Pantry, brands: [IngredientID: [String]] = [:], error: String? = nil) {
            self.purpose = purpose
            self.catalog = catalog
            self.pantry = pantry
            self.brands = brands
            self.error = error
        }
    }

    public struct Actions {
        public var close: () -> Void
        public var confirm: () -> Void
        /// Opens the ingredient picker for a line; the app puts the pick into the draft (`MeasureDraft.replace`).
        public var replace: (EditableMeasure.ID) -> Void

        public init(close: @escaping () -> Void, confirm: @escaping () -> Void, replace: @escaping (EditableMeasure.ID) -> Void) {
            self.close = close
            self.confirm = confirm
            self.replace = replace
        }
    }

    let model: Model
    let actions: Actions
    @Binding var draft: MeasureDraft
    /// The line whose amount is being written.
    @State private var open: EditableMeasure.ID?
    @FocusState private var typing: Bool
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStatic

    /// - Parameter writing: a line to open on, its amount being written; for previews.
    public init(model: Model, draft: Binding<MeasureDraft>, actions: Actions, writing line: Int? = nil) {
        self.model = model
        _draft = draft
        self.actions = actions
        _open = State(initialValue: line.flatMap { draft.wrappedValue.items.indices.contains($0) ? draft.wrappedValue.items[$0].id : nil })
    }

    private var recipe: Recipe { draft.original.recipe }

    public var body: some View {
        // What the user swaps in here is theirs, like the ones they swapped in before.
        let swapped = Set(draft.items.map(\.ingredient)).subtracting(recipe.items.map(\.ingredient))
        let index = Matcher(catalog: model.catalog).index(for: Pantry(owned: model.pantry.owned.union(swapped)))
        let strength = draft.strength(in: model.catalog)
        let protectZero = recipe.isNonAlcoholic || (strength?.isKnown == true && strength?.abv == 0)
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(model.purpose == .follow ? L10n.tr("这次换一下") : L10n.tr("核对用量"),
                           english: model.purpose == .follow ? "This round" : "Measures") {
                    Text(verbatim: "\(recipe.name) · \(recipe.versionName)")
                }
                servings.padding(.top, 20)
                if let strength, !strength.isKnown || strength.isTrace || (recipe.isNonAlcoholic && strength.abv > 0) {
                    Text(verbatim: strength.isKnown ? L10n.tr("酒精度") + " · " + strength.label : strength.label)
                        .font(InkFont.caption(14)).foregroundStyle(theme.accent)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                        .accessibilityIdentifier("measure.strength")
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(L10n.tr("材料 · 每杯用量")).font(InkFont.caption(13.5)).foregroundStyle(theme.inkSoft)
                    HandRule(seed: 74, color: theme.ink.opacity(0.7)).padding(.top, 6).padding(.bottom, 4)
                }
                .padding(.top, 24)
                ForEach($draft.items) { $item in
                    line($item, index: index, alcoholFree: protectZero)
                }
                InkToggle(L10n.tr("同时保存为我的常用版本"), isOn: $draft.savesVersion)
                    .accessibilityIdentifier("measure-save-version")
                    .padding(.top, 22)
                Text(L10n.tr("用量和牌子只记在这一杯上，酒柜里的不会少。"))
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .padding(.top, 4)
                if let error = model.error {
                    Text(error).font(InkFont.caption(13)).foregroundStyle(theme.accent).padding(.top, 10)
                }
                Color.clear.frame(height: 110)
            }
            .padding(.horizontal, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(PaperBackground())
        .safeAreaInset(edge: .bottom) { confirmBar }
        .sheetCloseButton(actions.close)
        .onChange(of: open) { typing = open != nil }
    }

    private var servings: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(L10n.tr("调几杯")).font(InkFont.item(18)).foregroundStyle(theme.ink).layoutPriority(1)
            LeaderDots().frame(minWidth: 10)
            ServingsStepper(servings: $draft.servings)
                .fixedSize()
                .accessibilityIdentifier("measure-servings")
        }
        .sensoryFeedback(trigger: draft.servings) { old, new in new > old ? .increase : .decrease }
    }

    // MARK: Lines

    private func line(_ item: Binding<EditableMeasure>, index: PantryIndex, alcoholFree: Bool) -> some View {
        let measure = item.wrappedValue
        let name = model.catalog[measure.ingredient]?.name ?? measure.ingredient.rawValue
        let skipped = draft.skipped.contains(measure.id)
        let status = Matcher(catalog: model.catalog).status(of: RecipeItem(measure.ingredient, Amount(1, measure.unit), optional: measure.optional),
                                                            index: index, alcoholFree: alcoholFree)
        return VStack(alignment: .leading, spacing: 0) {
            // On one line when it fits, like the prep list; a long name keeps its own line and the amount drops below.
            let label = HStack(alignment: .firstTextBaseline, spacing: 10) {
                mark(measure, status: status, skipped: skipped, name: name)
                    .frame(width: 24, height: 24)
                    .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 4 }
                Text(name)
                    .font(InkFont.item(19))
                    .foregroundStyle(skipped ? theme.inkFaint : status.blocksMaking ? theme.accent : theme.ink)
                if measure.optional {
                    Text(skipped ? L10n.tr("这次不加") : L10n.tr("可省略")).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    label.fixedSize()
                    LeaderDots().alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 3 }.frame(minWidth: 10)
                    amountButton(measure, name: name, skipped: skipped)
                }
                VStack(alignment: .trailing, spacing: 0) {
                    label.frame(maxWidth: .infinity, alignment: .leading)
                    amountButton(measure, name: name, skipped: skipped)
                }
            }
            if open == measure.id {
                writer(item, name: name).padding(.leading, 34).padding(.top, 6)
            }
            HStack(spacing: 18) {
                brandMenu(item)
                Button { actions.replace(measure.id) } label: {
                    Label(L10n.tr("换一样"), systemImage: "arrow.left.arrow.right").labelStyle(InkLabelStyle())
                        .font(InkFont.caption(14))
                        .foregroundStyle(theme.inkSoft)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("把{0}换成别的", name))
            }
            .padding(.leading, 34)
            .opacity(skipped ? 0.4 : 1)
            .disabled(skipped)
        }
        .padding(.top, 6)
    }

    /// An optional line is ticked to go in; the others are marked like the recipe page's lines.
    @ViewBuilder private func mark(_ measure: EditableMeasure, status: LineStatus, skipped: Bool, name: String) -> some View {
        if measure.optional {
            Button {
                if skipped { draft.skipped.remove(measure.id) } else { draft.skipped.insert(measure.id) }
            } label: {
                TickCircle(isOn: !skipped).frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .frame(width: 24, height: 24)
            .animation(Animation.ink(.easeOut(duration: 0.35), reduceMotion: reduceMotion), value: skipped)
            .sensoryFeedback(.selection, trigger: skipped)
            .accessibilityLabel(L10n.tr("这次加上{0}", name))
            .accessibilityAddTraits(.isToggle)
            .accessibilityValue(skipped ? L10n.tr("未勾选") : L10n.tr("已勾选"))
        } else {
            LineStatusMark(status: status).frame(width: 18, height: 18)
        }
    }

    /// The amount as it reads, underlined to say it can be written over; "?" in red until it is a number.
    private func amountButton(_ measure: EditableMeasure, name: String, skipped: Bool) -> some View {
        Button {
            withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { open = open == measure.id ? nil : measure.id }
        } label: {
            Text(amounts: measure.item.map { Serving.text(for: $0.amount, ounces: measure.ounces) } ?? "?", size: 18)
                .font(InkFont.body(18))
                .monospacedDigit()
                .foregroundStyle(measure.item == nil ? theme.accent : skipped ? theme.inkFaint : theme.ink)
                .overlay(alignment: .bottom) { HandUnderline(color: open == measure.id ? theme.accent : theme.inkFaint, seed: 71).offset(y: 6) }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(skipped)
        .accessibilityLabel(L10n.tr("{0}用量", name))
        .accessibilityValue(measure.item.map { Serving.text(for: $0.amount, ounces: measure.ounces, spoken: true) } ?? "")
    }

    /// Under the line: the number, written large, and the units it can be in, each reading as this amount would.
    private func writer(_ item: Binding<EditableMeasure>, name: String) -> some View {
        let measure = item.wrappedValue
        return VStack(alignment: .leading, spacing: 4) {
            Group {
                if isStatic {
                    Text(verbatim: measure.amount)
                } else {
                    TextField(L10n.tr("{0}用量", name), text: item.amount)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .focused($typing)
                        .tint(theme.accent)
                }
            }
            .font(InkFont.hand(30))
            .foregroundStyle(theme.ink)
            .frame(width: 120, alignment: .leading)
            .padding(.bottom, 2)
            .overlay(alignment: .bottom) { HandRule(seed: 61, color: theme.inkFaint) }
            if let reading = measure.reading {
                Text(amounts: reading, size: 13).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
            }
            WordFlow(lineSpacing: 0) {
                ForEach(Self.units(around: measure.unit), id: \.self) { unit in
                    CircleChoice(label(measure, in: unit), selected: measure.unit == unit) { item.wrappedValue.unit = unit }
                }
                // Replacing a whole fruit with juice (or syrup with a sugar cube) can cross these groups. Keep
                // uncommon units available without laying all fifteen options out on every line.
                PaperMenu {
                    ForEach(EditableMeasure.units.filter { !Self.units(around: measure.unit).contains($0) }, id: \.self) { unit in
                        Button(measure.unitLabel(unit)) { item.wrappedValue.unit = unit }
                    }
                } label: {
                    Label(L10n.tr("更多"), systemImage: "chevron.down")
                        .font(InkFont.caption(14)).frame(minHeight: 44)
                        .padding(.horizontal, 14)
                }
                .tint(theme.inkSoft)
                .accessibilityLabel(L10n.tr("用量单位"))
            }
            .padding(.horizontal, -14)
            .sensoryFeedback(.selection, trigger: measure.unit)
        }
        .transition(.ink(.opacity.combined(with: .move(edge: .top)), reduceMotion: reduceMotion))
    }

    /// One unit as this amount would read in it ("2 抖", "1½ oz"); "加满" for a top-up.
    private func label(_ measure: EditableMeasure, in unit: AmountUnit) -> String {
        guard unit != .topUp else { return L10n.tr("加满") }
        var reading = measure
        reading.unit = unit
        return reading.item.map { Serving.text(for: $0.amount, ounces: reading.ounces) } ?? measure.unitLabel(unit)
    }

    /// The usual units stay on the page; the menu provides the other group after an ingredient replacement.
    static func units(around unit: AmountUnit) -> [AmountUnit] {
        let poured: [AmountUnit] = [.ml, .dash, .drop, .barspoon, .tsp, .topUp]
        return poured.contains(unit) ? poured : EditableMeasure.units.filter { !poured.contains($0) }
    }

    /// The bottles at home this line can come from; nothing when there is no choice to make. Static renders show the
    /// menu's label, as they can't draw a menu.
    @ViewBuilder private func brandMenu(_ item: Binding<EditableMeasure>) -> some View {
        let brand = item.wrappedValue.brand
        let owned = model.brands[item.wrappedValue.ingredient] ?? []
        if isStatic {
            if !owned.isEmpty || !brand.isEmpty { brandLabel(brand) }
        } else if !owned.isEmpty || !brand.isEmpty {
            PaperMenu {
                ForEach(owned, id: \.self) { name in
                    Button { item.wrappedValue.brand = name } label: {
                        if name == brand { Label(name, systemImage: "checkmark") } else { Text(name) }
                    }
                }
                if !brand.isEmpty {
                    Button(L10n.tr("不写牌子")) { item.wrappedValue.brand = "" }
                }
            } label: {
                brandLabel(brand)
            }
            .tint(theme.ink)
            .accessibilityIdentifier("measure-brand")
        }
    }

    private func brandLabel(_ brand: String) -> some View {
        HStack(spacing: 4) {
            Text(brand.isEmpty ? L10n.tr("用哪瓶") : brand)
            Image(systemName: "chevron.down").imageScale(.small)
        }
        .font(InkFont.caption(14))
        .foregroundStyle(theme.inkSoft)
        .frame(minHeight: 44)
        .contentShape(.rect)
    }

    private var confirmBar: some View {
        Button(action: actions.confirm) {
            Label(model.purpose == .follow ? L10n.tr("就这样调") : L10n.tr("保存这次用量"), systemImage: "checkmark")
                .labelStyle(InkLabelStyle())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.ink)
        .disabled(!draft.isValid)
        .accessibilityIdentifier("measure-confirm")
        .accessibilityHint(draft.isValid ? "" : L10n.tr("用量要写成大于 0 的数字"))
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background {
            PaperBackground()
                .mask(LinearGradient(colors: [.clear, .black, .black], startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea()
        }
    }
}
