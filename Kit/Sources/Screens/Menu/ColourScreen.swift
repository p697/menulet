import Catalog
import Engine
import Ink
import SwiftUI

/// Every drink as a drop of its own colour, on one sheet. Slide a finger over it to read the names, tap one and its colour
/// runs until it is the page. It stands in for the list and its filters, and keeps the way to everything else at its foot.
public struct ColourScreen: View {
    public struct Actions {
        public var find: () -> Void = {}
        public var tonight: () -> Void = {}
        public var alcoholFree: (() -> Void)?
        public var counter: () -> Void = {}
        public var journal: () -> Void = {}
        public var menus: () -> Void = {}
        public var cabinet: () -> Void = {}
        public var settings: () -> Void = {}
        /// The drink stands on the first page now.
        public var picked: () -> Void = {}
        /// A drink of the reader's own has no print to stand there.
        public var open: (Recipe) -> Void = { _ in }
        public var close: (() -> Void)?
        public init() {}
    }

    private let model: MenuScreen.Model
    private let had: Set<String>
    private let actions: Actions
    @State private var order = Order()
    @State private var touch = ColourCard.Touch()
    @State private var lift = 0.0
    @State private var mine = false
    @State private var bloom = 0.0
    @State private var began: Date?
    @State private var leaving = false
    @State private var standing: String?
    private let stage = PaintStage.shared
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isOpenSpread) private var isOpenSpread
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `had` holds the cocktails in the journal.
    public init(model: MenuScreen.Model, had: Set<String>, actions: Actions) {
        self.model = model
        self.had = had
        self.actions = actions
    }

    public var body: some View {
        Group {
            if typeSize.isAccessibilitySize { list } else { card }
        }
        .foregroundStyle(theme.ink)
        .background(PaperBackground())
        .onAppear { leaving = false; bloom = 0 }
    }

    // MARK: The card

    private var card: some View {
        PaintPage { page in
            let count = model.drinks.count + 1
            // Standing half open, the card lies flat under the hand and the drink it points at stands above the fold.
            let top = page.bend.map { $0.upperBound + 12 } ?? Self.head
            let area = CGRect(x: 14, y: top, width: max(1, page.size.width - 28), height: max(1, page.size.height - top - Self.foot))
            let grid = ColourGrid(count: count, in: area)
            let drops = order.drops(model.drinks, had: had, columns: grid.columns)
            let chosen = touch.chosen.flatMap { drops.indices.contains($0) ? model.recipe(drops[$0].id) : nil }
            VStack(alignment: .leading, spacing: 0) {
                heading(chosen, blank: touch.chosen == drops.count - 1).frame(height: Self.head - 8, alignment: .topLeading)
                Spacer(minLength: 0)
                foot.frame(height: Self.foot - 6, alignment: .bottomLeading)
            }
            .padding(.horizontal, 19)
            .background(alignment: .top) {
                if let bend = page.bend { upright(chosen).frame(height: max(1, bend.lowerBound - Self.head - 12)).padding(.top, Self.head) }
            }
            .opacity(leaving ? 0 : 1)
            .background {
                Color.clear.contentShape(.rect)
                    .gesture(slide(grid, drops: drops))
                    .accessibilityHidden(true)
            }
            .background {
                GeometryReader { sheet in
                    let corner = sheet.frame(in: .global).origin
                    let shift = CGPoint(x: page.origin.x - corner.x, y: page.origin.y - corner.y)
                    ColourCard(drops, grid: grid.moved(by: shift), touch: touch.moved(by: shift), lift: lift, mine: mine ? 1 : 0, bloom: bloom)
                        .mask { LinearGradient(colors: [isOpenSpread ? .clear : .black, .black], startPoint: direction == .rightToLeft ? .leading : .trailing,
                                               endPoint: UnitPoint(x: direction == .rightToLeft ? 0.06 : 0.94, y: 0.5)) }
                }
                .environment(\.layoutDirection, .leftToRight)
                .ignoresSafeArea()
            }
            .overlay {
                Image(systemName: "plus").font(.system(size: max(7, grid.cell * 0.34), weight: .light)).foregroundStyle(theme.inkSoft)
                    .position(grid.center(of: drops.count - 1))
                    .environment(\.layoutDirection, .leftToRight)
                    .opacity(leaving || lift > 0.1 ? 0 : 1)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            .overlay { bands(in: area) }
            .sensoryFeedback(.selection, trigger: touch.chosen) { _, new in new != nil }
            // Swiped to another on the facing page, the card goes along to its colour.
            .onChange(of: (stage.heading ?? stage.drink)?.id) { _, id in
                guard isOpenSpread, began == nil, touch.chosen != nil, let index = drops.firstIndex(where: { $0.id == id }), index != touch.chosen else { return }
                withAnimation(spring) { touch.chosen = index; touch.point = grid.center(of: index) }
            }
        }
    }

    private static let head: CGFloat = 104, foot: CGFloat = 118

    private func slide(_ grid: ColourGrid, drops: [ColourDrop]) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !leaving else { return }
                if began == nil {
                    // A tap on the swollen part of the sheet means the drop drawn there.
                    guard let first = grid.index(at: touch.flat(value.startLocation, lift: lift, cell: grid.cell), count: drops.count) else { return }
                    began = .now
                    touch.chosen = first
                    touch.point = lift > 0.1 ? grid.center(of: first) : value.location
                    withAnimation(spring) { lift = 1 }
                }
                guard hypot(value.translation.width, value.translation.height) > 6 else { return }
                touch.point = value.location
                if let index = grid.index(at: value.location, count: drops.count), index != touch.chosen { touch.chosen = index }
            }
            .onEnded { value in
                defer { began = nil }
                guard let began, !leaving else { return }
                if Date.now.timeIntervalSince(began) < 0.3, hypot(value.translation.width, value.translation.height) < 8 {
                    choose(drops)
                } else if let index = touch.chosen {
                    // Let go, and the sheet settles around the last one, waiting to be tapped.
                    withAnimation(spring) { touch.point = grid.center(of: index); lift = 0.6 }
                }
            }
    }

    private var spring: Animation? { reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.86) }

    private func choose(_ drops: [ColourDrop]) {
        guard let index = touch.chosen, drops.indices.contains(index) else { return }
        guard let recipe = model.recipe(drops[index].id) else { calm(); actions.counter(); return }
        guard let drink = PaintDrink.of(recipe, catalog: model.catalog) else { calm(); actions.open(recipe); return }
        DrinkDeck.shared.follow(drops.compactMap { model.recipe($0.id) }.filter { PaintDrink.of($0, catalog: model.catalog) != nil })
        if isOpenSpread {
            // The facing page already holds a glass; this one takes its place.
            if stage.drink == nil { stage.show(drink, entrance: .wet) } else { stage.turn(to: drink, direction: 1) }
            withAnimation(spring) { lift = 0.6 }
            return
        }
        guard !reduceMotion else { stage.show(drink, entrance: .painted); actions.picked(); return }
        stage.warm([drink.id])
        withAnimation(.easeOut(duration: 0.16)) { leaving = true }
        withAnimation(.easeIn(duration: 0.42)) { bloom = 1 } completion: {
            DrinkDeck.shared.isArriving = true
            stage.show(drink, entrance: .flooded)
            actions.picked()
            calm()
        }
    }

    private func calm() {
        touch.chosen = nil
        lift = 0
    }

    /// The drink under the finger, else the one in the glass. It waits for the finger to linger.
    private func upright(_ chosen: Recipe?) -> some View {
        let id = chosen.flatMap(FolioPlate.original) ?? stage.drink?.id
        return ZStack {
            if let standing { FolioPlate(standing).id(standing).transition(.opacity) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id: id) {
            if standing != nil { try? await Task.sleep(for: .milliseconds(110)) }
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { standing = id }
        }
    }

    // MARK: Words

    @ViewBuilder private func heading(_ recipe: Recipe?, blank: Bool) -> some View {
        let echo = recipe.map { !$0.nameEn.isEmpty && L10n.showsEnglishEcho($0.nameEn, title: $0.name) } ?? false
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Group {
                    if let recipe {
                        Text(verbatim: echo ? recipe.nameEn : recipe.name)
                            .font(echo || InkFont.isLatin ? .custom(InkFont.serif, size: 44, relativeTo: .largeTitle) : InkFont.display(34))
                    } else if blank {
                        Text(verbatim: CoastOrder.tr("随心调")).font(InkFont.isLatin ? .custom(InkFont.serif, size: 44, relativeTo: .largeTitle) : InkFont.display(34))
                    } else {
                        Text(verbatim: "Colours").font(.custom(InkFont.serif, size: 44, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
                    }
                }
                .tracking(-0.6).lineLimit(1).minimumScaleFactor(0.5)
                Group {
                    if let recipe {
                        Text(verbatim: echo ? recipe.name : recipe.studioCaption)
                    } else if blank {
                        Text(verbatim: " ")
                    } else if mine, had.isEmpty {
                        Text(L10n.tr("喝过一杯，就上一格色"))
                    } else {
                        Text(verbatim: L10n.tr("色谱") + " · " + (mine ? "\(model.drinks.count { had.contains($0.recipe.cocktailID) }) / " : "") + String(model.drinks.count))
                            .monospacedDigit()
                    }
                }
                .font(InkFont.body(16)).foregroundStyle(theme.inkSoft).lineLimit(1)
            }
            .transaction { $0.animation = nil }
            .allowsHitTesting(false)
            Spacer(minLength: 0)
            if let close = actions.close, !isOpenSpread {
                InkCloseButton(action: close).padding(.trailing, -10).accessibilityIdentifier("colours.close")
            }
        }
        .padding(.top, 4)
    }

    private var foot: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 26) {
                choice(L10n.tr("全部"), id: "colours.all", chosen: !mine) { mine = false }
                choice(L10n.tr("我喝过的"), id: "colours.mine", chosen: mine) { mine = true }
            }
            InkScroll(.horizontal) { HStack(spacing: 24) { doors } }
                .padding(.horizontal, -19).contentMargins(.horizontal, 19, for: .scrollContent)
        }
        .padding(.bottom, 6)
    }

    private func choice(_ title: String, id: String, chosen: Bool, pick: @escaping () -> Void) -> some View {
        Button { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.9)) { pick() }; withAnimation(spring) { calm() } } label: {
            Text(verbatim: title).font(InkFont.item(18)).fixedSize()
                .foregroundStyle(chosen ? theme.ink : theme.inkSoft)
                .padding(.bottom, 3)
                .overlay(alignment: .bottom) { theme.accent.frame(height: 1.5).opacity(chosen ? 1 : 0) }
                .frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : []).accessibilityIdentifier(id)
    }

    /// Looking for one on the whole card; what the reader keeps on their own.
    @ViewBuilder private var doors: some View {
        if mine {
            door("我的收藏", "journal", actions.journal)
            door("酒单", "drinkMenus", actions.menus)
            door("酒柜", "cabinet", actions.cabinet)
            door("设置", "settings", actions.settings)
        } else {
            door("找酒", "search", actions.find)
            door("今晚能调", "tonight", actions.tonight)
            if let alcoholFree = actions.alcoholFree { door("无酒精", "alcohol-free", alcoholFree) }
            door("调酒台", "counter", actions.counter)
        }
    }

    private func door(_ title: String, _ id: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Text(L10n.tr(title)).font(InkFont.body(16)).fixedSize().frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink.opacity(0.82))
        .accessibilityIdentifier("colours." + id)
    }

    // MARK: Without the card

    /// Drinks by the colour they are called, for VoiceOver and for the largest type.
    private var groups: [(color: SearchColor, drinks: [DrinkSummary])] {
        let shown = mine ? model.drinks.filter { had.contains($0.recipe.cocktailID) } : model.drinks
        let sorted = Dictionary(grouping: shown) { SearchColor.of($0.recipe.look.colors.last ?? "#EEE9D7") }
        return SearchColor.allCases.compactMap { color in sorted[color].map { (color, $0) } }
    }

    /// One stop for each colour; a swipe up or down goes through its drinks.
    private func bands(in area: CGRect) -> some View {
        Color.clear.accessibilityElement(children: .contain).accessibilityChildren {
            VStack(spacing: 0) {
                ForEach(groups, id: \.color) { group in
                    ColourBand(title: group.color.name, drinks: group.drinks) { choose(only: $0) }
                }
            }
        }
        .frame(width: area.width, height: area.height)
        .position(x: area.midX, y: area.midY)
        .allowsHitTesting(false)
    }

    private func choose(only recipe: Recipe) {
        guard let drink = PaintDrink.of(recipe, catalog: model.catalog) else { actions.open(recipe); return }
        DrinkDeck.shared.follow(model.drinks.map(\.recipe).filter { PaintDrink.of($0, catalog: model.catalog) != nil })
        if isOpenSpread, stage.drink != nil { stage.turn(to: drink, direction: 1) } else { stage.show(drink, entrance: .painted) }
        actions.picked()
    }

    private var list: some View {
        InkScroll {
            LazyVStack(alignment: .leading, spacing: 0) {
                heading(nil, blank: false)
                foot.padding(.vertical, 8)
                ForEach(groups, id: \.color) { group in
                    Text(verbatim: group.color.name).font(InkFont.item()).foregroundStyle(theme.inkSoft)
                        .padding(.top, 22).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
                    ForEach(group.drinks) { drink in
                        Button { choose(only: drink.recipe) } label: {
                            HStack(spacing: 16) {
                                let colors = drink.recipe.look.colors.map { RGB(hex: $0).color }
                                Circle().fill(LinearGradient(colors: colors.reversed(), startPoint: .top, endPoint: .bottom)).frame(width: 34, height: 34)
                                    .overlay { Circle().stroke(theme.inkFaint, lineWidth: 0.6) }
                                Text(verbatim: drink.recipe.name).font(InkFont.body(19)).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: 60).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("colours.recipe." + drink.id)
                        Divider()
                    }
                }
            }
            .padding(.horizontal, 19).padding(.bottom, 40)
        }
    }

    /// The card's order, worked out again only when the drinks or its columns change.
    @MainActor private final class Order {
        private var ids: [String] = [], had: Set<String> = [], columns = 0, drops: [ColourDrop] = []

        func drops(_ drinks: [DrinkSummary], had: Set<String>, columns: Int) -> [ColourDrop] {
            let ids = drinks.map(\.id)
            if ids != self.ids || had != self.had || columns != self.columns {
                (self.ids, self.had, self.columns) = (ids, had, columns)
                drops = ColourDrop.arranged(drinks.map {
                    ColourDrop(id: $0.id, colors: $0.recipe.look.colors.map(RGB.init(hex:)), had: had.contains($0.recipe.cocktailID))
                }, columns: columns) + [.blank]
            }
            return drops
        }
    }
}

private struct ColourBand: View {
    let title: String
    let drinks: [DrinkSummary]
    let pick: (Recipe) -> Void
    @State private var index = 0

    var body: some View {
        let drink = drinks[min(index, drinks.count - 1)]
        Rectangle()
            .accessibilityElement()
            .accessibilityLabel(title + L10n.listSeparator + String(drinks.count))
            .accessibilityValue(drink.recipe.name)
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { index = (min(index, drinks.count - 1) + ($0 == .increment ? 1 : drinks.count - 1)) % drinks.count }
            .accessibilityAction { pick(drink.recipe) }
    }
}
