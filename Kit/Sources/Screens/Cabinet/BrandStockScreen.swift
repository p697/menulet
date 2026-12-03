import Catalog
import Ink
import SwiftUI

/// "家里的金酒" — every brand of one ingredient at home, each with how much is left: 有, 快用完 or 没有; and a line to
/// add another. Changes wait for the ✓ and the × leaves them, so marking one 没有 can still be taken back.
/// Present it in a `NavigationStack`, which carries both.
public struct BrandStockScreen: View {
    public enum Stock: Int, CaseIterable, Sendable {
        case have, low, gone

        var name: String {
            switch self {
            case .have: L10n.tr("有")
            case .low: L10n.tr("快用完")
            case .gone: L10n.tr("没有")
            }
        }
    }

    public struct Brand: Identifiable, Hashable, Sendable {
        /// Empty for a bottle with no brand written down.
        public var name: String
        public var stock: Stock
        /// Brands differing only in case are one brand, as the cabinet stores them.
        public var id: String { name.lowercased() }

        public init(name: String, stock: Stock) {
            self.name = name
            self.stock = stock
        }
    }

    public struct Model: Sendable {
        public var ingredient: Ingredient
        public var brands: [Brand]
        public var products: [Product]

        public init(ingredient: Ingredient, brands: [Brand], products: [Product] = []) {
            self.ingredient = ingredient
            self.brands = brands
            self.products = products
        }
    }

    public struct Actions {
        /// The ✓: every brand as it now stands, the ones added here last.
        public var save: ([Brand]) -> Void
        /// The ×: leave without changing anything.
        public var close: () -> Void

        public init(save: @escaping ([Brand]) -> Void, close: @escaping () -> Void) {
            self.save = save
            self.close = close
        }
    }

    let model: Model
    let actions: Actions
    @State private var brands: [Brand]
    @State private var newBrand = ""
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: Model, actions: Actions) {
        self.model = model
        self.actions = actions
        _brands = State(initialValue: model.brands)
    }

    private var typed: String { newBrand.trimmingCharacters(in: .whitespacesAndNewlines) }

    public var body: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(L10n.tr("家里的{0}", model.ingredient.name), english: "Brands & stock") {
                    Text(verbatim: L10n.tr("标记为没有会从酒柜移除这瓶；同品类的其他品牌会保留。快用完仍计入今晚能调。"))
                }
                HandRule(seed: 91, color: theme.ink.opacity(0.7)).padding(.top, 20)
                ForEach($brands) { $brand in
                    BrandStockRow(brand: $brand)
                    HandRule(seed: InkRandom.hash(brand.id), color: theme.inkFaint)
                }
                MenuSectionHeader(L10n.tr("再加一个品牌"), english: "Another bottle").padding(.top, 34)
                UnderlineField(L10n.tr("品牌与产品名称"), text: $newBrand) {
                    RingIconButton(L10n.tr("再加一个品牌"), systemImage: "plus", action: add)
                        .disabled(typed.isEmpty)
                        .opacity(typed.isEmpty ? 0.4 : 1)
                }
                .padding(.top, 8)
                .onSubmit(add)
                ForEach(model.products) { product in
                    Button {
                        newBrand = product.canonicalBrand
                        add()
                    } label: {
                        HStack(spacing: 14) {
                            ProductBottleIllustration(model.ingredient, product: product)
                                .frame(width: 38, height: 64)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(product.brand).font(InkFont.item(17)).foregroundStyle(theme.ink)
                                OriginalName(product.brand, original: product.brandEn)
                                    .font(InkFont.english(15)).foregroundStyle(theme.inkSoft)
                            }
                            Spacer()
                            Image(systemName: "plus").foregroundStyle(theme.inkSoft)
                        }
                        .padding(.vertical, 8)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("再加一个品牌") + " " + product.brand)
                    .accessibilityIdentifier("brand-add-" + product.id)
                }
                .padding(.top, 12)
                Color.clear.frame(height: 40)
            }
            .padding(.horizontal, 22)
        }
        .background(PaperBackground())
        .sheetCloseButton(actions.close)
        .sheetConfirmButton { actions.save(brands) }
        // A swipe down must not drop changes silently: the × or the ✓ says which.
        .interactiveDismissDisabled(brands != model.brands)
        .sensoryFeedback(.selection, trigger: brands)
    }

    /// A brand already listed is marked 有 again rather than listed twice.
    private func add() {
        let name = typed
        guard !name.isEmpty else { return }
        withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) {
            if let index = brands.firstIndex(where: { $0.id == name.lowercased() }) {
                brands[index].stock = .have
            } else {
                brands.append(Brand(name: name, stock: .have))
            }
        }
        newBrand = ""
    }
}

/// A brand's name and its three circles, side by side; the circles drop under the name when they don't fit beside it.
struct BrandStockRow: View {
    @Binding var brand: BrandStockScreen.Brand
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let name = Text(brand.name.isEmpty ? L10n.tr("未记品牌") : brand.name)
            .font(InkFont.item(18))
            .foregroundStyle(brand.name.isEmpty ? theme.inkSoft : theme.ink)
            .fixedSize(horizontal: false, vertical: true)
        // Each word pads its circle by 14: pull the first or last back to the row's edge.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 8) {
                name
                Spacer(minLength: 8)
                choices.padding(.trailing, -14)
            }
            VStack(alignment: .leading, spacing: 2) {
                name
                choices.padding(.leading, -14)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(brand.name.isEmpty ? L10n.tr("未记品牌") : brand.name)
    }

    private var choices: some View {
        HStack(spacing: 0) {
            ForEach(BrandStockScreen.Stock.allCases, id: \.self) { stock in
                CircleChoice(stock.name, selected: brand.stock == stock) { brand.stock = stock }
            }
        }
        .fixedSize()
    }
}
