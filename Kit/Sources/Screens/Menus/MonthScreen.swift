import Catalog
import Engine
import Ink
import SwiftUI

/// One month: its picture, and under it every drink in it.
public struct MonthScreen: View {
    let page: MonthPage
    let catalog: Catalog
    let isCurrent: Bool
    let repaint: (DrinkMenu.PosterStyle) -> Void
    let open: (DayMark) -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.isOpenSpread) private var isOpenSpread
    /// How many glasses hung here the last time, if they have been arranged anew since.
    @State private var before: Int?

    /// `open` is asked for a glass with a note or a recipe.
    public init(page: MonthPage, catalog: Catalog, isCurrent: Bool, repaint: @escaping (DrinkMenu.PosterStyle) -> Void,
                open: @escaping (DayMark) -> Void) {
        (self.page, self.catalog, self.isCurrent, self.repaint, self.open) = (page, catalog, isCurrent, repaint, open)
        let seen = L10n.defaults.integer(forKey: Self.key(page)), now = page.painted.count
        _before = State(initialValue: seen > 0 && seen < now && MenuPigments.Crowd.rows(seen) != MenuPigments.Crowd.rows(now) ? seen : nil)
    }

    private static func key(_ page: MonthPage) -> String { "month.seen.\(page.id)" }

    public var body: some View {
        PaperSpread {
            InkScroll {
                VStack(alignment: .leading, spacing: 0) {
                    if !isOpenSpread {
                        MonthPicture(page: page, catalog: catalog, before: before).frame(maxWidth: 460).frame(maxWidth: .infinity).padding(.bottom, 20)
                    }
                    if !page.painted.isEmpty {
                        DrinkMenuStylePicker(menu: Binding { page.painting(in: catalog) } set: { repaint($0.selectedPosterStyle) }, compact: true)
                            .padding(.horizontal, -6).padding(.bottom, 18)
                    }
                    Text(verbatim: words).font(InkFont.body(16)).foregroundStyle(theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
                    ForEach(page.glasses.reversed(), id: \.self) { glass in row(glass) }
                }
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
                .padding(.horizontal, 21).padding(.top, 8).padding(.bottom, 40)
            }
            .modifier(EndsAboveIndicator())
        } facing: {
            MonthPicture(page: page, catalog: catalog, before: before).padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(theme.ink)
        .onAppear { L10n.defaults.set(page.painted.count, forKey: Self.key(page)) }
    }

    private var words: String {
        if page.glasses.isEmpty { return isCurrent ? L10n.tr("这个月还是空的，倒第一杯就开始画。") : L10n.tr("这个月没有倒过酒。") }
        return isCurrent ? L10n.tr("倒过的、喝过的，都画在这一张上。") : page.words
    }

    private func row(_ glass: DayMark) -> some View {
        Button { open(glass) } label: {
            HStack(spacing: 16) {
                Group {
                    if let recipe = glass.recipe { FolioDrink(recipe: recipe, wash: false) } else { Color.clear }
                }
                .frame(width: 58, height: 74)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: glass.recipe?.name ?? glass.title).font(InkFont.item(19)).multilineTextAlignment(.leading)
                    Text(verbatim: L10n.date(glass.day.date, template: "MMMd") + (glass.isDrunk ? "" : L10n.clauseSeparator + L10n.tr("只倒了")))
                        .font(InkFont.body(14.5)).foregroundStyle(theme.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 7).contentShape(.rect)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.1)).frame(height: 0.5) }
        }
        .buttonStyle(.plain).disabled(glass.recipe == nil && glass.note == nil)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("month.\(glass.recipe?.id ?? "other")")
    }
}

extension MonthPage {
    /// Its picture on the wall and in the year, which the month grows out of and goes back into.
    var cover: String { "month.\(id)" }

    /// How many drinks there were, and what is known of them: friends had some of those that were made for an evening.
    var words: String {
        if drunk == 0 { return L10n.count("倒过 {0} 种", glasses.count) }
        return hasServed ? L10n.count("调过 {0} 种", drunk) : L10n.count("喝过 {0} 种", drunk)
    }
}

/// The year in the pictures it has so far, hung so that they fill the page however many there are. A month without one is no
/// more than a letter over them.
public struct YearScreen: View {
    let year: Int
    let years: [Int]
    let pages: [Int: MonthPage]
    let catalog: Catalog
    let turn: (Int) -> Void
    let open: (MonthPage) -> Void
    @State private var size = CGSize.zero
    @Environment(\.inkZoom) private var zoom
    @Environment(\.inkTheme) private var theme
    @Environment(\.isOpenSpread) private var isOpenSpread
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `pages` are the year's months by number.
    public init(year: Int, years: [Int], pages: [Int: MonthPage], catalog: Catalog, turn: @escaping (Int) -> Void, open: @escaping (MonthPage) -> Void) {
        (self.year, self.years, self.pages, self.catalog, self.turn, self.open) = (year, years, pages, catalog, turn, open)
    }

    public var body: some View {
        // Open, the earlier pictures hang on one page and the later ones on the other, and none is folded.
        PaperSpread {
            ScrollViewReader { scroll in
                InkScroll {
                    VStack(alignment: .leading, spacing: 18) {
                        heading
                        wall(isOpenSpread ? Array(hung.prefix(hung.count / 2)) : hung)
                    }
                    // Beside the system's column of controls the far page is narrower; both halves are drawn to its measure.
                    .frame(maxWidth: isOpenSpread ? 330 : 1080).frame(maxWidth: .infinity)
                    .padding(.horizontal, 21).padding(.top, 8).padding(.bottom, 40)
                }
                .onChange(of: year, initial: true) { if let latest = hung.last { scroll.scrollTo(latest, anchor: .bottom) } }
            }
        } facing: {
            InkScroll {
                VStack(alignment: .leading, spacing: 18) {
                    heading.hidden()
                    wall(Array(hung.suffix(hung.count - hung.count / 2)))
                }
                .frame(maxWidth: 330).frame(maxWidth: .infinity)
                .padding(.horizontal, 21).padding(.top, 8).padding(.bottom, 40)
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .foregroundStyle(theme.ink)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                ForEach(years, id: \.self) { other in
                    Button { turn(other) } label: {
                        Text(verbatim: L10n.date(Day(year: other, month: 1, day: 1).date, template: "y"))
                            .font(other == year ? InkFont.display(29) : InkFont.body(19)).foregroundStyle(other == year ? theme.ink : theme.inkSoft)
                            .frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain).allowsHitTesting(other != year).accessibilityAddTraits(other == year ? .isSelected : []).accessibilityIdentifier("year.\(other)")
                }
            }
            // Once every month hangs there, there is nothing left to say.
            if hung.count < 12 {
                HStack(spacing: 0) {
                    ForEach(1...12, id: \.self) { month in
                        Text(verbatim: L10n.date(Day(year: year, month: month, day: 1).date, template: "LLLLL"))
                            .font(InkFont.caption(12)).foregroundStyle(hung.contains(month) ? theme.ink : theme.inkFaint).lineLimit(1).minimumScaleFactor(0.5)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: 460).padding(.horizontal, -6)
                .accessibilityHidden(true)
            }
        }
    }

    /// The months with a picture. The first sheet of all waits for its paint; no other empty one is laid out.
    private var hung: [Int] {
        let painted = pages.filter { !$0.value.glasses.isEmpty }.keys.sorted()
        return painted.isEmpty && year == Day().year ? [Day().month] : painted
    }

    private func wall(_ months: [Int]) -> some View {
        let wide = min(isOpenSpread ? 330 : 1080, max(1, (isOpenSpread ? size.width / 2 : size.width) - 42))
        let most = typeSize.isAccessibilitySize ? 2 : isOpenSpread || size.width < 640 ? 3 : size.width < size.height ? 4 : 6
        let plan = YearWall(months.count, wide: wide, high: max(300, size.height - (hung.count < 12 ? 128 : 100)), most: most)
        var start = 0
        let rows = plan.rows.map { count -> [Int] in defer { start += count }; return Array(months[start..<(start + count)]) }
        return VStack(spacing: YearWall.lead) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(alignment: .bottom, spacing: YearWall.gap) {
                    ForEach(rows[r], id: \.self) { month in cell(month).frame(width: plan.width(in: r)).id(month) }
                }
                // Pictures alone in their rows hang to either side in turn.
                .frame(maxWidth: .infinity, alignment: plan.isStaggered ? (r.isMultiple(of: 2) ? .leading : .trailing) : .center)
            }
        }
    }

    private func cell(_ month: Int) -> some View {
        let page = pages[month] ?? MonthPage(year: year, month: month)
        return Button { zoom.from(page.cover) { open(page) } } label: {
            VStack(spacing: 5) {
                MonthPicture(page: page, catalog: catalog, small: true).inkZoomSource(page.cover)
                Text(verbatim: L10n.date(page.first.date, template: "LLL")).font(InkFont.body(14)).foregroundStyle(theme.inkSoft).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(page.glasses.isEmpty)
        .accessibilityLabel(L10n.date(page.first.date, template: "LLLL"))
        .accessibilityIdentifier("year.month.\(month)")
    }
}

/// How a year's pictures hang: in the rows that let them be largest and still be seen at once. Where a row has fewer than the
/// others it is the last, so the latest months are the largest.
struct YearWall: Equatable {
    static let gap: CGFloat = 14, lead: CGFloat = 20
    /// A picture's height for its width, and its name under it.
    private static let tall: CGFloat = 634.0 / 440, name: CGFloat = 24

    let rows: [Int]
    private let wide: CGFloat, scale: CGFloat
    /// Whether every picture has a row of its own, and there are more than one.
    var isStaggered: Bool { rows.count > 1 && rows.allSatisfy { $0 == 1 } }

    init(_ count: Int, wide: CGFloat, high: CGFloat, most: Int) {
        func share(_ rows: Int) -> [Int] { (0..<rows).map { count / rows + ($0 < count % rows ? 1 : 0) } }
        self.wide = wide
        var best: (rows: [Int], scale: CGFloat, size: CGFloat)?
        for n in 1...max(1, count) {
            let rows = share(n)
            guard count > 0, rows[0] <= most else { continue }
            let heights = rows.reduce(0) { $0 + Self.width(of: $1, wide) * Self.tall }, room = high - Self.name * CGFloat(n) - Self.lead * CGFloat(n - 1)
            let scale = min(1, room / heights), smallest = Self.width(of: rows[0], wide) * scale
            // Too small to be made out, they are better leafed through at a good size.
            guard smallest >= 84 else { continue }
            let size = rows.reduce(0) { $0 + CGFloat($1) * pow(Self.width(of: $1, wide) * scale, 2) }
            if size > best?.size ?? 0 { best = (rows, scale, size) }
        }
        rows = best?.rows ?? (count == 0 ? [] : share((count + most - 1) / most))
        scale = best?.scale ?? 1
    }

    private static func width(of row: Int, _ wide: CGFloat) -> CGFloat {
        row == 1 ? min(460, wide * 0.8) : (wide - gap * CGFloat(row - 1)) / CGFloat(row)
    }

    func width(in row: Int) -> CGFloat { Self.width(of: rows[row], wide) * scale }
}

/// Lines fade out above the home indicator instead of running under it.
private struct EndsAboveIndicator: ViewModifier {
    @Environment(\.isStaticRender) private var isStatic

    func body(content: Content) -> some View {
        if isStatic { content } else {
            content.mask {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 14)
                }
                .ignoresSafeArea(.container, edges: [.top, .horizontal])
            }
        }
    }
}
