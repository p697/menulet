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
    let open: (Recipe) -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.isOpenSpread) private var isOpenSpread

    public init(page: MonthPage, catalog: Catalog, isCurrent: Bool, repaint: @escaping (DrinkMenu.PosterStyle) -> Void,
                open: @escaping (Recipe) -> Void) {
        (self.page, self.catalog, self.isCurrent, self.repaint, self.open) = (page, catalog, isCurrent, repaint, open)
    }

    public var body: some View {
        PaperSpread {
            InkScroll {
                VStack(alignment: .leading, spacing: 0) {
                    if !isOpenSpread {
                        MonthPicture(page: page, catalog: catalog).frame(maxWidth: 460).frame(maxWidth: .infinity).padding(.bottom, 20)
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
            MonthPicture(page: page, catalog: catalog).padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(theme.ink)
    }

    private var words: String {
        if page.glasses.isEmpty { return isCurrent ? L10n.tr("这个月还是空的，倒第一杯就开始画。") : L10n.tr("这个月没有倒过酒。") }
        return isCurrent ? L10n.tr("倒过的、喝过的，都画在这一张上。") : page.words
    }

    private func row(_ glass: DayMark) -> some View {
        Button { if let recipe = glass.recipe { open(recipe) } } label: {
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
        .buttonStyle(.plain).disabled(glass.recipe == nil)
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

/// The year in the pictures it has so far. A month without one is only a name, and takes no more room than that.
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
        // Open, half the year lies on each page and no window is folded.
        PaperSpread {
            ScrollViewReader { scroll in
                InkScroll {
                    VStack(alignment: .leading, spacing: 18) {
                        heading
                        windows(isOpenSpread ? 1...6 : 1...12)
                    }
                    // Beside the system's column of controls the far page is narrower; both halves are drawn to its measure.
                    .frame(maxWidth: isOpenSpread ? 330 : 1080).frame(maxWidth: .infinity)
                    .padding(.horizontal, 21).padding(.top, 8).padding(.bottom, 40)
                }
                .onChange(of: year, initial: true) { if let latest { scroll.scrollTo(latest, anchor: .bottom) } }
            }
        } facing: {
            InkScroll {
                VStack(alignment: .leading, spacing: 18) {
                    heading.hidden()
                    windows(7...12)
                }
                .frame(maxWidth: 330).frame(maxWidth: .infinity)
                .padding(.horizontal, 21).padding(.top, 8).padding(.bottom, 40)
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .foregroundStyle(theme.ink)
    }

    private var heading: some View {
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
    }

    /// Wide enough and the whole year is seen at once.
    private var columns: Int {
        if typeSize.isAccessibilitySize { return 2 }
        return isOpenSpread || size.width < 640 ? 3 : size.width < size.height ? 4 : 6
    }

    private func windows(_ months: ClosedRange<Int>) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .bottom), count: columns), spacing: 18) {
            ForEach(months, id: \.self) { month in cell(month).id(month) }
        }
    }

    private var latest: Int? { pages.filter { !$0.value.glasses.isEmpty }.keys.max() }

    private func cell(_ month: Int) -> some View {
        let page = pages[month] ?? MonthPage(year: year, month: month)
        return Button { zoom.from(page.cover) { open(page) } } label: {
            VStack(spacing: 5) {
                // The first sheet of all waits for its paint; no other empty one is laid out.
                if !page.glasses.isEmpty || latest == nil && page.year == Day().year && month == Day().month {
                    MonthPicture(page: page, catalog: catalog, small: true).inkZoomSource(page.cover)
                }
                Text(verbatim: L10n.date(page.first.date, template: "LLL")).font(InkFont.body(14)).foregroundStyle(theme.inkSoft.opacity(page.glasses.isEmpty ? 0.6 : 1)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(page.glasses.isEmpty)
        .accessibilityLabel(L10n.date(page.first.date, template: "LLLL"))
        .accessibilityIdentifier("year.month.\(month)")
    }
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
