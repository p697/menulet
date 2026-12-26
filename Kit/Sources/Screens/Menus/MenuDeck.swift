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

/// A sheet to leaf through. Swiping previews a different printing without writing to
/// the user's document. The saved print remains available until explicitly replaced.
struct MenuDeck: View {
    let menus: [DrinkMenu]
    let catalog: Catalog
    let pending: [UUID: Int]
    let showingExport: Bool
    let actions: DrinkMenuLibrary.Actions
    let showShelf: () -> Void
    @State private var selection: UUID?
    @State private var preview: DrinkMenu.PosterStyle?
    @State private var confirm = false
    @State private var page = 0
    @State private var portion = 0
    @State private var overflow = 0
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.paperFold) private var fold

    private var current: DrinkMenu { menus.first(where: { $0.id == selection }) ?? menus[0] }
    private var style: DrinkMenu.PosterStyle { preview ?? current.selectedPosterStyle }

    var body: some View {
        let menu = current
        let isPreview = style != menu.selectedPosterStyle
        let printed = displayed(menu)
        let order = pending[menu.id] ?? 0
        let pages = printed.artworkPages(in: catalog)
        let index = min(page, max(0, pages.count - 1))
        GeometryReader { bounds in
            let facing = MenuFacing(size: bounds.size, fold: fold)
            facing.layout {
                artwork(menu, printed: printed, index: index, pages: pages)
                    .frame(width: facing.artWidth, height: fold.bend?.lowerBound)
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
                    controls(menu, displayed: printed, pending: order, previewing: isPreview, pages: pages.count)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: facing.spreadWidth)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(theme.ink)
        .background(PaperBackground())
        .ignoresSafeArea(.container, edges: bleeds ? .top : [])
        .onChange(of: menu.modifiedAt) { preview = nil }
        .onChange(of: menu.id) { preview = nil; portion = 0 }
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

    private var bleeds: Bool {
        fold.bend == nil && fold.span == nil && (style == .dusk || style == .swatch)
    }

    private func edit(_ menu: DrinkMenu) {
        if style == menu.selectedPosterStyle { actions.open(menu) } else { confirm = true }
    }

    private func artwork(_ menu: DrinkMenu, printed: DrinkMenu, index: Int, pages: [[DrinkMenu.Drink]]) -> some View {
        GeometryReader { geometry in
            FittedMenu(menu: printed, catalog: catalog, size: geometry.size,
                       page: index, portion: portion, overflow: $overflow)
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

    private func controls(_ menu: DrinkMenu, displayed: DrinkMenu, pending: Int, previewing: Bool, pages: Int) -> some View {
        HStack(spacing: 0) {
            Button { repaint(forward: true) } label: {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.left.and.right").font(.system(size: 14, weight: .light))
                    Text(verbatim: style.name).lineLimit(1).minimumScaleFactor(0.70)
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
                .accessibilityValue(pending == 0 ? "" : L10n.count("{0} 杯", pending))
                .accessibilityIdentifier("menus.order.\(menu.id)")
                Button(action: { edit(menu) }) {
                    Label(L10n.tr("编辑酒单"), systemImage: "pencil")
                }
                .accessibilityIdentifier("menus.edit")
                Button(action: actions.create) { Label(L10n.tr("新建酒单"), systemImage: "plus") }
                    .accessibilityIdentifier("menus.create")
                Button(action: showShelf) { Label(L10n.tr("酒单架"), systemImage: "square.stack") }
                    .accessibilityIdentifier("menus.shelf")
            } label: {
                Image(systemName: "ellipsis")
                    .overlay(alignment: .topTrailing) {
                        if pending > 0 {
                            Text(verbatim: String(pending)).font(InkFont.caption(13))
                                .foregroundStyle(theme.accent).offset(x: 10, y: -13)
                        }
                    }
                    .frame(width: 44, height: 44).contentShape(.rect)
            }
            .accessibilityLabel(L10n.tr("更多"))
            .accessibilityIdentifier("menus.more")
        }
        .font(InkFont.body(16)).buttonStyle(.plain)
        .foregroundStyle(theme.inkSoft)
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
            withAnimation(animation) {
                selection = menus[at + delta].id
                preview = nil
                page = 0
                portion = 0
            }
        } else if forward {
            actions.create()
        }
    }

    private func repaint(forward: Bool) {
        selection = current.id
        withAnimation(reduced ? nil : .easeInOut(duration: 0.28)) {
            preview = style.adjacentPainting(forward: forward)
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
    let portion: Int
    @Binding var overflow: Int
    @State private var height: CGFloat = 855
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let width = DrinkMenuArtPage.size.width
        let heightScale = size.height / min(max(height, 1), 1060)
        let scale = min(size.width / width, heightScale)
        let bleed = menu.selectedPosterStyle == .dusk || menu.selectedPosterStyle == .swatch
        let across = bleed ? min(size.width / width, scale * 1.09) : scale
        let step = max(1, size.height * 0.84)
        let remaining = max(0, height * scale - size.height)
        DrinkMenuArtPage(menu: menu, catalog: catalog, page: page)
            .environment(\.layoutDirection, direction)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .scaleEffect(x: across, y: scale, anchor: .topLeading)
            .frame(width: width*across, height: height*scale, alignment: .topLeading)
            .frame(width: size.width, height: size.height, alignment: .top)
            .environment(\.layoutDirection, .leftToRight)
            .offset(y: -min(CGFloat(portion) * step, remaining))
            .onChange(of: remaining / step, initial: true) { _, value in
                overflow = max(0, Int(ceil(value - 0.001)))
            }
    }
}
