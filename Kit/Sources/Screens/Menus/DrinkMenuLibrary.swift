import Catalog
import Engine
import Ink
import SwiftUI

/// 酒单: the menus as printed posters on a shelf. The menu in use (pinned, else the latest edited) leads, with the
/// evening's first action beside its cover; every cover opens its poster in one tap. Archived menus wait at the foot.
public struct DrinkMenuLibrary: View {
    public struct Actions {
        public var open: (DrinkMenu) -> Void
        public var create: () -> Void
        public var duplicate: (DrinkMenu) -> Void
        public var pin: (DrinkMenu) -> Void
        public var archive: (DrinkMenu) -> Void
        public var delete: (DrinkMenu) -> Void
        public var share: ((DrinkMenu) -> Void)?
        public var apply: ((DrinkMenu, DrinkMenu.PosterStyle, Bool) -> Void)?
        public var order: ((DrinkMenu) -> Void)?
        /// Animated glass for a printed recipe, or the saved instructions for a personal one.
        public var pour: (() -> Void)?
        public var follow: ((RecipeSnapshot) -> Void)?
        /// Shows the archived menus, or the shelf again.
        public var showArchive: ((Bool) -> Void)?
        public init(open: @escaping (DrinkMenu) -> Void, create: @escaping () -> Void,
                    duplicate: @escaping (DrinkMenu) -> Void, pin: @escaping (DrinkMenu) -> Void,
                    archive: @escaping (DrinkMenu) -> Void, delete: @escaping (DrinkMenu) -> Void) {
            self.open = open; self.create = create; self.duplicate = duplicate; self.pin = pin; self.archive = archive; self.delete = delete
        }
    }
    let menus: [DrinkMenu]
    let archivedCount: Int
    let archived: Bool
    let catalog: Catalog
    /// Drinks guests have ordered that the host hasn't cleared, by menu.
    let pending: [UUID: Int]
    let actions: Actions
    let showingExport: Bool
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isOpenSpread) private var isOpenSpread

    public init(menus: [DrinkMenu], catalog: Catalog, archived: Bool = false, pending: [UUID: Int] = [:],
                showingExport: Bool = false, actions: Actions) {
        self.showingExport = showingExport
        self.menus = DrinkMenu.sorted(menus, archived: archived)
        self.archivedCount = archived ? 0 : menus.count { $0.isArchived }
        self.archived = archived; self.catalog = catalog; self.pending = pending; self.actions = actions
    }

    /// The menu in use, printed on the facing page while iPhone Duo lies open.
    @State private var shelf = false
    private var printed: [DrinkMenu] { menus.filter { !$0.isDraft } }
    private var lead: DrinkMenu? { archived ? nil : menus.first }

    public var body: some View {
        if !archived, !shelf, actions.apply != nil, !printed.isEmpty {
            MenuDeck(latest: printed, catalog: catalog, pending: pending, showingExport: showingExport, actions: actions) { shelf = true }
                .readsPaperFold(leaving: 320)
        } else {
            library
        }
    }

    private var library: some View {
        // The covers stop above the three words instead of scrolling through them.
        VStack(spacing: 0) {
            spread
            // Runs on under the words. A sheet behind the whole page would take the taps meant for its covers.
            PaperBackground().frame(height: 1)
        }
    }

    private var spread: some View {
        PaperSpread {
            page
        } facing: {
            if let lead {
                LeadMenu(menu: lead, catalog: catalog, pending: pending[lead.id] ?? 0, actions: actions, facing: true)
                    .foregroundStyle(theme.ink)
            } else {
                FolioPlate("post1").frame(height: 260).opacity(CoastArt.available ? 1 : 0).accessibilityHidden(true)
            }
        }
    }

    private var page: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                if archived {
                    archiveHeader
                } else {
                    if shelf, !printed.isEmpty {
                        Button { shelf = false } label: {
                            Label(L10n.tr("酒单"), systemImage: "chevron.backward")
                                .font(InkFont.body(16)).frame(minHeight: 44).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("menus.back-to-print")
                    }
                    StudioHeader("Menus", title: L10n.tr("酒单")) {
                        if !menus.isEmpty {
                            Button(action: actions.create) {
                                Label(L10n.tr("新建酒单"), systemImage: "plus").labelStyle(InkLabelStyle()).font(InkFont.body(17))
                                    .frame(minHeight: 44).padding(.leading, 4).contentShape(.rect)
                            }
                            .buttonStyle(.plain).accessibilityIdentifier("menus.create")
                        }
                    }
                    .padding(.bottom, 10)
                    FolioRule()
                }
                if menus.isEmpty {
                    empty
                } else {
                    if !isOpenSpread, let lead {
                        LeadMenu(menu: lead, catalog: catalog, pending: pending[lead.id] ?? 0, actions: actions)
                            .padding(.top, 18).padding(.bottom, 26)
                        HandRule(seed: 731, color: theme.inkFaint)
                    }
                    shelf(Array(menus.dropFirst(lead == nil ? 0 : 1)))
                        .padding(.top, 28)
                }
                if archivedCount > 0 {
                    HandRule(seed: 733, color: theme.inkFaint).padding(.top, 34)
                    Button { actions.showArchive?(true) } label: {
                        Label {
                            Text(verbatim: L10n.tr("已归档") + " · " + String(archivedCount))
                        } icon: { Image(systemName: "archivebox").font(.system(size: 15, weight: .light)) }
                        .labelStyle(InkLabelStyle())
                        .font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                        .frame(maxWidth: .infinity, minHeight: 52).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("menus.archive")
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32)
        }
        .background(PaperBackground())
        .foregroundStyle(theme.ink)
    }

    private var archiveHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { actions.showArchive?(false) } label: {
                Label(L10n.tr("酒单"), systemImage: "chevron.backward")
                    .labelStyle(InkLabelStyle())
                    .font(InkFont.body(16)).foregroundStyle(theme.accent)
                    .frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("menus.archive")
            Text(L10n.tr("已归档")).font(InkFont.display()).accessibilityAddTraits(.isHeader)
            FolioRule()
        }
    }

    @ViewBuilder private var empty: some View {
        VStack(spacing: 20) {
            if CoastArt.available {
                FolioPlate("post1").frame(height: 156)
            } else {
                Image(systemName: "menucard").font(.system(size: 44, weight: .ultraLight)).foregroundStyle(theme.inkSoft)
            }
            Text(archived ? L10n.tr("还没有归档的酒单") : L10n.tr("为下一次相聚，写一份酒单"))
                .font(InkFont.title(23)).multilineTextAlignment(.center)
            if !archived {
                Button(action: actions.create) {
                    Label(L10n.tr("新建酒单"), systemImage: "plus").labelStyle(InkLabelStyle())
                }
                .buttonStyle(.ink)
                .accessibilityIdentifier("menus.list-create")
            }
        }.frame(maxWidth: .infinity).padding(.vertical, 60)
    }

    /// Two covers a row on a phone, more as the column widens. Static renders can't lay out lazy grids.
    @ViewBuilder private func shelf(_ others: [DrinkMenu]) -> some View {
        let large = typeSize.isAccessibilitySize
        let cells = others.map { ShelfItem.menu($0) } + (archived ? [] : [.create])
        if isStatic {
            let columns = large ? 1 : 2
            VStack(alignment: .leading, spacing: 30) {
                ForEach(Array(stride(from: 0, to: cells.count, by: columns)), id: \.self) { start in
                    HStack(alignment: .top, spacing: 20) {
                        ForEach(cells[start..<min(start + columns, cells.count)]) { cell($0) }
                        if cells.count - start < columns { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                }
            }
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: large ? 260 : 148, maximum: large ? 420 : 220), spacing: 20, alignment: .top)],
                      alignment: .leading, spacing: 30) {
                ForEach(cells) { cell($0) }
            }
        }
    }

    @ViewBuilder private func cell(_ item: ShelfItem) -> some View {
        switch item {
        case .menu(let menu):
            ShelfMenu(menu: menu, catalog: catalog, pending: pending[menu.id] ?? 0, actions: actions)
        case .create:
            Button(action: actions.create) {
                VStack(spacing: 10) {
                    Image(systemName: "plus").font(.system(size: 28, weight: .ultraLight)).foregroundStyle(theme.accent)
                    Text(L10n.tr("新建酒单")).font(InkFont.body(16)).multilineTextAlignment(.center)
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .aspectRatio(MenuCover.aspect, contentMode: .fit)
                .background(theme.ink.opacity(0.025))
                .overlay(Rectangle().strokeBorder(theme.ink.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .top)
            .accessibilityIdentifier("menus.list-create")
        }
    }

    private enum ShelfItem: Identifiable {
        case menu(DrinkMenu), create
        var id: String {
            switch self {
            case .menu(let menu): menu.id.uuidString
            case .create: "create"
            }
        }
    }
}

/// How many drinks, and when: an untouched starter menu has no date of its own.
private func caption(_ menu: DrinkMenu) -> String {
    var parts = [menu.isDraft ? L10n.tr("草稿") : L10n.tr("酒款：{0}", menu.drinks.count)]
    if !DefaultDrinkMenus.isUnedited(menu) { parts.append(L10n.date(menu.date ?? menu.modifiedAt, template: "MMMd")) }
    return parts.joined(separator: " · ")
}

private func coverSource(_ menu: DrinkMenu) -> String { "menu-cover-" + menu.id.uuidString }

/// The leading menu: its name in the masthead's voice beside its cover, and the evening's first action.
private struct LeadMenu: View {
    let menu: DrinkMenu
    let catalog: Catalog
    let pending: Int
    let actions: DrinkMenuLibrary.Actions
    /// Fills iPhone Duo's facing page: the cover above, larger, and the words under it.
    var facing = false
    @Environment(\.inkTheme) private var theme
    @Environment(\.inkZoom) private var zoom
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if facing {
            ViewThatFits(in: .vertical) {
                poster
                InkScroll { poster }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            card
        }
    }

    private var poster: some View {
        VStack(alignment: .leading, spacing: 26) {
            cover.frame(width: 256).frame(maxWidth: .infinity)
            words
        }
        .frame(maxWidth: 330)
        .padding(.horizontal, 24).padding(.vertical, 20)
    }

    private var card: some View {
        let large = typeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        return layout {
            words
            cover.frame(width: large ? 230 : 158)
        }
        .frame(maxWidth: 640, alignment: .leading)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            if menu.isPinned {
                Text(verbatim: "✳︎ " + L10n.tr("常用"))
                    .font(InkFont.body(14)).foregroundStyle(theme.accent).padding(.bottom, 8)
            }
            HStack(alignment: .top, spacing: 0) {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 5) {
                        BalancedText(menu.displayTitle, evenLines: true) { $0.font(InkFont.title(27)) }
                        if !menu.subtitle.isEmpty && menu.subtitle != menu.displayTitle {
                            let latin = menu.subtitle.unicodeScalars.allSatisfy(\.isASCII)
                            Text(verbatim: menu.subtitle)
                                .font(latin ? InkFont.english(18) : InkFont.body(15))
                                .foregroundStyle(latin ? theme.accent : theme.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text(verbatim: caption(menu)).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft).padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("menus.open.\(menu.id)")
                MenuDocumentActions(menu: menu, actions: actions).padding(.trailing, -10).padding(.top, -10)
            }
            if !menu.drinks.isEmpty, let order = actions.order {
                Button { order(menu) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "menucard").font(.system(size: 15))
                        if pending > 0 {
                            CountText("{0} 杯", count: pending).monospacedDigit()
                        } else {
                            Text(L10n.tr("给朋友点酒"))
                        }
                    }
                }
                .buttonStyle(.ink)
                .padding(.top, 18)
                .accessibilityLabel(L10n.tr("给朋友点酒"))
                .accessibilityValue(pending > 0 ? L10n.count("{0} 杯", pending) : "")
                .accessibilityHint(Text(verbatim: menu.displayTitle))
                .accessibilityIdentifier("menus.order.\(menu.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cover: some View {
        Button(action: open) {
            MenuCover(menu: menu, catalog: catalog)
                .inkZoomSource(coverSource(menu))
                .rotationEffect(.degrees(1.5))
                .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
    }

    private func open() { zoom.from(coverSource(menu)) { actions.open(menu) } }
}

/// A cover on the shelf, its name beneath and its actions behind "…".
private struct ShelfMenu: View {
    let menu: DrinkMenu
    let catalog: Catalog
    let pending: Int
    let actions: DrinkMenuLibrary.Actions
    @Environment(\.inkTheme) private var theme
    @Environment(\.inkZoom) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: open) {
                MenuCover(menu: menu, catalog: catalog)
                    .inkZoomSource(coverSource(menu))
                    .rotationEffect(.degrees(Double(Int(InkRandom.hash(menu.id.uuidString) % 5) - 2) * 0.6))
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 0) {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            if menu.isPinned {
                                Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(theme.inkSoft)
                                    .accessibilityLabel(L10n.tr("常用"))
                            }
                            Text(verbatim: menu.displayTitle).font(InkFont.item(17)).lineLimit(3)
                        }
                        Text(verbatim: caption(menu)).font(InkFont.caption(12)).foregroundStyle(theme.inkSoft)
                        if pending > 0 {
                            HStack(spacing: 4) {
                                Image(systemName: "menucard").font(.system(size: 11))
                                CountText("{0} 杯", count: pending).monospacedDigit()
                            }
                            .font(InkFont.caption(12)).foregroundStyle(theme.accent)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(L10n.tr("给朋友点酒"))
                            .accessibilityValue(L10n.count("{0} 杯", pending))
                        }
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

    private func open() { zoom.from(coverSource(menu)) { actions.open(menu) } }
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
                if !menu.drinks.isEmpty, !menu.isArchived, let order = actions.order {
                    Button(L10n.tr("给朋友点酒"), systemImage: "menucard") { order(menu) }
                }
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
