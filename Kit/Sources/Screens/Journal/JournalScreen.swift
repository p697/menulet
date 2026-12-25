import Catalog
import Ink
import SwiftUI

/// "我的记录" — the drinks the user made, kept like a hand-made bar journal: a sticker calendar on top,
/// then every entry in one running timeline, newest first.
public struct JournalScreen: View {
    public struct Model: Sendable {
        /// Photos here are only drawn as small prints: pass a downsized copy (about 360 px), not the original.
        public var entries: [LogEntry]
        public var catalog: Catalog
        /// Marks today on the calendar and stops paging into the future.
        public var today: Date

        public init(entries: [LogEntry], catalog: Catalog, today: Date = .now) {
            self.entries = entries
            self.catalog = catalog
            self.today = today
        }
    }

    public struct Actions {
        public var open: (LogEntry) -> Void
        public var newEntry: () -> Void

        public init(open: @escaping (LogEntry) -> Void, newEntry: @escaping () -> Void) {
            self.open = open
            self.newEntry = newEntry
        }
    }

    let model: Model
    let actions: Actions
    /// Any date inside the month the calendar shows.
    @Binding var month: Date
    /// The day a sticker just pointed at, underlined for a moment once the timeline gets there.
    @State private var markedDay: Date?
    @State private var fold: ClosedRange<CGFloat>?
    @AccessibilityFocusState private var focusedEntry: UUID?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: Model, month: Binding<Date>, actions: Actions) {
        self.model = model
        _month = month
        self.actions = actions
    }

    public var body: some View {
        let journal = Journal(model)
        if journal.entries.isEmpty {
            EmptyPage {
                header(journal)
            } content: {
                JournalEmptyCard(action: actions.newEntry)
            }
        } else {
            let page = CalendarPage(journal, month: month)
            ScrollViewReader { proxy in
                InkScroll {
                    PaperColumns(enabled: !typeSize.isAccessibilitySize, breakpoint: 820, fold: fold) {
                        VStack(alignment: .leading, spacing: 0) {
                            header(journal)
                            StickerCalendar(page: page, flip: flip, select: { show($0, proxy) },
                                            jump: { start in withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { proxy.scrollTo(TimelineItem.ID.month(start), anchor: .top) } })
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                .padding(.top, 26)
                        }
                        JournalStack {
                            timeline(journal, page: page)
                            Color.clear.frame(height: 40)
                        }
                    }
                    .readsFold($fold, leaving: 300)
                    .frame(maxWidth: 1160)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 22)
                }
            }
            .background(PaperBackground())
            .task(id: markedDay) {
                guard markedDay != nil else { return }
                do { try await Task.sleep(for: .seconds(1.8)) } catch { return }
                withAnimation(Animation.ink(.easeOut(duration: 0.4), reduceMotion: reduceMotion)) { markedDay = nil }
            }
        }
    }

    private func flip(by months: Int) {
        withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { month = JournalDate.addingMonths(months, to: month) }
    }

    /// Every sticker does the same thing: the timeline scrolls to that day and underlines it. Entries open from their rows.
    private func show(_ entries: [LogEntry], _ proxy: ScrollViewProxy) {
        guard let first = entries.first else { return }
        let day = JournalDate.dayStart(first.date)
        withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { proxy.scrollTo(TimelineItem.ID.day(day), anchor: .top) }
        withAnimation(Animation.ink(.easeOut(duration: 0.45).delay(0.25), reduceMotion: reduceMotion)) { markedDay = day }
        focusedEntry = first.id
    }

    // MARK: Header

    /// Writing a new entry lives in the navigation bar, like every page's buttons.
    private func header(_ journal: Journal) -> some View {
        TabPageHeader(L10n.tr("记录"), english: "Journal") {
            if !journal.entries.isEmpty { stats(journal) }
        }
    }

    private func stats(_ journal: Journal) -> some View {
        if let favorite = journal.favorite {
            return CountText("一共 {0} 杯 · 最常调 {1}", count: journal.entries.count, favorite, numberColor: theme.ink)
        }
        return CountText("一共 {0} 杯", count: journal.entries.count, numberColor: theme.ink)
    }

    // MARK: Timeline

    private func timeline(_ journal: Journal, page: CalendarPage) -> some View {
        // Right under the calendar, the month it shows needs no second title.
        let untitled = page.leadsTimeline ? page.start : nil
        return ForEach(journal.items) { item in
            switch item {
            case .month(let start, let count):
                if start == untitled {
                    Color.clear.frame(height: 0)
                } else {
                    MenuSectionHeader(JournalDate.englishMonth(start, today: model.today), english: "", count: count)
                        .padding(.top, 34)
                        .padding(.bottom, 4)
                }
            case .day(let date, let opensMonth):
                DayHeading(date: date, today: model.today, marked: markedDay == date)
                    .padding(.top, opensMonth ? (JournalDate.monthStart(date) == untitled ? 24 : 12) : 18)
            case .entry(let entry):
                Button { actions.open(entry) } label: {
                    JournalRow(entry: entry, recipe: journal.recipe(for: entry), today: nil)
                }
                .buttonStyle(.plain)
                .modifier(VoiceOverLanding(focus: $focusedEntry, id: entry.id))
            }
        }
    }
}

// MARK: - Data

/// Everything the page draws, derived once per render.
struct Journal {
    /// Newest first.
    let entries: [LogEntry]
    let items: [TimelineItem]
    /// Most-made drink, once something has been made more than once.
    let favorite: String?
    let catalog: Catalog
    let today: Date

    init(_ model: JournalScreen.Model) {
        entries = model.entries.sorted { $0.date > $1.date }
        catalog = model.catalog
        today = model.today

        let months = entries.map { JournalDate.monthStart($0.date) }
        var perMonth: [Date: Int] = [:]
        for month in months { perMonth[month, default: 0] += 1 }
        var items: [TimelineItem] = []
        var month: Date?
        var day: Date?
        for (entry, entryMonth) in zip(entries, months) {
            let opensMonth = entryMonth != month
            if opensMonth {
                items.append(.month(entryMonth, count: perMonth[entryMonth] ?? 0))
                month = entryMonth
            }
            let entryDay = JournalDate.dayStart(entry.date)
            if opensMonth || entryDay != day {
                items.append(.day(entryDay, opensMonth: opensMonth))
                day = entryDay
            }
            items.append(.entry(entry))
        }
        self.items = items

        var counts: [String: (count: Int, last: Date)] = [:]
        for entry in entries {
            let current = counts[entry.title]
            counts[entry.title] = ((current?.count ?? 0) + 1, max(current?.last ?? entry.date, entry.date))
        }
        let top = counts.max { a, b in (a.value.count, a.value.last) < (b.value.count, b.value.last) }
        favorite = top.flatMap { $0.value.count > 1 ? $0.key : nil }
    }

    func recipe(for entry: LogEntry) -> Recipe? { entry.recordedRecipe(in: catalog) }
}

/// One line of the timeline.
enum TimelineItem: Identifiable {
    enum ID: Hashable {
        case month(Date)
        case day(Date)
        case entry(UUID)
    }

    case month(Date, count: Int)
    case day(Date, opensMonth: Bool)
    case entry(LogEntry)

    var id: ID {
        switch self {
        case .month(let start, _): .month(start)
        case .day(let date, _): .day(date)
        case .entry(let entry): .entry(entry.id)
        }
    }
}

/// The month the calendar shows.
struct CalendarPage {
    let journal: Journal
    let start: Date
    /// Day of month → that day's entries, newest first.
    let byDay: [Int: [LogEntry]]
    /// Drinks logged this month.
    let count: Int

    init(_ journal: Journal, month: Date) {
        let start = JournalDate.monthStart(month)
        let end = JournalDate.addingMonths(1, to: start)
        let entries = journal.entries.filter { $0.date >= start && $0.date < end }
        self.journal = journal
        self.start = start
        byDay = Dictionary(grouping: entries) { JournalDate.day($0.date) }
        count = entries.count
    }

    var today: Date { journal.today }
    var isCurrentMonth: Bool { start == JournalDate.monthStart(today) }
    /// The timeline opens with this month, right under the calendar.
    var leadsTimeline: Bool { journal.entries.first.map { JournalDate.monthStart($0.date) } == start }
    var canGoBack: Bool { start > JournalDate.monthStart(min(journal.entries.last?.date ?? today, today)) }
    var canGoForward: Bool { start < JournalDate.monthStart(today) }
}

// MARK: - Calendar

/// A month drawn by hand, used as the timeline's index. Days with a drink get a little sticker of it.
struct StickerCalendar: View {
    let page: CalendarPage
    let flip: (Int) -> Void
    let select: ([LogEntry]) -> Void
    /// Scrolls the timeline to a month further down.
    let jump: (Date) -> Void
    @Environment(\.inkTheme) private var theme
    /// Only for where the week starts: Sunday in the US, Monday in most of Europe, or the user's own setting. SwiftUI
    /// keeps it current when the system region changes; date math stays on `JournalDate.calendar`.
    @Environment(\.calendar) private var readerCalendar

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            monthBar
            VStack(spacing: 6) {
                weekdayRow
                grid
                    .id(page.start)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            }
            .contentShape(.rect)
            .simultaneousGesture(swipe)
            footnote
        }
    }

    /// Ties the page to the timeline: says so when the month is empty, or points down to where its drinks are.
    /// Never scrolls on its own, so turning pages keeps the calendar in view.
    @ViewBuilder private var footnote: some View {
        if page.count == 0 {
            Text(verbatim: page.isCurrentMonth ? L10n.tr("这个月还没记过，调一杯吧。") : L10n.tr("这个月没有记录。"))
                .font(InkFont.body(15))
                .foregroundStyle(theme.inkSoft)
                .padding(.top, 2)
        } else if !page.leadsTimeline {
            Button { jump(page.start) } label: {
                HStack(spacing: 5) {
                    Text(L10n.count("查看 {1} 的 {0} 杯", page.count, L10n.date(page.start, template: "yMMMM")))
                    Image(systemName: "arrow.down").fontWeight(.regular)
                }
                .font(InkFont.body(15))
            }
            .buttonStyle(.inkQuiet)
            .padding(.leading, -12)
        }
    }

    /// A clearly sideways swipe turns the page; anything steeper is left to the scroll view.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24).onEnded { value in
            let dx = value.translation.width
            guard abs(dx) > 60, abs(dx) > abs(value.translation.height) * 2 else { return }
            if dx < 0, page.canGoForward { flip(1) }
            if dx > 0, page.canGoBack { flip(-1) }
        }
    }

    private var monthBar: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(JournalDate.englishMonth(page.start, today: page.today))
                .font(InkFont.headline(23))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.date(page.start, template: "yMMMM") + (page.count > 0 ? L10n.count("，记了 {0} 杯", page.count) : ""))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if page.count > 0 {
                // The menu's section-count hand, with "杯" so it does not read as part of the arrows.
                Text(L10n.count("{0} 杯", page.count))
                    .font(InkFont.caption(14))
                    .foregroundStyle(theme.inkSoft)
                    .padding(.trailing, 6)
                    .accessibilityHidden(true)
            }
            InkIconButton(symbol: "chevron.backward", label: L10n.tr("上个月"), size: 15) { flip(-1) }
                .disabled(!page.canGoBack)
            InkIconButton(symbol: "chevron.forward", label: L10n.tr("下个月"), size: 15) { flip(1) }
                .disabled(!page.canGoForward)
        }
        .padding(.trailing, -10)
    }

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(JournalDate.weekdays(startingOn: readerCalendar.firstWeekday).enumerated()), id: \.offset) { _, name in
                Text(name)
                    .font(InkFont.caption(12.5))
                    .foregroundStyle(theme.inkSoft)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 2)
        .overlay(alignment: .bottom) { HandRule(seed: 61, color: theme.inkFaint).offset(y: 6) }
        .accessibilityHidden(true)
    }

    private var grid: some View {
        let calendar = JournalDate.calendar
        let days = calendar.range(of: .day, in: .month, for: page.start)?.count ?? 30
        let leading = (calendar.component(.weekday, from: page.start) - readerCalendar.firstWeekday + 7) % 7
        let cells = Array(repeating: 0, count: leading) + Array(1...days)
        let todayDay = page.isCurrentMonth ? JournalDate.day(page.today) : nil
        let isFuture = { (day: Int) in todayDay.map { day > $0 } ?? (page.start > page.today) }
        return VStack(spacing: 0) {
            ForEach(Array(stride(from: 0, to: cells.count, by: 7)), id: \.self) { row in
                let days = (row..<row + 7).map { $0 < cells.count ? cells[$0] : 0 }
                // Weeks without a sticker fold down to a line of numbers.
                let hasStickers = days.contains { page.byDay[$0] != nil }
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                        DayCell(day: day, entries: page.byDay[day] ?? [], page: page,
                                isToday: day == todayDay, isFuture: isFuture(day), select: select)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.bottom, hasStickers ? 4 : 12)
            }
        }
        .padding(.top, 8)
    }
}

private struct DayCell: View {
    let day: Int
    let entries: [LogEntry]
    let page: CalendarPage
    let isToday: Bool
    let isFuture: Bool
    let select: ([LogEntry]) -> Void
    @Environment(\.inkTheme) private var theme

    /// The day's best drink gets the sticker; ties go to the latest.
    private var featured: LogEntry? { entries.max { ($0.rating, $0.date) < ($1.rating, $1.date) } }

    var body: some View {
        if day == 0 {
            Color.clear.frame(height: 1)
        } else if let featured {
            Button { select(entries) } label: { content(featured) }
                .buttonStyle(.plain)
                .accessibilityLabel([isToday ? L10n.tr("今天") : nil, L10n.date(featured.date, template: "MMMMd")].compactMap { $0 }
                    .joined(separator: L10n.clauseSeparator))
                .accessibilityValue(entries.map(\.title).joined(separator: L10n.listSeparator))
                .accessibilityHint(L10n.tr("轻点跳到这一天的记录"))
        } else {
            content(nil).accessibilityHidden(true)
        }
    }

    private func content(_ featured: LogEntry?) -> some View {
        VStack(spacing: 0) {
            Text("\(day)")
                .font(InkFont.hand(20))
                .handRoom()
                .foregroundStyle(isFuture ? theme.inkFaint : featured == nil ? theme.inkSoft : theme.ink)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 26, minHeight: 22)
                // Today gets a quiet pencil line; circles mean "selected" elsewhere in the app.
                .overlay(alignment: .bottom) {
                    if isToday { HandUnderline(color: theme.inkSoft, seed: 404).frame(width: 20).offset(y: 3) }
                }
            if let featured {
                let recipe = page.journal.recipe(for: featured)
                DrinkSticker(spec: .journal(recipe), portrait: recipe.flatMap(FolioPlate.original),
                             tilt: Double(InkRandom.hash(featured.id.uuidString) % 13) - 6)
                    .frame(width: 46, height: 46)
                    .overlay(alignment: .bottomTrailing) {
                        if entries.count > 1 { count }
                    }
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    /// How many drinks that day, written on a scrap of paper stuck to the sticker's edge.
    private var count: some View {
        Text("\(min(entries.count, 99))")
            .font(InkFont.caption(12))
            .foregroundStyle(theme.ink)
            .lineLimit(1)
            .fixedSize()
            .frame(minWidth: 17, minHeight: 17)
            .background(Circle().fill(theme.paper))
            .overlay { HandRing(color: theme.inkSoft) }
            .offset(x: 2, y: 2)
    }
}

// MARK: - Timeline rows

/// The day a group of entries was made: "10 今天", "9 昨天", "6 周二".
private struct DayHeading: View {
    let date: Date
    let today: Date
    /// Underlined for a moment after a calendar sticker points here.
    let marked: Bool
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("\(JournalDate.day(date))").font(InkFont.hand(24)).foregroundStyle(theme.ink).handRoom()
            Text(JournalDate.relativeDay(date, today: today) ?? JournalDate.weekday(date))
                .font(InkFont.caption(13))
                .foregroundStyle(theme.inkSoft)
        }
        .overlay(alignment: .bottom) {
            if marked {
                HandUnderline(color: theme.inkSoft, seed: 404)
                    .padding(.horizontal, -3)
                    .offset(y: 7)
                    .transition(.asymmetric(insertion: .modifier(active: PenStroke(progress: 0), identity: PenStroke(progress: 1)),
                                            removal: .opacity))
            }
        }
        // Every row already says its date.
        .accessibilityHidden(true)
    }
}

/// Lets VoiceOver land on the first drink of a day the calendar jumped to.
/// ImageRenderer draws focusable views blank, so static renders go without it.
private struct VoiceOverLanding: ViewModifier {
    let focus: AccessibilityFocusState<UUID?>.Binding
    let id: UUID
    @Environment(\.isStaticRender) private var isStatic

    func body(content: Content) -> some View {
        if isStatic { content } else { content.accessibilityFocused(focus, equals: id) }
    }
}

/// Reveals a mark left to right, as the pen draws it.
private struct PenStroke: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content.mask(alignment: .leading) { Rectangle().scaleEffect(x: progress, anchor: .leading) }
    }
}

/// One journal line: the drink (or its photo), name, stars, day and time, tags and the note.
struct JournalRow: View {
    let entry: LogEntry
    let recipe: Recipe?
    /// Nil under a heading that already gives the day.
    var today: Date? = .now
    @ScaledMetric(relativeTo: .caption) private var starSize: CGFloat = 12
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // Big type needs the whole width: the picture goes above the words.
                VStack(alignment: .leading, spacing: 8) {
                    thumbnail
                    words(stacked: true)
                }
            } else {
                HStack(alignment: .top, spacing: 14) {
                    thumbnail
                    words(stacked: false)
                }
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var thumbnail: some View {
        EntryThumbnail(entry: entry, recipe: recipe)
            .frame(width: 48, height: 66)
            .padding(.top, -4)
    }

    private func words(stacked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if stacked {
                title
                stars
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    title
                    Spacer(minLength: 0)
                    stars.alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 1 }
                }
            }
            meta
            if !entry.note.isEmpty {
                Text(entry.note)
                    .font(InkFont.body(15))
                    .foregroundStyle(theme.ink.opacity(0.85))
                    .lineSpacing(3)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
    }

    private var title: some View {
        Text(entry.title)
            .font(InkFont.item())
            .foregroundStyle(theme.ink)
            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
    }

    @ViewBuilder private var stars: some View {
        if entry.rating > 0 { JournalStars(rating: entry.rating, size: starSize) }
    }

    private var meta: some View {
        let tags = entry.tags.isEmpty ? "" : " · " + entry.tags.joined(separator: " · ")
        let moment = today.map { JournalDate.moment(entry.date, today: $0) } ?? JournalDate.time(entry.date)
        return Text(verbatim: moment + tags)
            .font(InkFont.caption(13.5))
            .foregroundStyle(theme.inkSoft)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
    }

    private var accessibilityText: String {
        var parts = ["\(JournalDate.dayLine(entry.date)) \(JournalDate.time(entry.date))", entry.title]
        if entry.rating > 0 { parts.append(L10n.tr("{0} 颗星", entry.rating)) }
        parts += entry.tags
        if !entry.note.isEmpty { parts.append(entry.note) }
        return parts.joined(separator: L10n.clauseSeparator)
    }
}

/// The small picture beside an entry: the user's photo as a little print, otherwise the drawing.
struct EntryThumbnail: View {
    let entry: LogEntry
    let recipe: Recipe?
    @Environment(\.inkTheme) private var theme

    var body: some View {
        if let photo = entry.photo {
            JournalPhoto(data: photo, id: entry.id.uuidString, side: 60)
                .frame(width: 42, height: 56)
                .clipped()
                .padding(2.5)
                .background(theme.shine.opacity(theme.isNight ? 0.85 : 1))
                .overlay { Rectangle().strokeBorder(theme.inkFaint.opacity(0.6), lineWidth: 0.5) }
                .rotationEffect(.degrees(-3))
        } else if let recipe {
            FolioDrink(recipe: recipe, wash: false)
        } else {
            DrinkIllustration(.journal(nil))
        }
    }
}

// MARK: - Empty

/// First visit: a few stickers waiting, one sentence, one button.
struct JournalEmptyCard: View {
    let action: () -> Void
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 18) {
            stickers
            Text(verbatim: L10n.tr("调完一杯，拍下来记在这里。"))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .font(InkFont.headline(19))
                .foregroundStyle(theme.ink)
                .padding(.top, 8)
            Text(verbatim: L10n.tr("每记一杯，月历上就多一张小贴纸。写两句味道，下次就知道怎么调得更好。"))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 290)
                .font(InkFont.body(15))
                .foregroundStyle(theme.inkSoft)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            Button(action: action) {
                Label(L10n.tr("记下第一杯"), systemImage: "camera").labelStyle(InkLabelStyle())
            }
            .buttonStyle(.ink)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 12)
    }

    /// A handful of keepsakes. The print picks up the same recipe artwork as its journal entry.
    @ViewBuilder private var stickers: some View {
        if CoastArt.available {
            HStack(spacing: -18) {
                ForEach(Array(["mojito", "spritz", "negroni"].enumerated()), id: \.element) { index, key in
                    VStack(spacing: 2) {
                        FolioPlate(key).frame(width: 91, height: 91)
                        if let name = Catalog.shared.recipe(key)?.name {
                            Text(verbatim: name).font(InkFont.caption(13)).lineLimit(1).minimumScaleFactor(0.65)
                                .foregroundStyle(theme.ink)
                        }
                    }
                    .frame(width: 101, height: 126)
                    .background(theme.paper)
                    .overlay(Rectangle().strokeBorder(theme.inkFaint, lineWidth: 0.6))
                    .rotationEffect(.degrees([-10.0, 1, 11][index]))
                    .offset(y: index == 1 ? -16 : 0)
                    .zIndex(index == 1 ? 1 : 0)
                }
            }
            .padding(.vertical, 18)
            .accessibilityHidden(true)
        } else {
            blankStickers
        }
    }

    private var blankStickers: some View {
        let specs = [
            DrinkSpec(glass: .highball, look: DrinkLook(colors: ["#DDEBC8"], opacity: 0.55, bubbles: true), ice: .cubes,
                      garnish: [.mint, .limeWheel], seed: 12),
            DrinkSpec(glass: .coupe, look: DrinkLook(colors: ["#F1E4B0"], opacity: 0.6, fill: 0.78), ice: .none,
                      garnish: [.limeWheel], seed: 24),
            DrinkSpec(glass: .rocks, look: DrinkLook(colors: ["#B8232F"], opacity: 0.75, fill: 0.62), ice: .bigCube,
                      garnish: [.orangeTwist], seed: 31),
        ]
        return HStack(spacing: -14) {
            ForEach(Array(specs.enumerated()), id: \.offset) { index, spec in
                DrinkSticker(spec: spec, tilt: [-9.0, 2, 10][index])
                    .frame(width: 84, height: 84)
                    .offset(y: index == 1 ? -8 : 0)
            }
        }
        .accessibilityHidden(true)
    }
}
