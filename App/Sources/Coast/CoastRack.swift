import Catalog
import Engine
import Ink
import SwiftUI

struct CoastRack: View {
    let game: CoastSession
    let compact: Bool
    var slots = 5

    var body: some View {
        let (pages, page, visible) = game.shelfPage(slots: slots)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                arrow(-1, pages: pages)
                ForEach(visible) { item in
                    CoastObject(game: game, item: item, pages: pages, compact: compact)
                }
                if visible.count < slots {
                    ForEach(0..<(slots - visible.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity).allowsHitTesting(false)
                    }
                }
                arrow(1, pages: pages)
            }
            .background(alignment: .bottom) {
                VStack(spacing: 0) {
                    Rectangle().fill(BarInk.gilt).frame(height: 1)
                    Rectangle().fill(LinearGradient(stops: [
                        .init(color: Color(hex: "#A56D37"), location: 0),
                        .init(color: Color(hex: "#613317"), location: 0.11),
                        .init(color: Color(hex: "#442214"), location: 0.2),
                        .init(color: Color(hex: "#643B20"), location: 1)
                    ], startPoint: .top, endPoint: .bottom))
                }.frame(height: 30)
            }
            .animation(game.reduced ? nil : .easeOut(duration: 0.2), value: game.shelf)
            .animation(game.reduced ? nil : .easeOut(duration: 0.2), value: page)
            HStack(spacing: 0) {
                ScrollViewReader { reader in
                    ScrollView(.horizontal) {
                        HStack(spacing: 0) {
                            ForEach(CoastSession.Shelf.allCases, id: \.self) { section in
                                if section != .cabinet || game.palette.shelves[section]?.isEmpty == false {
                                    Button { game.selectShelf(section) } label: {
                                        Text(section.label)
                                            .font(InkFont.headline(14.5))
                                            .lineLimit(1)
                                            .foregroundStyle(game.shelf == section ? BarInk.gilt : BarInk.ivory)
                                            .padding(.horizontal, 7)
                                            .frame(minWidth: 47, minHeight: 44)
                                            .overlay(alignment: .top) {
                                                if game.shelf == section {
                                                    Rectangle().fill(BarInk.gilt).frame(width: 21, height: 2)
                                                }
                                            }
                                            .contentShape(Rectangle())
                                    }
                                    .id(section)
                                    .accessibilityIdentifier("bar.shelf." + section.rawValue)
                                    .accessibilityAddTraits(section == game.shelf ? .isSelected : [])
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .onChange(of: game.shelf) { _, new in
                        withAnimation(game.reduced ? nil : .easeOut(duration: 0.24)) { reader.scrollTo(new, anchor: .center) }
                    }
                }
                Button { game.present(.palette) } label: {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(BarInk.ivory)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(CoastOrder.tr("找原料"))
                .accessibilityIdentifier("bar.search")
            }
            .frame(height: 46)
            .background(BarInk.forest)
        }
        .onChange(of: slots, initial: true) { _, count in
            if game.traySize != count {
                game.page = game.page * game.traySize / count
                game.traySize = count
            }
        }
    }

    private func arrow(_ delta: Int, pages: Int) -> some View {
        Button { game.changeShelfPage(delta, count: pages) } label: {
            Image(systemName: delta == -1 ? "chevron.backward" : "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(BarInk.forest)
                .frame(width: 22, height: 22)
                .background(BarInk.chalk.opacity(0.88), in: Circle())
                .overlay(Circle().stroke(BarInk.brass, lineWidth: 0.6))
                .padding(.bottom, 24)
                .frame(width: 29, height: 72)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(CoastOrder.tr(delta == -1 ? "上一页" : "下一页"))
        .accessibilityIdentifier(delta == -1 ? "bar.prev" : "bar.next")
        .disabled(pages <= 1).opacity(pages > 1 ? 1 : 0)
    }
}

struct CoastObject: View {
    let game: CoastSession
    let item: CoastPalette.Item
    let pages: Int
    let compact: Bool
    enum Display { case rack, pan, fruit }
    var display = Display.rack
    var roomy = false
    @State private var press: Task<Void, Never>?
    @State private var touch = false
    @State private var sliding = false
    @State private var dragging = false
    @State private var owner: UUID?
    @State private var attemptedHold = false
    @GestureState private var tracking = false

    private var suggested: Bool { game.hint?.key == item.id }
    private var placed: Bool {
        switch item {
        case .ice: game.removesIce
        case .leaves: game.cup.mint != nil
        case .sugarCube, .sugarSpoon: game.cup.sugar?.key == item.id
        case .garnish(let garnish): game.cup.garnishes.contains(garnish)
        case .drink: false
        }
    }

    var body: some View {
        let label = item == .ice && placed ? CoastOrder.tr("去冰") : item.label(game.catalog)
        Group {
            switch display {
            case .rack: rackItem(label)
            case .pan:
                CoastPan(game: game, item: item, compact: compact, roomy: roomy, touched: touch && !sliding, placed: placed)
            case .fruit:
                CoastIngredientArt(item: item, catalog: game.catalog)
                    .rotationEffect(.degrees(item.angle))
                    .scaleEffect(touch && !game.reduced ? 1.1 : 1)
                    .opacity(game.reach.item == item ? 0 : placed ? 0.34 : 1)
                    .animation(game.reduced ? nil : .easeOut(duration: 0.2), value: placed)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity)
        .contentShape(Rectangle())
        .zIndex(touch ? 1 : 0)
        .gesture(pressGesture)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(label)
        .accessibilityHint(placed ? L10n.tr("删除") : CoastOrder.tr("加一份"))
        .accessibilityAddTraits(placed ? .isSelected : [])
        .accessibilityIdentifier(identifier)
        .accessibilityAction { game.tap(item) }
        .accessibilityActions {
            if game.usesPaper && pages > 1 {
                Button(CoastOrder.tr("上一页")) { game.changeShelfPage(-1, count: pages) }
                Button(CoastOrder.tr("下一页")) { game.changeShelfPage(1, count: pages) }
            }
            if case let .garnish(fruit) = item, fruit.canPlaceByHand {
                Button(CoastOrder.tr("放在杯口左侧")) { game.place(fruit, side: -1) }
                Button(CoastOrder.tr("放在杯口右侧")) { game.place(fruit, side: 1) }
            }
        }
        .onChange(of: tracking) { _, tracked in
            if !tracked && touch { clear(cancelled: true) }
        }
        .onDisappear {
            clear(cancelled: true)
        }
    }

    private var identifier: String {
        if item == .ice { return "bar.ice" }
        // A fruit on the table and its labelled entry in the finder are
        // separate, equally actionable targets.
        if display == .fruit && (game.writing || !game.isFree || game.shelf == .garnish) {
            return "bar.fruit." + item.id
        }
        return "bar.item." + item.id
    }

    private func rackItem(_ label: String) -> some View {
        VStack(spacing: 0) {
            ZStack {
                if suggested && !game.usesPaper {
                    EllipticalGradient(colors: [BarInk.chalk, BarInk.gilt.opacity(0.65), .clear])
                        .padding(.horizontal, -10)
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(BarInk.red)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                CoastIngredientArt(item: item, catalog: game.catalog)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 5)
                    .shadow(color: BarInk.brown.opacity(0.14), radius: 2, y: 2)
                    .scaleEffect(touch && !game.reduced ? 1.09 : 1, anchor: .bottom)
                    .offset(y: touch && !game.reduced ? -7 : 0)
                    .opacity(game.reach.item == item ? 0.18 : (owner != nil && game.movie?.id == owner ? 0.43 : 1))
                    .animation(game.reduced ? nil : .spring(duration: 0.23), value: touch)
                if placed {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.callout).symbolRenderingMode(.palette)
                        .foregroundStyle(BarInk.chalk, BarInk.forest)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: compact ? 66 : 94)
            Text(label)
                .font(InkFont.headline(13.5))
                .foregroundStyle(game.usesPaper ? (suggested ? BarInk.red : BarInk.dark) : (suggested ? BarInk.gilt : BarInk.chalk))
                .lineLimit(L10n.isChinese && label.prefix(7).count <= 6 ? 1 : 2)
                .allowsTightening(true)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 2)
                .frame(height: 30)
        }
    }

    private var pressGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($tracking) { _, down, _ in down = true }
            .onChanged { value in
                if !touch {
                    touch = true
                    if case .drink(let id) = item {
                        press = Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(145))
                            guard !Task.isCancelled, touch, !sliding, !dragging else { return }
                            attemptedHold = true
                            owner = game.hold(id)
                        }
                    }
                }
                let delta = value.translation
                let frame = game.reach.glassFrame
                // In landscape the shelf is beside the glass. A diagonal reach
                // toward the bar must win over a horizontal shelf page change.
                let sideReach = !frame.isEmpty && abs(value.startLocation.x - frame.midX) > frame.width / 2
                    && (frame.midX - value.startLocation.x) * delta.width > 0 && delta.height < -7 && abs(delta.width) > 16
                if !attemptedHold && !sliding && !dragging && (delta.height < -19 || sideReach) {
                    dragging = true
                    press?.cancel()
                    game.pickUp(item, at: value.startLocation)
                }
                if !attemptedHold && !dragging && abs(delta.width) > (display == .pan ? 10 : 24) && abs(delta.width) > abs(delta.height) * 1.25 {
                    sliding = true
                    press?.cancel()
                } else if let owner {
                    game.aim(delta.width / 65, owner: owner)
                } else if dragging {
                    game.reach.move(item, to: value.location)
                }
            }
            .onEnded { value in
                if sliding {
                    if pages > 1, abs(value.translation.width) > 24 {
                        game.changeShelfPage(value.translation.width < 0 ? 1 : -1, count: pages)
                    }
                } else if let owner {
                    game.release(owner)
                } else if dragging {
                    game.drop(item, at: value.location)
                } else if !attemptedHold && value.translation.height < 28 {
                    game.tap(item)
                }
                clear(cancelled: false)
            }
    }

    private func clear(cancelled: Bool) {
        press?.cancel()
        if cancelled, let owner { game.cancelGesture(owner) }
        if cancelled, game.reach.item == item { game.reach.cancel() }
        press = nil
        touch = false
        owner = nil
        attemptedHold = false
        sliding = false
        dragging = false
    }
}

struct CoastIngredientArt: View {
    let item: CoastPalette.Item
    let catalog: Catalog

    var body: some View {
        Group {
            if item == .ice {
                CoastArt("ice-bigCube").scaledToFit()
            } else if let art = item.illustration(catalog) {
                FolioPlate(art)
            } else if case .drink(let id) = item, let ingredient = catalog[id] {
                BottleIllustration(ingredient)
            } else {
                Image(systemName: "circle.dotted").resizable().scaledToFit().padding(5)
                    .foregroundStyle(BarInk.brass)
            }
        }
        .accessibilityHidden(true)
    }
}
