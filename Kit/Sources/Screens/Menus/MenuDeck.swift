import Catalog
import Engine
import Ink
import SwiftUI

/// Use the actual glyph frame after scaling the page, so even vertical names on
/// an unfolded phone stay tappable. Printing never adds buttons to the artwork.
struct MenuNameFrames: PreferenceKey {
    static var defaultValue: [UUID: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [UUID: Anchor<CGRect>], nextValue: () -> [UUID: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, newest in newest })
    }
}

/// A sheet to leaf through. Between the paintings a swipe is the choice itself: it settles, then it is kept.
/// A menu printed in an older style only previews them, and keeps its print until the reader says otherwise.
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
    @State private var confirm = false
    @State private var page = 0
    @State private var portion = 0
    @State private var overflow = 0
    @State private var beside = 0.0
    @State private var spread = false
    @Environment(\.ownsPlus) private var ownsPlus
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.paperFold) private var fold

    init(latest: [DrinkMenu], start: UUID?, catalog: Catalog, showingExport: Bool, actions: DrinkMenuLibrary.Actions) {
        (self.latest, self.catalog, self.showingExport, self.actions) = (latest, catalog, showingExport, actions)
        _selection = State(initialValue: start)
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

    var body: some View {
        deck.onChange(of: bound, initial: true) { order = latest.map(\.id) }
    }

    @ViewBuilder private var deck: some View {
        let menu = current
        let isPreview = style != menu.selectedPosterStyle && !menu.selectedPosterStyle.isPainting
        let printed = displayed(menu)
        let pages = printed.artworkPages(in: catalog)
        let index = min(page, max(0, pages.count - 1))
        GeometryReader { bounds in
            let facing = MenuFacing(size: bounds.size, fold: fold, style: style)
            // Above a crease only the print reaches the top edge; everything below keeps clear of the bend.
            let raised = fold.bend != nil && runsOff ? bounds.safeAreaInsets.top : 0
            facing.layout {
                artwork(menu, printed: printed, index: index, pages: pages)
                    .frame(width: facing.artWidth, height: fold.bend.map { $0.lowerBound + raised })
                    .padding(.top, -raised)
                    .onChange(of: facing.artWidth != nil, initial: true) { _, value in spread = value }
                if let gap = fold.span { PaperGutter(width: gap.upperBound - gap.lowerBound) }
                if let bend = fold.bend { Color.clear.frame(height: bend.upperBound - bend.lowerBound) }
                VStack(spacing: 0) {
                    if facing.divided, pages.indices.contains(index) {
                        MenuReading(menu: menu, catalog: catalog, drinks: pages[index],
                                    position: menus.firstIndex(where: { $0.id == menu.id }) ?? 0,
                                    count: menus.count, isStart: portion == 0 && page == 0,
                                    isEnd: portion == overflow && page + 1 == pages.count,
                                    select: { pour($0, from: menu) }, turn: turn)
                    }
                    if choosing { paintings(printed) }
                    controls(menu, displayed: printed, previewing: isPreview, pages: pages.count)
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
        }
        .ignoresSafeArea(.container, edges: bleeds ? .top : [])
        .task(id: preview) {
            guard preview != nil, menu.selectedPosterStyle.isPainting else { return }
            try? await Task.sleep(for: .seconds(0.7))
            if !Task.isCancelled { keep() }
        }
        .task(id: Drying(menu: menu.id, edited: menu.modifiedAt, style: style, page: index)) {
            try? await Task.sleep(for: .seconds(0.35))
            guard !Task.isCancelled else { return }
            let beside = beside, spread = spread, below = fold.span != nil
            await MenuCompositionScene.dry(printed, catalog: catalog, page: index,
                                           styles: [style.adjacentPainting(forward: true), style.adjacentPainting(forward: false)],
                                           mirrored: direction == .rightToLeft) { .deck($0, beside: beside, spread: spread, below: below) }
        }
        .onDisappear(perform: keep)
        .onChange(of: menu.modifiedAt) { preview = nil }
        .onChange(of: menu.id) { preview = nil; portion = 0; choosing = false }
        .onChange(of: style) { page = 0; portion = 0 }
        .onChange(of: pages.count) { page = min(page, max(0, pages.count - 1)) }
        .onChange(of: overflow) { portion = min(portion, overflow) }
        .paperMenu(L10n.tr("编辑酒单"), isPresented: $confirm) {
            Button(L10n.tr("保存"), systemImage: "checkmark") { actions.apply?(menu, style, true) }
                .accessibilityIdentifier("menus.confirm-painting")
            Button(CoastOrder.tr("撤销"), systemImage: "arrow.uturn.backward") { preview = nil; actions.open(menu) }
                .accessibilityIdentifier("menus.discard-painting")
        }
    }

    private struct Drying: Equatable { let menu: UUID, edited: Date, style: DrinkMenu.PosterStyle, page: Int }

    /// The colours of everything printed beside the page, from the paper it lies on.
    private var sheet: InkTheme {
        let paper = current.selectedPaper.theme
        return paper.isNight == theme.isNight ? paper : theme
    }

    private func keep() {
        guard let preview, preview != current.selectedPosterStyle, current.selectedPosterStyle.isPainting else { return }
        actions.apply?(current, preview, false)
    }

    private var runsOff: Bool { fold.span == nil && (style == .dusk || style == .swatch) }
    private var bleeds: Bool { runsOff && fold.bend == nil }

    private func edit(_ menu: DrinkMenu) {
        if style == menu.selectedPosterStyle { actions.open(menu) }
        else if menu.selectedPosterStyle.isPainting { actions.apply?(menu, style, true) }
        else { confirm = true }
    }

    private func artwork(_ menu: DrinkMenu, printed: DrinkMenu, index: Int, pages: [[DrinkMenu.Drink]]) -> some View {
        GeometryReader { geometry in
            FittedMenu(menu: printed, catalog: catalog, size: geometry.size,
                       page: index, portion: portion, overflow: $overflow, beside: $beside, spread: spread, below: !runsOff)
                .id(printed.id.uuidString + style.rawValue + String(index))
                .transition(.opacity)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityHidden(true)
            // The wall wash and its rays extend beyond the trim. Keep them outside
            // the button label so their unclipped bounds never enlarge its AX frame.
            Button { edit(menu) } label: {
                Color.clear.contentShape(.rect)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .buttonStyle(.plain)
            .accessibilityLabel(menu.displayTitle)
            .accessibilityValue(style.name)
            .accessibilityIdentifier("menus.open.\(menu.id)")
            .accessibilityActivationPoint(style == .group ? .center : UnitPoint(x: 0.83, y: 0.94))
            .accessibilityAdjustableAction { step in turn(forward: step == .increment) }
        }
        .overlayPreferenceValue(MenuNameFrames.self) { frames in
            if actions.pour != nil, pages.indices.contains(index) {
                drinkNames(frames, drinks: pages[index], menu: menu)
            }
        }
        .scaleEffect(showingExport && !reduced ? 0.78 : 1)
        .rotationEffect(.degrees(showingExport && !reduced ? -3 : 0))
        .animation(reduced ? nil : .smooth(duration: 0.36), value: showingExport)
        .highPriorityGesture(DragGesture(minimumDistance: 22).onEnded { motion in
            let displacement = motion.translation
            if abs(displacement.width) > max(42, abs(displacement.height) * 1.3) {
                repaint(forward: (displacement.width < 0) == (direction == .leftToRight))
            } else if abs(displacement.height) > max(55, abs(displacement.width) * 1.3) {
                turn(forward: displacement.height < 0)
            }
        })
        .clipped()
    }

    /// Every painting at once. Touching one is the choice, like a swipe across the page; the page stays in sight above.
    private func paintings(_ printed: DrinkMenu) -> some View {
        DrinkMenuStylePicker(menu: Binding { printed } set: { repaint($0.selectedPosterStyle) }, compact: true, styles: DrinkMenu.PosterStyle.paintings)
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
                .accessibilityLabel(CoastOrder.tr("撤销"))
                .accessibilityIdentifier("menus.revert")
                Button { actions.apply?(menu, style, false) } label: {
                    Image(systemName: "checkmark").frame(width: 44, height: 44).contentShape(.rect)
                }
                .accessibilityLabel(L10n.tr("保存"))
                .accessibilityIdentifier("menus.apply")
            }
            Button { actions.share?(displayed) } label: {
                Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).contentShape(.rect)
            }
            .accessibilityLabel(L10n.tr("分享"))
            .accessibilityIdentifier("menus.share")
            PaperMenu(menu.displayTitle) {
                Button(action: { actions.order?(menu) }) {
                    Label(L10n.tr("给朋友点酒"), systemImage: "menucard")
                }
                .accessibilityIdentifier("menus.order.\(menu.id)")
                Button(action: { edit(menu) }) {
                    Label(L10n.tr("编辑酒单"), systemImage: "pencil")
                }
                .accessibilityIdentifier("menus.edit")
                Button(action: { actions.archive(menu) }) { Label(L10n.tr("归档"), systemImage: "archivebox") }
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

    private func displayed(_ menu: DrinkMenu) -> DrinkMenu {
        var copy = menu
        copy.selectedPosterStyle = style
        return copy
    }

    private func drinkNames(_ frames: MenuNameFrames.Value, drinks: [DrinkMenu.Drink], menu: DrinkMenu) -> some View {
        GeometryReader { proxy in
            ForEach(drinks) { drink in
                if let anchor = frames[drink.id] {
                    let rect = proxy[anchor]
                    if proxy.frame(in: .local).contains(CGPoint(x: rect.midX, y: rect.midY)) {
                        Button { pour(drink, from: menu) } label: {
                            Color.clear.frame(width: max(44, rect.width), height: max(44, rect.height))
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(menu.drinkName(drink))
                        .accessibilityIdentifier("menus.drink.\(drink.snapshot.recipe.id)")
                        .position(x: rect.midX, y: rect.midY)
                    }
                }
            }
        }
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

    private func turn(forward: Bool) {
        guard let at = menus.firstIndex(where: { $0.id == current.id }) else { return }
        let count = displayed(current).artworkPages(in: catalog).count
        let delta = forward ? 1 : -1
        let animation: Animation? = reduced ? nil : .easeInOut(duration: 0.3)
        if (0...overflow).contains(portion + delta) {
            withAnimation(animation) { portion += delta }
        } else if (0..<count).contains(page + delta) {
            withAnimation(animation) { portion = 0; page += delta }
        } else if menus.indices.contains(at + delta) {
            keep()
            withAnimation(animation) {
                selection = menus[at + delta].id
                preview = nil
                page = 0
                portion = 0
            }
        }
    }

    private func repaint(forward: Bool) { repaint(style.adjacentPainting(forward: forward)) }

    private func repaint(_ style: DrinkMenu.PosterStyle) {
        selection = current.id
        withAnimation(reduced ? nil : .easeInOut(duration: 0.28)) { preview = style }
    }

}

/// Measure once at export width and scale the result into the available page. A long image
/// keeps its readable top instead of shrinking a hundred names into one miniature.
private struct FittedMenu: View {
    let menu: DrinkMenu
    let catalog: Catalog
    let size: CGSize
    let page: Int
    let portion: Int
    @Binding var overflow: Int
    @Binding var beside: Double
    let spread: Bool
    let below: Bool
    @State private var height: CGFloat = 855
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let width = DrinkMenuArtPage.size.width
        let heightScale = size.height / min(max(height, 1), 1060)
        // Inside a spread the drops need room to end on their own half.
        let scale = min(size.width / width / (spread && menu.selectedPosterStyle == .swatch ? MenuFacing.room : 1), heightScale)
        let bleed = menu.selectedPosterStyle == .dusk || menu.selectedPosterStyle == .swatch
        let across = bleed ? min(size.width / width / (spread && menu.selectedPosterStyle == .swatch ? MenuFacing.room : 1), scale * 1.09) : scale
        let step = max(1, size.height * 0.84)
        let remaining = max(0, height * scale - size.height)
        let margin = Double(max(0, (size.width / (width * across) - 1) / 2))
        DrinkMenuArtPage(menu: menu, catalog: catalog, page: page)
            .environment(\.layoutDirection, direction)
            .environment(\.menuPress, .deck(menu.selectedPosterStyle, beside: margin, spread: spread, below: below))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .scaleEffect(x: across, y: scale, anchor: .topLeading)
            .frame(width: width*across, height: height*scale, alignment: .topLeading)
            .frame(width: size.width, height: size.height, alignment: .top)
            .environment(\.layoutDirection, .leftToRight)
            .offset(y: -min(CGFloat(portion) * step, remaining))
            .onChange(of: margin, initial: true) { _, value in beside = value }
            .onChange(of: remaining / step, initial: true) { _, value in
                overflow = max(0, Int(ceil(value - 0.001)))
            }
    }
}
