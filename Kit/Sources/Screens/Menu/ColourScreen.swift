import Catalog
import Engine
import Ink
import SwiftUI

/// Every drink as a drop of its own colour, on one sheet. Slide a finger over it to read the names, tap one and its colour
/// runs until it is the page. The same sheet can be read in several lights without losing a drop’s place.
public struct ColourScreen: View {
    public struct Actions {
        public var find: () -> Void = {}
        public var tonight: () -> Void = {}
        public var alcoholFree: (() -> Void)?
        public var counter: () -> Void = {}
        public var journal: () -> Void = {}
        public var replaceDetail: ((Recipe) -> Void)?
        public var compose: () -> Void = {}
        public var printSelection: ([Recipe], Bool) -> Bool = { _, _ in false }
        public var full: () -> Void = {}
        public var toggle: (Ingredient) -> Void = { _ in }
        public var cabinet: () -> Void = {}
        public var settings: () -> Void = {}
        /// The drink stands on the first page now.
        public var picked: () -> Void = {}
        /// A drink of the reader's own has no print to stand there.
        public var open: (Recipe) -> Void = { _ in }
        public init() {}
    }

    private let model: MenuScreen.Model
    private let actions: Actions
    @State private var order = Order()
    @State private var touch = ColourCard.Touch()
    @State private var lift = 0.0
    private let supply: ColourPantry
    private let matches: [ColourLight: Set<String>]
    @SceneStorage("studio.colourLight") private var light = ColourLight.all
    @State private var mixing = false
    @State private var preview: String?
    @State private var filtering = false
    @State private var more = false
    @State private var picking = false
    @State private var pickedIDs: [String] = []
    private var included: Set<String>? { matches[light] }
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
    public init(model: MenuScreen.Model, had: Set<String>, supply: ColourPantry = .init(), actions: Actions) {
        self.model = model
        self.supply = supply
        let listed = model.swatches
        matches = [.ready: Set(listed.filter { supply.ready[$0.swatchID] != nil }.map(\.id)),
                   .mine: Set(listed.filter { had.contains($0.swatchID) }.map(\.id)),
                   .liked: Set(listed.filter { supply.liked[$0.swatchID] != nil }.map(\.id)),
                   .creations: model.personal]
        self.actions = actions
    }

    public var body: some View {
        Group {
            if typeSize.isAccessibilitySize { list } else { card }
        }
        .foregroundStyle(theme.ink)
        .background(PaperBackground())
        .onAppear {
            leaving = false
            bloom = 0
            if light == .creations && model.personal.isEmpty { light = .all }
        }
        .onDisappear { began = nil; calm() }
        .onChange(of: included) { _, visible in
            calm()
            pickedIDs.removeAll { visible?.contains($0) == false || model.catalog.recipe($0) == nil }
        }
    }

    // MARK: The card

    private var card: some View {
        PaintPage { page in
            let count = model.swatches.count
            // Standing half open, the card lies flat under the hand and the drink it points at stands above the fold.
            let empty = included?.isEmpty == true && (light == .mine || light == .liked)
            let top = page.bend.map { $0.upperBound + 12 } ?? (Self.head + (empty ? 52 : 0))
            let bottom: CGFloat = mixing ? min(202, max(0, page.size.height - top - 90)) : 10
            let area = CGRect(x: 14, y: top, width: max(1, page.size.width - 28), height: max(1, page.size.height - top - bottom))
            let grid = ColourGrid(count: count, in: area)
            let drops = order.drops(model, had: included ?? [], columns: grid.columns)
            let chosen = touch.chosen.flatMap { drops.indices.contains($0) ? selectedRecipe(drops[$0]) : nil }
            let focus = previewPoint(in: area)
            VStack(alignment: .leading, spacing: 0) {
                heading(chosen).padding(.horizontal, 19).frame(height: Self.head, alignment: .topLeading)
                if included?.isEmpty == true && (light == .mine || light == .liked) {
                    Text(light == .mine ? L10n.tr("喝过一杯，就上一格色") : L10n.tr("收藏过的酒都在这儿，想喝了随时来翻。"))
                        .font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                        .padding(.horizontal, 19)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .background(PaperBackground())
                }
                Spacer(minLength: 0)
                if mixing {
                    if bottom < 190 {
                        InkScroll { box }.frame(height: bottom)
                    } else {
                        box.frame(height: bottom, alignment: .bottom)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                    ColourCard(drops, grid: grid.moved(by: shift), touch: touch.moved(by: shift), lift: lift, mine: included == nil ? 0 : 1, bloom: bloom,
                               clearing: page.bend == nil && preview != nil ? focus.offsetBy(dx: shift.x, dy: shift.y) : nil)
                        .mask { LinearGradient(colors: [isOpenSpread ? .clear : .black, .black], startPoint: direction == .rightToLeft ? .leading : .trailing,
                                               endPoint: UnitPoint(x: direction == .rightToLeft ? 0.06 : 0.94, y: 0.5)) }
                }
                .environment(\.layoutDirection, .leftToRight)
                .ignoresSafeArea()
            }
            .overlay {
                if let preview, let chosen, preview == chosen.id, page.bend == nil, !leaving {
                    DrinkIllustration(chosen)
                        .frame(width: focus.width, height: focus.height)
                        .position(x: focus.midX, y: focus.midY)
                        .id(preview).transition(.opacity)
                        .environment(\.layoutDirection, .leftToRight)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .task(id: chosen?.id) {
                guard page.bend == nil, let id = chosen?.id else { preview = nil; return }
                // Avoid decoding every print as the finger sweeps past.
                try? await Task.sleep(for: .milliseconds(preview == nil ? 125 : 65))
                guard !Task.isCancelled, !leaving else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { preview = id }
            }
            .onChange(of: grid) { _, _ in calm() }
            .overlay {
                if picking && touch.chosen == nil {
                    ForEach(pickedIDs, id: \.self) { id in
                        if let i = drops.firstIndex(where: { $0.id == id }), let pos = pickedIDs.firstIndex(of: id) {
                            Text(verbatim: String(pos + 1)).font(InkFont.item(13)).lineLimit(1).minimumScaleFactor(0.55)
                                .frame(width: grid.cell * 0.82, height: grid.cell * 0.82)
                                .background { Circle().fill(theme.paper).stroke(theme.ink, lineWidth: 1.2) }
                                .position(grid.center(of: i)).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                }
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

    private static let head: CGFloat = 64

    private func previewPoint(in area: CGRect) -> CGRect {
        let side = min(220, area.width * 0.54, area.height * 0.52)
        let x = min(area.maxX - side / 2, max(area.minX + side / 2, touch.point.x))
        let above = touch.point.y - area.minY > side + 32
        let y = touch.point.y + (above ? -1 : 1) * (side / 2 + 32)
        return CGRect(x: x - side / 2, y: min(area.maxY - side, max(area.minY, y - side / 2)), width: side, height: side)
    }

    private func selectedRecipe(_ drop: ColourDrop) -> Recipe? {
        guard let r = model.catalog.recipe(drop.id) ?? model.recipe(drop.id) else { return nil }
        return included?.contains(r.id) == false ? nil : preferred(r)
    }

    private func preferred(_ recipe: Recipe) -> Recipe {
        if light == .ready { return supply.ready[recipe.swatchID] ?? recipe }
        if light == .liked { return supply.liked[recipe.swatchID] ?? recipe }
        return recipe
    }

    private func nearest(_ point: CGPoint, grid: ColourGrid, drops: [ColourDrop]) -> Int? {
        guard let index = grid.index(at: point, count: drops.count) else { return nil }
        if included == nil || drops[index].had { return index }
        var best: Int?, distance = grid.cell * 1.35
        for offset in -1...1 {
            for dx in -1...1 {
                let i = index + offset * grid.columns + dx
                guard drops.indices.contains(i), drops[i].had else { continue }
                let center = grid.center(of: i), d = hypot(center.x - point.x, center.y - point.y)
                if d < distance { best = i; distance = d }
            }
        }
        return best
    }

    private func slide(_ grid: ColourGrid, drops: [ColourDrop]) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !leaving else { return }
                if began == nil {
                    guard value.startLocation.y >= grid.origin.y - 5 else { return }
                    guard let first = nearest(value.startLocation, grid: grid, drops: drops) else { return }
                    began = .now
                    touch.chosen = first
                    touch.point = lift > 0.1 ? grid.center(of: first) : value.location
                    withAnimation(spring) { lift = 1 }
                }
                guard hypot(value.translation.width, value.translation.height) > 6 else { return }
                touch.point = value.location
                touch.chosen = nearest(value.location, grid: grid, drops: drops)
            }
            .onEnded { value in
                defer { began = nil }
                guard began != nil, !leaving else { return }
                let area = CGRect(origin: grid.origin, size: CGSize(width: CGFloat(grid.columns) * grid.cell,
                                                                     height: CGFloat(grid.rows) * grid.cell))
                guard area.insetBy(dx: -6, dy: -6).contains(value.location), touch.chosen != nil else { calm(); return }
                choose(drops)
            }
    }

    private var spring: Animation? { reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.86) }

    private func choose(_ drops: [ColourDrop]) {
        guard let index = touch.chosen, drops.indices.contains(index) else { return }
        guard let recipe = selectedRecipe(drops[index]) else { calm(); return }
        if picking { calm(); mark(drops[index].id); return }
        if let replace = actions.replaceDetail { calm(); replace(recipe); return }
        guard let drink = PaintDrink.of(recipe, catalog: model.catalog) else { calm(); actions.open(recipe); return }
        DrinkDeck.shared.follow(drops.compactMap { selectedRecipe($0) }.filter { FolioPlate.original(for: $0) != nil })
        if isOpenSpread {
            // The facing page already holds a glass; this one takes its place.
            if stage.drink == nil { stage.show(drink, entrance: .wet) } else { stage.turn(to: drink, direction: 1) }
            withAnimation(spring) { calm() }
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
        preview = nil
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

    private var box: some View {
        ColourBox(ingredients: model.pans, supply: supply, suggested: supply.next.flatMap { model.catalog[$0.ingredient] },
                  tap: actions.toggle, close: { withAnimation(spring) { mixing = false } })
    }

    private func mark(_ id: String) {
        if let index = pickedIDs.firstIndex(of: id) { pickedIDs.remove(at: index) }
        else if pickedIDs.count < 100 { pickedIDs.append(id) }
        else { actions.full() }
    }

    private func makePrint() {
        let drinks = pickedIDs.compactMap { model.catalog.recipe($0) }.map(preferred)
        guard !drinks.isEmpty, actions.printSelection(drinks, light == .ready) else { return }
        picking = false
        pickedIDs = []
    }

    private func heading(_ recipe: Recipe?) -> some View {
        HStack(spacing: 4) {
            if let recipe {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Text(verbatim: recipe.name).font(InkFont.display(27))
                    if !recipe.nameEn.isEmpty, L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name) {
                        Text(verbatim: recipe.nameEn).font(.custom(InkFont.serif, size: 20)).foregroundStyle(theme.inkSoft)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.6).allowsHitTesting(false)
                Spacer(minLength: 0)
            } else if picking {
                InkCloseButton { picking = false; pickedIDs = [] }
                    .frame(width: 44, height: 44).accessibilityIdentifier("colours.cancel-print")
                Spacer(minLength: 0)
                Button(action: makePrint) {
                    Text(L10n.tr("制作酒单（{0}）", pickedIDs.count)).font(InkFont.item(18)).lineLimit(1).minimumScaleFactor(0.65)
                        .frame(minHeight: 44).contentShape(.rect)
                }
                .disabled(pickedIDs.isEmpty).accessibilityIdentifier("colours.print-selection")
            } else {
                Button { filtering = true } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(verbatim: light.title).font(InkFont.display(26))
                        Text(verbatim: String(included?.count ?? model.swatches.count)).font(InkFont.body(17)).foregroundStyle(theme.inkSoft)
                        Image(systemName: "chevron.down").font(.system(size: 12, weight: .medium)).foregroundStyle(theme.inkSoft)
                    }
                    .lineLimit(1).minimumScaleFactor(0.55).frame(minHeight: 44).contentShape(.rect)
                }
                .accessibilityIdentifier("colours.all")
                .paperMenu(L10n.tr("色谱"), isPresented: $filtering) { options }
                Spacer(minLength: 0)
                if !mixing, included?.isEmpty != true {
                    Button { picking = true } label: {
                        Image(systemName: "menucard").frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .accessibilityLabel(L10n.tr("制作酒单")).accessibilityIdentifier("colours.pick")
                }
                if light == .ready, !mixing {
                    Button { withAnimation(spring) { mixing = true } } label: {
                        Image(systemName: "paintpalette").frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .accessibilityLabel(L10n.tr("选择材料")).accessibilityIdentifier("colours.pans")
                }
                Button(action: actions.find) { Image(systemName: "magnifyingglass").frame(width: 44, height: 44).contentShape(.rect) }
                    .accessibilityLabel(L10n.tr("找酒")).accessibilityIdentifier("colours.search")
                Button { more = true } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(.rect) }
                    .accessibilityLabel(L10n.tr("更多")).accessibilityIdentifier("colours.more")
                    .paperMenu(isPresented: $more) { doors }
            }
        }
        .buttonStyle(.plain).font(.system(size: 19)).padding(.top, 4)
    }

    @ViewBuilder private var options: some View {
        ForEach(ColourLight.allCases, id: \.self) { item in
            if item != .creations || !model.personal.isEmpty {
                Button {
                    calm()
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.38)) {
                        light = item
                        mixing = item == .ready
                    }
                } label: {
                    HStack {
                        Text(verbatim: item.title)
                        Spacer()
                        Text(verbatim: String(matches[item]?.count ?? model.swatches.count)).foregroundStyle(theme.inkSoft)
                        if item == light { Image(systemName: "checkmark") }
                    }
                }
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(item == light ? .isSelected : [])
                .accessibilityIdentifier(item == .all ? "colours.showAll" : "colours." + item.rawValue)
            }
        }
    }

    @ViewBuilder private var doors: some View {
        if light == .ready && !supply.ready.isEmpty { door("制作酒单", "create-menu", actions.compose) }
        door("我的收藏", "journal", actions.journal)
        door("调酒台", "counter", actions.counter)
        if let alcoholFree = actions.alcoholFree { door("无酒精", "alcohol-free", alcoholFree) }
        door("今晚能调", "tonight", actions.tonight)
        door("酒柜", "cabinet", actions.cabinet)
        door("设置", "settings", actions.settings)
    }

    private func door(_ title: String, _ id: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Text(L10n.tr(title)) }.accessibilityIdentifier("colours." + id)
    }

    // MARK: Without the card

    /// Drinks by the colour they are called, for VoiceOver and for the largest type.
    private var groups: [(color: SearchColor, drinks: [Recipe])] {
        let shown = model.swatches.filter { included?.contains($0.id) != false }.map(preferred)
        let sorted = Dictionary(grouping: shown) { SearchColor.of($0.look.colors.last ?? "#EEE9D7") }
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

    private func choose(only candidate: Recipe) {
        let recipe = preferred(candidate)
        if picking {
            if let swatch = model.swatches.first(where: { $0.swatchID == candidate.swatchID }) { mark(swatch.id) }
            return
        }
        if let replace = actions.replaceDetail { replace(recipe); return }
        guard let drink = PaintDrink.of(recipe, catalog: model.catalog) else { actions.open(recipe); return }
        DrinkDeck.shared.follow(groups.flatMap { $0.drinks }.filter { FolioPlate.original(for: $0) != nil })
        if isOpenSpread, stage.drink != nil { stage.turn(to: drink, direction: 1) } else { stage.show(drink, entrance: .painted) }
        if !isOpenSpread { actions.picked() }
    }

    private var list: some View {
        InkScroll {
            LazyVStack(alignment: .leading, spacing: 0) {
                heading(nil)
                if mixing { box }
                ForEach(groups, id: \.color) { group in
                    Text(verbatim: group.color.name).font(InkFont.item()).foregroundStyle(theme.inkSoft)
                        .padding(.top, 22).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
                    ForEach(group.drinks) { drink in
                        Button { choose(only: drink) } label: {
                            HStack(spacing: 16) {
                                let colors = drink.look.colors.map { RGB(hex: $0).color }
                                Circle().fill(LinearGradient(colors: colors.reversed(), startPoint: .top, endPoint: .bottom)).frame(width: 34, height: 34)
                                    .overlay { Circle().stroke(theme.inkFaint, lineWidth: 0.6) }
                                Text(verbatim: drink.name).font(InkFont.body(19)).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                if picking, let position = pickedIDs.firstIndex(where: { model.catalog.recipe($0)?.swatchID == drink.swatchID }) {
                                    Text(verbatim: String(position + 1)).font(InkFont.item(18))
                                }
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
        private var edition: UUID?, had: Set<String> = [], columns = 0, drops: [ColourDrop] = []

        func drops(_ model: MenuScreen.Model, had: Set<String>, columns: Int) -> [ColourDrop] {
            if model.edition != edition || had != self.had || columns != self.columns {
                (edition, self.had, self.columns) = (model.edition, had, columns)
                drops = ColourDrop.arranged(model.swatches.map {
                    ColourDrop(id: $0.id, colors: $0.look.colors.map(RGB.init(hex:)), had: had.contains($0.id))
                }, columns: columns)
            }
            return drops
        }
    }
}

private struct ColourBand: View {
    let title: String
    let drinks: [Recipe]
    let pick: (Recipe) -> Void
    @State private var index = 0

    var body: some View {
        let drink = drinks[min(index, drinks.count - 1)]
        Rectangle()
            .accessibilityElement()
            .accessibilityLabel(title + L10n.listSeparator + String(drinks.count))
            .accessibilityValue(drink.name)
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { index = (min(index, drinks.count - 1) + ($0 == .increment ? 1 : drinks.count - 1)) % drinks.count }
            .accessibilityAction { pick(drink) }
    }
}
