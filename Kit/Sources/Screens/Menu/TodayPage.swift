import Catalog
import Engine
import Ink
import SwiftUI

/// What the first page knows about its day: the drink picked for it, why, and what the month has seen so far.
public struct TodayPage {
    public struct Actions {
        /// A glass was filled by hand.
        public var pour: (Recipe) -> Void = { _ in }
        /// "真喝了一杯".
        public var drink: (Recipe) -> Void = { _ in }
        /// It was only a tap: the entry it made goes again.
        public var takeBack: (Recipe) -> Void = { _ in }
        /// What was written about today's drink.
        public var open: (Recipe) -> Void = { _ in }
        /// Opens a month's picture.
        public var month: ((MonthPage) -> Void)?
        public init() {}
    }

    let day: Day
    let pick: Recipe?
    let reason: String?
    let marks: [Day: DayMark]
    /// The picture at the foot of the page: this month's, and until it has a glass in it the last one that was painted.
    let month: MonthPage
    /// The recipes the reader said they drank today.
    let drunk: Set<String>
    /// Said a moment ago with one tap, and nothing written about it since.
    let isFresh: (Recipe) -> Bool
    let actions: Actions

    public init(day: Day, pick: Recipe?, reason: String?, marks: [Day: DayMark], months: [MonthPage] = [], drunk: Set<String> = [],
                isFresh: @escaping (Recipe) -> Bool = { _ in false }, actions: Actions = .init()) {
        (self.day, self.pick, self.reason, self.marks, self.drunk) = (day, pick, reason, marks, drunk)
        (self.isFresh, self.actions) = (isFresh, actions)
        month = Self.month(of: months, on: day)
    }

    /// `months` is newest first. Nothing has been painted yet: a blank sheet, for the first glass to fall on.
    static func month(of months: [MonthPage], on day: Day) -> MonthPage {
        let now = MonthPage(year: day.year, month: day.month)
        return months.first { $0.id <= now.id && !$0.painted.isEmpty } ?? now
    }

    /// Nothing poured and nothing drunk yet.
    var isOpen: Bool { marks[day] == nil }

    /// Asked for where its page is already in sight, as across the fold of an open iPhone Duo: the day's own drink comes back to it,
    /// and where it stands already it gives a nod. An empty glass stays as it is, for only a hand on the glass pours.
    @MainActor public func comeBack(catalog: Catalog) {
        let stage = PaintStage.shared
        DrinkDeck.shared.follow([])
        guard let drink = pick.flatMap({ PaintDrink.of($0, catalog: catalog) }) else { return }
        if stage.heading?.id != drink.id { stage.turn(to: drink, direction: -1, entrance: isOpen ? .waiting : .wet) }
        else if stage.poured > 0.05, !stage.isBusy { stage.nudge() }
    }

    func date(_ day: Day) -> String { L10n.date(day.date, template: "MMMd") }

    /// A drink's story in whole sentences, the longest telling first: the page takes the first there is room for.
    static func tellings(_ recipe: Recipe) -> [String] {
        let limit = L10n.isChinese || ["ja", "ko"].contains(L10n.language) ? 46 : 96
        var text = "", told: [String] = []
        (recipe.story ?? "").enumerateSubstrings(in: (recipe.story ?? "").startIndex..., options: [.bySentences]) { sentence, _, _, stop in
            guard let sentence, (text + sentence).trimmingCharacters(in: .whitespaces).count <= limit else { stop = true; return }
            text += sentence
            told.append(text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return told.reversed() + [recipe.tagline]
    }
}

/// The month's own painting, small at the foot of the page. The glass poured today falls into it and is one more in the picture; a
/// tap opens the month out of it. It says nothing of the days between.
struct MonthKeepsake: View {
    let page: TodayPage
    let catalog: Catalog
    /// Today's drop is still in the air, so the picture is still without it.
    var awaits = false
    @State private var shown: MonthPage?
    @State private var nods = 0
    @Environment(\.inkTheme) private var theme
    @Environment(\.inkZoom) private var zoom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Kept for it at the foot of the page.
    static let height: CGFloat = 50
    private var month: MonthPage { shown ?? page.month }
    /// The wall of menus has the same picture; the month grows out of the one that was touched.
    private var source: String { "today." + month.cover }
    private var name: String { L10n.date(month.first.date, template: "LLLL") }

    var body: some View {
        Button { zoom.from(source) { page.actions.month?(month) } } label: {
            HStack(spacing: 10) {
                SmallMonth(page: month, catalog: catalog, nods: nods).frame(height: Self.height - 2)
                    .inkZoomSource(source)
                    .anchorPreference(key: TodayDrop.self, value: .center) { $0 }
                Text(verbatim: name).font(InkFont.body(14.5)).foregroundStyle(theme.inkSoft).lineLimit(1).fixedSize()
            }
            .frame(minHeight: Self.height).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(name)
        .accessibilityValue(month.painted.compactMap { $0.recipe?.name }.joined(separator: L10n.listSeparator))
        .accessibilityIdentifier("home.month")
        .onChange(of: Seen(month: page.month, today: page.marks[page.day], awaits: awaits), initial: true) { old, new in
            guard !new.awaits else { if shown == nil { shown = old.month }; return }
            let isFirst = shown == nil, lands = old.awaits
            shown = new.month
            guard !isFirst, !reduceMotion, lands || old.month.id == new.month.id && old.today != new.today && new.today != nil else { return }
            Task {
                // Written down under a sheet, it is seen once the sheet has gone.
                if !lands { try? await Task.sleep(for: .milliseconds(520)) }
                nods += 1
            }
        }
    }

    private struct Seen: Equatable { let month: MonthPage, today: DayMark?, awaits: Bool }
}

/// The picture itself, which gives a little under a glass that has just come into it.
public struct SmallMonth: View {
    let page: MonthPage
    let catalog: Catalog
    let nods: Int
    @Environment(\.inkTheme) private var theme

    public init(page: MonthPage, catalog: Catalog, nods: Int = 0) { (self.page, self.catalog, self.nods) = (page, catalog, nods) }

    public var body: some View {
        MonthPicture(page: page, catalog: catalog, small: true)
            // A dark frame would melt into the page at night.
            .overlay { if theme.isNight, !page.painted.isEmpty { Rectangle().strokeBorder(theme.ink.opacity(0.26), lineWidth: 0.75) } }
            .keyframeAnimator(initialValue: 1.0, trigger: nods) { $0.scaleEffect($1) } keyframes: { _ in
                CubicKeyframe(1.16, duration: 0.14)
                SpringKeyframe(1, duration: 0.6, spring: .init(response: 0.36, dampingRatio: 0.5))
            }
    }
}

/// Where today's glass belongs, for the colour on its way there.
struct TodayDrop: PreferenceKey {
    static let defaultValue: Anchor<CGPoint>? = nil
    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) { value = value ?? nextValue() }
}
