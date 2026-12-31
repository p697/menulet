import Catalog
import Engine
import Ink
import SwiftUI

/// 酒单: the picture this month is turning into, the menus friends have drunk from, and the way to have them over again.
public struct MenuWall: View {
    public struct Actions {
        public var month: () -> Void
        public var year: () -> Void
        /// Has friends over, or goes back to the evening under way.
        public var party: () -> Void
        public var open: (DrinkMenu) -> Void
        public var create: () -> Void
        /// Goes on with an evening that was never put away, or puts it away.
        public var resume: (UUID) -> Void = { _ in }
        public var finish: (UUID) -> Void = { _ in }
        /// The menus put away.
        public var archive: () -> Void = {}
        public init(month: @escaping () -> Void, year: @escaping () -> Void, party: @escaping () -> Void,
                    open: @escaping (DrinkMenu) -> Void, create: @escaping () -> Void) {
            (self.month, self.year, self.party, self.open, self.create) = (month, year, party, open, create)
        }
    }

    let month: MonthPage
    let menus: [DrinkMenu]
    let archived: Int
    let catalog: Catalog
    /// An evening is under way tonight.
    let evening: Bool
    /// Evenings of other days that nobody has put away, the latest first.
    let open: [PartyNight]
    let actions: Actions
    @Environment(\.inkTheme) private var theme
    @Environment(\.isOpenSpread) private var isOpenSpread
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.inkZoom) private var zoom
    /// The room above the button, what the first row of menus takes with its heading, and how tall the month is for its width.
    @State private var room: CGFloat = 0
    @State private var covers: [UUID: CGFloat] = [:]
    @State private var shape: CGFloat = 0
    /// How wide the month came out on a page of its own.
    @State private var facingWidth: CGFloat = 0

    public init(month: MonthPage, menus: [DrinkMenu], catalog: Catalog, evening: Bool, open: [PartyNight] = [], actions: Actions) {
        self.month = month
        self.menus = DrinkMenu.sorted(menus)
        archived = menus.count { $0.isArchived }
        self.catalog = catalog
        self.evening = evening
        self.open = open
        self.actions = actions
    }

    public var body: some View {
        PaperSpread {
            VStack(spacing: 0) {
                InkScroll {
                    VStack(alignment: .leading, spacing: 0) {
                        if !isOpenSpread { now.padding(.bottom, 34) }
                        if !open.isEmpty { waiting.padding(.bottom, 20) }
                        kept
                    }
                    .frame(maxWidth: 820, alignment: .leading).frame(maxWidth: .infinity)
                    .padding(.horizontal, 21).padding(.top, 14).padding(.bottom, 26)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
                invite
            }
        } facing: {
            facing
        }
        .foregroundStyle(theme.ink)
    }

    // MARK: This month

    private var now: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 20))
        return layout {
            Button { zoom.from(month.cover) { actions.month() } } label: { MonthPicture(page: month, catalog: catalog, small: true).inkZoomSource(month.cover) }
                .buttonStyle(.plain).frame(maxWidth: stacked ? 260 : 300)
                .onGeometryChange(for: CGFloat.self) { $0.size.width > 1 ? ($0.size.height / $0.size.width * 100).rounded() / 100 : 0 } action: { shape = $0 }
                .containerRelativeFrame(.horizontal) { width, _ in stacked ? min(width, 260) : fitted(min(300, width * 0.5)) }
                .accessibilityLabel(L10n.date(month.first.date, template: "LLLL")).accessibilityValue(words).accessibilityIdentifier("menus.month")
            caption
        }
    }

    /// A little smaller, when that is all it takes for the first menus to stand above the button with their names whole.
    private func fitted(_ width: CGFloat) -> CGFloat {
        guard room > 0, shape > 0, let row = menus.prefix(2).compactMap({ covers[$0.id] }).max() else { return width }
        let left = (room - 14 - 34 - 44 - 14 - row - 10 - (open.isEmpty ? 0 : CGFloat(open.count) * 48 + 20)) / shape
        return left < width && left > width * 0.78 ? left : width
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: L10n.date(month.first.date, template: "LLLL")).font(InkFont.display(27)).lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: words).font(InkFont.body(16)).foregroundStyle(theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button(action: actions.year) {
                Text(L10n.tr("看这一年")).font(InkFont.body(17)).foregroundStyle(theme.accent).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).padding(.top, 8).accessibilityIdentifier("menus.year")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var words: String {
        if month.glasses.isEmpty { return L10n.tr("倒第一杯，就开始画") }
        return month.words
    }

    private var facing: some View {
        // The words begin where the picture does, however narrow the page's height makes it.
        VStack(alignment: .leading, spacing: 22) {
            Button { zoom.from(month.cover) { actions.month() } } label: { MonthPicture(page: month, catalog: catalog).inkZoomSource(month.cover) }
                .buttonStyle(.plain)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { facingWidth = $0 }
                .frame(maxHeight: .infinity)
                .accessibilityLabel(L10n.date(month.first.date, template: "LLLL")).accessibilityValue(words).accessibilityIdentifier("menus.month")
            caption.frame(width: facingWidth > 1 ? facingWidth : nil)
        }
        .frame(maxWidth: 420).padding(.horizontal, 30).padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Evenings still open

    private var waiting: some View {
        VStack(spacing: 0) {
            ForEach(open, id: \.menu.id) { night in
                HStack(spacing: 20) {
                    Text(verbatim: night.name).font(InkFont.item(17)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    MenuWord(L10n.tr("接着"), "menus.resume", color: theme.ink) { actions.resume(night.menu.id) }
                    MenuWord(L10n.tr("收好"), "menus.finish", color: theme.inkSoft) { actions.finish(night.menu.id) }
                }
                .frame(minHeight: 48)
                .accessibilityElement(children: .contain).accessibilityLabel(night.name)
            }
        }
    }

    // MARK: Kept menus

    private var kept: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                if !menus.isEmpty {
                    Text(menus.allSatisfy(DefaultDrinkMenus.isUnedited) ? L10n.tr("几张现成的") : L10n.tr("以前的酒单"))
                        .font(InkFont.body(17)).foregroundStyle(theme.inkSoft).accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 8)
                Button(action: actions.create) {
                    Text(L10n.tr("新建酒单")).font(InkFont.body(16)).foregroundStyle(theme.accent).frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityIdentifier("menus.create")
            }
            let large = typeSize.isAccessibilitySize
            if isStatic {
                HStack(alignment: .top, spacing: 18) { ForEach(menus.prefix(2)) { cover($0) } }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: large ? 260 : 148, maximum: large ? 420 : 240), spacing: 18, alignment: .top)],
                          alignment: .leading, spacing: 26) {
                    ForEach(menus) { cover($0) }
                }
            }
            if archived > 0 {
                Button(action: actions.archive) {
                    Text(verbatim: L10n.tr("已归档") + " · " + String(archived)).font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                        .frame(maxWidth: .infinity, minHeight: 52).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityIdentifier("menus.archive")
            }
        }
    }

    private func cover(_ menu: DrinkMenu) -> some View {
        let source = menuCoverSource(menu)
        return Button { zoom.from(source) { actions.open(menu) } } label: {
            VStack(alignment: .leading, spacing: 8) {
                MenuCover(menu: menu, catalog: catalog).inkZoomSource(source)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: menu.displayTitle).font(InkFont.item(17)).lineLimit(2).multilineTextAlignment(.leading)
                    if let when = menu.occasion { Text(verbatim: when).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft).lineLimit(2).multilineTextAlignment(.leading) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading).contentShape(.rect)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { covers[menu.id] = $0 }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("menus.cover.\(menu.id)")
    }

    private var invite: some View {
        Button(action: actions.party) {
            Text(evening ? L10n.tr("接着今晚的酒单") : L10n.tr("请朋友来"))
                // It stays on the page, so at the largest sizes it gives way to what is behind it.
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(maxWidth: 420)
        }
        .buttonStyle(.ink)
        .padding(.horizontal, 21).padding(.vertical, 8)
        .accessibilityIdentifier("menus.party")
    }
}

extension DrinkMenu {
    /// When it was poured, and for whom.
    var occasion: String? {
        guard !DefaultDrinkMenus.isUnedited(self) else { return nil }
        // An evening called by its day has said it already.
        let when = eveningDay == nil ? L10n.date(date ?? modifiedAt, template: "MMMd") : nil
        let guests = namedGuests.prefix(3), with = guests.isEmpty ? nil : L10n.tr("和{0}", guests.joined(separator: L10n.listSeparator))
        let words = [when, with].compactMap(\.self).joined(separator: L10n.clauseSeparator)
        return words.isEmpty ? nil : words
    }
}
