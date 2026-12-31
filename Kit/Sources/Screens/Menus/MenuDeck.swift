import Catalog
import Engine
import Ink
import SwiftUI

/// A sheet to leaf through. Between the paintings a swipe is the choice itself: it settles, then it is kept.
/// A menu printed in an older style only previews them, and keeps its print until the reader says otherwise.
/// Everything on the page is changed where it is printed: a drink, the title, the small lines.
struct MenuDeck: View {
    let latest: [DrinkMenu]
    let catalog: Catalog
    let showingExport: Bool
    let actions: DrinkMenuLibrary.Actions
    @State private var selection: UUID?
    @State private var deleting = false
    @State private var order: [UUID] = []
    @State private var preview: DrinkMenu.PosterStyle?
    @State private var choosing = false
    /// What of the page is in hand, and the drinks that could stand in its place.
    @State private var hold: MenuHold?
    @State private var candidates: [PartyScreen.Candidate] = []
    @State private var asked = 0
    @State private var written: CGRect?
    /// The menu before each change made here, the last one last. Words are taken back as they were before the writing.
    @State private var before: [DrinkMenu] = []
    @State private var wrote = false
    /// The style the menu came in. One no longer offered can be gone back to while the page is open.
    @State private var arrived: DrinkMenu.PosterStyle?
    @State private var page = 0
    @State private var portion = 0
    /// How far the page lies from its place, and how far its own print is pulled along inside it. The finger moves these.
    @State private var slide = CGSize.zero
    @State private var pull: CGFloat = 0
    @State private var hand = PageHand()
    @State private var frame = Frame()
    /// The pages lying ready around this one.
    @State private var around: [MenuLeaf: Spot] = [:]
    /// The page that stays up while the paint of the one just chosen dries under it.
    @State private var standing: (leaf: MenuLeaf, spot: Spot)?
    @State private var dry: Set<MenuLeaf> = []
    @State private var heights: [MenuLeaf: CGFloat] = [:]
    @State private var ticks = 0
    /// The page the finger is pulling in. Its paint cannot wait behind the others'.
    @State private var wanted: MenuLeaf?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.ownsPlus) private var ownsPlus
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.paperFold) private var fold
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Where a page lies, in pages aside and pages down, and how far its print is scrolled there.
    private struct Spot { var x = 0.0, y = 0.0, scrolled: CGFloat = 0 }
    /// The room for the pages, and how much of it at the top only a print that runs off the paper takes.
    private struct Frame: Equatable { var size = CGSize.zero, top: CGFloat = 0, spread = false }

    init(latest: [DrinkMenu], start: UUID?, catalog: Catalog, showingExport: Bool, hold: MenuHold? = nil, actions: DrinkMenuLibrary.Actions) {
        (self.latest, self.catalog, self.showingExport, self.actions) = (latest, catalog, showingExport, actions)
        _selection = State(initialValue: start)
        _hold = State(initialValue: hold)
        _candidates = State(initialValue: hold.flatMap { _ in latest.first { $0.id == start } }.flatMap { actions.offered?($0) } ?? [])
    }

    /// Keeping a style is an edit, and the latest edit leads the shelf. The pages here stay where they were until one is
    /// added, removed or pinned, so the next page is still the next.
    private var menus: [DrinkMenu] {
        let place = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        guard place.count == latest.count, latest.allSatisfy({ place[$0.id] != nil }) else { return latest }
        return latest.sorted { place[$0.id, default: 0] < place[$1.id, default: 0] }
    }
    private var bound: [UUID: Bool] { Dictionary(uniqueKeysWithValues: latest.map { ($0.id, $0.isPinned) }) }

    private var current: DrinkMenu { menus.first(where: { $0.id == selection }) ?? menus[0] }
    private var style: DrinkMenu.PosterStyle { preview ?? current.selectedPosterStyle }
    private var leaf: MenuLeaf { MenuLeaf(menu: current.id, style: style, page: page) }

    var body: some View {
        deck
            .modifier(MenuDesk(hold: $hold, menu: current, written: written, aside: fold.span?.upperBound ?? 0, change: change))
            .onChange(of: bound, initial: true) { order = latest.map(\.id) }
            .onChange(of: current.id, initial: true) {
                (before, arrived) = ([], current.selectedPosterStyle)
                if current.isDraft { hold = .more } else if hold?.drink.map({ id in !current.drinks.contains { $0.id == id } }) ?? false { hold = nil }
            }
            .onChange(of: hold, initial: true) { _, hold in
                wrote = false
                if hold != nil { choosing = false }
            }
            .task(id: Offer(menu: current.id, ingredients: current.ingredientIDs, isWanted: hold != nil)) {
                if hold != nil { candidates = actions.offered?(current) ?? [] }
            }
            .onChange(of: Drinks(menu: current.id, ids: current.drinks.map(\.id))) { was, now in
                guard was.menu == now.menu else { return }
                let old = was.ids, new = now.ids
                // Changed for another, also from the wall of all drinks, it is not in hand any more. One moved still is.
                if Set(old) != Set(new) { hold = nil }
                // What was just put on the menu, or moved, may stand on another of its pages.
                guard let drink = hold?.drink ?? new.first(where: { !old.contains($0) }),
                      let at = displayed(current).artworkPages(in: catalog).firstIndex(where: { $0.contains { $0.id == drink } }) else { return }
                if at != page { (page, portion) = (at, 0) }
            }
    }

    private struct Drinks: Equatable { let menu: UUID, ids: [UUID] }

    private struct Offer: Equatable { let menu: UUID, ingredients: Set<IngredientID>, isWanted: Bool }

    private func change(_ edit: (inout DrinkMenu) -> Void) {
        let old = current, style = old.selectedPosterStyle.isPainting ? preview : nil
        guard actions.change(old, { menu in
            // The painting on the page is the one being changed, also when it has not been kept yet.
            if let style { menu.selectedPosterStyle = style }
            edit(&menu)
        }) else { return }
        if !wrote { before.append(old) }
        wrote = hold?.isWriting == true
    }

    private func undo() {
        guard let old = before.popLast(), old.id == current.id else { return }
        hold = nil
        _ = actions.change(old) { menu in
            let now = menu
            menu = old
            // Another painting is chosen, not written: a swipe goes back to it.
            (menu.posterStyle, menu.isPinned, menu.isArchived) = (now.posterStyle, now.isPinned, now.isArchived)
        }
    }

    @ViewBuilder private var deck: some View {
        let menu = current
        let isPreview = style != menu.selectedPosterStyle && !menu.selectedPosterStyle.isPainting
        let printed = displayed(menu)
        let pages = printed.artworkPages(in: catalog)
        let index = min(page, max(0, pages.count - 1)), large = typeSize.isAccessibilitySize
        GeometryReader { bounds in
            // The pages always have the room up to the top edge, and only a print that runs off the paper uses it: one that does
            // can then come in beside one that does not, and nothing jumps when they change places.
            let top = fold.span == nil ? bounds.safeAreaInsets.top : 0
            let facing = MenuFacing(size: CGSize(width: bounds.size.width, height: bounds.size.height + (fold.bend == nil && runsOff(style) ? top : 0)),
                                    fold: fold, style: style)
            facing.layout {
                artwork(menu, index: index, pages: pages, top: top, spread: facing.artWidth != nil)
                    .frame(width: facing.artWidth, height: fold.bend.map { $0.lowerBound + top } ?? (large && !facing.divided ? bounds.size.height * 0.34 + top : nil))
                    .padding(.top, -top)
                if let gap = fold.span { PaperGutter(width: gap.upperBound - gap.lowerBound) }
                if let bend = fold.bend { Color.clear.frame(height: bend.upperBound - bend.lowerBound) }
                VStack(spacing: 0) {
                    // Letters in a painting do not grow. For whoever needs them large, the same page is written out under it.
                    if facing.divided || large && !isHeld, pages.indices.contains(index) {
                        MenuReading(menu: menu, catalog: catalog, drinks: pages[index], chosen: hold?.drink,
                                    position: menus.firstIndex(where: { $0.id == menu.id }) ?? 0,
                                    count: menus.count, isStart: portion == 0 && page == 0,
                                    isEnd: portion == overflow && page + 1 == pages.count,
                                    write: isPreview ? nil : { hold = .words(.title) }, select: { choose($0.id) }, turn: turn)
                    }
                    if isHeld {
                        MenuHand(hold: $hold, menu: menu, candidates: candidates, catalog: catalog, change: change,
                                 browse: { actions.browse?(menu, $0) }, pour: actions.pour == nil ? nil : { pour($0, from: menu) })
                            .environment(\.inkTheme, sheet)
                            .transition(.opacity)
                    } else {
                        if choosing { paintings(printed) }
                        controls(menu, displayed: printed, previewing: isPreview, pages: pages.count)
                        if !isPreview, !choosing, !menu.drinks.isEmpty, let order = actions.order {
                            PartyButton(title: L10n.tr("给朋友点酒"), id: "menus.order.\(menu.id)") { order(menu) }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: facing.spreadWidth)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(sheet.ink)
        .background {
            // The page lies on more of its own paper; only a sheet from the other half of the day shows its edge.
            Group {
                if sheet.isNight == theme.isNight { MenuPaper(paper: menu.selectedPaper) } else { PaperBackground() }
            }
            .environment(\.inkTheme, sheet)
            .ignoresSafeArea()
            .id(menu.selectedPaper)
            .transition(.opacity)
        }
        .sensoryFeedback(.selection, trigger: ticks)
        .sensoryFeedback(.selection, trigger: hold) { $1 != nil }
        .task(id: preview) {
            guard preview != nil, menu.selectedPosterStyle.isPainting else { return }
            try? await Task.sleep(for: .seconds(0.7))
            if !Task.isCancelled { keep() }
        }
        // Once the page lies still, the ones around it are laid out, so that turning never waits for them.
        .task(id: Lying(leaf: leaf, menus: menus.map(\.id), pages: pages.count, isCovered: standing != nil)) {
            guard standing == nil, (try? await Task.sleep(for: .seconds(0.5))) != nil, !hand.holding else { return }
            around = ways.reduce(into: [:]) { found, way in if case .leaf(let next)? = next(way) { found[next] = spot(way) } }
            wanted = nil
            // And the cover on the wall, which shows this painting from now on.
            let (cover, _) = MenuCover.cover(of: displayed(current), in: catalog)
            await MenuPainting.dry(cover, cover.artworkPages(in: catalog).first ?? [], catalog: catalog, mirrored: direction == .rightToLeft, press: .cover, for: .ahead)
        }
        .task(id: Covered(leaf: leaf, by: standing?.leaf, dry: dry.contains(leaf))) {
            guard standing != nil else { return }
            // Paint that never comes must not hold the page for ever.
            if !dry.contains(leaf), (try? await Task.sleep(for: .seconds(8))) == nil { return }
            withAnimation(.easeInOut(duration: 0.35)) { standing = nil }
        }
        .onDisappear(perform: keep)
        .onChange(of: menu.selectedPosterStyle) { preview = nil }
        .onChange(of: menu.id) { preview = nil; portion = 0; choosing = false }
        .onChange(of: style) { page = 0; portion = 0 }
        .onChange(of: pages.count) { page = min(page, max(0, pages.count - 1)) }
        .onChange(of: overflow) { portion = min(portion, overflow) }
    }

    private struct Lying: Equatable { let leaf: MenuLeaf, menus: [UUID], pages: Int, isCovered: Bool }
    private struct Covered: Equatable { let leaf: MenuLeaf, by: MenuLeaf?, dry: Bool }

    /// The colours of everything printed beside the page, from the paper it lies on.
    private var sheet: InkTheme {
        let paper = current.selectedPaper.theme
        return paper.isNight == theme.isNight ? paper : theme
    }

    private func keep() {
        guard let preview, preview != current.selectedPosterStyle, current.selectedPosterStyle.isPainting else { return }
        apply(preview)
    }

    private func apply(_ style: DrinkMenu.PosterStyle) { _ = actions.change(current) { $0.selectedPosterStyle = style } }

    private func runsOff(_ style: DrinkMenu.PosterStyle) -> Bool { fold.span == nil && (style == .dusk || style == .swatch) }

    /// Something is in hand that the drinks under the page are for.
    private var isHeld: Bool { switch hold { case nil, .words: false; default: true } }

    /// Touched again, a drink is let go. A print only being tried on is not changed.
    private func choose(_ id: UUID?) {
        guard style == current.selectedPosterStyle || current.selectedPosterStyle.isPainting else { return }
        hold = id == nil || hold?.drink == id ? nil : id.map(MenuHold.drink)
    }

    private struct Sheet: Identifiable {
        let leaf: MenuLeaf, spot: Spot
        var id: MenuLeaf { leaf }
    }

    /// This page, those lying around it, and on top the one that has not left yet.
    private var sheets: [Sheet] {
        var sheets = around.filter { $0.key != leaf && $0.key != standing?.leaf }.map { Sheet(leaf: $0.key, spot: $0.value) }
        sheets.append(Sheet(leaf: leaf, spot: Spot(scrolled: scroll(of: portion) - pull)))
        if let standing, standing.leaf != leaf { sheets.append(Sheet(leaf: standing.leaf, spot: standing.spot)) }
        return sheets
    }

    private func artwork(_ menu: DrinkMenu, index: Int, pages: [[DrinkMenu.Drink]], top: CGFloat, spread: Bool) -> some View {
        GeometryReader { geometry in
            let size = geometry.size, inset = runsOff(style) ? 0 : top
            ZStack(alignment: .topLeading) {
                ForEach(sheets) { sheet in lying(sheet, size: size, top: top, spread: spread) }
            }
            .onChange(of: Frame(size: size, top: top, spread: spread), initial: true) { _, new in frame = new }
            // The wall wash and its rays extend beyond the trim. Keep them outside
            // the button label so their unclipped bounds never enlarge its AX frame.
            Button {
                if hand.holding { return }
                // The bare page puts down what is in hand. With nothing in hand it shows what there is to touch.
                if hold == nil { asked += 1 } else { hold = nil }
            } label: {
                Color.clear.contentShape(.rect)
            }
            .frame(width: size.width, height: max(0, size.height - inset))
            .buttonStyle(.plain)
            .accessibilityLabel(menu.displayTitle)
            .accessibilityValue(style.name)
            .accessibilityIdentifier("menus.open.\(menu.id)")
            .accessibilityActivationPoint(style == .group ? .center : UnitPoint(x: 0.83, y: 0.94))
            .accessibilityAdjustableAction { step in turn(forward: step == .increment) }
            .padding(.top, inset)
        }
        .overlayPreferenceValue(MenuNameFrames.self) { frames in
            if pages.indices.contains(index), style == menu.selectedPosterStyle || menu.selectedPosterStyle.isPainting {
                MenuGlasses(menu: menu, drinks: pages[index], frames: frames, choice: Binding { hold?.drink } set: { choose($0) },
                            words: MenuWords(write: { hold = .words($0) }, lift: { hold = hold == .sticker($0) ? nil : .sticker($0) },
                                             hold: hold, seen: { written = $0 }),
                            asked: asked, id: "menus.drink.")
            }
        }
        .scaleEffect(showingExport && !reduced ? 0.78 : 1)
        .rotationEffect(.degrees(showingExport && !reduced ? -3 : 0))
        .animation(reduced ? nil : .smooth(duration: 0.36), value: showingExport)
        .onPageSwipe(perform: drag)
        .clipped()
    }

    @ViewBuilder private func lying(_ sheet: Sheet, size: CGSize, top: CGFloat, spread: Bool) -> some View {
        if let owner = menus.first(where: { $0.id == sheet.leaf.menu }) {
            let leaf = sheet.leaf, here = leaf == self.leaf, kept = !here && leaf == standing?.leaf
            let inset = runsOff(leaf.style) ? 0 : top, room = CGSize(width: size.width, height: max(1, size.height - inset))
            FittedMenu(menu: displayed(owner, in: leaf.style), catalog: catalog, size: room, page: leaf.page,
                       height: Binding { heights[leaf] ?? 855 } set: { heights[leaf] = $0 },
                       scrolled: sheet.spot.scrolled, spread: spread, below: !runsOff(leaf.style),
                       seen: here ? { [hand] in hand.scrolled = $0 } : nil)
                .clipped()
                .padding(.top, inset)
                .backgroundPreferenceValue(MenuDrying.self) { wet in
                    Color.clear.onChange(of: wet == 0, initial: true) { _, done in
                        if done { dry.insert(leaf) } else { dry.remove(leaf) }
                    }
                }
                .onDisappear { dry.remove(leaf) }
                // The names under the finger are those of this page only.
                .transformPreference(MenuNameFrames.self) { if !here { $0 = [:] } }
                .environment(\.printsOrders, !here || hold == nil)
                .environment(\.paintsAhead, !here && leaf != wanted)
                .environment(\.paintsUnseen, here && standing != nil)
                .environment(\.layoutDirection, direction)
                .modifier(PageOffset(place: CGSize(width: sheet.spot.x * (size.width + Self.gap) + slide.width,
                                                   height: sheet.spot.y * (size.height + Self.gap) + slide.height),
                                     seen: here ? { [hand] in hand.seen = $0 } : nil))
                .environment(\.layoutDirection, .leftToRight)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityHidden(true)
                .zIndex(kept ? 1 : 0)
                .transition(kept ? .opacity : .identity)
        }
    }

    /// Every painting at once. Touching one is the choice, like a swipe across the page; the page stays in sight above.
    private func paintings(_ printed: DrinkMenu) -> some View {
        DrinkMenuStylePicker(menu: Binding { printed } set: { new in
            if new.paper != printed.paper { change { $0.selectedPaper = new.selectedPaper } } else { repaint(new.selectedPosterStyle) }
        }, compact: true, older: arrived.map { $0 == .list || DrinkMenu.PosterStyle.paintings.contains($0) ? [.list] : [.list, $0] } ?? [.list], choosesPaper: true)
            .environment(\.inkTheme, sheet)
            .padding(.horizontal, 12)
            .frame(maxWidth: 600)
            .transition(.opacity)
    }

    private func controls(_ menu: DrinkMenu, displayed: DrinkMenu, previewing: Bool, pages: Int) -> some View {
        HStack(spacing: 0) {
            Button { withAnimation(reduced ? nil : .smooth(duration: 0.28)) { choosing.toggle() } } label: {
                HStack(spacing: 7) {
                    Text(verbatim: style.name).lineLimit(1).minimumScaleFactor(0.70)
                    if !ownsPlus, PlusAccess.needsPlus(style) {
                        Text(verbatim: "Plus").font(InkFont.caption(12)).foregroundStyle(theme.accent)
                    }
                    Image(systemName: "chevron.up").font(.system(size: 12, weight: .light)).rotationEffect(.degrees(choosing ? 180 : 0))
                }
                .frame(minWidth: 44, minHeight: 44).contentShape(.rect)
            }
            .accessibilityLabel(L10n.tr("款式"))
            .accessibilityValue(style.name)
            .accessibilityIdentifier("menus.painting")
            .accessibilityAdjustableAction { step in repaint(forward: step == .increment) }
            Spacer(minLength: 0)
            if pages > 1 && !previewing {
                Button { turn(forward: true) } label: {
                    Text(verbatim: "\(min(page + 1, pages)) / \(pages)").font(InkFont.caption(14))
                        .frame(minWidth: 52, minHeight: 44).contentShape(.rect)
                }
                .accessibilityLabel(L10n.tr("下一张"))
                .accessibilityIdentifier("menus.next-page")
            }
            if previewing {
                Button { preview = nil } label: {
                    Image(systemName: "arrow.uturn.backward").frame(width: 44, height: 44).contentShape(.rect)
                }
                .accessibilityLabel(L10n.tr("撤销"))
                .accessibilityIdentifier("menus.revert")
                Button { apply(style) } label: {
                    Image(systemName: "checkmark").frame(width: 44, height: 44).contentShape(.rect)
                }
                .accessibilityLabel(L10n.tr("保存"))
                .accessibilityIdentifier("menus.apply")
            }
            if !previewing {
                if !before.isEmpty {
                    Button(action: undo) { Image(systemName: "arrow.uturn.backward").frame(width: 44, height: 44).contentShape(.rect) }
                        .accessibilityLabel(L10n.tr("撤销")).accessibilityIdentifier("menus.undo")
                }
                Button { hold = .more } label: { Image(systemName: "plus").frame(width: 44, height: 44).contentShape(.rect) }
                    .accessibilityLabel(L10n.tr("加一杯")).accessibilityIdentifier("menus.add")
            }
            Button { actions.share?(displayed) } label: {
                Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).contentShape(.rect)
            }
            .disabled(menu.drinks.isEmpty)
            .accessibilityLabel(L10n.tr("分享"))
            .accessibilityIdentifier("menus.share")
            PaperMenu(menu.displayTitle) {
                Button(L10n.tr("编辑酒单"), systemImage: "pencil") { hold = .words(.title) }.accessibilityIdentifier("menus.edit")
                Button(L10n.tr("本次原料"), systemImage: "shippingbox") { actions.ingredients?(menu) }.accessibilityIdentifier("menus.ingredients")
                Button(L10n.tr("复制酒单"), systemImage: "doc.on.doc") { actions.duplicate(menu) }.accessibilityIdentifier("menus.copy")
                Button(menu.isPinned ? L10n.tr("取消置顶") : L10n.tr("置顶"), systemImage: menu.isPinned ? "pin.slash" : "pin") { actions.pin(menu) }
                    .accessibilityIdentifier("menus.pin")
                Button(menu.isArchived ? L10n.tr("移出归档") : L10n.tr("归档"), systemImage: "archivebox") { actions.archive(menu) }
                    .accessibilityIdentifier("menus.put-away")
                Button(role: .destructive) { deleting = true } label: { Label(L10n.tr("删除"), systemImage: "trash") }
                    .accessibilityIdentifier("menus.delete")
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 44, height: 44).contentShape(.rect)
            }
            .accessibilityLabel(L10n.tr("更多"))
            .accessibilityIdentifier("menus.more")
            .confirmationDialog(L10n.tr("删除这份酒单？"), isPresented: $deleting, titleVisibility: .visible) {
                Button(L10n.tr("删除"), role: .destructive) { actions.delete(menu) }
            } message: { Text(L10n.tr("酒单中的原配方会保留。")) }
        }
        .font(InkFont.body(16)).buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .foregroundStyle(sheet.inkSoft)
        .padding(.leading, 21).padding(.trailing, 10)
        .frame(maxWidth: 600)
    }

    private func displayed(_ menu: DrinkMenu) -> DrinkMenu { displayed(menu, in: style) }

    private func displayed(_ menu: DrinkMenu, in style: DrinkMenu.PosterStyle) -> DrinkMenu {
        var copy = menu
        copy.selectedPosterStyle = style
        return copy
    }

    private func pour(_ drink: DrinkMenu.Drink, from menu: DrinkMenu) {
        let snapshot = drink.snapshot
        guard !snapshot.recipe.isPersonal, let glass = PaintDrink.of(snapshot.recipe, catalog: catalog),
              let open = actions.pour else { actions.follow?(snapshot); return }
        let printed = menu.drinks.map(\.snapshot.recipe).filter { !$0.isPersonal && FolioPlate.original(for: $0) != nil }
        DrinkDeck.shared.follow(printed)
        PaintStage.shared.pourFromMenu(glass, reduceMotion: reduced)
        open()
    }

    // MARK: Turning

    /// Paper between two pages passing by.
    private static let gap: CGFloat = 12

    private struct Way { let across: Bool, forward: Bool }
    private enum Next { case leaf(MenuLeaf), portion(Int) }
    private var ways: [Way] { [true, false].flatMap { across in [true, false].map { Way(across: across, forward: $0) } } }

    /// Where the next page lies: beside this one the same menu in the next painting, under it the rest of the menu and then
    /// the next one.
    private func spot(_ way: Way) -> Spot {
        way.across ? Spot(x: way.forward == (direction == .leftToRight) ? 1 : -1) : Spot(y: way.forward ? 1 : -1)
    }

    private func next(_ way: Way) -> Next? {
        let menu = current, delta = way.forward ? 1 : -1
        if way.across { return .leaf(MenuLeaf(menu: menu.id, style: style.adjacentPainting(forward: way.forward), page: 0)) }
        if (0...overflow).contains(portion + delta) { return .portion(portion + delta) }
        if (0..<displayed(menu).artworkPages(in: catalog).count).contains(page + delta) { return .leaf(MenuLeaf(menu: menu.id, style: style, page: page + delta)) }
        guard let at = menus.firstIndex(where: { $0.id == menu.id }), menus.indices.contains(at + delta) else { return nil }
        return .leaf(MenuLeaf(menu: menus[at + delta].id, style: menus[at + delta].selectedPosterStyle, page: 0))
    }

    /// A page taller than the screen is read in steps.
    private var step: CGFloat { max(1, room.height * 0.84) }
    private var room: CGSize { CGSize(width: frame.size.width, height: max(1, frame.size.height - (runsOff(style) ? 0 : frame.top))) }
    private var hidden: CGFloat { frame.size.height < 1 ? 0 : max(0, FittedMenu.fit(style, in: room, height: heights[leaf] ?? 855, spread: frame.spread).height - room.height) }
    private var overflow: Int { max(0, Int(ceil(hidden / step - 0.001))) }
    private func scroll(of portion: Int) -> CGFloat { min(CGFloat(portion) * step, hidden) }

    private func distance(_ way: Way, to next: Next?) -> CGFloat {
        if case .portion(let portion)? = next { return abs(scroll(of: portion) - scroll(of: self.portion)) }
        return way.across ? frame.size.width + Self.gap : frame.size.height + Self.gap
    }

    /// Puts the page where the finger has it, without a moment's delay.
    private func lay(_ slide: CGSize, pull: CGFloat = 0) {
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { (self.slide, self.pull) = (slide, pull) }
    }

    private func drag(_ swipe: PageSwipe) {
        switch swipe {
        case .began(let across):
            hand.holding = true
            hold = nil
            (hand.ticked, hand.farthest) = (false, 0)
            // A page caught while it still has some way to go is held in the direction it was going.
            hand.across = across ? abs(hand.seen.height) < 24 : abs(hand.seen.width) >= 24
            hand.base = hand.across ? hand.seen.width : hand.seen.height + scroll(of: portion) - hand.scrolled
            for way in ways where way.across == hand.across {
                if case .leaf(let next)? = next(way), around[next] == nil { around[next] = spot(way) }
            }
            pulled(to: hand.base)
        case .moved(let moved):
            let way = hand.across ? moved.width : moved.height
            if abs(way) > abs(hand.farthest) { hand.farthest = way }
            pulled(to: hand.base + way)
        case .ended(let moved, let speed):
            hand.holding = false
            let speed = hand.across ? speed.width : speed.height, pulled = hand.base + (hand.across ? moved.width : moved.height)
            // A flick over before the page could follow has no way behind it, only speed.
            let at = pulled != 0 ? pulled : speed < 0 ? -0.01 : 0.01
            let way = way(of: at), next = next(way), distance = distance(way, to: next)
            let thrown = PageThrow.speed(speed, at: at, farthest: hand.farthest)
            if next == nil, leaves(way) {
                if PageThrow.leaves(at, speed: thrown) {
                    if !hand.ticked { ticks += 1 }
                    // Goes back from where the finger left it.
                    dismiss()
                } else {
                    withAnimation(PageThrow.settle(-at, speed: speed, reduced: reduced)) { (slide, pull) = (.zero, 0) }
                }
            } else if let next, PageThrow.turns(at, speed: thrown, over: distance) {
                if !hand.ticked { ticks += 1 }
                go(to: next, way, PageThrow.settle((at < 0 ? -1 : 1) * max(0, distance - abs(at)), speed: speed, reduced: reduced))
            } else {
                withAnimation(PageThrow.settle(-at, speed: next == nil ? 0 : speed, reduced: reduced)) { (slide, pull) = (.zero, 0) }
            }
        case .cancelled:
            hand.holding = false
            withAnimation(PageThrow.settle(0, speed: 0, reduced: reduced)) { (slide, pull) = (.zero, 0) }
        }
    }

    /// Pulled down with nothing before it, the page goes back where it was opened from.
    private func leaves(_ way: Way) -> Bool { !way.across && !way.forward }

    private func way(of pull: CGFloat) -> Way { Way(across: hand.across, forward: (pull < 0) == (!hand.across || direction == .leftToRight)) }

    private func pulled(to at: CGFloat) {
        let way = way(of: at), next = next(way), distance = distance(way, to: next)
        if case .leaf(let leaf)? = next, wanted != leaf { wanted = leaf }
        var place = at
        if next == nil {
            if leaves(way) {
                if !hand.ticked, PageThrow.leaves(at, speed: 0) { hand.ticked = true; ticks += 1 }
            } else { place = PageThrow.rubber(at, over: distance) }
        } else if abs(at) > distance {
            place = (at < 0 ? -1 : 1) * distance + PageThrow.rubber(at - (at < 0 ? -1 : 1) * distance, over: distance)
        }
        if next != nil, !hand.ticked, PageThrow.passes(at, over: distance) {
            hand.ticked = true
            ticks += 1
        }
        if case .portion? = next { lay(.zero, pull: place) } else { lay(hand.across ? CGSize(width: place, height: 0) : CGSize(width: 0, height: place)) }
    }

    /// Makes the next page this one. Everything keeps its place on the table, and the table moves.
    private func go(to next: Next, _ way: Way, _ animation: Animation) {
        guard case .leaf(let leaf) = next else {
            if case .portion(let portion) = next { withAnimation(animation) { (self.portion, slide, pull) = (portion, .zero, 0) } }
            return
        }
        let old = self.leaf, aside = spot(way), scrolled = scroll(of: portion)
        func moved(_ spot: Spot) -> Spot { Spot(x: spot.x - aside.x, y: spot.y - aside.y, scrolled: spot.scrolled) }
        if leaf.menu != old.menu { keep() }
        withAnimation(animation) {
            around = around.mapValues(moved)
            around[old] = moved(Spot(scrolled: scrolled))
            around[leaf] = nil
            if let up = standing { standing = (up.leaf, moved(up.spot)) }
            show(leaf)
            (slide, pull) = (.zero, 0)
        }
    }

    private func show(_ leaf: MenuLeaf) {
        selection = leaf.menu
        preview = leaf.style == menus.first { $0.id == leaf.menu }?.selectedPosterStyle ? nil : leaf.style
        page = leaf.page
        portion = 0
    }

    private func turn(forward: Bool) {
        let way = Way(across: false, forward: forward)
        guard let next = next(way) else { return }
        guard case .leaf(let leaf) = next, !reduced else {
            if case .leaf(let leaf) = next { change(to: leaf) } else { go(to: next, way, PageThrow.settle(0, speed: 0, reduced: reduced)) }
            return
        }
        let settle = PageThrow.settle(0, speed: 0, reduced: false)
        if around[leaf] != nil { return go(to: next, way, settle) }
        // It has to lie there before it can come in.
        around[leaf] = spot(way)
        Task {
            try? await Task.sleep(for: .milliseconds(30))
            go(to: next, way, settle)
        }
    }

    private func repaint(forward: Bool) { repaint(style.adjacentPainting(forward: forward)) }

    private func repaint(_ style: DrinkMenu.PosterStyle) {
        guard style != self.style else { return }
        change(to: MenuLeaf(menu: current.id, style: style, page: 0))
    }

    /// The page chosen comes up through the old one, once its paint is dry.
    private func change(to leaf: MenuLeaf) {
        let old = self.leaf
        if leaf.menu != old.menu { keep() }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            // Several chosen in a row: the first stays up until the last is dry, and none in between is seen.
            if standing == nil || standing?.spot.x != 0 || standing?.spot.y != 0 { standing = (old, Spot(scrolled: scroll(of: portion))) }
            if standing?.leaf == leaf { standing = nil }
            around[old] = nil
            around[leaf] = nil
            show(leaf)
            (slide, pull) = (.zero, 0)
        }
    }
}

/// Measure once at export width and scale the result into the available page. A long image
/// keeps its readable top instead of shrinking a hundred names into one miniature.
private struct FittedMenu: View {
    let menu: DrinkMenu
    let catalog: Catalog
    let size: CGSize
    let page: Int
    @Binding var height: CGFloat
    /// How far the print is moved up behind its frame.
    let scrolled: CGFloat
    let spread: Bool
    let below: Bool
    let seen: ((CGFloat) -> Void)?
    @Environment(\.layoutDirection) private var direction

    /// The printed page as it is shown: its size, which can be taller than the frame.
    static func fit(_ style: DrinkMenu.PosterStyle, in size: CGSize, height: CGFloat, spread: Bool) -> CGSize {
        let width = DrinkMenuArtPage.size.width, heightScale = size.height / min(max(height, 1), 1060)
        // Inside a spread the drops need room to end on their own half.
        let widest = size.width / width / (spread && style == .swatch ? MenuFacing.room : 1), scale = min(widest, heightScale)
        let bleed = style == .dusk || style == .swatch
        return CGSize(width: width * (bleed ? min(widest, scale * 1.09) : scale), height: height * scale)
    }

    var body: some View {
        let width = DrinkMenuArtPage.size.width, fit = Self.fit(menu.selectedPosterStyle, in: size, height: height, spread: spread)
        let margin = Double(max(0, (size.width / fit.width - 1) / 2))
        DrinkMenuArtPage(menu: menu, catalog: catalog, page: page)
            .environment(\.layoutDirection, direction)
            .environment(\.menuPress, .deck(menu.selectedPosterStyle, beside: margin, spread: spread, below: below))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .scaleEffect(x: fit.width / width, y: fit.height / max(1, height), anchor: .topLeading)
            .frame(width: fit.width, height: fit.height, alignment: .topLeading)
            .frame(width: size.width, height: size.height, alignment: .top)
            .environment(\.layoutDirection, .leftToRight)
            .modifier(PageOffset(place: CGSize(width: 0, height: -scrolled), seen: seen.map { seen in { seen(-$0.height) } }))
    }
}
