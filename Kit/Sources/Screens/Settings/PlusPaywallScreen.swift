import Catalog
import Engine
import Ink
import SwiftUI

/// A small extra page of the menu: one purchase, every way of painting, no countdown or invented discount.
public struct PlusPaywallScreen: View {
    public struct Model: Sendable {
        public var price: String?
        public var loading: Bool
        public var busy: Bool
        public var purchased: Bool
        public var unavailable: Bool
        public var message: String?
        public init(price: String? = nil, loading: Bool = false, busy: Bool = false,
                    purchased: Bool = false, unavailable: Bool = false, message: String? = nil) {
            self.price = price; self.loading = loading; self.busy = busy
            self.purchased = purchased; self.unavailable = unavailable; self.message = message
        }
    }
    public struct Actions {
        public var purchase: () -> Void
        public var restore: () -> Void
        public var retry: () -> Void
        public var done: () -> Void
        public init(purchase: @escaping () -> Void, restore: @escaping () -> Void, retry: @escaping () -> Void,
                    done: @escaping () -> Void = {}) {
            self.purchase = purchase; self.restore = restore; self.retry = retry; self.done = done
        }
    }
    /// The menu it was asked for from, in the style it is painted in. Without one, the page shows a menu of its own.
    let menu: DrinkMenu?
    let catalog: Catalog
    let model: Model
    let actions: Actions
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isStaticRender) private var isStatic
    /// The page above the checkout, and the words on it: the pictures take what is left.
    @State private var page: CGFloat = 0
    @State private var words: CGFloat = 0
    /// The painting taken off the wall to be looked at.
    @State private var held: DrinkMenu.PosterStyle?

    public init(model: Model, actions: Actions, menu: DrinkMenu? = nil, catalog: Catalog = .shared) {
        self.model = model
        self.actions = actions
        self.menu = menu
        self.catalog = catalog
    }

    public var body: some View {
        InkScroll {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("MENULET").tracking(3)
                    Text("PLUS").foregroundStyle(theme.accent)
                }
                .font(InkFont.caption(12))
                // A name reads the same way in every language.
                .environment(\.layoutDirection, .leftToRight)
                .padding(.top, 14)
                .accessibilityLabel("Menulet Plus")
                if !typeSize.isAccessibilitySize { pictures.padding(.top, 18) }
                VStack(spacing: 0) {
                    Text(verbatim: model.purchased ? L10n.tr("谢谢你，添上这一页。") : L10n.tr("再添几种画法"))
                        .font(InkFont.title(32))
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.center)
                        .padding(.top, 24)
                        .accessibilityAddTraits(.isHeader)
                    // In the largest type there is no room for pictures that could still be made out.
                    if typeSize.isAccessibilitySize {
                        Text(verbatim: names).font(InkFont.body(17)).foregroundStyle(theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.center)
                            .padding(.top, 10)
                    }
                    BalancedText(model.purchased ? L10n.tr("全部画法都能用了。") : L10n.tr("你的酒单，换一种画法就是另一张画。配方、酒架、请客一直免费。"),
                                 alignment: .center) { $0.font(InkFont.body(16)).foregroundStyle(theme.inkSoft).lineSpacing(4) }
                        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.center)
                        .frame(maxWidth: 360)
                        .padding(.top, 10).padding(.bottom, 22)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if abs($0 - words) >= 1 { words = $0 } }
                if isStatic { checkout }
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { page = $0 }
        .accessibilityHidden(held != nil)
        .overlayPreferenceValue(PlusPlaces.self) { places in
            if held != nil { PlusLeaves(menu: shown, catalog: catalog, styles: PlusPaintings.hung(shown), places: places, shown: $held) }
        }
        // Pulled down, the painting goes back, not the page.
        .interactiveDismissDisabled(held != nil)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isStatic { checkout.padding(.horizontal, 24).background(PaperBackground()) }
        }
        .background(PaperBackground())
    }

    /// Every painting there is to add, each one this very menu.
    private var pictures: some View {
        // A low sheet, as on iPad, still shows every word under them.
        let room = page > 0 && words > 0 ? page - words - 54 : 270
        return PlusPaintings(menu: shown, catalog: catalog, room: max(190, room), held: $held)
    }

    private var names: String { PlusAccess.paintings.map(\.name).joined(separator: L10n.listSeparator) }

    private var shown: DrinkMenu {
        if let menu, !menu.drinks.isEmpty { return menu }
        var sample = DrinkMenu(title: L10n.tr("今晚"))
        for id in ["negroni", "mojito", "espresso_martini", "tequila_sunrise", "blue_lagoon"] {
            if let recipe = catalog.recipe(id) { sample.add(recipe, catalog: catalog) }
        }
        return sample
    }

    private var checkout: some View {
        VStack(spacing: 4) {
            HandRule(seed: 819, color: theme.inkFaint).padding(.bottom, 12)
            if let message = model.message {
                Text(message).font(InkFont.body(14)).foregroundStyle(theme.ink)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8).accessibilityIdentifier("plus.message")
            }
            if model.purchased {
                Button(L10n.tr("已买断"), action: actions.done).buttonStyle(.inkSecondary).accessibilityIdentifier("plus.owned")
            } else if model.unavailable {
                Text(L10n.tr("暂时不可用"))
                    .font(InkFont.body(14)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center)
                Button(L10n.tr("重试"), action: actions.retry).buttonStyle(.inkSecondary).disabled(model.loading || model.busy)
                    .accessibilityIdentifier("plus.retry")
            } else {
                Button(action: actions.purchase) {
                    HStack(spacing: 10) {
                        if model.busy || model.loading { ProgressView().tint(theme.paper) }
                        Text(model.busy ? L10n.tr("正在处理…") : model.price.map { L10n.tr("一次买断 · {0}", $0) } ?? L10n.tr("正在读取价格…"))
                            .fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity)
                }
                .buttonStyle(.ink)
                .disabled(model.price == nil || model.busy || model.loading)
                .accessibilityIdentifier("plus.purchase")
            }
            Text(L10n.tr("一次付款，不用订阅。"))
                .font(InkFont.caption(13)).foregroundStyle(theme.inkSoft).padding(.top, 5)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { restoreButton; legalLinks }.fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 0) { restoreButton; legalLinks }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var restoreButton: some View {
        Button(L10n.tr("恢复购买"), action: actions.restore)
            .buttonStyle(.inkQuiet).disabled(model.busy).accessibilityIdentifier("plus.restore")
    }

    private var legalLinks: some View {
        HStack(spacing: 6) {
            websiteLink(L10n.tr("隐私政策"), path: "privacy")
            Text(" · ").accessibilityHidden(true)
            websiteLink(L10n.tr("用户条款"), path: "terms")
        }
        .font(InkFont.caption(12)).foregroundStyle(theme.inkSoft)
    }

    @ViewBuilder private func websiteLink(_ title: String, path: String) -> some View {
        if isStatic { Text(title).frame(minHeight: 44) }
        else {
            Link(title, destination: URL(string: "https://menulet.app/" + path + (L10n.isChinese ? "?lang=zh-Hans" : ""))!)
                .frame(minHeight: 44)
        }
    }
}

/// The paintings Plus adds, hung close together, all of them from the start: a page finished earlier is simply there, and one still
/// to be painted shows its glasses until it is dry. The one it was asked for hangs in the middle, and they are painted outwards from it.
struct PlusPaintings: View {
    let menu: DrinkMenu
    let catalog: Catalog
    let room: CGFloat
    @Binding var held: DrinkMenu.PosterStyle?
    @State private var width: CGFloat = 0
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.isStaticRender) private var isStatic

    private static let gap: CGFloat = 9

    /// The one it was asked for first.
    static func styles(_ menu: DrinkMenu) -> [DrinkMenu.PosterStyle] {
        let asked = menu.selectedPosterStyle
        return PlusAccess.paintings.filter { $0 == asked } + PlusAccess.paintings.filter { $0 != asked }
    }

    /// The same, row by row, as one reads the wall.
    static func hung(_ menu: DrinkMenu) -> [DrinkMenu.PosterStyle] {
        let styles = styles(menu)
        return rows(of: styles.count).flatMap { $0.map { styles[$0] } }
    }

    var body: some View {
        let rows = Self.rows(of: PlusAccess.paintings.count), styles = isStatic ? printed : Self.styles(menu)
        // Pages are about three quarters as wide as they are high.
        let widest = CGFloat(rows.map(\.count).max() ?? 1), across = max(width, 280)
        let height = min((room - Self.gap * CGFloat(rows.count - 1)) / CGFloat(rows.count), (across - Self.gap * (widest - 1)) / widest / 0.75, 132)
        VStack(spacing: Self.gap) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: Self.gap) {
                    ForEach(rows[row], id: \.self) { place in
                        if place < styles.count {
                            let style = styles[place]
                            Button { if held == nil { held = style } } label: {
                                MenuPicture(menu: painted(style), catalog: catalog, small: true).frame(height: height)
                                    .environment(\.paintsPlace, place)
                            }
                            .buttonStyle(.plain)
                            .anchorPreference(key: PlusPlaces.self, value: .bounds) { [style: $0] }
                            .opacity(held == style ? 0 : 1)
                            .accessibilityLabel(style.name)
                            .accessibilityIdentifier("plus.painting.\(style.rawValue)")
                        }
                    }
                }
                .frame(maxWidth: .infinity).frame(height: height)
            }
        }
        .overlay {
            if isStatic, styles.isEmpty { Text(verbatim: names).font(InkFont.body(17)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plus.paintings")
    }

    private var names: String { PlusAccess.paintings.map(\.name).joined(separator: L10n.listSeparator) }

    /// Places in rows, numbered from the middle of the wall outwards.
    nonisolated static func rows(of count: Int) -> [[Int]] {
        let short = count / 3, sizes = count % 3 == 1 ? [short, short + 1, short] : count % 3 == 2 ? [short + 1, short, short + 1] : [short, short, short]
        var spots: [(row: Int, column: Int, away: Double)] = []
        for (row, size) in sizes.enumerated() {
            for column in 0..<size { spots.append((row, column, hypot(Double(column) - Double(size - 1) / 2, Double(row - 1) * 1.3))) }
        }
        let order = spots.indices.sorted { (spots[$0].away, $0) < (spots[$1].away, $1) }
        var rows = sizes.map { [Int](repeating: 0, count: $0) }
        for (number, spot) in order.enumerated() { rows[spots[spot].row][spots[spot].column] = number }
        return rows
    }

    /// A proof has no time to wait in: what does not come out whole at once is left out of it.
    private var printed: [DrinkMenu.PosterStyle] {
        Self.styles(menu).filter { style in
            guard let order = order(of: painted(style)) else { return false }
            return MenuPigments.print(order).whole && MenuPigments.ready(order) != nil
        }
    }

    /// What the page's first sheet is known by once it has been painted.
    private func order(of menu: DrinkMenu) -> MenuPigments.Order? {
        guard let drinks = menu.artworkPages(in: catalog).first, !drinks.isEmpty else { return nil }
        let style = menu.selectedPosterStyle, entries = drinks.prefix(style.capacity).map { MenuEntry($0, in: menu, catalog: catalog) }
        let sheets = (drinks.count + style.capacity - 1) / style.capacity
        return MenuCompositionScene(entries: entries, style: style, paper: menu.selectedPaper, credit: style.isPicture ? MenuCredit(menu) : nil)
            .order(mirrored: direction == .rightToLeft, press: MenuPress.cover.joining(sheets))
    }

    private func painted(_ style: DrinkMenu.PosterStyle) -> DrinkMenu {
        var menu = menu
        menu.selectedPosterStyle = style
        return menu
    }
}

extension EnvironmentValues {
    /// Whether every way of painting is already this reader's. Previews and pictures say nothing about it.
    @Entry public var ownsPlus = true
}

/// A painting's name, with a small word beside the ones that are part of Plus until they are bought.
struct PlusName: View {
    let style: DrinkMenu.PosterStyle
    let chosen: Bool
    let size: CGFloat
    @Environment(\.ownsPlus) private var owns
    @Environment(\.inkTheme) private var theme

    init(_ style: DrinkMenu.PosterStyle, chosen: Bool, size: CGFloat = 17) {
        self.style = style
        self.chosen = chosen
        self.size = size
    }

    var body: some View {
        let font = size < 15 ? InkFont.caption(size) : InkFont.body(size)
        if !owns, PlusAccess.needsPlus(style) {
            Text("\(Text(verbatim: style.name).font(font).foregroundStyle(chosen ? theme.ink : theme.inkSoft)) \(Text(verbatim: "Plus").font(InkFont.caption(max(10, size * 0.64))).foregroundStyle(theme.accent))").font(font)
        } else {
            Text(verbatim: style.name).font(font).foregroundStyle(chosen ? theme.ink : theme.inkSoft)
        }
    }
}
