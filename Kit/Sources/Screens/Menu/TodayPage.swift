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
        /// The picture this month is turning into.
        public var month: (() -> Void)?
        public init() {}
    }

    let day: Day
    let pick: Recipe?
    let reason: String?
    let marks: [Day: DayMark]
    /// The recipes the reader said they drank today.
    let drunk: Set<String>
    /// Said a moment ago with one tap, and nothing written about it since.
    let isFresh: (Recipe) -> Bool
    let actions: Actions

    public init(day: Day, pick: Recipe?, reason: String?, marks: [Day: DayMark], drunk: Set<String> = [],
                isFresh: @escaping (Recipe) -> Bool = { _ in false }, actions: Actions = .init()) {
        (self.day, self.pick, self.reason, self.marks, self.drunk) = (day, pick, reason, marks, drunk)
        (self.isFresh, self.actions) = (isFresh, actions)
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

/// The month as a row of drops, one to a day: the colour poured, larger where it was drunk. A finger along it reads the
/// days, and lifted, turns the page to that day's glass.
struct MonthStrip: View {
    let page: TodayPage
    let viewing: Day?
    /// Today's drop is still on its way, so its place is still open.
    var awaits = false
    /// The drop that has just arrived.
    var landed: Bool
    let choose: (DayMark) -> Void
    let back: () -> Void
    @State private var pointed: Int?
    @State private var width: CGFloat = 1
    @State private var labelWidth: CGFloat = 0
    @GestureState private var pressing = false
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var days: [Day] { page.day.wholeMonth }
    static let height: CGFloat = 44
    private var red: Color { theme.accent }

    var body: some View {
        // Beside a large name the days would have no room left.
        let large = typeSize.isAccessibilitySize
        let line = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 12))
        line {
            let name = Text(verbatim: L10n.date(page.day.date, template: "LLLL")).font(InkFont.body(14.5)).lineLimit(1).fixedSize()
                .foregroundStyle(theme.inkSoft).frame(minHeight: Self.height).contentShape(.rect)
            if let month = page.actions.month {
                Button(action: month) { name }.buttonStyle(.plain).accessibilityIdentifier("home.month")
            } else {
                name.accessibilityHidden(true)
            }
            row
        }
        .frame(height: large ? nil : Self.height)
    }

    private var row: some View {
        HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element) { index, day in
                drop(day, isPointed: pointed == index).frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.height).contentShape(.rect)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .overlay(alignment: .topLeading) { label }
        .gesture(DragGesture(minimumDistance: 0).updating($pressing) { _, down, _ in down = true }
            .onChanged { point(at: $0.location.x) }
            .onEnded { _ in release() })
        .onChange(of: pressing) { _, down in
            // The system may take the finger for itself.
            guard !down else { return }
            Task { if !pressing { withAnimation(.easeOut(duration: 0.2)) { pointed = nil } } }
        }
        .sensoryFeedback(.selection, trigger: pointed) { _, new in new != nil }
        .accessibilityElement()
        .accessibilityLabel(L10n.tr("这个月每天倒的酒"))
        .accessibilityValue(words(for: pointed.map { days[$0] } ?? viewing ?? page.day))
        .accessibilityAdjustableAction { way in
            let now = pointed ?? days.firstIndex(of: viewing ?? page.day) ?? 0
            pointed = min(today, max(0, now + (way == .increment ? 1 : -1)))
        }
        .accessibilityAction { release() }
        .accessibilityIdentifier("home.days")
    }

    private var today: Int { days.firstIndex(of: page.day) ?? 0 }

    @ViewBuilder private func drop(_ day: Day, isPointed: Bool) -> some View {
        let isToday = day == page.day, mark = isToday && awaits ? nil : page.marks[day]
        let color = mark?.colors.first.map { RGB(hex: $0).color }
        // The ring stays off the drops either side: on a phone a day is hardly wider than this.
        let isRinged = day == viewing || isToday && mark != nil
        ZStack {
            if let color {
                Circle().fill(color)
                // A pale drink still has an edge on pale paper.
                Circle().strokeBorder(theme.ink.opacity(0.16), lineWidth: 0.6)
            } else {
                Circle().strokeBorder(isToday ? red : theme.ink.opacity(day > page.day ? 0.13 : 0.24), lineWidth: isToday ? 1.4 : 0.9)
            }
        }
        .frame(width: isRinged ? 5.6 : 7.4, height: isRinged ? 5.6 : 7.4)
        .opacity(mark?.isDrunk == false ? 0.72 : 1)
        .overlay { if isRinged { Circle().strokeBorder(day == viewing ? theme.ink : red, lineWidth: 1).padding(-2.1) } }
        .anchorPreference(key: TodayDrop.self, value: .center) { isToday ? $0 : nil }
        // The colour is there the moment the drop is; only its size springs.
        .animation(reduceMotion ? nil : .spring(response: isPointed ? 0.34 : 0.42, dampingFraction: 0.52)) {
            $0.scaleEffect(isPointed ? 2.1 : isToday && landed ? 2.2 : mark?.isDrunk == true && !isRinged ? 1.28 : 1)
        }
    }

    /// Above the finger, never past either end of the page.
    @ViewBuilder private var label: some View {
        if let pointed {
            let step = width / CGFloat(days.count), mirrored = direction == .rightToLeft
            let middle = step * (CGFloat(mirrored ? days.count - 1 - pointed : pointed) + 0.5)
            Text(verbatim: words(for: days[pointed])).font(InkFont.item(16)).lineLimit(1).fixedSize()
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background { Capsule().fill(theme.paper).shadow(color: .black.opacity(0.15), radius: 6, y: 2) }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { labelWidth = $0 }
                .offset(x: min(width - labelWidth, max(-60, middle - labelWidth / 2)), y: -30)
                .environment(\.layoutDirection, direction)
                .allowsHitTesting(false).accessibilityHidden(true)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .environment(\.layoutDirection, .leftToRight)
                .transition(.opacity)
        }
    }

    private func words(for day: Day) -> String {
        guard let mark = page.marks[day] else {
            return page.date(day) + L10n.clauseSeparator + (day == page.day ? L10n.tr("今天还没倒") : L10n.tr("空着"))
        }
        return [page.date(day), mark.recipe?.name ?? mark.title, mark.isDrunk && !mark.isServed ? L10n.tr("喝过") : nil].compactMap { $0 }.joined(separator: L10n.clauseSeparator)
    }

    private func point(at x: CGFloat) {
        var index = min(days.count - 1, max(0, Int(x / max(1, width) * CGFloat(days.count))))
        if direction == .rightToLeft { index = days.count - 1 - index }
        let next = min(today, index)
        if next != pointed { pointed = next }
    }

    private func release() {
        guard let index = pointed else { return }
        if index == today { back() } else if let mark = page.marks[days[index]] { choose(mark) }
        withAnimation(.easeOut(duration: 0.25)) { pointed = nil }
    }
}

/// Where today's drop belongs, for the colour on its way there.
struct TodayDrop: PreferenceKey {
    static let defaultValue: Anchor<CGPoint>? = nil
    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) { value = value ?? nextValue() }
}
