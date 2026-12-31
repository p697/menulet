import Catalog
import Engine
import Ink
import SwiftUI

/// The printed menus, one page at a time from `start`; without one, the menus that were put away.
public struct DrinkMenuLibrary: View {
    public struct Actions {
        public var open: (DrinkMenu) -> Void
        public var duplicate: (DrinkMenu) -> Void
        public var pin: (DrinkMenu) -> Void
        public var archive: (DrinkMenu) -> Void
        public var delete: (DrinkMenu) -> Void
        public var share: ((DrinkMenu) -> Void)?
        /// Changes the menu as it was saved, which is not always as it is shown. False when it could not be kept.
        public var change: (DrinkMenu, (inout DrinkMenu) -> Void) -> Bool = { _, _ in false }
        /// What could stand on this menu, the drinks at hand first.
        public var offered: ((DrinkMenu) -> [PartyScreen.Candidate])?
        /// Every drink there is, for the place of one or for the end of the menu.
        public var browse: ((DrinkMenu, UUID?) -> Void)?
        /// What there is to mix this menu from.
        public var ingredients: ((DrinkMenu) -> Void)?
        /// Has friends over with this menu.
        public var order: ((DrinkMenu) -> Void)?
        /// Animated glass for a printed recipe, or the saved instructions for a personal one.
        public var pour: (() -> Void)?
        public var follow: ((RecipeSnapshot) -> Void)?
        public init(open: @escaping (DrinkMenu) -> Void, duplicate: @escaping (DrinkMenu) -> Void, pin: @escaping (DrinkMenu) -> Void,
                    archive: @escaping (DrinkMenu) -> Void, delete: @escaping (DrinkMenu) -> Void) {
            self.open = open; self.duplicate = duplicate; self.pin = pin; self.archive = archive; self.delete = delete
        }
    }
    let start: UUID?
    let menus: [DrinkMenu]
    let catalog: Catalog
    let hold: MenuHold?
    let actions: Actions
    let showingExport: Bool
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(menus: [DrinkMenu], catalog: Catalog, start: UUID? = nil, showingExport: Bool = false, hold: MenuHold? = nil, actions: Actions) {
        self.hold = hold
        self.start = start
        self.showingExport = showingExport
        // One that was put away is leafed through among the others put away.
        let archived = start.map { id in menus.contains { $0.id == id && $0.isArchived } } ?? true
        self.menus = DrinkMenu.sorted(menus, archived: archived).filter { start == nil || !$0.isDraft || $0.id == start }
        self.catalog = catalog; self.actions = actions
    }

    public var body: some View {
        if start != nil, !menus.isEmpty {
            MenuDeck(latest: menus, start: start, catalog: catalog, showingExport: showingExport, hold: hold, actions: actions)
                .readsPaperFold(leaving: 320)
        } else {
            archive
        }
    }

    private var archive: some View {
        InkScroll {
            Group {
                if menus.isEmpty {
                    Text(L10n.tr("还没有归档的酒单")).font(InkFont.title(23)).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity).padding(.vertical, 60)
                } else if isStatic {
                    HStack(alignment: .top, spacing: 20) { ForEach(menus.prefix(2)) { ShelfMenu(menu: $0, catalog: catalog, actions: actions) } }
                } else {
                    let large = typeSize.isAccessibilitySize
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: large ? 260 : 148, maximum: large ? 420 : 220), spacing: 20, alignment: .top)],
                              alignment: .leading, spacing: 30) {
                        ForEach(menus) { ShelfMenu(menu: $0, catalog: catalog, actions: actions) }
                    }
                }
            }
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32)
        }
        .background(PaperBackground())
        .foregroundStyle(theme.ink)
    }
}

func menuCoverSource(_ menu: DrinkMenu) -> String { "menu-cover-" + menu.id.uuidString }

/// A cover, its name beneath and its actions behind "…".
private struct ShelfMenu: View {
    let menu: DrinkMenu
    let catalog: Catalog
    let actions: DrinkMenuLibrary.Actions
    @Environment(\.inkTheme) private var theme
    @Environment(\.inkZoom) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: open) { MenuCover(menu: menu, catalog: catalog).inkZoomSource(menuCoverSource(menu)) }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 0) {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: menu.displayTitle).font(InkFont.item(17)).lineLimit(3)
                        if let when = menu.occasion { Text(verbatim: when).font(InkFont.caption(12)).foregroundStyle(theme.inkSoft) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("menus.open.\(menu.id)")
                MenuDocumentActions(menu: menu, actions: actions).padding(.trailing, -12).padding(.top, -10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private func open() { zoom.from(menuCoverSource(menu)) { actions.open(menu) } }
}

/// Keep each confirmation owned by its menu, so iOS anchors it to that menu's button.
private struct MenuDocumentActions: View {
    let menu: DrinkMenu
    let actions: DrinkMenuLibrary.Actions
    @State private var confirmingDelete = false
    @Environment(\.isStaticRender) private var isStatic

    private var glyph: some View {
        Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44).contentShape(.rect)
    }

    var body: some View {
        if isStatic {
            glyph
        } else {
            PaperMenu {
                Button(L10n.tr("复制酒单"), systemImage: "doc.on.doc") { actions.duplicate(menu) }
                Button(menu.isPinned ? L10n.tr("取消置顶") : L10n.tr("置顶"), systemImage: menu.isPinned ? "pin.slash" : "pin") { actions.pin(menu) }
                Button(menu.isArchived ? L10n.tr("移出归档") : L10n.tr("归档"), systemImage: "archivebox") { actions.archive(menu) }
                Button(L10n.tr("删除"), systemImage: "trash", role: .destructive) { confirmingDelete = true }
            } label: {
                glyph
            }
            .accessibilityLabel(L10n.tr("管理酒单"))
            .accessibilityValue(Text(verbatim: menu.displayTitle))
            .accessibilityIdentifier("menus.actions.\(menu.id)")
            .confirmationDialog(L10n.tr("删除这份酒单？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button(L10n.tr("删除"), role: .destructive) { actions.delete(menu) }
            } message: { Text(L10n.tr("酒单中的原配方会保留。")) }
        }
    }
}
