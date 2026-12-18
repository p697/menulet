import Catalog
import Engine
import Ink
import SwiftUI

/// A journal attempt together with its immutable reference, or an explicitly marked present-day comparison.
public struct RecipeTweak: Identifiable, Sendable {
    public var entry: LogEntry
    public var snapshot: RecipeSnapshot
    public var reference: RecipeBaseline?
    public var report: SpecDiff.Report?
    public var usesCurrentRecipe: Bool
    public var id: UUID { entry.id }

    public init?(entry: LogEntry, catalog: Catalog) {
        guard let snapshot = entry.snapshot else { return nil }
        self.entry = entry
        self.snapshot = snapshot
        usesCurrentRecipe = snapshot.baseline == nil
        reference = snapshot.baseline ?? SpecDiff.reference(for: snapshot.recipe, in: catalog).map {
            // The catalog has no historical bottle choice. Do not invent a brand change for an old log.
            RecipeBaseline(recipe: $0, brands: snapshot.brands, ingredients: $0.items.compactMap { catalog[$0.ingredient] })
        }
        report = reference.map { SpecDiff.diff(base: $0, actual: snapshot) }
    }

    public static func history(for recipe: Recipe, entries: [LogEntry], catalog: Catalog) -> [RecipeTweak] {
        entries.filter { $0.snapshot?.recipe.cocktailID == recipe.cocktailID }
            .compactMap { RecipeTweak(entry: $0, catalog: catalog) }
            .sorted { $0.entry.date == $1.entry.date ? $0.id.uuidString < $1.id.uuidString : $0.entry.date > $1.entry.date }
    }

    public static func best(in entries: [RecipeTweak]) -> UUID? {
        entries.filter { $0.entry.rating > 0 }.sorted {
            if $0.entry.rating != $1.entry.rating { return $0.entry.rating > $1.entry.rating }
            return $0.entry.date == $1.entry.date ? $0.id.uuidString < $1.id.uuidString : $0.entry.date > $1.entry.date
        }.first?.id
    }

    func ingredient(_ id: IngredientID, catalog: Catalog) -> String {
        (snapshot.ingredients.first { $0.id == id } ?? reference?.ingredients.first { $0.id == id } ?? catalog[id])?.name ?? id.rawValue
    }
}

/// The same per-glass comparison on the recipe page and in a journal entry.
public struct RecipeChanges: View {
    public let tweak: RecipeTweak
    public let catalog: Catalog
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(tweak: RecipeTweak, catalog: Catalog) { self.tweak = tweak; self.catalog = catalog }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if tweak.usesCurrentRecipe {
                Text(verbatim: tweak.reference == nil ? L10n.tr("参考配方已不在酒单中") : L10n.tr("和现在的配方比"))
                    .font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
            }
            if let report = tweak.report {
                ForEach(Array(report.changes.enumerated()), id: \.offset) { _, change in
                    changeLine(change)
                }
                if report.unchangedIngredients > 0 || report.changes.isEmpty {
                    Text(verbatim: L10n.tr("其余照旧"))
                        .font(InkFont.caption(14)).foregroundStyle(theme.inkSoft)
                }
            }
        }
    }

    @ViewBuilder private func changeLine(_ change: SpecDiff.Change) -> some View {
        switch change {
        case let .amount(id, before, after):
            let name = tweak.ingredient(id, catalog: catalog)
            line(name, before: before.map { Serving.comparison($0, against: after) }, after: after.map { Serving.comparison($0, against: before) },
                 spokenBefore: before.map { Serving.comparison($0, against: after, spoken: true) },
                 spokenAfter: after.map { Serving.comparison($0, against: before, spoken: true) }, amounts: true)
        case let .brand(id, before, after):
            line(tweak.ingredient(id, catalog: catalog) + " · " + L10n.tr("品牌"), before: before, after: after)
        case let .method(before, after): line(L10n.tr("调法"), before: before.name, after: after.name)
        case let .ice(before, after): line(L10n.tr("冰"), before: before.name, after: after.name)
        }
    }

    private func line(_ title: String, before: String?, after: String?, spokenBefore: String? = nil,
                      spokenAfter: String? = nil, amounts: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: title).font(InkFont.body(16)).foregroundStyle(theme.ink)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 9) { values(before: before, after: after, amounts: amounts) }
                VStack(alignment: .leading, spacing: 4) { values(before: before, after: after, amounts: amounts, vertical: true) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("{0}，从 {1} 改成 {2}", title, spokenBefore ?? before ?? L10n.tr("无"), spokenAfter ?? after ?? L10n.tr("无")))
    }

    @ViewBuilder private func values(before: String?, after: String?, amounts: Bool, vertical: Bool = false) -> some View {
        if let before {
            value(before, amounts: amounts, old: true)
                .overlay { if amounts && !typeSize.isAccessibilitySize { HandStrike() } }
        }
        Image(systemName: before == nil ? "plus" : vertical ? "arrow.down" : "arrow.forward").font(InkFont.body(16)).foregroundStyle(theme.inkSoft)
        value(after ?? L10n.tr("无"), amounts: amounts, old: false)
    }

    @ViewBuilder private func value(_ text: String, amounts: Bool, old: Bool) -> some View {
        if amounts {
            Text(amounts: text, size: typeSize.isAccessibilitySize ? 18 : 21)
                .foregroundStyle(old ? theme.inkSoft : theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(verbatim: text).font(InkFont.body(16)).foregroundStyle(old ? theme.inkSoft : theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The newest three attempts and a native push to the complete history. Tapping always replays the stored snapshot.
public struct RecipeTweaks: View {
    public var entries: [RecipeTweak]
    public var catalog: Catalog
    public var replay: (RecipeSnapshot) -> Void
    @Environment(\.inkTheme) private var theme

    public init(entries: [RecipeTweak], catalog: Catalog, replay: @escaping (RecipeSnapshot) -> Void) {
        self.entries = entries; self.catalog = catalog; self.replay = replay
    }

    public var body: some View {
        let best = RecipeTweak.best(in: entries)
        VStack(alignment: .leading, spacing: 16) {
            MenuSectionHeader(L10n.tr("你的改法"), english: "Your tweaks")
            Text(verbatim: L10n.tr("材料 · 每杯用量")).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
            ForEach(Array(entries.prefix(3))) { tweak in row(tweak, best: best) }
            if entries.count > 3 {
                NavigationLink {
                    InkScroll {
                        VStack(alignment: .leading, spacing: 20) {
                            PageHeader(L10n.tr("你的改法"), english: "Your tweaks")
                            Text(verbatim: L10n.tr("材料 · 每杯用量")).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
                            ForEach(entries) { tweak in row(tweak, best: best) }
                        }.padding(24)
                    }
                    .background(PaperBackground())
                    .paperBack()
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                } label: {
                    Label(L10n.tr("查看全部改法"), systemImage: "arrow.forward").font(InkFont.item(16))
                }
                .buttonStyle(.inkQuiet)
            }
        }
    }

    private func row(_ tweak: RecipeTweak, best: UUID?) -> some View {
        Button { replay(tweak.snapshot) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(verbatim: JournalDate.dayLine(tweak.entry.date)).font(InkFont.hand(20))
                        JournalStars(rating: tweak.entry.rating)
                    }
                    Spacer(minLength: 0)
                    if tweak.id == best {
                        InkStatus(L10n.tr("定稿"), mark: .bookmark)
                    }
                }
                RecipeChanges(tweak: tweak, catalog: catalog)
                HandRule(seed: 413, color: theme.inkFaint).padding(.top, 8)
            }
            .foregroundStyle(theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(L10n.tr("照上次再调"))
    }
}
