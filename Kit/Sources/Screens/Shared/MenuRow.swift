import Catalog
import Engine
import Ink
import SwiftUI

/// One line of the menu: small drawing, name, English name, dotted leader and strength.
public struct MenuRow: View {
    let drink: DrinkSummary
    var showsStatus: Bool
    @Environment(\.inkTheme) private var theme

    public init(_ drink: DrinkSummary, showsStatus: Bool = false) {
        self.drink = drink
        self.showsStatus = showsStatus
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 14) {
            FolioDrink(recipe: drink.recipe, wash: false)
                .frame(width: 48, height: 66)
                .padding(.top, -4)
            VStack(alignment: .leading, spacing: 5) {
                // A long name takes the line for itself, and wraps before it pushes the strength off the page.
                ViewThatFits(in: .horizontal) {
                    title(echo: true)
                    title(echo: false)
                }
                Text(drink.recipe.tagline)
                    .font(InkFont.caption(14))
                    .foregroundStyle(theme.inkSoft)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if showsStatus, !drink.needsConfirmation.isEmpty {
                    Text(L10n.tr("需确认材料品类")).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
                }
                if showsStatus, !drink.missing.isEmpty {
                    Text(L10n.tr("还差{0}", drink.missing.map(\.name).joined(separator: L10n.listSeparator)))
                        .font(InkFont.caption(13.5))
                        .foregroundStyle(theme.accent)
                }
            }
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private func title(echo: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(drink.recipe.name)
                .font(InkFont.item())
                .foregroundStyle(theme.ink)
                .layoutPriority(2)
            if echo {
                OriginalName(drink.recipe.name, original: drink.recipe.nameEn)
                    .font(InkFont.english(15))
                    .foregroundStyle(theme.inkSoft)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            LeaderDots()
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
                .frame(minWidth: 12)
            Text(verbatim: drink.strength.compactLabel)
                .font(InkFont.hand(20))
                .foregroundStyle(theme.ink)
                .monospacedDigit()
                .fixedSize()
                .handRoom()
                .layoutPriority(3)
        }
    }

    /// The name, then what stands between it and the glass, as `MenuLine` reads its own; then strength and menu line.
    private var accessibilityText: String {
        let status: String? = if !drink.needsConfirmation.isEmpty { L10n.tr("需确认材料品类") }
            else if !drink.missing.isEmpty { L10n.tr("还差{0}", drink.missing.map(\.name).joined(separator: L10n.listSeparator)) }
            else if drink.usesSubstitute { L10n.tr("替代后可调") }
            else { nil }
        return drink.menuDescription(status: status)
    }
}

extension DrinkSummary {
    /// The existing localized sentences expect an integer followed by a percent
    /// sign. Keep their wording for normal estimates, and never pass a fake zero.
    func menuDescription(status: String? = nil) -> String {
        if !strength.isKnown || strength.isTrace {
            return [recipe.name, status, strength.spokenLabel, recipe.tagline]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: L10n.listSeparator)
        }
        guard let status else { return L10n.tr("{0}，约 {1}% 酒精度，{2}", recipe.name, strength.percent, recipe.tagline) }
        return L10n.tr("{0}，{1}，约 {2}% 酒精度，{3}", recipe.name, status, strength.percent, recipe.tagline)
    }
}

extension Strength {
    /// A stored label may predate a change of ingredients or measurements.
    func confirmsAlcoholFree(_ recipe: Recipe) -> Bool {
        recipe.isNonAlcoholic && isKnown && abv == 0
    }
}

/// Section title in the menu voice: Chinese heading, small English subtitle, optional count.
public struct MenuSectionHeader: View {
    let title: String
    let english: String
    let count: Int?
    @Environment(\.inkTheme) private var theme

    public init(_ title: String, english: String, count: Int? = nil) {
        self.title = title
        self.english = english
        self.count = count
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(InkFont.headline()).foregroundStyle(theme.ink)
                // The English echo is decoration, left out of what VoiceOver reads; at accessibility sizes it gives way
                // to the title.
                if !typeSize.isAccessibilitySize, !english.isEmpty, L10n.showsEnglishEcho(english, title: title) {
                    Text(english).font(InkFont.english(15)).foregroundStyle(theme.inkSoft).lineLimit(1).accessibilityHidden(true)
                }
                Spacer()
                if let count {
                    Text("\(count)").font(InkFont.hand(22)).foregroundStyle(theme.inkSoft).handRoom()
                }
            }
            HandRule(seed: InkRandom.hash(title), color: theme.ink.opacity(0.7))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
